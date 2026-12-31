#!/bin/bash
# Rebuild the macOS and Windows desktop packages from the current project files.
# Usage:
#   ./export-desktop.sh
# Does not commit. Copies saves aside before exporting.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
cd "$ROOT"

if [ ! -x "$GODOT" ]; then
  echo "找不到 Godot：$GODOT" >&2
  exit 1
fi

SAVE_DIR="$HOME/Library/Application Support/Godot/app_userdata/Frosthold/saves"
BACKUP_DIR="$ROOT/../frosthold-save-backup/export-$(date +%Y%m%d-%H%M%S)"
if [ -d "$SAVE_DIR" ]; then
  mkdir -p "$BACKUP_DIR"
  cp -p "$SAVE_DIR"/. "$BACKUP_DIR"/ 2>/dev/null || true
  echo "已备份存档到 $BACKUP_DIR"
fi

mkdir -p export/macos export/windows

echo "正在导出 macOS…"
"$GODOT" --headless --path . --export-release "macOS" "export/macos/Frosthold.zip"
rm -rf export/macos/Frosthold.app
ditto -x -k export/macos/Frosthold.zip export/macos/

echo "正在导出 Windows…"
"$GODOT" --headless --path . --export-release "Windows Desktop" "export/windows/Frosthold.exe"

echo
echo "导出完成："
ls -lT export/macos/Frosthold.zip export/macos/Frosthold.app export/windows/Frosthold.exe
