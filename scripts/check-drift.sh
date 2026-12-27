#!/usr/bin/env bash
# Read-only drift check comparing this repo's templates/snapshots against live host & container files.
# Source overrides from ~/.config/dsh-browser.env or set env vars directly.
set -euo pipefail

if [[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/dsh-browser.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "${XDG_CONFIG_HOME:-$HOME/.config}/dsh-browser.env"
  set +a
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CONTAINER_CLI="${CONTAINER_CLI:-podman}"
DSH_CONTAINER="${DSH_CONTAINER:-dsh}"
DSH_PLUGIN_SRC="${DSH_PLUGIN_SRC:-/root/.dsh/packages/dsh-browser-view}"
DSH_CHROMIUM_ROOT="${DSH_CHROMIUM_ROOT:-/root/.dsh/chromium-bin}"
DRIFT=0

check_host() {
  local repo_file="$1" live_file="$2"
  if [[ ! -f "$live_file" ]]; then
    echo "MISSING (host): $live_file"
    DRIFT=1
  elif ! diff -q "$repo_file" "$live_file" >/dev/null 2>&1; then
    echo "DRIFT   (host): $live_file"
    DRIFT=1
  else
    echo "OK      (host): $live_file"
  fi
}

check_host_template() {
  local tmpl_file="$1" live_file="$2"
  if [[ ! -f "$live_file" ]]; then
    echo "MISSING (host): $live_file"
    DRIFT=1
  elif ! sed "s|@HOME@|$HOME|g" "$tmpl_file" | grep -v '^#' | diff -q - <(grep -v '^#' "$live_file") >/dev/null 2>&1; then
    echo "DRIFT   (host): $live_file"
    DRIFT=1
  else
    echo "OK      (host): $live_file"
  fi
}

check_container() {
  local repo_file="$1" container_path="$2"
  if ! "$CONTAINER_CLI" exec "$DSH_CONTAINER" test -f "$container_path" 2>/dev/null; then
    echo "MISSING ($DSH_CONTAINER): $container_path"
    DRIFT=1
  elif ! "$CONTAINER_CLI" exec "$DSH_CONTAINER" cat "$container_path" | diff -q "$repo_file" - >/dev/null 2>&1; then
    echo "DRIFT   ($DSH_CONTAINER): $container_path"
    DRIFT=1
  else
    echo "OK      ($DSH_CONTAINER): $container_path"
  fi
}

check_host "$ROOT/deploy/systemd/dsh-cdp-browser.service" "$HOME/.config/systemd/user/dsh-cdp-browser.service"
check_host "$ROOT/deploy/systemd/dsh-cdp-browser-testing.service" "$HOME/.config/systemd/user/dsh-cdp-browser-testing.service"
check_host "$ROOT/deploy/desktop/dsh-browser-desktop.sh" "$HOME/.local/bin/dsh-browser-desktop.sh"
check_host_template "$ROOT/deploy/desktop/dsh-browser.desktop.in" "$HOME/.local/share/applications/dsh-browser.desktop"
check_host "$ROOT/deploy/desktop/dsh-browser.svg" "$HOME/.local/share/icons/hicolor/scalable/apps/dsh-browser.svg"
check_host "$ROOT/deploy/desktop/dsh-browser-home.html" "$HOME/.local/share/dsh-browser-home.html"

if command -v "$CONTAINER_CLI" >/dev/null 2>&1 && "$CONTAINER_CLI" exec "$DSH_CONTAINER" true >/dev/null 2>&1; then
  check_container "$ROOT/deploy/container/chromium-bin/launch-cdp-persistent.sh" "$DSH_CHROMIUM_ROOT/launch-cdp-persistent.sh"
  check_container "$ROOT/deploy/container/chromium-bin/launch-cdp-profile.sh" "$DSH_CHROMIUM_ROOT/launch-cdp-profile.sh"
  check_container "$ROOT/deploy/container/chromium-bin/fonts.conf" "$DSH_CHROMIUM_ROOT/fonts/fonts.conf"
  check_container "$ROOT/deploy/container/plugin/relink.sh" "$DSH_PLUGIN_SRC/relink.sh"
  check_container "$ROOT/deploy/container/plugin/home.html" "$DSH_PLUGIN_SRC/home.html"
else
  echo "SKIP    ($DSH_CONTAINER): container '$DSH_CONTAINER' not reachable via '$CONTAINER_CLI'"
fi

if [[ "$DRIFT" -ne 0 ]]; then
  echo ""
  echo "Drift detected. Review diffs above before syncing."
  exit 1
fi
echo ""
echo "All checked host and container snapshots match live files."
