#!/usr/bin/env bash
# Temporarily swap DSH's loopback CDP endpoint from headless container Chromium
# to a visible desktop Chromium/Chrome window on this Linux host.
# When the window closes (or Ctrl+C), the headless systemd service restarts.
#
# Note: http://127.0.0.1:<port> is the Chrome DevTools Protocol (CDP) API port,
# not a web page to open in your regular browser. Use the visible Chromium window
# itself and DSH Web's Browser tab (default: http://127.0.0.1:3080/).
set -euo pipefail

# Optional user overrides
if [[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/dsh-browser.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${XDG_CONFIG_HOME:-$HOME/.config}/dsh-browser.env"
  set +a
fi

PORT="${DSH_CDP_PORT:-9225}"
CDP_HOST="${DSH_CDP_HOST:-127.0.0.1}"
SERVICE_NAME="${DSH_CDP_SERVICE:-dsh-cdp-browser.service}"
WEB_URL="${DSH_WEB_URL:-http://127.0.0.1:3080/}"
HOME_FILE="${DSH_DESKTOP_HOME:-$HOME/.local/share/dsh-browser-home.html}"
HOME_PAGE="file://$HOME_FILE"
FROM_DESKTOP_ENTRY=0

if [[ "${1:-}" == "--desktop-entry" ]]; then
  FROM_DESKTOP_ENTRY=1
  shift
fi

URL="${1:-$HOME_PAGE}"
if [[ "$URL" == "--url" && $# -ge 2 ]]; then
  URL="$2"
fi

# Prefer system Chrome/Chromium (ships with OS AppArmor sandbox profile).
USING_PLAYWRIGHT=0
if [[ -n "${DSH_DESKTOP_CHROME:-}" ]]; then
  CHROME_BIN="$DSH_DESKTOP_CHROME"
elif command -v google-chrome >/dev/null 2>&1; then
  CHROME_BIN="$(command -v google-chrome)"
elif command -v chromium >/dev/null 2>&1; then
  CHROME_BIN="$(command -v chromium)"
elif command -v chromium-browser >/dev/null 2>&1; then
  CHROME_BIN="$(command -v chromium-browser)"
else
  # Fall back to the newest Playwright-cached Chromium under $HOME.
  CHROME_BIN=""
  shopt -s nullglob
  candidates=("$HOME"/.cache/ms-playwright/chromium-*/chrome-linux*/chrome)
  shopt -u nullglob
  if [[ ${#candidates[@]} -gt 0 ]]; then
    CHROME_BIN="${candidates[${#candidates[@]}-1]}"
    USING_PLAYWRIGHT=1
  fi
fi

PROFILE_DIR="${DSH_DESKTOP_PROFILE:-$HOME/.local/share/dsh-browser-desktop-profile}"

if [[ -z "$CHROME_BIN" || ! -x "$CHROME_BIN" ]]; then
  echo "Error: desktop Chrome/Chromium not found. Install google-chrome/chromium or set DSH_DESKTOP_CHROME." >&2
  exit 1
fi

mkdir -p "$PROFILE_DIR"

# If already running on this port (e.g., clicked app icon twice), open a new tab.
if curl -sf "http://$CDP_HOST:$PORT/json/version" >/dev/null 2>&1 && pgrep -f "user-data-dir=$PROFILE_DIR" >/dev/null 2>&1; then
  if [[ "$URL" != "about:blank" ]]; then
    curl -sf -X PUT "http://$CDP_HOST:$PORT/json/new?$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$URL")" >/dev/null || true
  fi
  exit 0
fi

EXTRA_FLAGS=()
if [[ -n "${DSH_DESKTOP_CHROME_FLAGS:-}" ]]; then
  # shellcheck disable=SC2206
  EXTRA_FLAGS=($DSH_DESKTOP_CHROME_FLAGS)
elif [[ "$FROM_DESKTOP_ENTRY" -eq 1 && "$USING_PLAYWRIGHT" -eq 1 ]]; then
  # Playwright Chromium has no SUID sandbox / AppArmor profile on Ubuntu 23.10+.
  # Installing system google-chrome or chromium avoids this branch completely.
  EXTRA_FLAGS=("--no-sandbox")
fi

RESTART_SERVICE=0
cleanup() {
  if [[ "$RESTART_SERVICE" -eq 1 ]]; then
    echo "Restarting $SERVICE_NAME ..."
    systemctl --user start "$SERVICE_NAME" || true
  fi
}
trap cleanup EXIT INT TERM

if systemctl --user is-active --quiet "$SERVICE_NAME" 2>/dev/null; then
  RESTART_SERVICE=1
  echo "Stopping headless $SERVICE_NAME to free port $PORT ..."
  systemctl --user stop "$SERVICE_NAME"
  sleep 1
fi

echo "Launching visible browser: $CHROME_BIN"
echo "CDP endpoint: http://$CDP_HOST:$PORT (for DSH — open $WEB_URL in your regular browser)"
echo "Profile: $PROFILE_DIR"
echo "Close the browser window (or press Ctrl+C) to return to headless container Chromium."

"$CHROME_BIN" \
  "${EXTRA_FLAGS[@]}" \
  --no-first-run \
  --no-default-browser-check \
  --disable-backgrounding-occluded-windows \
  --disable-renderer-backgrounding \
  --disable-background-timer-throttling \
  --window-size=1280,840 \
  --remote-debugging-address="$CDP_HOST" \
  --remote-debugging-port="$PORT" \
  --user-data-dir="$PROFILE_DIR" \
  "$URL"
