#!/usr/bin/env bash
# Shared configuration for the Twin-owned LunCoSim acceptance gates.
#
# This file is sourced by the gates. Machine-local values may be placed in
# <Twin>/.env (which is ignored by the parent repository), or supplied in the
# environment. A packaged binary normally runs from the Twin root; a source
# target/debug binary is run from its workspace root so its development assets
# remain available.

load_luncosim_config() {
    local config_file="${TWIN_ROOT}/.env"
    if [[ ! -e "${config_file}" ]]; then
        return 0
    fi
    if [[ ! -r "${config_file}" ]]; then
        echo "LunCoSim config is not readable: ${config_file}" >&2
        return 2
    fi

    # Preserve explicit environment values over .env values. This keeps CI and
    # one-off invocations able to select a binary without editing local config.
    local env_bin="${LUNCOSIM_BIN-}" env_bin_set="${LUNCOSIM_BIN+x}"
    local env_port="${LUNCOSIM_TEST_API_PORT-}" env_port_set="${LUNCOSIM_TEST_API_PORT+x}"

    # .env is an explicitly trusted, local shell configuration file. It is
    # never committed; see .env.example for the supported variables.
    # shellcheck disable=SC1090
    source "${config_file}"

    [[ -n "${env_bin_set}" ]] && LUNCOSIM_BIN="${env_bin}"
    [[ -n "${env_port_set}" ]] && LUNCOSIM_TEST_API_PORT="${env_port}"

    # Cache ownership belongs to the installed LunCoSim copy. Ignore stale
    # shell/.env values so an old workspace override cannot change the runtime
    # cache behind the handover gate's back.
    unset LUNCOSIM_CACHE
}

resolve_luncosim_bin() {
    if [[ -n "${LUNCOSIM_BIN:-}" ]]; then
        if [[ ! -x "${LUNCOSIM_BIN}" ]]; then
            echo "LUNCOSIM_BIN is not executable: ${LUNCOSIM_BIN}" >&2
            return 2
        fi
        printf '%s\n' "${LUNCOSIM_BIN}"
        return 0
    fi

    local command_name
    for command_name in luncosim luncosim.exe; do
        if command -v "${command_name}" >/dev/null 2>&1; then
            command -v "${command_name}"
            return 0
        fi
    done

    echo "LunCoSim executable was not found on PATH." >&2
    echo "Set LUNCOSIM_BIN in ${TWIN_ROOT}/.env to the installed binary or AppImage." >&2
    return 2
}

resolve_luncosim_run_root() {
    local binary="$1"
    local binary_dir source_root
    binary_dir="$(cd -- "$(dirname -- "${binary}")" && pwd)"
    source_root="$(cd -- "${binary_dir}/../.." && pwd)"
    if [[ -f "${source_root}/Cargo.toml" && -d "${source_root}/assets" ]]; then
        printf '%s\n' "${source_root}"
    else
        # Packaged binaries resolve their own assets relative to the binary;
        # the Twin root is the correct cwd for twin:// scene content.
        printf '%s\n' "${TWIN_ROOT}"
    fi
}
