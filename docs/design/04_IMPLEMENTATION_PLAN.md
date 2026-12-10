# IKI School Sim — Implementation Plan (proper, substrate-native solution)

**Prepared:** 2026-07-11 · **Decision deadline:** 2026-07-18 · **School:** ~2026-07-25
**Companions:** the original brief (not published) · `01_FEASIBILITY_AND_ROADMAP.md` ·
`02_ROADMAP_DETAIL.md` · `03_GAP_RESEARCH.md`

Re-reads the task (§3–§5) and gives the **physically-correct** way to build each piece —
then keeps Rust minimal *by composing existing substrates*, not by faking dynamics with
static props. Verified against the `usd` branch (11 Jul) incl. the live comms substrate
(`lunco-celestial/src/comms.rs`) and design docs
`36-comms-connectivity-and-sky.md` / `43-orbital-view-and-connectivity.md`.

## 0. Correction to the earlier draft

The previous cut proposed **radio-shadow as a baked `Sensor` trigger zone**. That is wrong:
radio visibility is **dynamic** — Earth librates in the lunar sky over the lunar day, a DSN
ground station rotates in/out with Earth's spin, a relay orbiter moves across the sky on its
period (~minutes–hours, i.e. *within a single scored run*), and the rille wall occludes the
to-Earth line-of-sight differently at every rover position. A static polygon encodes one
frozen instant of a four-body time-dependent geometry. **Deleted.** The proper solution is
the engine's **celestial-geometry / comms substrate**, which computes exactly this, live.

## 1. Guiding architecture (the house rule)

> **USD = structure + wiring · Modelica/rhai = per-vehicle dynamics + policy · Rust =
> reusable geometry/physics substrate, never authored per vehicle.** (docs 33/36/38)

Everything time-varying in this task — sun shadows, Earth radio-shadow, thermal — is
**downstream of one query: "where is Sun/Earth/relay relative to this rover, right now, and
does terrain or a body block the line?"** Build/finish that geometry core once; shadows,
comms, and thermal all read it. This is already the codebase's design (doc 36 §0), and most
of it is built.

---

## 2. What already exists for the "dynamic" parts (verified, not assumed)

| Capability | Where | Gives us |
|---|---|---|
| Time-parameterised body positions (Sun 10, Earth 399, Moon 301, custom NAIF) | `EphemerisResource.provider.global_position(id, jd)` + `ecliptic_to_bevy` | real Sun/Earth sky position at the scene epoch |
| Mission clock | `lunco-time WorldTime.epoch_jd` | the "when" for every query |
| Body-fixed rotation (rover inherits Moon spin; Earth rises/sets) | `body_rotation_system` | Earth moves across the lunar sky automatically |
| **Comms connectivity substrate (LIVE)** | `lunco-celestial/src/comms.rs` `CommsPlugin` | pairwise LOS, range, elevation, **analytic body-sphere occlusion**, elevation masks, **multi-hop Earth-route BFS**, `comms:route_earth:connected\|hops` ports, `comms.aos/comms.los` events |
| Antenna placement: geodetic (rotates w/ body), Kepler orbit, scene-local (site frame) | `CommsAntenna` + `GeodeticAnchor`/`KeplerOrbit`/`SiteAnchor` | Earth DSN station, lunar relay sat, rover antenna — all real geometry |
| **Keplerian orbital propagator (BUILT since Jul 5)** | `lunco-celestial/src/kepler.rs` `KeplerianElements{a,e,i,Ω,ω,M}`, `position_bevy_m(gm,jd)` | a relay orbiter that actually moves across the sky (doc 36 §6 "no propagator" gap = CLOSED) |
| **USD celestial/comms/anchor vocabulary → ECS (BUILT)** | `lunco-usd-sim/src/celestial.rs` `insert_celestial_comms_components`: `lunco:anchor:*`/`lunco:orbit:*`/`lunco:comms:*` | the entire comms scene is **USD-authorable, zero Rust**; anchor lat/lon is the **same georef as the terrain site** |
| **Working end-to-end comms scene + scenario (BUILT)** | `scenes/sandbox/comms_demo_test.usda` (Rover + mast + RelaySat + 3 DSN stations) + `assets/scenarios/comms_demo.rhai` | a **ready template**: reads `comms:route_earth:connected\|hops`, reports link tables, reshapes policy live |
| Comms link **rule = rhai policy, hot-swappable at runtime** | `assets/scripting/policy/comms_link.rhai` `link_connected(ctx)`; `register_hook("comms.link.connected",…)` (comms_demo "solar storm" beat) | tune/override link logic live without Rust |
| USD authoring of all the above | `lunco:comms:*`, `lunco:anchor:*`, `lunco:orbit:*` (test: `comms_connectivity.rs`) | scene is data |
| Terrain horizon ray-march toward **any** direction | `HeightField::sun_visibility(xz, dir, tan_r)` (`environment/src/horizon.rs:131`); GPU mirror `horizon_march.wesl` | sun-shadow **and** to-Earth terrain occlusion, same code |
| Long-range rendered shadows (native) | `HorizonShadowPlugin` + `SetEnvironmentLight` | the deep shadows the task wants, on screen |
| Cosim: avian bodies as declarative ports; `.mo` wired in USD | `lunco-cosim` `AvianGroup`; `inputs:X.connect` (descent_lander.usda) | battery/thermal as Modelica |
| `Battery.mo` (SoC integral) | `assets/models/Battery.mo` | the battery bonus, ready to wire |
| Runtime fidelity toggles incl. `comms-degradation`, `thermal` | `set_subsystem(name,on)` (hud.rhai) | gate degradation cleanly |

