#!/bin/bash
set +e
ROOT="/Users/chai-peng/Desktop/project/whiteout-survival-pc"
GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
cd "$ROOT"
rm -rf assets/town
rm -f tools/generate_town_art.py
rmdir tools 2>/dev/null || true
BACKUP="/Users/chai-peng/Desktop/project/frosthold-save-backup/ui3d-precheck-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BACKUP"
cp -R "$HOME/Library/Application Support/Godot/app_userdata/Frosthold/saves" "$BACKUP/" 2>/dev/null || true
echo BACKUP=$BACKUP

pass_count=0
fail_count=0

run_phase() {
  local n="$1"
  local mode="$2"
  echo "===== PHASE $n $mode ====="
  local scene="res://tests/phase${n}_boot.tscn"
  local out="/tmp/frost_phase${n}_${mode:-run}.txt"
  if [ ! -f "tests/phase${n}_boot.tscn" ]; then echo missing; fail_count=$((fail_count+1)); return; fi
  if [ "$n" = "1" ]; then
    "$GODOT" --headless --path . --scene "$scene" -- --mode="$mode" > "$out" 2>&1
  else
    "$GODOT" --headless --path . --scene "$scene" > "$out" 2>&1
  fi
  if grep -q "SCRIPT ERROR" "$out"; then
    echo SCRIPT_ERROR
    grep -E "SCRIPT ERROR|Parse Error" "$out" | head -20
    fail_count=$((fail_count+1))
    return
  fi
  if grep -E "PASS" "$out" | tail -3; then
    pass_count=$((pass_count+1))
  else
    echo NO_PASS
    grep -E "PHASE|FAIL|ERROR|PASS" "$out" | tail -20
    fail_count=$((fail_count+1))
  fi
}

run_phase 1 fresh
run_phase 1 reload
for n in 2 3 4 5 6 7 8; do run_phase $n run; done
echo "SUMMARY pass=$pass_count fail=$fail_count"