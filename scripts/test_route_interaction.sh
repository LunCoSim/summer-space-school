#!/usr/bin/env bash
# Native viewport acceptance for route editing and possession handoff.

set -euo pipefail

TWIN_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
source "${TWIN_ROOT}/scripts/luncosim_config.sh"
load_luncosim_config
BIN="$(resolve_luncosim_bin)"
RUN_ROOT="$(resolve_luncosim_run_root "${BIN}")"
RUNNER="${RUN_ROOT}/scripts/api/run_editor_scene_test.py"
SCENE="${TWIN_ROOT}/sim/scenes/tests/route_window_interaction.usda"
PORT="${LUNCOSIM_ROUTE_EDITOR_API_PORT:-4708}"
TIMEOUT="${LUNCOSIM_ROUTE_EDITOR_TIMEOUT:-300}"
LOG="${RUN_ROOT}/target/scene-tests/route_window_interaction.summer-space-school.log"

if [[ ! -f "${RUNNER}" ]]; then
    echo "missing production editor test runner: ${RUNNER}" >&2
    echo "Set LUNCOSIM_BIN to the source checkout's production binary." >&2
    exit 2
fi
if [[ ! -f "${SCENE}" ]]; then
    echo "missing route interaction scene: ${SCENE}" >&2
    exit 2
fi

export LUNCOSIM_BIN="$(cd "$(dirname "${BIN}")" && pwd)/$(basename "${BIN}")"
export LUNCOSIM_ISOLATED_RUN=1
export LUNCOSIM_EPHEMERAL_SETTINGS=1
mkdir -p "$(dirname "${LOG}")"

python3 "${RUNNER}" \
    --port "${PORT}" \
    --timeout "${TIMEOUT}" \
    --scene "${SCENE}" \
    --log "${LOG}"
