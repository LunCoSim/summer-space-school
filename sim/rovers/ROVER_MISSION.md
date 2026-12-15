# Summer School rover mission systems

The rover is a Lunokhod-inspired educational vehicle with a modern payload, not a historical reconstruction. This upgrade implements the operator's 2026-10-28 request for realistic instruments, an articulated camera mast, and connected OBC/EPS/data systems. Historical payload context: [LROC's Lunokhod 2 account](https://lroc.im-ldi.com/images/699?language=english). Modern mast precedent: [NASA VIPER pan/tilt stereo cameras](https://www.nasa.gov/general/nasa-viper-robotic-moon-rover-team-raises-its-mighty-mast/). These references support the configuration, not the study power, radiation, geometry or performance values below.

The removed spheres represented camera housings, a magnetometer head and a laser reflector. Their replacements are identifiable stereo optics, fixed front/rear hazard cameras, a fluxgate housing and a six-element demonstration reflector array. The green dish indicator remains a link visualization. The large translucent sphere in the original screenshot is the visual Dome of route waypoint W0, overlapping the rover start. Workshop mode hides waypoint domes while keeping their invisible triggers.

## Ownership and wiring

Each wheel has one axle-centred render group from
`sim/components/wheel_assembly.usda`. Its local +X points inboard. The tread,
rim, reducer and motor sleeve travel together with the wheel. The electrical
motor, transmission and their colliders stay at the chassis mounts. The
visible sleeves are rotationally symmetric and have no colliders.

The flat-ground physics test checks all eight mounting offsets at rest and
measures the hub-to-housing distances under load. It collects composed part
bounds in batches before checking intersections across component families.

`lunokhod2.usda` composes the shared drivetrain and Twin-owned `../components/rover_payload.usda`. USD owns geometry, standard materials, bodies, hinges and connections. `School*.mo` models under `../models` own continuous equipment behavior. The generic engine camera-feed renderer displays a selected native camera without replacing the external viewport. There are no third-party changes.

The existing battery and solar deck remain the electrical sources. EPS distributes power through resistive essential/payload branches; it does not add an ideal voltage source. OBC, recorder and hazard cameras use the essential branch. Science camera, dosimeter, mast and RF amplifier use the shed-able branch. The OBC gates payload capture and explicit transmitter authorization. EPS sheds the payload below its authored SOC threshold and restores it above the separate recovery threshold. Existing traction wiring remains on the battery bus.

Camera and dosimeter traffic enters powered, finite, nonvolatile mass memory. Accepted/rejected writes and delivered service are separate. The RF budget supplies available capacity to the recorder; actual recorder delivery enters the modem. The amplifier consumes electrical power, publishes available carrier independently of duty, and dissipates conversion losses. Traverse scenes obtain actual range/visibility from the antenna aperture. A detached rover has no connected peer by default and stores its traffic. The aperture supplies geometry; radio and data telemetry belong to the electrical network.

Equipment heat combines OBC, camera, detector, memory, mast, EPS and amplifier dissipation through the shared thermal mass/radiator models. This is a lumped equipment thermal study with a prescribed radiative sink, not a complete lunar day/night thermal model. Solar-panel thermal conditions retain their existing separate owner.

## Controls and measurements

Select the rover's `Electrical` network in Models or the live ports view. Its command inputs are:

| Input | Meaning |
|---|---|
| `pan_command_rad`, `tilt_command_rad` | Camera commands in radians, limited by the travel limits and slew rate authored on `MastDrive` (`parameters:pan_limit_rad`, `parameters:tilt_limit_rad`, `parameters:slew_rad_s`; ±pi and 0.35 rad/s). The workshop buttons read the same limits. Pointing requires the powered OBC and payload bus, independently of science acquisition. Tilt pi is inverted. |
| `mast_pan_jog`, `mast_tilt_jog` (rover root) | Held jog demand from -1 to 1. It moves the mast target at the slew rate as an offset on the commanded angle, and the offset stays after release. The rover's `Controls` binds `auxiliary_1`/`auxiliary_2` (I/K by default) to tilt and `auxiliary_3`/`auxiliary_4` (J/L) to pan. `camera_pan_target_rad`/`camera_tilt_target_rad` report the effective target. |
| `payload_request` | 1 enables nonessential payload, subject to EPS SOC admission; 0 sheds it. |
| `science_request`, `hazard_request` | OBC capture duty requests, 0..1. |
| `transmit_request` | OBC RF authorization, 0..1. Disabled retains amplifier standby draw, advertises no RF service and preserves recorder data. |
| `environment_dose_uGy_h` | Prescribed nonnegative radiation environment; illustrative default, not measured lunar-site data. |
| `link_range_m`, `link_connected` | Detached test-fixture inputs; actual traverse scenes wire these to sampled antenna geometry. |

The frame is Y-up, -Z-forward. Pan rotates about mount +Y, then tilt about the pan frame +X. Stereo cameras are native mounted sensor cameras on the tilt body; fixed front/rear cameras are native mounted sensor cameras. Their optical boresight is -Z. `camera_pan_rad`/`camera_tilt_rad` are controller states; read `MastYawJoint.angle` and `MastTiltJoint.angle` for actual native joint positions. The servo is a reduced pointing/power model, not a calibrated electromechanical actuator or brake qualification.

Cumulative `collected_mb`, `delivered_mb` and `rejected_mb` integrate accepted, delivered and rejected traffic in Modelica (decimal MB). They retain one physical accounting history; attempt comparison takes deltas without resetting memory. Equipment power aliases expose the same solved loads.

Useful public outputs include `obc_power_w`, `payload_bus_v`, `payload_permit`, `science_bps`, `hazard_bps`, `stored_gb`, `rejected_bps`, `link_capacity_bps`, `downlink_bps`, `equipment_temperature_k`, `radiation_valid`, `radiation_uGy_h` and `radiation_dose_uGy`.

The dosimeter models finite response time and nonparalyzable detector dead time. `physical_dose_uGy` integrates prescribed exposure even when unpowered; measured accumulated dose advances only when the instrument is operating. A retained reading with `radiation_valid=0` is unavailable, not a current zero-dose observation. Counts are deterministic expected rates, not stochastic event samples. No lunar radiation transport, shielding geometry or radiation damage prediction is claimed.

The camera traffic rates, electrical loads, 8 GB recorder, detector calibration, mast slew, EPS thresholds, thermal capacitance and sink are authored study assumptions. Camera traffic models acquisition and storage load; it is not an encoding of actual rendered pixels. The native sensor cameras provide the actual scene views. The magnetometer housing, penetrometer and reflector are geometry; they do not claim new calibrated science measurements.

## Verification

Run `scripts/test_rover_mission_systems.sh` with `LUNCOSIM_BIN` set to the production binary. The SysML mapping is `SchoolRoverMission::missionSystems` in `twin.toml`. Its finite acceptance rubric is the 17 named assertions in `sim/scenarios/tests/rover_mission_systems.rhai`: powered operation, finite storage overflow, commanded and measured inverted pointing, payload shutdown, essential-service survival, retained data, and RF/payload recovery. The small recorder capacity in that fixture accelerates the storage boundary; the production rover retains 8 GB. A PASS is simulation evidence under these assumptions, not flight qualification.

`sim/scenes/tests/rover_mission_systems.usda` includes a `ReviewCamera` for a headful demonstration. Existing flat-ground mobility acceptance remains `scripts/test_lunokhod2_physics.sh`; real DEM mission operation is a separate check.

The actual Apollo 15 startup gate is `scripts/test_modelica_startup.sh`. It composes the production traverse and checks advancing drivetrain/electrical solvers, solar current, battery charge state, sampled link range, radio capacity, and runtime wiring diagnostics.

## Student entry scene

The default `rover_workshop.usda` references the Apollo 15 traverse, uses an explicit 100 MB teaching recorder, adds a local opaque screen and presents student controls, independent selectable camera windows, a stereo pair and two-attempt comparison. The physical battery and motor limits stay unchanged. [WORKSHOP.md](WORKSHOP.md) is the facilitator runbook, including the three-minute opening, roles, comparison limits and radiation investigation.

The solar deck is clear: the pan/tilt mast is carried by a front chassis bracket, the dish by a rear bracket, the dosimeter and reflector sit on the front face, and the Wi-Fi unit is rear mounted. Electronics and the harness remain below the deck. The panel cell dimensions are 1.44 × 1.44 m, matching the 2.0736 m² electrical area. The mast swept radius stays forward of the panel frame at all admitted pan/tilt angles.

The two mast cameras have a 0.23 m physical stereo baseline. The workshop can open both eyes simultaneously; each additional camera view selects a native camera identity and follows its actual transform. HUD telemetry groups are Twin preferences; scene cards expose bounded width, text scaling and optional dragging.

Camera acquisition is explicitly switched through `science_request` and
`hazard_request`; the classroom profile sets both camera groups' `p_idle_w` to
zero. Acquiring science and hazard groups demand 8 W and 6 W respectively.
Mast electrical demand uses `SchoolMastDrive.p_controller_w` (0.4 W) and
`p_axis_slew_w` (8 W per full-rate axis), exposed as `mast_power_w` alongside
science, hazard, OBC, recorder and radio demand. These are study coefficients,
not measured flight hardware specifications. Renderer view selection, depth
and noise do not command physical acquisition. The workshop gate exercises
power switching and finite motor slew through the solved electrical network.
