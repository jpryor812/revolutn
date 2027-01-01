#!/bin/zsh
# Godot 4.7.2. This hands off to the isolated project and save harness.
set -eu
cd "${0:A:h}/.."
if (( $# )); then
  exec zsh tools/check_industrial.zsh "$@"
fi
suites=(field_desk village_daily village_opening village_finance village_uniforms village_tactics village_damage village_siege village_offensive village_visits village_visit_sites village_roads village_flanks village_orders village_scouts village_yard village_journal village_defense village_supply village_progress village_calendar movement combat gamepad management frontier bahia industrial_defense industrial_defense_routes industrial_design industrial_build industrial_access industrial_inland industrial_councils industrial_journal worker_motion game_save)
for f in tests/test_charter_*.gd tests/test_hybrid_*.gd; do
  suites+=("${${f:t:r}#test_}")
done
exec zsh tools/check_industrial.zsh "${suites[@]}"
