#!/bin/zsh
# Five Shores tests. Older campaigns and graphical captures run separately.
set -eu
cd "${0:A:h}/.."
suites=(five_shores)
for file in tests/test_island_*.gd; do
  case "$file" in
    tests/test_island_capture.gd|tests/test_island_travel.gd|tests/test_island_view.gd) continue ;;
  esac
  suites+=("${${file:t:r}#test_}")
done
exec zsh tools/check_charter.zsh "${suites[@]}"
