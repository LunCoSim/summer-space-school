# IKI School Rover Simulation — Gap Analysis & Roadmap

Target: seminar (training, ~25 laptops) + scored simulation (10–11 teams) joint with the
remote-sensing section. Scope decision due **July 18**; School ≈ July 25.
Scene: 1000×1000 m, rille 40–50 m deep NE→SW, SE highland shadowing it, sun low from ESE,
Earth low on E horizon (radio shadow in rille), rover starts NW, POI at rille bottom center.

## What already works (verified in code, no new work)

| Requirement | Status | Where |
|---|---|---|
| 2–3 rover variants: CoM, mass, motor torque, grip, steering lock | READY — all USD attributes, per-instance `over` overrides | `physics:centerOfMass`, `physxVehicleEngine:peakTorque`, `lunco:frictionCoefficient`, `lunco:maxSteerAngle`; parsed in `lunco-usd-avian/src/lib.rs:1144-1172`, `lunco-usd-sim/src/lib.rs:1013-1052` |
| Tipping over (real CoM/inertia rigid body) | READY | `six_wheel_rover.usda:44-45` demonstrates authored CoM. *11 Jul:* **auto overturn-recovery/righting** now built-in — the scoring tip-over *detector* (P1.5) is still net-new |
| Slope limit via friction cone + wheel slip | READY | `lunco-mobility/src/wheel_spin.rs` (μ·N traction cap, slip-ratio model) |
| Low-sun long shadows at 1 km scale | READY (native) | `SetEnvironmentLight` (`lunco-environment/src/lib.rs:259`) + heightfield ray-march shadows to 1500 m (`lunco-environment/src/horizon.rs`) |
| Headless server, native + **browser** clients (WebTransport) | READY | `sandbox-server`, `lunco-networking/DEPLOY.md` (UDP 5888 QUIC, nginx, systemd) |
| 25 concurrent clients: auth, possession | READY (untested at scale) | Auto-auth Observer on connect; possession exclusive per rover; team-vs-team steal denied by `assets/scripting/policy/control_authority.rhai` |
| Client asset auto-download (CID manifest) | READY | `lunco-networking/src/scenario_sync.rs` |
| Prediction desync ("chaos") + headless frozen wheels | FIXED | `PendingCorrection` bleed; `lunco-usd-sim/src/shader.rs:43-96` |
| Tutorial/coach system for the seminar | READY | `lunco-tutorial` + `assets/tutorials/sandbox/first_drive.rhai` as template |
| Waypoint markers + enter/exit trigger zones | READY | `assets/vessels/markers/waypoint.usda`, `lunco-mobility/src/sensing.rs:212` |
| Mission/objective + task sequencer (rhai, declarative) | READY | `assets/scripting/prelude/{mission,tasks,nav}.rhai` |
| Instructor telemetry (all rovers) | READY (raw) | MCP `read_ports`/`watch_ports`; Mission Control panel (`lunco-ui/src/mission_control.rs`) |
| Procedural terrain: craters, rocks, brush dig/raise/flatten | READY | `lunco-terrain-core`, `lunco-obstacle-field`, `assets/scripting/tools/terrain.rhai` |
| Real-DEM import (float32 GeoTIFF + metadata.yaml, square) | READY | `lunco-terrain-bake/src/dem.rs:143` (moved from `terrain-surface`; consumes external `lunar_terrain_exporter` sites) |

## Gaps (must build)

### P0 — blockers for the joint remote-sensing activity
1. **DEM export to GIS (GeoTIFF)** — no production export path exists. Seed: test-only
   encoder `lunco-terrain-bake/src/dem.rs:220` (`encode_tiff_f32`). Add an
   `ExportTerrainDem` command sampling the active `HeightSource` onto a grid; emit
   world-file/geo-tags from `TerrainGeoref` (georef is data-only — use a local metric CRS
   and document the convention; fine for a synthetic 1 km scene). **~1–2 d**
