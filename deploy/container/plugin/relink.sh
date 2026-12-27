#!/usr/bin/env bash
# Sync enhanced dsh-browser-view from source directory into the DSH web profile
# node_modules (a real directory is required so DSH's ESM app-boot hook resolves
# @deepseek-ai/cordis relative to the package realpath).
set -euo pipefail

SRC="${DSH_PLUGIN_SRC:-/root/.dsh/packages/dsh-browser-view}"
TARGET="${DSH_PLUGIN_TARGET:-/root/.dsh/profiles/web/node_modules/@linxin666/dsh-client-ui-browser-view}"
BACKUP="${DSH_BACKUP_DIR:-/root/.dsh/backups/dsh-client-ui-browser-view-orig}"

if [[ -L "$TARGET" ]]; then
  rm -f "$TARGET"
elif [[ -d "$TARGET" && ! -e "$BACKUP" ]]; then
  mkdir -p "$(dirname "$BACKUP")"
  cp -a "$TARGET" "$BACKUP"
fi

mkdir -p "$TARGET"
cp -a "$SRC/package.json" "$SRC/cordis.patch.yml" "$TARGET/"
for opt in icon.svg README.md; do
  [[ -f "$SRC/$opt" ]] && cp -a "$SRC/$opt" "$TARGET/"
done
rm -rf "$TARGET/lib" "$TARGET/locale"
cp -a "$SRC/lib" "$TARGET/lib"
[[ -d "$SRC/locale" ]] && cp -a "$SRC/locale" "$TARGET/locale"
echo "Synced $SRC -> $TARGET"
