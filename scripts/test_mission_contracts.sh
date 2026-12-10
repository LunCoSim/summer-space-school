#!/usr/bin/env bash
#
# Product-contract audit for the Summer Space School Twin.
#
# Runtime gates prove the live simulation. This companion checks the authored
# learning/presentation contract that headless simulation cannot render: every
# lesson exposes its completion policy, temporary UI/control state is cleaned
# up, and mission outcomes have stable telemetry mnemonics.

set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"

expect() {
    local file="$1"
    local pattern="$2"
    local label="$3"
    if ! rg -q -- "$pattern" "$root/$file"; then
        echo "FAIL: $label ($file)" >&2
        exit 1
    fi
}

expect twin.toml '"usd.runtime_persistence" = false' \
    'Twin opens the authored scene without saved runtime overrides'

# These five authored lesson programs are the product journey. Their order is
# the smoke gate's explicit launch order, not a second USD schema.
for lesson in \
    ss1_the_site route_check ss2_follow_route ss3_radio_shadow ss4_scored_run; do
    expect "sim/tutorials/${lesson}.rhai" 'fn on_start' "lesson source $lesson"
done

# Route assessment, route completion, link-loss hand-off and scoring each need
# an authored observable policy.
expect sim/tutorials/route_check.rhai 'worst_grade\(\)' 'route-grade calculation'
expect sim/tutorials/route_check.rhai 'rover_slip_limit\(\)' 'rover-specific route limit'
expect sim/tutorials/ss2_follow_route.rhai 'objective\("return_home"' 'route return objective'
expect sim/tutorials/ss3_radio_shadow.rhai 'subscribe\("link.los"\)' 'radio-loss telemetry subscription'
expect sim/tutorials/ss3_radio_shadow.rhai 'SetControlPath' 'radio-loss control hand-off'
expect sim/tutorials/ss4_scored_run.rhai 'emit\("SCORE"' 'scored-run telemetry'
expect sim/tutorials/ss4_scored_run.rhai 'fn update_hud' 'scored-run live HUD'

# Temporary presentation and control state must be retracted on abandonment.
expect sim/tutorials/route_check.rhai 'fn on_stop' 'route-check cleanup hook'
expect sim/tutorials/route_check.rhai 'overlay\(false\)' 'route-check overlay cleanup'
expect sim/tutorials/ss3_radio_shadow.rhai 'fn on_stop' 'radio-shadow cleanup hook'
expect sim/tutorials/ss3_radio_shadow.rhai 'SetControlPath.*down: false' 'radio-shadow control cleanup'
expect sim/tutorials/ss4_scored_run.rhai 'fn on_stop' 'scored-run cleanup hook'
expect sim/tutorials/ss4_scored_run.rhai 'clear_hint\(\)' 'scored-run HUD cleanup'

# Mission results are exported through the shared typed telemetry bus. These
# mnemonics are documented in sim/scenarios/README.md for UI/API consumers.
for metric in \
    SS_MISSION_OBJECTIVE SS_MOBILITY_PATH_M SS_POWER_SOC_FINAL \
    SS_THERMAL_MOTOR_TEMP_PEAK_K SS_COMMS_LINK_LOST_BITS \
    SS_COMMS_DOWNLINK_SECONDS SS_COMMS_LINK_STATE SS_COMMS_LINK_CONNECTED \
    SS_POINTING_MAST_YAW_PEAK_RAD SS_POINTING_MAST_ELEVATION_PEAK_RAD SCORE; do
    expect sim/scenarios/missions/lunar_shift.rhai "emit\(\"$metric\"" "Lunar Shift telemetry $metric"
done
for metric in SS_APOLLO_SOC_INITIAL SS_APOLLO_SOLAR_POWER_W SS_APOLLO_MOTOR_TEMP_K OBJECTIVE_READY; do
    expect sim/scenarios/missions/apollo15_resource_recovery.rhai "emit\(\"$metric\"" "Apollo telemetry $metric"
done

expect sim/rovers/lunokhod2.usda 'double outputs:soc.connect' \
    "Lunokhod battery SOC boundary"
expect sim/rovers/lunokhod2.usda 'outputs:battery_capacity_ah.connect' \
    "Lunokhod battery capacity boundary"
expect sim/rovers/lunokhod2.usda 'double outputs:solar_power.connect' \
    "Lunokhod solar production boundary"
expect sim/rovers/lunokhod2.usda 'outputs:solar_available_power.connect' \
    "Lunokhod sunlight-available power boundary"
expect sim/rovers/lunokhod2.usda 'outputs:battery_discharge_power.connect' \
    "Lunokhod battery discharge power boundary"

# Continuous channels live on the subsystem that owns their port. The telemetry
# browser therefore presents them in native entity groups, while the mnemonic
# prefixes keep recordings and API exports grouped the same way.
for channel in \
    mobility.speed power.battery_soc thermal.motor_temp_left \
    comms.downlink_rate; do
    expect sim/scenes/missions/lunar_shift.usda "lunco:telemetry:name = \"$channel\"" \
        "Lunar Shift grouped continuous telemetry $channel"
done

echo "PASS: Summer Space School mission, presentation, and telemetry contracts"
