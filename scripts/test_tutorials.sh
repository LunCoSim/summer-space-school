#!/usr/bin/env bash
#
# Headless behavioral smoke gate for the Summer Space School Twin.
#
# This lives with the Twin because the lessons, their scene, and their public
# lesson sources are product assets. It starts the production LunCoSim binary
# against this Twin, invokes each lesson through the generic RunScenarioAsset
# command, and requires each scenario's typed startup event. Rhai runtime errors make
# the gate fail.

set -euo pipefail

TWIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "${TWIN_ROOT}/scripts/luncosim_config.sh"
load_luncosim_config
PORT="${LUNCOSIM_TEST_API_PORT:-37411}"
LUNCOSIM_BIN="$(resolve_luncosim_bin)"
RUN_ROOT="$(resolve_luncosim_run_root "${LUNCOSIM_BIN}")"
LOG_DIR="$(mktemp -d "${TMPDIR:-/tmp}/summer-space-school-tutorial-smoke.XXXXXX")"
LOG_FILE="${LOG_DIR}/luncosim.log"
PID=""

cleanup() {
    if [[ -n "${PID}" ]] && kill -0 "${PID}" 2>/dev/null; then
        curl --fail --silent --show-error \
            -H 'Content-Type: application/json' \
            -d '{"type":"ExecuteCommand","command":"Exit","params":{}}' \
            "http://127.0.0.1:${PORT}/api/commands" >/dev/null 2>&1 || true
        for _ in $(seq 1 80); do
            if ! kill -0 "${PID}" 2>/dev/null; then
                break
            fi
            sleep 0.25
        done
        if kill -0 "${PID}" 2>/dev/null; then
            echo "LunCoSim did not stop after typed Exit; log: ${LOG_FILE}" >&2
            # The process is owned by this gate. Do not leave a failed test
            # holding its API port, but keep the typed Exit path authoritative
            # whenever the application close flow responds.
            kill "${PID}" 2>/dev/null || true
        fi
        wait "${PID}" 2>/dev/null || true
    fi
    if curl --fail --silent "http://127.0.0.1:${PORT}/api/commands/schema" >/dev/null 2>&1; then
        echo "API port ${PORT} remained available after cleanup" >&2
    fi
}
trap cleanup EXIT

if [[ ! -x "${LUNCOSIM_BIN}" ]]; then
    echo "missing luncosim binary: ${LUNCOSIM_BIN}" >&2
    echo "Set LUNCOSIM_BIN in ${TWIN_ROOT}/.env or put luncosim on PATH." >&2
    exit 2
fi

if [[ ! -f "${TWIN_ROOT}/sim/scenes/traverse_apollo15.usda" ]]; then
    echo "missing School scene: ${TWIN_ROOT}/sim/scenes/traverse_apollo15.usda" >&2
    exit 2
fi

