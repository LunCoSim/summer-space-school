#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
twin_root="$(cd -- "${script_dir}/.." && pwd)"
TWIN_ROOT="${twin_root}"
source "${script_dir}/luncosim_config.sh"
load_luncosim_config
luncosim_bin="$(resolve_luncosim_bin)"
run_root="$(resolve_luncosim_run_root "${luncosim_bin}")"
positive_scene="${twin_root}/sim/scenes/tests/lunokhod2_antenna_mount.usda"
positive_scenario="${twin_root}/sim/scenarios/tests/lunokhod2_antenna_mount.rhai"
negative_scene="${twin_root}/sim/scenes/tests/lunokhod2_antenna_mount_negative.usda"
negative_scenario="${twin_root}/sim/scenarios/tests/lunokhod2_antenna_mount_negative.rhai"
visual_scene="${twin_root}/sim/scenes/tests/lunokhod2_antenna_mount_visual.usda"
visual_scenario="${twin_root}/sim/scenarios/tests/lunokhod2_antenna_mount_visual.rhai"
top_scene="${twin_root}/sim/scenes/tests/lunokhod2_antenna_mount_top.usda"

if [[ ! -x "${luncosim_bin}" ]]; then
    echo "Missing LunCoSim binary: ${luncosim_bin}" >&2
    echo "Set LUNCOSIM_BIN in ${twin_root}/.env or put luncosim on PATH." >&2
    exit 2
fi

cd "${run_root}"
"${luncosim_bin}" --validate "${positive_scenario}" "${positive_scene}"
"${luncosim_bin}" test --scene "${positive_scene}" \
    --verdict-channel LUNOKHOD2_ANTENNA_MOUNT

"${luncosim_bin}" --validate "${negative_scenario}" "${negative_scene}"
"${luncosim_bin}" test --scene "${negative_scene}" \
    --verdict-channel LUNOKHOD2_ANTENNA_MOUNT_NEGATIVE

"${luncosim_bin}" --validate "${visual_scenario}" "${visual_scene}"
"${luncosim_bin}" --validate "${top_scene}"
