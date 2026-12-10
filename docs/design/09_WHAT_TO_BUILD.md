# What to build to make the Summer Space School possible

**Prepared:** 2026-07-11 · **Decision:** 18 Jul · **School:** ~25 Jul. The single prioritized
build list. Rationale/design in `04` (how), `06` (core), `07` (visibility), `08` (modeling).

## The headline

The scored sim needs **one real piece of Rust** — generalize `sun_visibility` into a terrain
line-of-sight capability — plus **authoring** (DEM, USD scenes, rhai, Modelica). Everything
else is already built (comms substrate, Kepler, ephemeris, rovers, attitude ports, cosim,
tutorial system) or is offline data. Drive-and-score works with **zero Modelica**; Modelica is
the bonus/fidelity layer.

---

## Critical path (must be green for the 18 Jul demo)

Full loop: **offline DEM → remote-sensing QGIS analysis → route → drive → live radio-shadow → score.**

### A. Rust — the only hard engineering (one generic query; see `10`)
1. **`TerrainRaycast` query provider** — a generic ray-vs-terrain query that **marches the
   height oracle** (`DemHeightField`, ground-truth, headless, collider-independent), joining
   the existing generic `Raycast`/`GroundHeight`/oracle-height providers. Reuses the oracle
   sampler + the shared march kernel (`07 §3`; render march stays render). **Domain-free** —
   no "LOS"/"comms"/"visibility" name; reusable by AI/sensors/spawn/camera. `10 §2,§7`.
2. *(if trivial)* expose `elevation`/`range`/`occulted_by_body` as query helpers (all derive
   from positions + gravity-up + `segment_hits_sphere`, which exist). `10 §2`.

*That is the entire core critical path* — one generic query. **Connectivity itself is
authored** (item 9), not core. No core "LOS"; no domain tag.

### B. Data + USD — the scene (no Rust)
5. **Offline DEM**: numpy/gdal script → square float32 GeoTIFF + `metadata.yaml` (rille **or**
   crater bowl, SE hill, slopes tuned + verified `gdaldem slope`) → import as a dem-layer
   site. Hand remote-sensing the same file. `04 §3`.
6. **Scene `.usda`**: dem layer; `DistantLight` (sun low ESE); site anchor lat/lon; **comms
   scene** = Earth DSN station + rover antenna (+ optional Kepler relay), adapted from
   `scenes/sandbox/comms_demo_test.usda`.
7. **3 rover variants** (`over`-tune existing drivetrains: easy = rocker_bogie, medium =
   skid/six_wheel, awful = high-CoM/low-torque/low-μ). `04 §7`.
8. **Route**: offline converter (GeoJSON/CSV → USD waypoint prims) + a `metadata` note of the
   epoch + sun/Earth az/el (so remote-sensing analysis matches the sim).

### C. rhai — behaviour (no Rust)
9. **Comms subsystem = constraint composition** (`comms.rhai`, `10`): link-up iff all
   constraints pass — range, elevation mask, body-occultation, **terrain (`TerrainRaycast`)**,
   margin; standard set ships, users add constraints (Fresnel/rain/pattern) with no core
   change. Verdict via the existing `comms.link.connected` hook; relay routing = rhai
   reachability. (Interim: reuse the built-in `comms.rs` + `comms_link.rhai` for the workshop.)
10. **Mission/scoring** (adapt `rover_surface_ops.rhai`): reach-POI + return objectives;
    radio-shadow → autonomy on `comms.los` (`this.manual=false` + `set_subsystem(
    "comms-degradation",true)`); scoring via **distance predicates** (`world_pos`+`arrived`,
    NOT Sensor zones), tip-over from the existing `roll`/`pitch` ports, `elapsed_seconds()`
    timer, penalties, `objectives_hud`, `emit` scoreboard. 2–3 difficulty tiers.
11. **Route line**: rhai marker beads snapped to terrain height.

**Milestone 18 Jul:** the full loop demoable with live radio-shadow that reacts to the rover
descending the rille and to Earth/relay motion. Lock scope.

---

## Bonuses (only if the critical path is green) — Modelica subsystems

Each reusable part model is composed through USD ports. Connected electrical parts share
one `CollectionAPI:components` scope and generated Modelica wrapper; other independent
domains use their own scope. See `08 §4`.
- **Battery** — reuse `Battery.mo` (SoC → HUD + fail-on-depletion).
- **Solar** — author `SolarArray.mo` (`P=P0·sun_visibility·cosθ`).
- **Thermal** — author `RoverThermal.mo` (radiative `der(T)`; cool-in-shadow emerges from
  `sun_visibility→0`; overheat from torque).
- *(optional)* `CommsLink.mo` (range→rate→buffer data backlog) · expanded electrical
  component collection (acausal bus; wrapper generated at runtime).

---

## Supporting / conditional (not blockers)

- **Instructor scoreboard**: static HTML/JS off the HTTP API (scoring `emit`s). No Rust.
- **25-client scale**: **load-test first** (API-driven headless clients, staggered joins);
  fix only what breaks (AOI spawn/despawn broadcast, lightyear cap, cold-join backpressure).
  Per-team server sessions sidestep most of it. `04 §9`, `06 §6`.
- **Seminar tutorials** S1–S8 (`05`): S1/S8 build now; S2–S6 author against the interfaces,
  light up as items land.
- **Optional core polish**: horizon-angle map (O(1) queries + the remote-sensing rasters, `07 §3b`);
  ephemeris-driven sun/Earth direction (`06 §3`); `BasisCurves` route renderer.

---

## Explicitly do NOT build (already there / wrong layer)

Tip-over detector (attitude ports exist) · DEM export command (author offline) · rille
primitive (offline/`Craters` modifier) · `directional_shadow_map` raster (remote-sensing QGIS) · comms
substrate / Kepler / USD comms vocabulary (built) · any new `lunco:comms:*` / `lunco:vis:*`
domain tag · a core **"LOS"/"visibility"/"sun_visibility" concept** (connectivity is authored
over generic geometry queries, `10`) · rigid-body/wheel physics in Modelica (Avian owns it,
`08 §2`). The **render** sun-shadow march stays in render — don't promote it to a sim substrate.

---

## Ownership summary

| Layer | Build | Effort |
|---|---|---|
| **Rust core** | one generic `TerrainRaycast` query (oracle-backed) + maybe `elevation`/`occulted_by_body` helpers | **the only hard part** — one generic query, no domain concept |
| **Data/USD** | offline DEM, scene, comms antennas, 3 rovers, route waypoints | authoring |
| **rhai** | comms constraint-composition, mission/scoring, radio-shadow autonomy, route line | authoring |
| **Modelica** | (bonus) Battery/Solar/Thermal/CommsLink subsystems | authoring, optional |
| **Ops** | scoreboard page, 25-client test, deploy, tutorials | validation/content |

**Bottom line:** add **one generic geometry query — `TerrainRaycast`** (oracle-backed) to the
core, then **author everything else**: the DEM, the comms scene, the rovers, the mission/
scoring rhai, and the **comms subsystem as a constraint composition** over generic geometry
(extensible without core changes, `10`) — plus, for bonuses, the Modelica subsystems. The core
gains no "LOS"/"comms"/"visibility" concept; connectivity is authored and improvable by users.
That is everything the Summer Space School needs.