2. **Rille scene** — no linear-trench primitive. Add a segment-distance trough
   `HeightModifier` (`lunco-terrain-core/src/modifier.rs`); compose: base noise + rille
   (40–50 m, slope tuned to borderline-passable) + SE hill + craters/rocks. 1000×1000 m ⇒
   `half_extent=500`, ~1025² grid ≈ 1 m/px. Author in USD layers so it distributes via CID
   manifest. **~2–3 d incl. slope tuning.**
   *Update 11 Jul:* the **crater-scene alternative is now zero-Rust** — parametric
   `Craters`/`CraterField` modifier landed (`lunco-terrain-core/src/crater.rs`, composed via
   `LayeredHeightSource`) plus an interactive crater brush tool. Only a *rille* still needs
   the net-new trough primitive.
3. **Route import + route visualization** — no GIS import, no route line. Minimal: CSV
   (x,y[,z]) → spawn waypoint markers + rhai `run_plan` array; polyline gizmo over terrain
   for the driven route. GeoJSON optional. **~1–2 d**

### P1 — core gameplay
4. **Radio shadow — DYNAMIC, via the built comms substrate** (⚠️ *supersedes the Jul-5
   "raster/TriggerZone" plan; spec 019 is obsolete*). The comms connectivity substrate is
   live (`lunco-celestial/comms.rs`): antennas from ephemeris (Earth 399, librates) / geodesy
   (DSN rotates) / Kepler orbit (relay moves) / scene-local (rover); analytic body-sphere
   occlusion; Earth-route BFS; ports `comms:route_earth:connected|hops`; `comms.aos/los`
   events; link rule = rhai policy (`comms_link.rhai`), hot-swap via `register_hook`. Working
   template: `scenes/sandbox/comms_demo_test.usda` + `comms_demo.rhai`. **Build = author the
   rille comms scene + finish terrain occlusion** (`Occlusion::Terrain`, doc 36 §3, via the
   `sun_visibility` march so the rille wall cuts the Earth link); rover reacts to `comms.los`
   → autonomy. See `04_IMPLEMENTATION_PLAN.md §4`. **~2 d.**
5. **Scoring layer (rhai)** — no points/penalty/leaderboard primitive. Build on the event
   bus: waypoint points, penalties (tip-over via a cosim tilt port; danger-zone *proximity*;
   time), run timer, MISSION_COMPLETE totals to HUD + `emit` for the scoreboard. ⚠️ **Detect
   via distance predicates** (`world_pos`+`arrived`), NOT Sensor zones — the rover
   raycast-wheel collider doesn't reliably trip avian Sensors (`rover_surface_ops.rhai`).
   Template: `rover_surface_ops.rhai`. 2–3 difficulty variants = same scene, harder rover +
   stricter scoring + less prepared route. **~2–3 d**
6. **25-client load validation** — nothing above 1v1 exists (`net_smoke.rs`). Build a bot
   swarm (N processes of a headless client driving a possessed rover) or a scripted manual
   test on LAN. Watch: lightyear default client cap (unverified), spawn/despawn still
   broadcast-to-all (AOI phase 2 pending), cold-join asset fetch has crude backpressure —
   stagger joins. **~2 d**

### P2 — bonuses (only if P0/P1 are green by Jul 18)
7. **Battery limit — Modelica.** Select the rover's shipped `power = "battery"`
   variant: its USD component collection composes the battery and motor facets into one
   generated acausal Modelica model. Read the `soc` boundary output for the HUD and
   mission-fail policy. **~1–2 d**
8. **Thermal bonus — Modelica.** Author `RoverThermal.mo`: radiative `der(T)` = absorbed
   solar (flux·`sun_visibility(rover)` → cooling emerges in shadow, no zone) − εσT⁴A + motor
   heat from torque; `set_subsystem("thermal")` gate exists; rhai reads T → overheat fail.
   **~1 d**
9. **Instructor scoreboard** — aggregate team scores/positions (data already reachable via
   `read_ports` and the event bus); simple panel or web page off the HTTP API. **~1–2 d**

