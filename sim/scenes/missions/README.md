# Summer Space School missions

## Apollo 15 Resource Recovery

`apollo15_resource_recovery.usda` is the playable capstone on the real Apollo
15 terrain. It composes the surveyed traverse with one resource-capable rover;
the original visual-fidelity Lunokhod remains disabled, so there is exactly one
vehicle to drive.

The opening mission objectives are deliberately simple and physical: take
control, follow the USD-authored route to the crater-floor POI, and return to
the USD-authored start. The rover begins at `Route/W0`, rather than merely near
the terrain, so the route and return condition share a single source of truth.

Run its two headless contracts from this Twin. The scripts discover an
installed `luncosim` on `PATH`; otherwise configure `LUNCOSIM_BIN` in the
untracked `.env` copied from `.env.example`:

```bash
bash scripts/test_apollo15_resource_recovery.sh
```

They verify separately that:

1. the generated electrical island publishes battery state and solar power and
   the motor thermal model is live; and
2. the playable route endpoints exist and the resource rover is actually at the
   authored start.

The headless runner intentionally has no UI command registry, so its
`SetHint`/`SetObjectives` messages are presentation-only diagnostics, not a
mission failure. Test objective completion itself through an interactive run;
later acceptance slices will add deterministic behaviour-driven checks for
radio, autonomy, science, and scoring.

## Lunar Shift mission

`lunar_shift.usda` is a compact, deterministic vertical slice of the
Summer Space School mission loop. It uses production LunCoSim mechanisms while
keeping policy in Rhai and continuous calculations in Modelica.

## What one run proves

| System | Production asset/model | Automatic evidence |
|---|---|---|
| Mobility | skid rover, raycast wheels, Rhai navigation/control | round-trip path exceeds 18 m |
| Electrical | rover-root synthesized battery, solar panel, four DC motors, science payload, transmitter | parked charge; motor, capture, and downlink discharge; recovery charge |
| Thermal | `RoverMotorThermal.mo` | temperature rises under the driven duty cycle and remains bounded |
| Link geometry | base/rover antennas plus an authored ridge occluder | clear start, deterministic shadow, restored AOS |
| Science, RF, storage | `CameraPayload.mo`, `CommsLink.mo`, `Transmitter.mo` | payload-generated bits fill in shadow, drain after AOS, transmitter draws bus power, no overflow |
| Mast pointing | `EarthTracker.mo`, mast yaw/elevation joints | both joint angle ports exist and each slews by more than 1 mrad |
| Mission policy | `lunar_shift.rhai` | objectives, score, 23 engineering assertions, process exit verdict |

The scenario intentionally uses a short blind leg instead of the full Apollo 15
terrain. Range barely changes, so the ridge—not distance—is the load-bearing
cause of link loss.

Run from this Twin:

```bash
./scripts/test_lunar_shift_acceptance.sh
```

The runner uses the Twin root as its working directory for an installed
package. For a `target/debug` binary it detects and uses that binary's source
workspace, preserving development `lunco://` asset discovery. The normal
installed copy owns its bundled assets and platform-specific user cache.

## Known gaps exposed by the slice

- Solar incidence is derived from the live ephemeris Sun direction and the
  production panel's authored normal. The mission authors its epoch because a
  fixed-time acceptance run must not depend on wall-clock lunar daylight.
- The thermal model uses its authored ambient and command-derived heating; it
  is not coupled to the environment or measured electrical losses.
- The deterministic ridge proves the link occlusion mechanism, but the real
  Apollo terrain route, Earth pointing, multi-hop relay, and UI presentation
  still need separate runtime gates.
- Payload data flows into communications and transmitter demand flows back into
  the electrical island, so the co-simulation scheduler reports that cross-domain
  cycle and applies its documented one-step-per-hop delay. This gate verifies the
  loop is stable; tighter control loops need explicit dependency/delay semantics.
- The acceptance gates use the same authored asset declarations as the runtime.
  A missing terrain or an unresolved connection is a failed runtime setup, not
  a state the mission is allowed to paper over.

## Rhai structure

The mission uses the native Rhai task driver. Its one-second `act_for` task calls
small reducer functions, which receive an explicit state map and copy the
returned fields into hook-bound `this`; the fixed-step engine owns scheduling.
This keeps policy in Rhai without a second cursor or a per-tick script loop.
