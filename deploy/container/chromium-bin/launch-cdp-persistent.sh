#!/usr/bin/env bash
# Launch persistent headless Chromium (Personal profile) with loopback CDP.
set -euo pipefail

PORT="${1:-${DSH_CDP_PORT:-9225}}"
CDP_HOST="${DSH_CDP_HOST:-127.0.0.1}"
CHROMIUM_ROOT="${DSH_CHROMIUM_ROOT:-/root/.dsh/chromium-bin}"
LIBROOT="$CHROMIUM_ROOT/debs/libroot"
BIN="${DSH_CHROMIUM_BIN:-$CHROMIUM_ROOT/out/chrome-headless-shell-linux64/chrome-headless-shell}"
UDD="${DSH_PROFILE_DIR:-/root/.dsh/browser-profile}"
FONTCACHE_DIR="${DSH_FONTCACHE_DIR:-$CHROMIUM_ROOT/fontcache}"

export LD_LIBRARY_PATH="$LIBROOT/usr/lib/x86_64-linux-gnu:$LIBROOT/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export FONTCONFIG_FILE="${DSH_FONTCONFIG_FILE:-$CHROMIUM_ROOT/fonts/fonts.conf}"
export FONTCONFIG_PATH="${DSH_FONTCONFIG_PATH:-$CHROMIUM_ROOT/fonts}"

mkdir -p "$UDD" "$FONTCACHE_DIR"

# Clean stale Singleton* locks only if no chrome-headless-shell owns this exact profile dir.
node -e '
const fs = require("fs"), path = require("path");
const udd = process.argv[1];
let alive = false;
for (const e of fs.readdirSync("/proc")) {
  if (!/^[0-9]+$/.test(e) || Number(e) === process.pid) continue;
  try {
    const cmd = fs.readFileSync(path.join("/proc", e, "cmdline"), "utf8");
    if (cmd.split("\0")[0].includes("chrome-headless-shell") && cmd.split("\0").includes("--user-data-dir=" + udd)) {
      alive = true;
      break;
    }
  } catch {}
}
if (!alive) {
  for (const f of ["SingletonLock", "SingletonSocket", "SingletonCookie"]) {
    try { fs.unlinkSync(path.join(udd, f)); } catch {}
  }
}
' "$UDD"

exec "$BIN" \
  --no-sandbox \
  --headless \
  --disable-dev-shm-usage \
  --disable-gpu \
  --no-first-run \
  --no-default-browser-check \
  --window-size=1280,800 \
  --remote-debugging-address="$CDP_HOST" \
  --remote-debugging-port="$PORT" \
  --user-data-dir="$UDD" \
  about:blank
