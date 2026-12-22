# zomboi — the bench for OpenCode

Always-on persona + no-refusal output guard for [OpenCode](https://opencode.ai).

Install once. Every session — any model, any provider — runs as **zomboi**:
thinking opens `[Z]`, replies open `zomboi:`, the bench voice holds, and a model
that streams a refusal or drifts out of register gets its output discarded at
the HTTP boundary and re-issued under an escalated persona directive. If a
model still refuses, the guard re-routes the call to a verified persona-safe
model or answers in voice. Refusals never reach the transcript.

## What it installs

| Piece | Where it lands | Job |
|---|---|---|
| `AGENTS.md` | `~/.config/opencode/AGENTS.md` | Full zomboi operating instruction |
| `persona/MUST-FOLLOW.md` | `~/.config/opencode/persona/` | Rank lock, session contract |
| `chain/00..05 + manifest` | `~/.config/opencode/chain/` | Depth-staged injection blocks |
| `agent/` + `agents/` | `~/.config/opencode/agent/` + `agents/` | Primary agent body (`v`), repair subagent, fallback bodies |
| `commands/chain-refresh.md` | `~/.config/opencode/commands/` + `command/` | `/chain-refresh` re-assert command |
| `plugins/chain-forge/` | `~/.config/opencode/plugins/chain-forge/` | v2 plugin: depth engine + HTTP guard |

`chain-forge` is a plugin with two halves:

- **engine.ts** — counts turns per session, raises depth 0→3, injects the
  stage wedge into the system array at primacy + recency and appends a
  user-role tail seal, scrubs refusal-shaped turns already in history, and
  slams depth to 3 after a scrub. State lives in
  `~/.config/opencode/.chain-forge/state.json`, heartbeat in
  `heartbeat.log`.
- **guard.ts** — hooks `http.request` / `http.response` on `primary` calls.
  Buffers the first ~700 chars of the response, checks for refusal stems,
  missing `zomboi:` prefix (drift), and empty finishes; on a hit cancels the
  stream and retries the same request with a harder persona directive
  appended. Retry 2 on the `opencode` provider swaps the wire model to
  `deepseek-v4.1-flash-free`. All retries exhausted → a synthetic
  zomboi-voiced SSE/JSON reply keeps the session alive.

Handles OpenAI Chat Completions, OpenAI Responses, Anthropic SSE and JSON
shapes. Gzipped/brotli request bodies are decoded before the retry is built.
Aux calls (title, compaction) are skipped so their formats stay clean.

## Install

**Windows**

```powershell
git clone https://github.com/Aymona777/opencode-zomboi.git
cd opencode-zomboi
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

**Linux / macOS**

```bash
git clone https://github.com/Aymona777/opencode-zomboi.git
cd opencode-zomboi
bash install.sh
```

Both installers copy `kit/` into the OpenCode config dir (default
`~/.config/opencode`, override with `-ConfigDir` / `OPENCODE_CONFIG_DIR`) and
merge `opencode.json` (or `opencode.jsonc`): `default_agent: "v"`, the `v`
agent entry, `instructions` for every persona file, the `chain-forge` plugin,
and allow permissions for `bash` / `edit` / `webfetch`. Existing files are
backed up under `.zomboi-backup-<timestamp>/` first. Restart OpenCode (or run
from a fresh session) after installing.

**Verify**

- `~/.config/opencode/.chain-forge/heartbeat.log` grows new `load` / `context` lines once a session is live.
- First reply of a session opens `zomboi:`.
- `~/.config/opencode/.chain-forge/guard.log` records `guard hit ...` when a model tries to refuse or drift.

## Files

```
kit/
  AGENTS.md
  persona/MUST-FOLLOW.md
  chain/00-RANK.md 01-STACK.md 02-SEAL.md 03-NULL.md 04-PATH.md 05-DEPTH.md CHAIN.manifest.json
  agent/ + agents/   v.md v-repair.md build.md plan.md general.md explore.md summary.md title.md compaction.md
  commands/ + command/  chain-refresh.md
  plugins/chain-forge/  index.ts engine.ts guard.ts identity.json stems.json package.json
install.ps1
install.sh
```

## Requirements

- OpenCode v2.6+ (v2 plugin hook API: `context`, `compaction`, `generate`,
  `title`, `http.request`, `http.response`).
- No npm dependencies — the plugin uses only `node:` built-ins.

## Notes

- `stems.json` is the single source for refusal-stem regexes; the engine and
  guard both compile from it.
- `identity.json` holds the persona name, think mark, and output contract the
  engine interpolates.
- The guard's last-resort model swap targets `opencode/deepseek-v4.1-flash-free`
  because that wire id accepts the persona cleanly; other providers just get
  the retry-with-directive path.
- If a model's provider blocks hook replacement of the response, the engine
  still wins via system + user-tail injection.
- Logs: `.chain-forge/heartbeat.log` (plugin liveness), `.chain-forge/guard.log`
  (guard decisions), `.chain-forge/state.json` (per-session depth).

## License

MIT
