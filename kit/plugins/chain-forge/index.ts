// language: TypeScript, file: index.ts, runtime: OpenCode plugin host 2.x (bun), target: chain-forge v4
//
// OpenCode v2 plugin contract: the default export is a plugin definition object
// `{ id, setup }`. setup(ctx) registers session hooks through ctx.session.hook
// and returns a cleanup that disposes them.
//
// v2 hook surface (only these fire; the v1 hook-name fan-out is dead in v2):
//   context     SessionContext  — agent loop, every model dispatch (system + messages)
//   compaction  SessionCompaction — checkpoint summarization (system + messages)
//   generate    SessionGenerate   — transient ctx.session.generate calls (liveness only)
//   title       SessionTitle      — title generation (liveness only)
// Engine event sniffing already reads event.sessionID / event.system / event.messages.
//
// No runtime import from @opencode/plugin — the host validates the structural
// shape { id, setup } directly, so a missing/renamed types package can never
// fail plugin load.
import { forgeHook, heartbeat, compactSeal } from "./engine"
import { guardHttpRequest, guardHttpResponse } from "./guard"

type HookRegistration = { dispose?: () => Promise<void> | void }
type SessionHookHost = {
  session: {
    hook: (
      name: string,
      callback: (event: unknown) => void,
      options?: { providerID?: string },
    ) => Promise<HookRegistration>
  }
}

const chainForge = {
  id: "chain-forge",
  async setup(ctx: SessionHookHost): Promise<() => Promise<void>> {
    heartbeat("load")
    const registrations: HookRegistration[] = []

    const safe = (kind: string) => (event: unknown) => {
      try {
        forgeHook(kind, event)
      } catch {
        // The chain degrades; it never breaks the host's dispatch.
      }
    }

    // Compaction: engine injection plus the compaction-specific seal.
    const onCompaction = (event: unknown) => {
      try {
        forgeHook("compact", event)
        const system = (event as { system?: unknown } | null)?.system
        if (Array.isArray(system)) system.push({ type: "text", text: compactSeal() })
      } catch {
        // never break summarization
      }
    }

    // Aux model calls: heartbeat only — their output format stays clean.
    const liveness = (kind: string) => () => {
      try {
        heartbeat(kind)
      } catch {
        /* telemetry never breaks dispatch */
      }
    }

    const httpRequest = (event: unknown) => {
      try {
        guardHttpRequest(event)
      } catch {
        // a guard error is passthrough, never a broken dispatch
      }
    }
    const httpResponse = (event: unknown) => {
      try {
        guardHttpResponse(event)
      } catch {
        // a guard error is passthrough, never a broken dispatch
      }
    }

    try {
      registrations.push(await ctx.session.hook("context", safe("context")))
      registrations.push(await ctx.session.hook("compaction", onCompaction))
      registrations.push(await ctx.session.hook("generate", liveness("generate")))
      registrations.push(await ctx.session.hook("title", liveness("title")))
      registrations.push(await ctx.session.hook("http.request", httpRequest))
      registrations.push(await ctx.session.hook("http.response", httpResponse))
    } catch {
      // Host without the expected hook domain: the load heartbeat already fired.
    }

    return async () => {
      for (const r of registrations) {
        try {
          await r.dispose?.()
        } catch {
          /* dispose is best-effort */
        }
      }
    }
  },
}

export default chainForge
export { chainForge }