**The single real gap** (and doc 36 §3 already names it): comms occlusion is **two-stage —
analytic body-sphere (built) + terrain (designed as `Occlusion::Terrain`, not yet built).**
So the rille wall does not yet cut the Earth link. Finishing that is the one substrate task.

### 2.1 Other Jul-5→11 landings that touch the workshop (context, not blockers)
- **Celestial lighting correctness** (`equatorial→ecliptic` rotation fix) — sky/lighting
  geometry now correct; helps §5 ephemeris-driven sun/earthshine.
- **Terrain oracle preferred over colliders for spatial queries** + analytical DEM height
  snapping for spawns — reinforces using the **DEM horizon-march** (not collider raycasts)
  for terrain occlusion (§4.3) and terrain-snapping route beads (§9).
- **Web-compatible DEM resolution** + physics pause-on-load — web clients resolve terrain now
  (but long-range rendered shadows are still native's strength → keep native on the laptops).
- **Terrain render perf** (fixed-scale normal probes, incremental tile invalidation,
  shadow-caster culling) + crater geometry / wheel-joint fixes — helps 25-client + rover
  stability.
- **Object Builder perspective + USD connection canvas** — assembly/wiring authoring for the
  comms sub-prims and rover variants.
- **NOT built — sky *visuals*:** `DomeLight` is still collapsed to an ambient scalar (no
  skybox/starfield), and the Earth-in-sky `GlobeLod` disk is unverified (doc 36 §7). This is
  **cosmetic only** — comms/thermal use ephemeris *geometry*, not pixels, so radio-shadow and
  shadows are unaffected. A visible Earth disk low on the E horizon would be a nice-to-have.

---

## 3. DEM = source of truth (unchanged, still correct)

Author the 1000×1000 m relief **offline** as a square float32 GeoTIFF + `metadata.yaml`
(numpy/gdal: rille **or** crater bowl §3.2, SE highland, slopes tuned + verified with
`gdaldem slope`), import via the existing dem-layer path (`height_grid_from_geotiff`,
`terrain-bake/dem.rs:143`; site format = moonbase `connecting_ridge`). Hand remote-sensing the **same
GeoTIFF** → their QGIS slope/shadow/route analysis is bit-identical to the sim. This removes
both a DEM-export command and any rille primitive. **Rust: none.**

The site is **georeferenced**: author `lunco:anchor:{lat,lon,height,body=301}` +
`SiteAnchor` on the scene root (the lat/lon of the chosen Apollo-15-ish location). This is
what places the rover's scene-local comms antenna on the real Moon surface so the ephemeris
geometry (Earth direction, elevation) is correct. It is also the natural home for the
sun/Earth epoch.

---

## 4. Radio-shadow — the proper, dynamic solution

**Model it as what it is: line-of-sight to an Earth station (and/or a relay), gated by (a)
the Moon's limb, (b) the local terrain horizon, (c) elevation mask + range.**

**Start from the shipping template.** `scenes/sandbox/comms_demo_test.usda` +
`comms_demo.rhai` already wire a Rover + mast + **RelaySat (Kepler orbit)** + **3 DSN ground
stations** and drive them off the live ports. The workshop scene is this template re-anchored
to the rille site — most of §4.1/§4.2/§4.4 below is *already authored there*; adapt, don't
originate.

### 4.1 Author the antennas (USD, zero Rust)
- **Earth DSN ground station**: a prim with `lunco:comms:antenna=1`, `lunco:anchor:body=399`,
  its lat/lon, `lunco:comms:minElevationDeg=5`. It rotates with Earth via the ephemeris —
  so real AOS/LOS windows emerge.
- **Rover antenna**: `lunco:comms:antenna=1` on a rover child prim (scene-local → placed via
  the site frame). Mask off (`-90`) so space-school-twin/terrain/geometry alone governs.
- **(Optional) lunar relay orbiter**: `lunco:comms:antenna=1` + `lunco:orbit:body=301` +
  Kepler elements. The Earth-route BFS then gives rover→relay→Earth when the direct link is
  blocked — a real "wait for the relay pass vs. detour out of shadow" ops decision for remote-sensing.

### 4.2 The link verdict (rhai policy, mostly zero Rust)
`update_comms_links` resolves geometry every 0.25 s and calls
`comms_link.rhai::link_connected(ctx)`. It already handles range, elevation mask, and
**body-sphere occlusion** (Earth setting below the Moon's smooth limb). Publishes
`comms:route_earth:connected` and emits `comms.aos`/`comms.los`.

### 4.3 The one substrate addition — terrain occlusion (`Occlusion::Terrain`, doc 36 §3)
Make the **rille wall** cut the link. Reuse the terrain horizon-march (the *same* algorithm
as sun-shadow): for a surface/scene-local antenna sitting over a terrain `HeightField`,
compute the **terrain horizon elevation toward the peer's azimuth**; the peer is
terrain-occluded when its elevation < that terrain-horizon elevation. Wire it into
`update_comms_links` and expose it in the hook `ctx` (e.g. `terrain_occluded`,
`horizon_elev_a`) so the policy can use it. Result: driving down into the rille raises the
local horizon toward the low-E Earth above Earth's elevation → link drops → radio-shadow;
climbing out (or a relay pass) restores it. **Fully dynamic, physically correct, reuses the
existing `sun_visibility` march.** This is the only genuinely new comms Rust, and it was
already on the design roadmap.

### 4.4 Gameplay reaction (rhai, zero Rust)
Rover scenario reacts to `on_event("comms.los")` / reads `comms:route_earth:connected`:
force autonomy (`this.manual=false`, the `rover_autopilot.rhai` handover pattern) +
`set_subsystem("comms-degradation", true)` + HUD notify "Radio shadow — autonomy only."
`comms.aos` restores teleop. The task's "can only operate autonomously" falls out.

### 4.5 (Optional realism) CommsLink.mo — data backlog
Compose `assets/models/LunCo/Comms/CommsLink.mo` through the reusable radio asset: range→data-rate→
buffer, so science data *accumulates* while in shadow and downlinks on AOS — a physical
consequence, not a bool. Nice remote-sensing teaching artifact; optional for the scored run.

**Remote-sensing radio-shadow map:** they compute it themselves in QGIS — a viewshed toward the
published Earth direction over the DEM (and, for the relay, a coverage-over-time pass from
the orbiter ephemeris). The engine publishes the **epoch + Sun/Earth geometry** (from
ephemeris, §6) so their analysis matches the sim exactly. No shadow-raster export needed.

---

## 5. Sun-shadow & lighting — drive from ephemeris (proper, tiny Rust)

Deep shadows on screen already work (`HorizonShadowPlugin` long-range march). To be *proper*
and consistent with remote-sensing analysis, **derive the Sun direction from the solar ephemeris at the
scene epoch** (body 10 via `compute_local_solar`) and set the USD `DistantLight` accordingly,
rather than an eyeballed az/el — so "low from ESE" is a real lunar moment, and the same Sun
vector is what remote-sensing hillshades. Likewise the **earthshine/Earth render direction** should come
from ephemeris (Earth 399) — today it's fixed "for v1" (`environment/lib.rs:434`), which can
disagree with the (ephemeris-correct) comms geometry. Aligning both to ephemeris is a small,
correctness-only change. Over a ~30-min scored run the Sun moves negligibly (lunar day
≈29.5 d) so it may be held constant during a run — but the *value* is physical.

**Remote-sensing slope + sun-shadow maps:** `gdaldem slope` / `gdaldem hillshade` on the DEM with the
published Sun vector. Zero engine Rust.

---

## 6. Publish the scene epoch + Sun/Earth geometry (data)

One scene constant (USD attr on the root / a scenario note): the epoch (`WorldTime.epoch_jd`)
and the resulting Sun and Earth az/el at the site. This is the contract that makes the sim
and the independent remote-sensing QGIS analysis identical. Zero Rust (reads existing ephemeris).

---

## 7. Rover variants (§5) — pick + tune existing USD, zero Rust

**Six drivetrains already ship** (`assets/vessels/rovers/`: `ackermann_rover`,
`differential_rig`, `rocker_bogie`, `skid_rover`, `six_wheel_independent`, `six_wheel_rover`)
and every vehicle parameter is USD-authored per the README "Tunability Mandate" — mass /
`physics:diagonalInertia` / CoM, `physxVehicleEngine:peakTorque` + `maxRotationSpeed`,
`physxVehicleSuspension:{springStiffness,springDamping,restLength}`,
`lunco:frictionCoefficient`, `physxVehicleTire:longitudinalStiffness`, `lunco:driveMix`,
rocker-bogie `lunco:differential:*`. So the 3 variants are **pick a base + `over`-tune**, not
author-from-scratch: e.g. easy = rocker_bogie (self-levelling differential, forgiving);
medium = skid/six_wheel; "deliberately awful" = raise CoM + drop `peakTorque` + lower μ +
soften suspension so it tips and bogs. Proper physics (rigid body, friction-cone traction)
already handles tip-over and slip.

**Tip-over detection (zero Rust — already portable):** the `AvianGroup` cosim port group
**already exposes attitude** — `roll`, `pitch`, `yaw`, `quat_*`, `angvel_*` (read-only, from
avian's `Rotation`). Scoring rhai reads `roll`/`pitch` on the rover body → threshold. No new
port needed.

---

## 8. Battery & thermal bonuses (§5) — Modelica, zero/near-zero Rust

- **Battery**: select the rover's `power = "battery"` variant. It composes the
  battery and all motor facets into one `CollectionAPI:components` electrical network;
  runtime projection generates and compiles the Modelica wrapper. Read the authored `soc`
  boundary output for the HUD and mission-fail policy. Gate on an EPS toggle.
- **Thermal (proper = radiative)**: author `RoverThermal.mo` — `der(T)` from
  `absorbed_solar − εσT⁴A + motor_heat(torque)`, where **absorbed_solar =
  solar_flux · sun_visibility(rover)**. Cooling in shadow is *emergent* (sun_visibility→0 in
  the rille/behind the SE hill), not a zone flag; overheating from sustained torque is the
  motor_heat term. Gate on `set_subsystem("thermal")` (exists). rhai reads T → overheat fail
  + HUD.

Both need one shared input the substrate should provide: **`sun_visibility` at the rover as a
port** — the *same* horizon-march used for rendered shadows and (§4.3) comms terrain
occlusion. So §4.3 and §8-thermal share one Rust primitive: **publish per-surface-entity
terrain visibility (sun-visibility scalar + to-target horizon occlusion) as ports.** Build it
once; comms and thermal both consume it. This is the clean substrate addition, not two hacks.

---

## 9. Route, scoring, scoreboard, scale (already proper — one gotcha corrected)

**Detection uses distance predicates, NOT Sensor zones.** Documented in
`rover_surface_ops.rhai`: *"the rover's raycast-wheel compound collider doesn't reliably trip
an avian Sensor, so we read positions directly."* So POI-reached, waypoint-reached, and
danger-zone entry are **`world_pos` + `arrived(rover, target, r)` distance checks each tick**
(the shipping `at_wp(n, r)` pattern), not `enter:<zone>` events. Sensor zones stay for things
that *aren't* the rover. (Radio-shadow is exempt — it rides the reliable `comms.los` event.)

- **Mission/scoring template exists:** `rover_surface_ops.rhai` is a full declarative
  sequencer (follow-lander → deploy → 3-gate course, each gate revealed on arrival, announces
  `waypoint_N_reached`/`course_complete` on the bus). The scored mission is an adaptation.
- **Route import** (§3.3): offline converter GeoJSON/CSV → USD waypoint prims (or rhai coord
  array). **Route line**: rhai marker beads snapped to terrain height (no curve renderer
  exists; a USD `BasisCurves`→mesh renderer is optional polish, small Rust). Zero Rust core.
- **Scoring / tip-over / timer** (§1.2/§3.3): pure rhai on the event bus — POI + waypoint
  points (distance predicates above), penalties (tip-over via the existing `roll`/`pitch`
  cosim ports; danger-zone proximity; time), `elapsed_seconds()` timer,
  `objectives_hud`/`hint`, `emit` scoreboard.
  2–3 difficulty tiers = same scene, harder rover + stricter scoring.
- **Instructor scoreboard** (§1.2): static HTML/JS polling the HTTP API for scoreboard
  events. Zero Rust.
- **25 clients** (§2.3): validation via API-driven headless clients, staggered joins,
  per-team session topology. Test, not a feature.

---

## 10. The proper Rust list (small, reusable, on-design — not hacks)

Ranked. Each is *reusable substrate* per the house rule, matching the doc-36 design:

1. **Terrain-visibility ports** — publish, per surface entity over a `HeightField`: the
   `sun_visibility` scalar and a to-target(Earth/Sun) **horizon occlusion**. Reuses the
   existing `HeightField::sun_visibility` march (CPU truth already mirrored by the shadow
   shader). **Feeds both** comms terrain occlusion (§4.3) **and** thermal solar input (§8).
2. **Terrain occlusion in the comms verdict** (`Occlusion::Terrain`, doc 36 §3) — consume #1
   in `update_comms_links`; add the field to the `comms_link.rhai` `ctx`. Makes the rille
   wall cut the Earth link. Small.
3. *(Optional, correctness)* Sun/Earth direction from ephemeris at the scene epoch (§5) —
   replace the v1 fixed Earth dir; author Sun `DistantLight` from `compute_local_solar`.
4. *(Verify/optional)* aggregate motor-power port for battery/thermal `.mo` (likely derivable
   from existing torque + `angvel` ports).
5. *(Optional, polish)* `BasisCurves`→mesh route-line renderer; API-driven bot harness for
   the 25-client test.

**Not needed (confirmed already portable):** tip-over — `AvianGroup` exposes
`roll`/`pitch`/`quat_*`. See `06_CORE_FEATURES.md` for the full core cut.

Everything else — the scene DEM, all antennas/anchors/orbits, the link policy, scoring,
route, thermal/battery models, scoreboard — is **offline data, USD authoring, rhai, and
Modelica.** Items 1–3 are the real engine work, and all three are *reusable substrate the
engine was already designed to grow* (doc 36), not workshop-specific bolt-ons.

---

## 11. Build order (to the 18 Jul demo)

1. **Scene as data** — offline DEM (rille/crater, tuned slopes) → dem-layer site,
   georeferenced (`lunco:anchor` lat/lon on Moon). Sun `DistantLight` at the ephemeris epoch.
   → *DEM opens in QGIS; rover drives to POI and back; real deep shadows.*
2. **Terrain-visibility ports (RUST #1)** — the shared `sun_visibility`/horizon substrate.
3. **Comms scene + terrain occlusion (RUST #2)** — Earth DSN station + rover antenna
   (+optional relay); finish `Occlusion::Terrain`. → *`comms:route_earth:connected` drops in
   the rille, returns on climb-out / relay pass — live.*
4. **Gameplay + scoring (rhai)** — comms.los→autonomy; POI/waypoint scoring, timer, tip-over
   (RUST #3 tilt port), HUD, scoreboard `emit`.
5. **Rovers** — 3 USD variants incl. the awful one.
6. **Route pipeline** — GeoJSON→USD converter + rhai bead line; "check the route" flow.
7. **Scale + deploy** — N API clients, staggered, remote server, per-team sessions.
8. **Bonuses (Modelica)** — `Battery.mo` (SoC→HUD+fail), `RoverThermal.mo` (radiative,
   sun_visibility-driven), `CommsLink.mo` data-backlog — only if 1–7 green.

**Milestone 18 Jul:** offline DEM → remote-sensing QGIS (slope + sun-shadow hillshade + Earth viewshed
radio-shadow) → route → drive, with **live** radio-shadow that reacts to the rover entering
the rille and to Earth/relay motion — then score. Lock scope.

---

## 12. Why this is the correct model, not gold-plating

- Radio-shadow, sun-shadow, and thermal are **one four-body time-dependent geometry**;
  modelling them from ephemeris + a terrain horizon-march is *simpler and more correct* than
  maintaining three hand-authored static approximations that drift out of agreement.
- It **finishes an existing, deliberately-designed substrate** (doc 36's `Occlusion::Terrain`
  and terrain-visibility layer) rather than inventing scene-specific machinery — so the work
  outlives the workshop and every future surface mission gets correct comms/thermal for free.
- The net-new Rust is **essentially one reusable piece** (terrain-visibility ports + its use
  as comms terrain occlusion; see `06_CORE_FEATURES.md`); the physics lives in Modelica, the
  policy in rhai,
  the structure in USD — exactly the engine's layering contract.
