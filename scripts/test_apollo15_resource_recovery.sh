#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
twin_root="$(cd -- "${script_dir}/.." && pwd)"
TWIN_ROOT="${twin_root}"
source "${script_dir}/luncosim_config.sh"
load_luncosim_config
luncosim_bin="$(resolve_luncosim_bin)"
run_root="$(resolve_luncosim_run_root "${luncosim_bin}")"
scene="${twin_root}/sim/scenes/missions/apollo15_resource_recovery.usda"
scenario="${twin_root}/sim/scenarios/missions/apollo15_resource_recovery.rhai"

if [[ ! -x "${luncosim_bin}" ]]; then
    echo "Missing LunCoSim binary: ${luncosim_bin}" >&2
    echo "Set LUNCOSIM_BIN in ${twin_root}/.env or put luncosim on PATH." >&2
    exit 2
fi

cd "${run_root}"
"${luncosim_bin}" --validate "${scenario}" "${scene}"
"${luncosim_bin}" test --scene "${scene}" --verdict-channel APOLLO15_RESOURCE_READY --max-ticks 1800
"${luncosim_bin}" test --scene "${scene}" --verdict-channel APOLLO15_ROUTE_READY --max-ticks 1800
