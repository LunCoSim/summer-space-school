# Summer Space School scenario tests

**Scenarios → Scenario** lists the workshop, terrain traverses and mission
scenes. The separate **Test Scenarios** submenu lists the fixtures under
`sim/scenes/tests/`, with their observers under `sim/scenarios/tests/`.
`twin.toml` registers both folders explicitly, following the Tesla Roadster
Twin's menu structure. Twin tests remain available in that submenu regardless
of the global Library test-visibility setting.

Every scenario is tested through its authored public entry point. Run the full
suite from the Twin root:

```bash
bash scripts/test_scenarios.sh
```

| Scenario | Asset | Behavioural test |
| --- | --- | --- |
| The Site, Check the Route, Fly the Route, Radio Shadow, Scored Run | `sim/tutorials/*.rhai` | `scripts/test_tutorials.sh` validates each lesson source and launches it through the generic `RunScenarioAsset` command. |
| Apollo 15 Modelica startup | `sim/scenarios/tests/modelica_startup.rhai` | Run `scripts/test_modelica_startup.sh` on the actual Apollo 15 terrain; requires advancing drivetrain and equipment/electrical networks, solar current, battery state, and the powered radio’s sampled range and solved capacity. |
| Rover Mission Lab workshop | `sim/scenarios/tests/rover_workshop.rhai` | `scripts/test_rover_workshop.sh` exercises UI actions, idle mast pointing, payload-off holding, real radio occlusion, conserved data and two recorded attempts plus camera off/on power, slew demand, visible waypoints and positive/negative photo geometry and verifies live screen and cutaway transitions against the USD generation. |
| Rover mission systems | `sim/scenarios/tests/rover_mission_systems.rhai` | `scripts/test_rover_mission_systems.sh` exercises the powered OBC/EPS, camera inversion, finite memory, payload shedding and radio recovery through 17 assertions. |
| Mission/presentation/telemetry contract | tutorial hooks, mission Rhai | `scripts/test_mission_contracts.sh` checks the authored learning journey, route and radio policies, score/HUD and cleanup hooks, and stable telemetry mnemonics. |
| Lunar Shift | `sim/scenarios/missions/lunar_shift.rhai` | `scripts/test_lunar_shift_acceptance.sh` validates the source and scene, then requires the deterministic mission verdict. |
| Apollo 15 Resource Recovery | `sim/scenarios/missions/apollo15_resource_recovery.rhai` | `scripts/test_apollo15_resource_recovery.sh` validates the source and scene, then requires both resource and route readiness verdicts. |
| Lunokhod 2 structure and flat-ground physics | `sim/scenarios/tests/lunokhod2_physics.rhai` | `scripts/test_lunokhod2_physics.sh` checks composed attachments, the default `variation = "easy"` speed curve, -Z autopilot travel, charging during the ride, bounded upright settling, and mounted-part retention. |
| Lunokhod 2 handling on soil | `lunco://scenarios/tests/vehicle_handling.rhai` (shared LunCoSim acceptance) | `scripts/test_lunokhod2_handling.sh` drives `sim/scenes/tests/lunokhod2_handling.usda` on the soil-backed Apollo 15 site through a straight run, a steady skid turn and a braking stop, and checks speed, heading hold, sideslip, yaw rate, skid pivot, stopping time and brake heading. |
| Lunokhod 2 antenna mount | `sim/scenarios/tests/lunokhod2_antenna_mount.rhai` | `scripts/test_lunokhod2_antenna_mount.sh` checks the shared mast, rod, dish/feed, link endpoint, and rear bracket radio on both `easy` and `authentic` rover variations, plus a negative missing-mount fixture. |
| Lunokhod 2 antenna mount visual | `sim/scenarios/tests/lunokhod2_antenna_mount_visual.rhai` | The same script validates the visual observer; offscreen `--record-offline` runs of `sim/scenes/tests/lunokhod2_antenna_mount_visual.usda` and `sim/scenes/tests/lunokhod2_antenna_mount_top.usda` supply close and top render evidence. |

