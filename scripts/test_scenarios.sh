#!/usr/bin/env bash
#
# One product-level gate for every Summer Space School scenario.
#
# The tutorial script validates all tutorial Rhai sources and starts each lesson
# through the public API. The two mission scripts validate their source/scene
# pairs and wait for their scenario-owned verdict channels. Keep this orchestration
# in the Twin: it tests authored product behaviour, not an engine-private detail.

set -euo pipefail

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

"${script_dir}/test_tutorials.sh"
"${script_dir}/test_route_interaction.sh"
"${script_dir}/test_mission_contracts.sh"
"${script_dir}/test_lunar_shift_acceptance.sh"
"${script_dir}/test_apollo15_resource_recovery.sh"
"${script_dir}/test_lunokhod2_physics.sh"
"${script_dir}/test_lunokhod2_handling.sh"
"${script_dir}/test_lunokhod2_antenna_mount.sh"

echo "PASS: all Summer Space School scenarios"
