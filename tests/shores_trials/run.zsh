#!/bin/zsh
# A long physics run can exceed check_industrial's 12,000-frame limit.
set -eu
cd "${0:A:h}/../.."
engine="${GODOT_BIN:-$HOME/Downloads/Godot.app/Contents/MacOS/Godot}"
[[ -x "$engine" ]] || engine=/Applications/Godot.app/Contents/MacOS/Godot
[[ -x "$engine" ]] || { echo "Set GODOT_BIN to the Godot 4.7.2 executable"; exit 1; }
export HOME=$(mktemp -d "${TMPDIR:-/tmp}/shores.XXXXXXXX")
echo "Trial log in $HOME/trial.log"
set -o pipefail
"$engine" --path "$PWD" --headless --fixed-fps 30 -s res://tests/test_island_playtest.gd 2>&1 | tee "$HOME/trial.log"
grep -q 'TRIAL .* FAILURES 0' "$HOME/trial.log"
if grep -q 'SCRIPT ERROR' "$HOME/trial.log"; then exit 1; fi
