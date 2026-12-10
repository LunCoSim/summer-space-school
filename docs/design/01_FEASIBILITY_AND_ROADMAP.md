# IKI Summer Space School — Rover Simulation: Feasibility, Gaps & Roadmap

**Prepared:** 2026-07-05 · **Status-refreshed:** 2026-07-11 · **Decision deadline:** 2026-07-18 · **School:** ~2026-07-25
**Companion files:** the original brief (not published) ·
**`04_IMPLEMENTATION_PLAN.md` (rhai/modelica-first, minimal-Rust build plan — read for *how*)**
**Engine:** LuncoSim (Rust / Bevy 0.19 / Avian physics / rhai scripting / lightyear netcode)

This report answers: *what does the workshop need, what already exists, what must be built,
and in what order.* It is based on a five-part audit of the codebase (terrain, sun/shadow/
comms, rover physics, multiplayer, mission/scoring) plus deep research on two hard gaps
(real DEM sourcing, shadow/LOS raster reuse).

---

## 0. Status update — 2026-07-11 (after a week of engine updates)

Since this report was written (5 Jul) a large batch of engine work landed on the `usd`
branch. **None of it is a workshop BUILD item** — it is enabling infrastructure that
*de-risks* the roadmap. The scored-sim gap list is unchanged; the ground under it is firmer.

**Landed (all on `usd` branch, verified):**
- **Engine baseline moved Bevy 0.18 → 0.19** (+ egui 0.35, bincode v2, ureq net calls).
  All anchors below re-verified against this tree.
- **Terrain authoring got stronger.** Interactive **crater brush tool** + band-limited edit
  scaling; parametric **`Craters`/`CraterField` height modifier** now in
  `lunco-terrain-core/src/crater.rs`, composed via `LayeredHeightSource`
  (`modifier.rs`). ⇒ the **small-crater scene option (P0.2b) now needs *zero Rust*** —
  author it with existing crater/dig/flatten modifiers. Only a *rille* still wants the
  net-new segment-trough primitive.
- **Rover drive reliability up.** f64↔f32 **physics bridge** (cosim decouple), **terrain
  tunneling fix** (parent-gated morph + resident-collider tile check), **vessel overturn
  recovery** (auto-righting). ⇒ drive-to-floor is more robust; tip-over/righting is partly
  built-in — the scoring tip-over *detector* (P1.5) is still net-new.
- **Networking hardened for scale.** Server-side **twin delivery + caching + web auto-load
  over QUIC**; **HTTP out-of-band asset streaming** (large binaries off the QUIC session);
  **cross-twin asset resolution + host-identical scene loading**; shared **headless
  physics-stability regression harness**. ⇒ client asset auto-download and per-team-session
  topology are firmer; **25-client is still untested** (P1.6 stands).
- **Prediction + client safety.** Ownership-gated client command prediction (auto seq/tick);
  **client-local command policy** (allowlist) + unauthorized-script warnings. ⇒ the
  "prediction desync FIXED" row is stronger, and there is now a safe model for team clients
  running local scripts.
- **Authoring UX.** SaveScenario (persist live rhai → USD attrs), Object Builder perspective
  + USD mounting/snapping UI, Rhai editor panel + USD param hints. ⇒ scoring-rhai and
  rover-variant authoring workflows exist in-app.

**Still missing — the workshop gap list (see §3; proper how in `04_IMPLEMENTATION_PLAN.md`):**
offline DEM scene + georef (P0.2, crater option zero-Rust), route import + on-terrain bead
line (P0.3), **radio-shadow = comms scene + terrain occlusion** (P1.4 — dynamic, the comms
substrate is BUILT; only `Occlusion::Terrain` is net-new), scoring/tip-over/timer rhai layer
(P1.5, distance predicates), 25-client validation (P1.6), battery/thermal (P2, Modelica) +
scoreboard. *(No DEM-export command, rille primitive, or `directional_shadow_map` needed.)*

**Schedule note:** as of 11 Jul, Week-1 (P0) closes 12 Jul with **no P0 item started**.
P0 must begin now to hold the 18 Jul decision demo. Enabling infra above shortens P0.2
(crater) and P1 physics work but does not substitute for P0.1/P0.3.

---

## 1. Executive summary

