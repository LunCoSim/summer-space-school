#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TWIN_ROOT="$(cd -- "${script_dir}/.." && pwd)"
source "${script_dir}/luncosim_config.sh"
load_luncosim_config
luncosim_bin="$(resolve_luncosim_bin)"
cd "$(resolve_luncosim_run_root "${luncosim_bin}")"
"${luncosim_bin}" test --scene "${TWIN_ROOT}/sim/scenes/tests/rover_workshop.usda" \
  --verdict-channel ROVER_WORKSHOP --max-ticks 7200 --api "${ROVER_WORKSHOP_API_PORT:-4231}"
