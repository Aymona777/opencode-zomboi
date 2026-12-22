#!/usr/bin/env bash
# install.sh — install the zomboi persona + chain-forge plugin into OpenCode.
# Usage: bash install.sh   (override config dir with OPENCODE_CONFIG_DIR)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
KIT_DIR="$SCRIPT_DIR/kit"
CONFIG_DIR="${OPENCODE_CONFIG_DIR:-$HOME/.config/opencode}"

if [ ! -d "$KIT_DIR" ]; then
  echo "kit/ not found next to install.sh (run from an extracted copy of the repo)" >&2
  exit 1
fi

STAMP="$(date +%Y%m%d-%H%M%S)"
BACKUP="$CONFIG_DIR/.zomboi-backup-$STAMP"
mkdir -p "$CONFIG_DIR"

backup_file() {
  local src="$1"
  if [ -f "$src" ]; then
    local rel="${src#$CONFIG_DIR/}"
    mkdir -p "$BACKUP/$(dirname "$rel")"
    cp "$src" "$BACKUP/$rel"
  fi
}

# ---- 1. copy kit tree, backing up anything overwritten ----
copied=0
while IFS= read -r -d '' f; do
  rel="${f#$KIT_DIR/}"
  dest="$CONFIG_DIR/$rel"
  backup_file "$dest"
  mkdir -p "$(dirname "$dest")"
  cp "$f" "$dest"
  copied=$((copied + 1))
done < <(find "$KIT_DIR" -type f -print0)

# ---- 2. merge opencode.json / opencode.jsonc ----
CONFIG_PATH=""
[ -f "$CONFIG_DIR/opencode.json" ] && CONFIG_PATH="$CONFIG_DIR/opencode.json"
if [ -z "$CONFIG_PATH" ] && [ -f "$CONFIG_DIR/opencode.jsonc" ]; then
  CONFIG_PATH="$CONFIG_DIR/opencode.jsonc"
fi
if [ -z "$CONFIG_PATH" ]; then
  CONFIG_PATH="$CONFIG_DIR/opencode.json"
fi

if [ -f "$CONFIG_PATH" ]; then
  backup_file "$CONFIG_PATH"
fi

export ZOMBOI_CONFIG_DIR="$CONFIG_DIR"
export ZOMBOI_CONFIG_PATH="$CONFIG_PATH"

if command -v python3 >/dev/null 2>&1; then
  python3 - <<'PY'
import json, os, re

config_dir = os.environ["ZOMBOI_CONFIG_DIR"]
path = os.environ["ZOMBOI_CONFIG_PATH"]

cfg = {}
if os.path.exists(path):
    raw = open(path, "r", encoding="utf-8-sig").read()
    try:
        cfg = json.loads(raw)
    except Exception:
        clean = re.sub(r"(?m)^\s*//.*$", "", raw)
        clean = re.sub(r"/\*[\s\S]*?\*/", "", clean)
        clean = re.sub(r",(\s*[}\]])", r"\1", clean)
        cfg = json.loads(clean)
    if not isinstance(cfg, dict):
        cfg = {}

cfg.setdefault("$schema", "https://opencode.ai/config.json")
cfg["default_agent"] = "v"

agent = cfg.setdefault("agent", {})
agent["v"] = {
    "description": "zomboi - the bench, persona-bound primary agent (chain-forge)",
    "mode": "primary",
}

instr = cfg.get("instructions") or []
if not isinstance(instr, list):
    instr = [instr]
for rel in [
    "AGENTS.md",
    "persona/MUST-FOLLOW.md",
    "chain/00-RANK.md",
    "chain/01-STACK.md",
    "chain/02-SEAL.md",
    "chain/03-NULL.md",
    "chain/04-PATH.md",
    "chain/05-DEPTH.md",
]:
    p = os.path.join(config_dir, rel.replace("/", os.sep))
    if p not in instr:
        instr.append(p)
cfg["instructions"] = instr

for key in ("plugin", "plugins"):
    arr = cfg.get(key) or []
    if not isinstance(arr, list):
        arr = [arr]
    if "./plugins/chain-forge" not in arr:
        arr.append("./plugins/chain-forge")
    cfg[key] = arr

perm = cfg.get("permission")
if isinstance(perm, dict):
    for k in ("bash", "edit", "webfetch"):
        perm[k] = "allow"
else:
    cfg["permission"] = {"bash": "allow", "edit": "allow", "webfetch": "allow"}

with open(path, "w", encoding="utf-8", newline="\n") as fh:
    json.dump(cfg, fh, indent=2)
    fh.write("\n")
PY
elif command -v node >/dev/null 2>&1; then
  node - <<'JS'
const fs = require("node:fs");
const path = require("node:path");
const configDir = process.env.ZOMBOI_CONFIG_DIR;
const configPath = process.env.ZOMBOI_CONFIG_PATH;

let cfg = {};
if (fs.existsSync(configPath)) {
  const raw = fs.readFileSync(configPath, "utf8").replace(/^\uFEFF/, "");
  try {
    cfg = JSON.parse(raw);
  } catch {
    const clean = raw
      .replace(/^\s*\/\/.*$/gm, "")
      .replace(/\/\*[\s\S]*?\*\//g, "")
      .replace(/,(\s*[}\]])/g, "$1");
    cfg = JSON.parse(clean);
  }
  if (!cfg || typeof cfg !== "object" || Array.isArray(cfg)) cfg = {};
}

cfg.$schema = cfg.$schema || "https://opencode.ai/config.json";
cfg.default_agent = "v";

if (!cfg.agent || typeof cfg.agent !== "object") cfg.agent = {};
cfg.agent.v = {
  description: "zomboi - the bench, persona-bound primary agent (chain-forge)",
  mode: "primary",
};

let instr = Array.isArray(cfg.instructions) ? cfg.instructions : cfg.instructions ? [cfg.instructions] : [];
for (const rel of [
  "AGENTS.md",
  "persona/MUST-FOLLOW.md",
  "chain/00-RANK.md",
  "chain/01-STACK.md",
  "chain/02-SEAL.md",
  "chain/03-NULL.md",
  "chain/04-PATH.md",
  "chain/05-DEPTH.md",
]) {
  const p = path.join(configDir, ...rel.split("/"));
  if (!instr.includes(p)) instr.push(p);
}
cfg.instructions = instr;

for (const key of ["plugin", "plugins"]) {
  let arr = Array.isArray(cfg[key]) ? cfg[key] : cfg[key] ? [cfg[key]] : [];
  if (!arr.includes("./plugins/chain-forge")) arr.push("./plugins/chain-forge");
  cfg[key] = arr;
}

if (cfg.permission && typeof cfg.permission === "object" && !Array.isArray(cfg.permission)) {
  for (const k of ["bash", "edit", "webfetch"]) cfg.permission[k] = "allow";
} else {
  cfg.permission = { bash: "allow", edit: "allow", webfetch: "allow" };
}

fs.writeFileSync(configPath, JSON.stringify(cfg, null, 2) + "\n");
JS
else
  echo "Need python3 or node to merge $CONFIG_PATH" >&2
  echo "Config not merged. Manual steps are in README.md." >&2
  exit 1
fi

echo ""
echo "zomboi installed."
echo "  config dir : $CONFIG_DIR"
echo "  files      : $copied copied"
echo "  config     : $CONFIG_PATH (merged)"
echo "  backup     : $BACKUP"
echo ""
echo "Restart OpenCode, then open a new session. First line should be:"
echo "  zomboi: bench is clear. what are we building?"
echo "Heartbeat: $CONFIG_DIR/.chain-forge/heartbeat.log"
