#!/bin/zsh
# Run from any directory on macOS. All writes stay in a disposable copy.
set -eu
cd "${0:A:h}/.."
engine="${GODOT_BIN:-$HOME/Downloads/Godot.app/Contents/MacOS/Godot}"
[[ -x "$engine" ]] || engine=/Applications/Godot.app/Contents/MacOS/Godot
[[ -x "$engine" ]] || { echo "Set GODOT_BIN to the Godot 4.7.2 executable"; exit 1; }
work=$(mktemp -d "${TMPDIR:-/tmp}/bc-test.XXXXXXXX")
echo "Isolated project and logs in $work"
for entry in project.godot icon.svg icon.svg.import data assets scenes scripts tests shaders .godot; do
  if [[ -e "$entry" ]]; then
    cp -cR "$entry" "$work/" 2>/dev/null || cp -R "$entry" "$work/"
  fi
done
sed -i '' "s/^config\/name=.*/config\/name=\"BananaTest-${work:t}\"/" "$work/project.godot"
grep -q '^config/name="BananaTest-' "$work/project.godot"
export HOME="$work/home"
mkdir -p "$HOME"
if [[ ! -d "$work/.godot/imported" ]]; then
  "$engine" --path "$work" --headless --import >"$work/import.log" 2>&1
fi
checks=("$@")
if (( $#==0 )); then
  checks=(labor rhythm frontier partners fleet shops campaign_cycle first_steps bahia trade harbor save game_save production management competition deals revolution rival_run)
  for f in tests/test_industrial_*.gd; do
    [[ "$f" == tests/test_industrial_capture.gd ]] && continue
    checks+=("${${f:t:r}#test_}")
  done
fi
failures=0
for testname in "${checks[@]}"; do
  [[ "$testname" =~ '^[a-z0-9_]+$' ]] || exit 2
  logfile="$work/$testname.log"
  result=0
  "$engine" --path "$work" --headless --fixed-fps 30 --quit-after 12000 -s "res://tests/test_$testname.gd" >"$logfile" 2>&1 || result=$?
  if (( result )) || grep -Eq 'SCRIPT ERROR|^ *FAIL([ :]|$)|FAILURES [1-9]|[1-9][0-9]* (errors|failed)' "$logfile"; then
    echo "FAIL $testname ($logfile)"
    (( ++failures ))
  else
    echo "OK $testname"
  fi
done
echo "${#checks[@]} suites • $failures failed"
exit "$failures"
