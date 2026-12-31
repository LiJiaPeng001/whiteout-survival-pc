#!/bin/bash
set -e
ROOT="/Users/chai-peng/Desktop/project/whiteout-survival-pc"
GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
cd "$ROOT"

# Full UI screenshot
python3 - <<'PY'
from pathlib import Path
p = Path('tests/phase9_visual.gd')
t = p.read_text()
if '01_town_ui.png' not in t:
    t = t.replace('await _shot("01_town_day.png")', 'await _shot("01_town_day.png")\n\tawait _shot_full("01_town_ui.png")')
    t += '''
func _shot_full(name: String) -> void:
\tawait get_tree().process_frame
\tawait get_tree().process_frame
\tvar img: Image = get_viewport().get_texture().get_image()
\tif img == null:
\t\tprint(\"SHOT_FULL_FAILED %s\" % name)
\t\treturn
\timg.save_png(\"%s/%s\" % [OUT_DIR, name])
\timg.save_png(\"%s/%s\" % [DESKTOP_DIR, name])
\tprint(\"SHOT %s size=%sx%s\" % [\"%s/%s\" % [DESKTOP_DIR, name], img.get_width(), img.get_height()])
'''
    p.write_text(t)
    print('patched')
else:
    print('already')
PY

"$GODOT" --path . --rendering-driver opengl3 --scene res://tests/phase9_visual_boot.tscn > /tmp/phase9_vis4.txt 2>&1 &
PID=$!
for i in $(seq 1 90); do
  grep -q "PHASE9_VISUAL" /tmp/phase9_vis4.txt 2>/dev/null && break
  kill -0 $PID 2>/dev/null || break
  sleep 1
done
sleep 2
kill $PID 2>/dev/null || true
wait $PID 2>/dev/null || true
grep -E "SHOT|PHASE9|SCRIPT ERROR" /tmp/phase9_vis4.txt | head -30

# Exports
mkdir -p export/macos export/windows
echo "=== macOS export ==="
"$GODOT" --headless --path . --export-release "macOS" "export/macos/Frosthold.zip" > /tmp/export_mac.txt 2>&1
echo MAC_EXIT=$?
tail -20 /tmp/export_mac.txt
if [ -f export/macos/Frosthold.zip ]; then
  rm -rf export/macos/Frosthold.app
  ditto -x -k export/macos/Frosthold.zip export/macos/
  ls -la export/macos/ | head
fi
echo "=== Windows export ==="
"$GODOT" --headless --path . --export-release "Windows Desktop" "export/windows/Frosthold.exe" > /tmp/export_win.txt 2>&1
echo WIN_EXIT=$?
tail -20 /tmp/export_win.txt
ls -la export/windows/ | head

# Restore player save from earliest ui3d backup that has slot files, else precheck
SAVE_DIR="$HOME/Library/Application Support/Godot/app_userdata/Frosthold/saves"
mkdir -p "$SAVE_DIR"
SRC=""
for d in /Users/chai-peng/Desktop/project/frosthold-save-backup/ui3d-20261231-092513 /Users/chai-peng/Desktop/project/frosthold-save-backup/ui3d-precheck-*; do
  if [ -f "$d/saves/slot_1.json" ]; then SRC="$d/saves"; break; fi
done
if [ -z "$SRC" ]; then
  SRC=$(ls -td /Users/chai-peng/Desktop/project/frosthold-save-backup/*/saves 2>/dev/null | head -1)
fi
echo RESTORE_FROM=$SRC
if [ -n "$SRC" ] && [ -d "$SRC" ]; then
  cp -R "$SRC"/. "$SAVE_DIR"/
  ls -la "$SAVE_DIR"
else
  echo NO_SAVE_TO_RESTORE
fi

# Commit
git status -sb
git add -A
git status -sb | head -40
git commit -m "$(cat <<'EOF'
Replace flat city map with oblique 3D low-poly snow town

City view now uses a SubViewport 3D world with original low-poly
buildings for hearth, kitchen, lumber camp and the rest of the
settlement, Kenney CC0 trees and rocks, paths, and fire/steam/saw FX.
EOF
)"
git log -1 --oneline
git status -sb