mapfile -t SCRIPTS < <(find "${TWIN_ROOT}/sim/tutorials" -maxdepth 1 -name '*.rhai' -print | sort)
if [[ ${#SCRIPTS[@]} -eq 0 ]]; then
    echo "no tutorial scripts found" >&2
    exit 2
fi

echo "==> preflight: ${#SCRIPTS[@]} tutorial scripts"
(
    cd "${RUN_ROOT}"
    "${LUNCOSIM_BIN}" --validate "${SCRIPTS[@]}" \
        "${TWIN_ROOT}/sim/scenes/traverse_apollo15.usda"
)

echo "==> start Summer Space School headless on API port ${PORT}"
(
    cd "${RUN_ROOT}"
    "${LUNCOSIM_BIN}" --no-ui --api "${PORT}" \
        --scene "${TWIN_ROOT}/sim/scenes/traverse_apollo15.usda"
) >"${LOG_FILE}" 2>&1 &
PID=$!

for _ in $(seq 1 60); do
    if curl --fail --silent "http://127.0.0.1:${PORT}/api/commands/schema" >/dev/null; then
        break
    fi
    sleep 0.25
done
if ! curl --fail --silent "http://127.0.0.1:${PORT}/api/commands/schema" >/dev/null; then
    echo "LunCoSim API did not become ready; log: ${LOG_FILE}" >&2
    exit 1
fi

api_command() {
    local name="$1"
    local params="$2"
    curl --fail-with-body --silent --show-error \
        -H 'Content-Type: application/json' \
        -d "{\"type\":\"ExecuteCommand\",\"command\":\"${name}\",\"params\":${params}}" \
        "http://127.0.0.1:${PORT}/api/commands"
}

wait_for_lesson_start() {
    local lesson="$1"
    for _ in $(seq 1 240); do
        if rg -q "name=school.lesson.started.*data=\"${lesson}\"" "${LOG_FILE}"; then
            return 0
        fi
        sleep 0.25
    done
    echo "tutorial ${lesson} did not publish its on_start event; log: ${LOG_FILE}" >&2
    return 1
}

assert_no_runtime_errors() {
    if rg -n \
        -e '\[rhai\].*(ERROR|Error|error)' \
        -e 'ERROR.*\[rhai\]' \
        -e 'ERROR.*\[scenario\]' \
        -e 'TUTORIAL_FAILED' \
        -e 'unknown id' \
        -e 'no lesson source' \
        -e 'abandoning' \
        "${LOG_FILE}"; then
        echo "tutorial runtime errors; log retained at ${LOG_FILE}" >&2
        return 1
    fi
}

# Admit the initial Twin before selecting a lesson; its replacement retires
# scenario hosts queued against the previous application world.
scene_target="$(python3 - "${PORT}" <<'PYREADY'
import json,sys,time,urllib.request
port=sys.argv[1]
def command(name,params):
    request=urllib.request.Request(f'http://127.0.0.1:{port}/api/commands',json.dumps(dict(type='ExecuteCommand',command=name,params=params)).encode(),{'Content-Type':'application/json'})
    with urllib.request.urlopen(request,timeout=10) as response:return json.load(response)['data']
end=time.monotonic()+120
while time.monotonic()<end:
    state=command('GetReadiness',{})
    owner=command('GetToolLibrary',{'name':'runtime_ui'})
    if state['ready'] and state['readiness_tracked'] and not state['world_hold'] and state['pending_count']==0 and owner['active_twin'] is not None:
        target=int(command('RunRhai',{'code':'print(find_path("/Traverse"));'})['stdout'].strip())
        if target>0:
            print(target)
            break
    time.sleep(.25)
else:raise SystemExit('Initial Twin did not become ready')
PYREADY
)"

sources=(
    twin://SummerSpaceSchool/sim/tutorials/ss1_the_site.rhai
    twin://SummerSpaceSchool/sim/tutorials/route_check.rhai
    twin://SummerSpaceSchool/sim/tutorials/ss2_follow_route.rhai
    twin://SummerSpaceSchool/sim/tutorials/ss3_radio_shadow.rhai
    twin://SummerSpaceSchool/sim/tutorials/ss4_scored_run.rhai
)
labels=(
    TheSite
    CheckTheRoute
    FlyTheRoute
    RadioShadow
    ScoredRun
)
for index in "${!sources[@]}"; do
    source="${sources[${index}]}"
    lesson="${labels[${index}]}"
    echo "==> ${source}"
    api_command RunScenarioAsset "{\"target\":${scene_target},\"source_asset\":\"${source}\",\"reload_policy\":\"restart\"}"
    # A fixed sleep can race asynchronous scene/model startup and hide a broken
    # on_start. Wait for the authored scenario startup event, which
    # is emitted by on_start, before advancing the lesson.
    wait_for_lesson_start "${lesson}"
    assert_no_runtime_errors
done

assert_no_runtime_errors

echo "PASS: Summer Space School tutorials preflight and execute cleanly"
echo "log: ${LOG_FILE}"
