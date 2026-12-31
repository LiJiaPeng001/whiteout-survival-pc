#!/bin/bash
set +e
ROOT="/Users/chai-peng/Desktop/project/whiteout-survival-pc"
GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
cd "$ROOT"

pass_count=0
fail_count=0
run_phase() {
  local n="$1"
  local mode="$2"
  echo "===== PHASE $n $mode ====="
  local scene="res://tests/phase${n}_boot.tscn"
  local out="/tmp/frost_p${n}_${mode:-run}.txt"
  if [ "$n" = "1" ]; then
    "$GODOT" --headless --path . --scene "$scene" -- --mode="$mode" > "$out" 2>&1
  else
    "$GODOT" --headless --path . --scene "$scene" > "$out" 2>&1
  fi
  if grep -q "SCRIPT ERROR" "$out"; then
    echo SCRIPT_ERROR; grep "SCRIPT ERROR\|Parse Error" "$out" | head -15
    fail_count=$((fail_count+1)); return
  fi
  if grep -E "PASS" "$out" | tail -2; then pass_count=$((pass_count+1)); else
    echo NO_PASS; grep -E "PHASE|FAIL|ERROR|PASS" "$out" | tail -15; fail_count=$((fail_count+1)); fi
}
run_phase 1 fresh
run_phase 1 reload
for n in 2 3 4 5 6 7 8; do run_phase $n run; done
echo SUMMARY pass=$pass_count fail=$fail_count

mkdir -p export/macos export/windows
"$GODOT" --headless --path . --export-release "macOS" "export/macos/Frosthold.zip" > /tmp/ex_mac.txt 2>&1
echo MAC_EXIT=$?
tail -5 /tmp/ex_mac.txt
if [ -f export/macos/Frosthold.zip ]; then rm -rf export/macos/Frosthold.app; ditto -x -k export/macos/Frosthold.zip export/macos/; fi
"$GODOT" --headless --path . --export-release "Windows Desktop" "export/windows/Frosthold.exe" > /tmp/ex_win.txt 2>&1
echo WIN_EXIT=$?
tail -5 /tmp/ex_win.txt
ls -la export/macos/ export/windows/ | head -20

SAVE_DIR="$HOME/Library/Application Support/Godot/app_userdata/Frosthold/saves"
mkdir -p "$SAVE_DIR"
SRC="/Users/chai-peng/Desktop/project/frosthold-save-backup/ui3d-polish-20261231-093919/saves"
if [ ! -f "$SRC/slot_1.json" ]; then SRC="/Users/chai-peng/Desktop/project/frosthold-save-backup/ui3d-20261231-092513/saves"; fi
echo RESTORE_FROM=$SRC
cp -R "$SRC"/. "$SAVE_DIR"/
ls -la "$SAVE_DIR"

git add -A
git status -sb | head -40
git commit -m "$(cat <<'EOF'
Polish 3D town: clearer hearth kitchen lumber and UI layout

Hide floating labels until hover/selection, shrink perimeter trees,
expand the city map when the detail panel is closed, and rebuild the
hearth, kitchen, and lumber camp so fire, cookware, and the saw read
in still screenshots.
EOF
)"
git log -1 --format='%H %s'