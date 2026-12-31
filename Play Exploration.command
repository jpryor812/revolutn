#!/bin/zsh
set -eu
cd "${0:A:h}"
exec zsh "Play Banana Company.command" res://scenes/main.tscn "$@"
