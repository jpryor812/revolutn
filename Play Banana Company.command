#!/bin/zsh
set -eu
cd "${0:A:h}"
for app in "$HOME/Downloads/Godot.app" /Applications/Godot.app; do
  if [[ -x "$app/Contents/MacOS/Godot" ]]; then
    if [[ ! -d .godot/imported || ! -s .godot/global_script_class_cache.cfg ]]; then
      echo "Preparing Banana Company for first play…"
      "$app/Contents/MacOS/Godot" --headless --path "$PWD" --import
    fi
    exec "$app/Contents/MacOS/Godot" --path "$PWD" "$@"
  fi
done
echo "Open project.godot with Godot 4.7.2 to play Banana Company."
exit 1
