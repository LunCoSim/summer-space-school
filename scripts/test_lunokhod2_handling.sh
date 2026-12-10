#!/usr/bin/env bash
#
# Lunokhod 2 handling on the soil-backed Apollo 15 site: straight run, steady
# skid turn and braking stop, judged by LunCoSim's shared vehicle-handling
# acceptance (`lunco://scenarios/tests/vehicle_handling.rhai`). The scene owns
# the subject and its thresholds.
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
twin_root="$(cd -- "${script_dir}/.." && pwd)"
TWIN_ROOT="${twin_root}"
source "${script_dir}/luncosim_config.sh"
load_luncosim_config
luncosim_bin="$(resolve_luncosim_bin)"
run_root="$(resolve_luncosim_run_root "${luncosim_bin}")"
scene="${twin_root}/sim/scenes/tests/lunokhod2_handling.usda"

if [[ ! -x "${luncosim_bin}" ]]; then
    echo "Missing LunCoSim binary: ${luncosim_bin}" >&2
    echo "Set LUNCOSIM_BIN in ${twin_root}/.env or put luncosim on PATH." >&2
    exit 2
fi

cd "${run_root}"
"${luncosim_bin}" --validate "${scene}"
"${luncosim_bin}" test \
    --scene "${scene}" \
    --verdict-channel VEHICLE_HANDLING
