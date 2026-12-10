#!/usr/bin/env bash
set -euo pipefail
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TWIN_ROOT="$(cd -- "${script_dir}/.." && pwd)"
source "${script_dir}/luncosim_config.sh"
load_luncosim_config
luncosim_bin="$(resolve_luncosim_bin)"
cd "$(resolve_luncosim_run_root "${luncosim_bin}")"
"${luncosim_bin}" test --scene "${TWIN_ROOT}/sim/scenes/tests/rover_mission_systems.usda" \
    --verification 'SchoolRoverMission::missionSystems' --max-ticks 3600
