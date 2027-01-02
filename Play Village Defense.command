#!/bin/zsh
set -eu
cd "${0:A:h}"
exec "./Play Banana Company.command" res://scenes/standalone.tscn "$@"