Not needed: sun-shadow raster export — analyzing shadows/slopes from the DEM **is the
remote-sensing task** (QGIS hillshade/slope). We only publish the exact sun and Earth az/el used by the
engine so their analysis matches the sim.

## Risks / decisions
- **Browser vs native clients**: web DEM terrain resolution now works (Jul-5→11 landing), but
  wasm still skips the long-range terrain-shadow bake (CSM only) and earthshine — the rille's
  shadow won't read correctly in browsers. **Recommend native builds on the 25 laptops**;
  browser as fallback for spectating.
- **Shared world vs per-team sessions**: rover↔rover collision under prediction is
  deferred. Option A: one shared world (atmosphere, but collision contact between team
  rovers is soft). Option B: one server process per team (11 sessions ≈ 2–3 connections
  each — trivially within tested territory, isolates failures, allows per-team restart
  without disturbing others). **Recommend B for the scored simulation, A for the seminar.**
- Terrain data source: synthetic (P0.2) is the low-risk default. Real data is **proven,
  not stretch**: the moonbase project (`terrain/connecting_ridge/`)
  holds a ready site in exactly the importer's format (3200×3200 float32 GeoTIFF +
  metadata.yaml, NASA PGDA site 78, Shackleton Connecting Ridge 16 km @ 5 m/px), and
  `moonbase_scene.usda` shows the USD wiring (`lunco:layer="dem"`,
  `demSource="space-school-twin/terrain/connecting_ridge"`, horizonShadows on). Generator =
  [`lunar_terrain_exporter`](https://github.com/jasmeet0915/artemis_mission_simulator/tree/main/lunar_terrain_exporter);
  same pipeline can produce a Hadley-Rille (Apollo 15) site from an LROC NAC DTM.
  Bonus: with a real-data site, remote-sensing can receive the **source GeoTIFF crop directly** —
  the P0.1 export command is then only needed for synthetic/brush-modified terrain.
  Connecting Ridge itself is the wrong scene (no rille; 5 m/px is coarse for a 1 km
  window) but works as an integration testbed today.
- Steering jitter / rigid-axle constraints (avian solver) are known but workable; keep
  `SubstepCount(12)`.

## Timeline (originally Jul 5; refreshed Jul 11)

**Week 1, Jul 6–12 — P0.** DEM export command; rille HeightModifier + scene v1; route
import + viz. *Milestone: DEM opens in QGIS with correct scale; rover drives into the
rille; a CSV route from QGIS appears as markers in the scene.*
**STATUS 11 Jul: P0 not started.** Week's engine work went to enabling infra (Bevy 0.19
migration, crater modifier, physics/terrain stability, networking hardening). P0 must start
immediately to hold the Jul 18 demo; the crater modifier shortens the scene task.

**Week 2, Jul 13–18 — P1.** Comms scene + terrain occlusion (dynamic radio-shadow); scoring
+ tip-over + timer (rhai, distance predicates); 3 tuned rover variants (easy/medium/
deliberately-awful, from the 6 shipped drivetrains); 25-client load test on the remote
server; seminar tutorial script drafted from `first_drive.rhai`.
*Milestone Jul 18 (decision date): full loop demo — DEM → GIS analysis → route → drive →
live radio-shadow → score — shown to the remote-sensing side; lock scope.*

**Week 3, Jul 19–24 — hardening.** Dry-run with 2 real teams; difficulty variants 2–3;
instructor scoreboard; bonuses (battery/thermal) only if everything else is green; server
deploy per DEPLOY.md + staggered-join procedure; offline fallback plan (LAN server on
site — IKI internet is good, but have a local box).

Rough total: **12–16 dev-days**, dominated by rhai/USD authoring. **Net-new Rust is small &
reusable** (not the Jul-5 list): terrain-visibility ports (reuse `sun_visibility`), comms
`Occlusion::Terrain`, a cosim tilt port — see `04_IMPLEMENTATION_PLAN.md §10`. No DEM-export
command, no trench modifier (DEM authored offline), no Earth-LOS raster (radio-shadow = comms
substrate), no route polyline renderer required (rhai beads).