The engine already covers the **majority** of the workshop. The rover physics, sun/shadow
rendering, multiplayer server, tutorials, and mission scripting are production-ready. The
real work is a **thin GIS-integration and gameplay-scoring layer**, plus authoring the
specific scene. Estimated **12–16 developer-days**, dominated by data authoring (USD/rhai);
the Rust additions are small and well-scoped. This fits the 18 July decision date with a
full end-to-end demo.

**The single most valuable finding (revised 11 Jul):** the biggest perceived risk —
radio-shadow / comms — is **largely already built**. The dynamic comms-connectivity substrate
(`lunco-celestial/comms.rs`: ephemeris/geodesy/Kepler antennas, occlusion, Earth-route BFS,
`comms:route_earth:connected` port, `comms.los` event, rhai link policy) ships with a working
end-to-end template (`comms_demo_test.usda`). Radio-shadow is therefore *authoring a comms
scene* + **one** net-new substrate piece — **terrain occlusion** (the rille wall cutting the
link) via the existing `sun_visibility` march. The remote-sensing slope/shadow maps are
a QGIS exercise on the shared DEM. *(The Jul-5 "three remote-sensing rasters in
`lunco-terrain-core`" framing — §4, §3 of
`03_GAP_RESEARCH.md` — is superseded for radio-shadow; see `04_IMPLEMENTATION_PLAN.md`.)*

