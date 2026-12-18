#!/bin/zsh
set -eu
cd "${0:A:h}"
for app in "$HOME/Downloads/Godot.app" /Applications/Godot.app; do
  if [[ -x "$app/Contents/MacOS/Godot" ]]; then
    exec "$app/Contents/MacOS/Godot" --path "$PWD" -s res://tests/preview_auction.gd "$@"
  fi
done
echo "Open project.godot with Godot 4.7.2 to play Banana Company."
exit 1
