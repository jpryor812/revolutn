#!/bin/zsh
# Same isolated project, asset import and save handling as the original tests.
set -eu
cd "${0:A:h}/.."
exec zsh tools/check_industrial.zsh hq_land hq_pass hq_landing hq_build hq_citizens hq_economy hq_council hq_combat hq_campaign hq_controls hq_race hq_pacing