The tests discover `luncosim` on `PATH`, or read the machine-local
`.env` file. Copy `.env.example` to `.env` and set
`LUNCOSIM_BIN` when LunCoSim was installed outside `PATH`; optionally set
`LUNCOSIM_TEST_API_PORT`. The installed copy owns its bundled assets and
platform-specific user cache, so the handover does not depend on a particular
source-worktree layout.

## Telemetry contract

Events use LunCoSim's typed shared telemetry bus, reaching the black-box log
and API subscribers. Continuous graphs should read the owning subsystem ports;
the final events below are stable mission-summary values.

The Telemetry browser's groups are the owning prims, so Lunar Shift publishes
one channel on each relevant subsystem: `Rover` (`mobility.speed`,
`power.battery_soc`), `Thermal` (`thermal.motor_temp_left`), and `LinkAperture`
(`comms.downlink_rate`). Event mnemonics use the same
`SS_<GROUP>_...` grouping for dashboards and exports.

| Event | Value | Presentation use |
| --- | --- | --- |
| `OBJECTIVE_COMPLETE`, `OBJECTIVE_READY` | objective name | objective rail and mission timeline |
| `SCORE` | integer score | instructor scoreboard and participant debrief |
| `SS_MISSION_OBJECTIVE` | objective name | mission timeline |
| `SS_MOBILITY_PATH_M` | metres | **Mobility** distance card |
| `SS_POWER_SOC_FINAL` | fraction | **Power** energy debrief |
| `SS_THERMAL_MOTOR_TEMP_PEAK_K` | kelvin | **Thermal** safety card |
| `SS_COMMS_LINK_STATE`, `SS_COMMS_LINK_CONNECTED` | `AOS`/`LOS`, boolean | **Comms** live link state |
| `SS_COMMS_LINK_LOST_BITS`, `SS_COMMS_DOWNLINK_SECONDS` | bits, seconds | **Comms** outcome and delivery cards |
| `SS_POINTING_MAST_YAW_PEAK_RAD`, `SS_POINTING_MAST_ELEVATION_PEAK_RAD` | radians | **Pointing** mast-actuation diagnostic |
| `SS_APOLLO_SOC_INITIAL`, `SS_APOLLO_SOLAR_POWER_W`, `SS_APOLLO_MOTOR_TEMP_K` | fraction, watts, kelvin | Apollo briefing readiness panel |

The Lunokhod electrical boundary admits all five solar environment inputs: mount-frame direction, direct-normal irradiance, and terrain visibility. The external environment probe remains outside the acausal component collection.

The Lunokhod electrical boundary exposes the solved `battery_capacity_ah`
model output. The battery and solar-panel components own the live browser
channels `power.battery_soc` and `power.solar_power`. The panel additionally publishes
`solar_available_power` (incident-light production before bus loading), while
the battery publishes signed `battery_net_power` plus separate
`battery_charge_power` and `battery_discharge_power`. Motor members expose
their solved `electrical_power`, `terminal_current_a`, terminal voltage, and
mechanical power through the generated component telemetry. The first and
last are model outputs; capacity is a nameplate value published from the
authored Battery input rather than invented by the UI. `solar_power` remains
the power actually delivered to the loaded bus, so it may fall when motors
draw current without falsely implying that sunlight production fell.

The Lunokhod default `easy` variation is an authored USD opinion: it raises the
motor `inputs:no_load_speed` from 277.83 to 1389.15 rad/s (5x) while retaining
the same 128:1 reduction and wheel radius. The motor, torque boundary, gearbox,
and Avian shaft are collected into the same Modelica network as the battery and
panel. During the scored ride, positive `battery_net_power` and
`battery_charge_power` therefore mean that panel surplus is charging the pack
under the battery equation; no UI or Rust-side charging is injected.

The rover mission equipment, control ports and verification entry point are documented in [ROVER_MISSION.md](../rovers/ROVER_MISSION.md). The mission-systems gate exercises camera inversion, payload shedding, storage overflow and powered RF recovery through the production scene runner.

Lunar Shift uses the articulated antenna component with explicit Earth-direction
probe connections. Its camera and transmitter commands use scalar-port admission.
Acceptance checks their electrical demand in the solar/battery/motor power balance;
strong sunlight can leave the battery charging while equipment operates. The
four-wheel appearance wrapper preserves the standard chassis collider, and its
mission spawn poses clear the authored suspension rest envelope.