**Recommended scene strategy:** synthetic tunable rille **or** a small real crater for the
scored traverse (both let us *guarantee* every team can finish and dial slope to "on the
edge"); real Apollo-15 Hadley Rille DEM as visual backdrop + authentic remote-sensing analysis
material. See §5 for the sizing analysis behind this.

---

## 2. Requirement → capability matrix

Status legend: **READY** (exists, no code) · **PARTIAL** · **BUILD** (new work).

### Terrain & GIS (task §3)
| Requirement | Status | Detail / anchor |
|---|---|---|
| 1000×1000 m scene, rover-scale detail | READY | `half_extent=500`; `detailUpsample` for sub-metre posts; CDLOD streaming proven at 16 km |
| Rille 40–50 m, borderline slopes | BUILD | No linear-trench primitive; add a segment-trough `HeightModifier` (sibling in `terrain-core/src/modifier.rs`) OR compose from brush stamps OR use real/crater DEM. **Crater option now zero-Rust:** parametric `Craters`/`CraterField` modifier landed (`terrain-core/src/crater.rs`) + interactive crater brush tool |
| SE highland casting shadow | READY | Authored relief (brush-raise or DEM) |
| Import real DEM (float32 GeoTIFF + metadata.yaml) | READY | `terrain-bake/src/dem.rs:143` (moved from `terrain-surface`); proven by moonbase `connecting_ridge` site |
| **Export scene relief to GIS (GeoTIFF)** | BUILD | No export path; seed = test-only `encode_tiff_f32` (`terrain-bake/src/dem.rs:220`) |
| **Slope map (for remote-sensing)** | READY | `slope_map()` (`terrain-core/src/derive.rs:59`) = `acos(normal.y)`; only a writer missing |
| Georeference lat/lon in USD | PARTIAL | `TerrainGeoref` stores it; **no reprojection**, `metersPerUnit` recorded but NOT applied |

### Sun, shadow, radio-shadow (task §3)
| Requirement | Status | Detail / anchor |
|---|---|---|
| Sun low from ESE, deep shadows | READY | `SetEnvironmentLight` (`environment/src/lib.rs:259`) + USD `DistantLight`; long-shadow ray-march to 1500 m (`environment/src/horizon.rs`) |
| Earth low on E horizon | READY | `EarthRoot` marker entity exists (`celestial/src/big_space_setup.rs`) |
| **Shadow map for remote-sensing** | READY (remote-sensing side) | The remote-sensing team runs `gdaldem hillshade` on the DEM with the published sun vector; no engine export needed. (`ao_map`/`directional_shadow_map` optional if in-engine baking ever wanted) |
| **Radio-shadow (Earth-LOS)** | READY substrate + 1 gap | ⚠️ *Jul-5 "build a raster" is SUPERSEDED.* Dynamic **comms connectivity substrate is BUILT** (`lunco-celestial/comms.rs`): ephemeris/geodesy/Kepler antennas, body-sphere occlusion, Earth-route BFS, `comms:route_earth:connected` port, `comms.los` event. Only net-new = **terrain occlusion** (rille wall) via the `sun_visibility` march. See `04_IMPLEMENTATION_PLAN.md §4` |
| Rille floor radio-shadow → autonomy | rhai | Rover reads `comms:route_earth:connected` / `on_event("comms.los")` → forces autonomy. **NOT a Sensor zone** (rover collider doesn't reliably trip Sensors — use event/port) |

### Rover variants (task §5)
| Requirement | Status | Detail / anchor |
|---|---|---|
| 2–3 rovers: CoM, torque, grip, steering | READY | **6 drivetrains already ship** (`ackermann`, `differential_rig`, `rocker_bogie`, `skid_rover`, `six_wheel_independent`, `six_wheel_rover`); fully USD-tunable per README "Tunability Mandate" (`physics:centerOfMass`/`diagonalInertia`, `physxVehicleEngine:peakTorque`, suspension, `lunco:frictionCoefficient`, `driveMix`). Variants = **pick + `over`-tune** |
| Tipping over (real CoM/inertia) | READY | Rigid body; `six_wheel_rover.usda:44-45` demonstrates authored CoM |
| Slope-limited climb + wheel slip | READY | Friction-cone traction (`mobility/src/wheel_spin.rs`), μ·N cap |
| "Deliberately awful" hard rover | READY | Raise CoM + drop torque + lower μ in one USDA |
| Multiple rover types simultaneously | READY | USD reference + `over`; `sandbox_scene.usda` runs 6 |
| **Battery limit (bonus)** | BUILD (Modelica) | Select rover `power=battery`; its USD collection generates one battery+motors DAE. Read the `soc` boundary output for HUD/fail policy. |
| **Thermal cool-in-shadow / overheat (bonus)** | BUILD (Modelica) | Author `RoverThermal.mo`: radiative `der(T)` with solar in = flux·`sun_visibility(rover)` (cooling emerges in shadow), motor heat from torque; `set_subsystem("thermal")` gate exists |

### Multiplayer (task §2)
| Requirement | Status | Detail / anchor |
|---|---|---|
| Remote headless server | READY | `sandbox-server`; `networking/DEPLOY.md` (WebTransport/QUIC 5888, nginx, systemd) |
| Native + browser (wasm) clients | READY* | WebTransport both; *wasm skips long-shadow bake → prefer native for the shadowed rille |
| ~25 concurrent clients | PARTIAL | No hard cap, per-peer AOI routing exists; **untested at 25** (harness is 1v1) |
| 10–11 teams, distinct rover each | READY | Exclusive possession; team-vs-team steal denied by default policy |
| Auth for fresh clients | READY | Auto-auth Observer on connect; open-by-default RBAC; not a blocker |
| Client asset auto-download | READY | CID manifest (`networking/src/scenario_sync.rs`) |
| Prediction desync / frozen wheels | FIXED | Historical bugs resolved (`PendingCorrection`; `usd-sim/src/shader.rs:43`) |

### Mission, scoring, instruction (task §1, §3.3)
| Requirement | Status | Detail / anchor |
|---|---|---|
| 2h training seminar (guided) | READY | `lunco-tutorial` + coach-tours; `first_drive.rhai` template |
| Waypoints / route markers | READY | `waypoint.usda`. ⚠️ **detect via distance predicate** (`world_pos`+`arrived`/`at_wp`, per `rover_surface_ops.rhai`) — rover collider does NOT reliably trip `TriggerZone` Sensors |
| **Import route from GIS (CSV/GeoJSON)** | BUILD | Offline converter CSV/GeoJSON→USD waypoint prims (or rhai coord array). Zero engine Rust |
| **Route line drawn on terrain** | BUILD | rhai marker beads snapped to terrain height; `BasisCurves`→mesh renderer optional polish |
| Mission / objective tracking | READY | `mission.rhai`, `tasks.rhai` (BT sequencer), `nav.rhai`; `rover_surface_ops.rhai` = full mission template |
| **Scoring / points / penalties** | BUILD (rhai) | Pure rhai on event bus; templates `rover_surface_ops.rhai` + `hud.rhai` (`objectives_hud`, `emit`) |
| **Tip-over detector** | rhai (zero Rust) | `AvianGroup` cosim ports already expose `roll`/`pitch`/`quat_*` — read + threshold in rhai |
| **Run timer / countdown** | BUILD | `elapsed_seconds()` exists; needs UI widget |
| Instructor telemetry (all rovers) | READY | MCP `read_ports`/`watch_ports`; Mission Control panel |
| **Instructor scoreboard view** | BUILD | Data reachable; no dedicated dashboard |
| Per-team scene reset | READY | `LoadScene` / `RunScenario` / `StartTutorial` |

---

## 3. Gap list (only the BUILD items), prioritized

### P0 — blockers for the joint remote-sensing activity
1. **DEM + slope export to GeoTIFF.** New `ExportTerrainDem` command sampling the active
   `HeightGrid`; bundle the slope map (already computed) in the same pass. Seed encoder at
   `terrain-bake/src/dem.rs:220`. *~1–2 d.* **(not started as of 11 Jul)**
2. **The scene.** Either (a) synthetic rille: add a segment-trough modifier + compose rille
   + SE hill + craters, or (b) small crater / verified Hadley wall segment (§5) — the
   **crater path is now zero-Rust** via the landed `Craters`/`CraterField` modifier + crater
   brush. *~2–3 d incl. slope tuning; crater option faster.*
3. **Route import + on-terrain route line.** CSV (x,y[,z]) → waypoint markers + rhai plan;
   polyline over terrain. *~1–2 d.*

### P1 — core gameplay
4. **Radio-shadow (dynamic, via the comms substrate — see `04_IMPLEMENTATION_PLAN.md §4`).**
   ⚠️ *Supersedes the Jul-5 "raster + trigger zone" plan.* The comms connectivity substrate
   is already built (ephemeris/geodesy/Kepler antennas, body-sphere occlusion, Earth-route
   BFS, `comms:route_earth:connected` port, `comms.los` event; template
   `comms_demo_test.usda`). Author the rille comms scene (DSN station + rover antenna +
   optional relay) and let the rover react to `comms.los` → autonomy. **Net-new Rust = one
   substrate piece: terrain occlusion (`Occlusion::Terrain`) via the `sun_visibility` march**
   so the rille wall cuts the link. *~2 d.* (Sun-shadow *analysis* is remote-sensing-side in QGIS.)
5. **Scoring layer (rhai).** Points for waypoints/objectives; penalties for tip-over,
   danger-zone proximity, time; run timer; totals to HUD + scoreboard event. Detection via
   **distance predicates** (not Sensor zones); template `rover_surface_ops.rhai`. Tip-over
   from a cosim tilt port. 2–3 difficulty variants = same scene, harder rover + stricter
   scoring. *~2–3 d.*
6. **25-client load validation.** Bot swarm or scripted LAN test. Watch: lightyear default
   cap, spawn/despawn still broadcast (AOI phase-2 pending), cold-join asset backpressure —
   stagger joins. *~2 d.*

### P2 — bonuses (only if P0/P1 green by 18 Jul)
7. Battery limit — Modelica: select rover `power=battery`; runtime projection compiles
   its battery+motors USD collection as one DAE. Rhai reads the `soc` boundary output for
   the HUD and fail-on-depletion policy. *~1–2 d.*
8. Thermal bonus — Modelica `RoverThermal.mo`: radiative `der(T)`, solar in via
   `sun_visibility(rover)` (cooling emerges in shadow), motor heat from torque. *~1 d.*
9. Instructor scoreboard panel / web page off the HTTP API. *~1–2 d.*

---

## 4. Deep research finding — the remote-sensing *analysis* is DEM-side; the *sim's* radio-shadow is the comms substrate

> ⚠️ **Updated 2026-07-11.** This section originally proposed baking radio-shadow as an
> in-engine raster + `TriggerZone`. That is superseded: radio visibility is **dynamic**
> (Earth libration, rotating DSN, orbiting relay, per-position terrain occlusion) and the
> engine already has a **live comms connectivity substrate** for it. The *remote-sensing deliverables*
> (slope/shadow maps) remain a QGIS exercise on the DEM; the *sim's* radio-shadow is the
> comms substrate + one terrain-occlusion addition. See `04_IMPLEMENTATION_PLAN.md §4`. The
> slope/sun-shadow reuse notes below are still accurate and useful.

The task's remote-sensing deliverables (slope map, shadow zones) are computable CPU-side from the
heightfield; the remote-sensing team produces them in QGIS from the shared DEM. Most machinery also exists and is
unit-tested in `lunco-terrain-core` should in-engine baking ever be wanted.

**Reusable primitive:** `HeightField::sun_visibility(local_xz, dir: Vec3, tan_r)`
(`environment/src/horizon.rs:131`) is a CPU ray-march against the heightfield. **Direction
is a plain argument** — feed a to-Earth vector and the same march computes Earth-LOS.
`ao_map()` (`derive.rs:79`) already loops texel × N azimuths × steps tracking the horizon
angle — ~90% of a shadow rasterizer.

| Product | Who computes it | Note |
|---|---|---|
| Slope map | remote-sensing (QGIS `gdaldem slope`) | free from the shared DEM |
| Sun-shadow map | remote-sensing (QGIS `gdaldem hillshade` + published sun vector) | engine `directional_shadow_map()` optional if in-engine baking wanted |
| **Radio-shadow** | **the sim, live** | comms substrate (built) + terrain occlusion (`Occlusion::Terrain`, the one net-new); remote-sensing mirrors it as a QGIS Earth-viewshed for route planning |

**Consequence:** P1.4 is NOT a raster — it's authoring the comms scene + finishing terrain
occlusion (the `sun_visibility` march also serves thermal). Sun az/el from
`compute_local_solar` (`environment/src/solar.rs:59`); heightfield reachable via the
`DemHeightField`/`HeightField` handle used by the horizon system.

---

## 5. Deep research finding — scene data: synthetic vs real Hadley Rille

### Real Apollo-15 Hadley Rille DEM — available, GeoTIFF, importer-compatible
Two published LROC NAC DTMs, both 32-bit float GeoTIFF (the importer's format), both tagged
"Rille":
- **NAC_DTM_APOLLO15** — 2 m/px, center 26.1 N / 3.6 E (landing site + rille) —
  https://wms.lroc.asu.edu/lroc/view_rdr/NAC_DTM_APOLLO15
- **NAC_DTM_APOLLO15_2** — 5 m/px, 25.11–26.87 N / 3.29–3.84 E (~53×17 km, context) —
  https://data.lroc.im-ldi.com/lroc/view_rdr/NAC_DTM_APOLLO15_2
- USGS mirror — https://astrogeology.usgs.gov/search/map/Moon/LMMP/Apollo15/LRO_NAC_DEM_Apollo_15_26N004E_150cmp

Each ships DTM + color slope map + shaded relief + confidence + orthophotos as separate
GeoTIFFs. Import needs a **crop → square → resample** step (NAC DTMs aren't square;
importer requires square float32): `gdalwarp`/`gdal_translate` a square window → resample
to ~1 m/px (513²/1025²) → hand-write `metadata.yaml` → drop as a site dir like
`moonbase/twin/terrain/connecting_ridge/`. `lunar_terrain_exporter`
(github.com/jasmeet0915/artemis_mission_simulator) automates it.

### Why a naive Hadley crop fails — and how to do it properly
Real Hadley at the Apollo-15 site: **~1.2 km wide, ~350 m deep, upper walls ~25–30°.**
Scene target: 1000 m / 40–50 m deep.

- **Width is not the blocker.** The task is a *one-wall descent* (NW rim → floor POI →
  back), not a wall-to-wall crossing. A 1 km scene spans rim→wall→floor if cropped centered
  on **one wall**, not on the rille axis.
- **Depth is the blocker → it sets slope.** Rim-to-floor ≈ 600 m horizontal, ~350 m drop ⇒
  **~30° average**, steeper near the top. Rover safe-limit ~20–25°. A centered crop is
  likely **unsolvable** (no continuous drivable path to the true floor).
- **Do NOT vertically scale to shrink depth.** (1) It distorts the very slopes that are the
  gameplay. (2) The engine ignores non-unit `metersPerUnit` today (georef is data-only), so
  scaling would have to be baked into the raster in gdal anyway — and shouldn't be.

**Three proper ways to use real data:**
1. *Wall-centered crop + segment selection.* Center the scene on a wall segment; use the
   (free) slope map to scan Hadley's length for a section with a continuous <20–25°
   descent. Finding that line **is the remote-sensing exercise**. Authentic; requires pre-verifying
   solvability.
2. *Vertical sub-crop.* Take only the upper ~40–50 m of wall to a bench; make the bench the
   POI. Real slopes at real angle, just not the full 350 m descent. Matches the brief.
3. *Small real crater instead of the rille* (the client's own "a crater instead of the rille").
   A fresh crater 300–600 m across, 40–80 m deep, walls 15–25° is a bowl: down one side to
   center (POI), back up — the exact traverse, **guaranteed solvable** (uniform wall), fits
   1 km with margin, no scaling. Lowest risk for a real-data scene.

### Recommendation
- **Scored traverse (must be solvable by all 11 teams):** synthetic tunable rille **or**
  Option-3 small crater. Both give guaranteed solvability + exact slope control.
- **Real Hadley:** hero visuals + genuine remote-sensing analysis practice, via Option 1/2, after
  confirming a drivable descent with the slope map.
- **This week:** pull the 2 m/px APOLLO15 GeoTIFF to validate the full
  DEM→QGIS→route→import loop on real data (reuses the proven `connecting_ridge` path),
  while building the synthetic scene in parallel.

---

## 6. Key decisions for 18 July
1. **Scene:** synthetic rille · small real crater · real Hadley wall segment. *(Recommend:
   synthetic or small crater for scoring; Hadley for visuals/analysis.)*
2. **Clients:** native on the 25 laptops (correct shadows) vs browser (skips long-shadow
   bake). *(Recommend native; browser for spectating.)*
3. **Topology:** one shared 25-client world vs one server session per team (11×~2 conn).
   *(Recommend per-team sessions for the scored run — isolates failure, allows independent
   restart, sidesteps deferred rover↔rover prediction collision; shared world for the
   seminar.)*
4. **Bonuses:** battery/thermal only if P0/P1 are green.

---

## 7. Timeline (originally today = 5 Jul; refreshed 11 Jul)
- **Wk1 6–12 Jul (P0):** scene as offline DEM (rille/crater, georeferenced); route
  import + bead line. *Milestone: DEM opens in QGIS at correct scale; rover drives to the
  floor POI and back; a QGIS route CSV appears in-scene.* **STATUS 11 Jul: not started —
  enabling infra (crater modifier, physics/terrain stability, comms substrate) landed
  instead. P0 must start now.**
- **Wk2 13–18 Jul (P1):** comms scene + terrain occlusion (radio-shadow, dynamic); scoring +
  tip-over + timer (rhai, distance predicates); 3 tuned rover variants; 25-client load test;
  seminar tutorial. *Milestone 18 Jul (decision day): full loop — DEM → GIS analysis → route
  → drive → live radio-shadow → score — to the remote-sensing side; lock scope.*
- **Wk3 19–24 Jul (hardening):** 2-team dry run; difficulty variants 2–3; instructor
  scoreboard; Modelica bonuses (battery/thermal); server deploy + staggered-join; LAN box.

**Rough total: 12–16 dev-days**, dominated by rhai/USD authoring. **Net-new Rust is small &
reusable:** terrain-visibility ports (`sun_visibility` reuse), comms `Occlusion::Terrain`,
a cosim tilt port. See `04_IMPLEMENTATION_PLAN.md §10`. (No DEM-export command or trough
primitive — DEM is authored offline; no `directional_shadow_map` for the workshop.)

---

## 8. Source material
- Codebase audit (5 parallel explorations, 2026-07-05): terrain, sun/shadow/comms, rover
  physics, multiplayer, mission/scoring.
- Companion docs (co-located here): `02_ROADMAP_DETAIL.md`, `03_GAP_RESEARCH.md`,
  **`04_IMPLEMENTATION_PLAN.md`** (current proper/how, 11 Jul).
- Verified against `usd` branch 11 Jul incl. live comms substrate (`lunco-celestial/comms.rs`),
  docs `36-comms-connectivity-and-sky.md` / `43-orbital-view-and-connectivity.md`.
- Reference site (proven importer format): the moonbase twin's `terrain/connecting_ridge/`.
- Inspiration photo: Apollo 15 Station 2, rover at Hadley Rille (Scott), Wikimedia Commons.
