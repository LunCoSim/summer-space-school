# Handover — Summer Space School twin

Operational handover for whoever runs, finishes, or continues this twin.
Originally written 2026-07-19; operational state refreshed 2026-08-28. The
historical review behind the earlier gap analysis is `design/15_FULL_REVIEW_2026-07-19.md`;
the current mission slices and their gates live under
`sim/scenes/missions/`. The remote-sensing team's interface is
`REMOTE_SENSING_HANDOFF.md` — send them that file, not this one.

---

## 1. What this twin is

A 1000×1000 m traverse exercise on a **100 % real** Apollo 15 LROC NAC DTM
crop (46.2 m crater on the Hadley mare, 26.0371°N 3.6584°E): students plan a
route in QGIS from the same GeoTIFF the sim renders, check it against their
rover's physics, drive it, and get scored. Five lessons under `sim/tutorials/`,
one scene (`sim/scenes/traverse.usda`), three rover tiers (easy/medium/awful =
μ 1.3/0.5/0.4 ⇒ slip limits 52.4°/26.6°/21.8°).

Canonical numbers live in `SURVEY.md`. The DEM's georeferencing lives **in the
GeoTIFF itself**. The logical asset is
`terrain/apollo15/materials/textures/heightmap.tif`; the materialized file is
under `.cache/terrain/apollo15/` and travels with the Twin.
This Twin-owned generated terrain is separate from the local LunCoSim
installation's private engine cache. It carries
ModelPixelScale, ModelTiepoint and GeoKeys: 1.960861 m/px, extent −501…+501 m,
with no sidecar metadata or worldfile. If a tool shows extent 0…512, it ignored
the tags and the result is not valid for route analysis.

## 2. How to run it

```bash
# From the repository root. Copy .env.example to .env first when the installed
# binary is not on PATH, then set LUNCOSIM_BIN to its absolute path.
cd /path/to/summer-space-school
./scripts/test_tutorials.sh
```

The runner discovers `luncosim` on `PATH`, or reads the untracked Twin-local
`.env` file. An installed package runs from the Twin root. A source build is
also supported for maintainers and is automatically run from its source
workspace. The local LunCoSim installation owns its bundled assets and user
cache. The API port is still a CLI argument to LunCoSim;
`LUNCOSIM_TEST_API_PORT` only configures the gate's chosen port. Do not put a
machine-specific binary path or cache path in `twin.toml`.

- Lessons: 🎓 Tutorials menu → **🛰️ Summer Space School** → start in order.
  The API identities are the curriculum prim paths: `/SummerSpaceSchool/TheSite`,
  `/SummerSpaceSchool/CheckTheRoute`, `/SummerSpaceSchool/FlyTheRoute`,
  `/SummerSpaceSchool/RadioShadow`, and `/SummerSpaceSchool/ScoredRun`.
- ⚠ **Do not open any other twin first.** Opening another twin runs
  `retain_bundled()` and silently unregisters this twin's lessons for the
  session; they do not come back on reloading the scene.
- Commands: `POST /api/commands` with `{"type":"ExecuteCommand","command": …, "params": …}`; schema at
  `GET /api/commands/schema`; readiness via Ping.

## 3. The verification that gates everything

`bash scripts/test_tutorials.sh` is the current behavioural
gate. It validates the twin scripts and scene with the built `luncosim` binary,
then starts every curriculum lesson by its prim-path identity. It waits for the
lesson's authored `on_start` notification before skipping it, so asynchronous
scene/model startup cannot hide a broken lesson. A lesson failure, unknown
identity, missing source, or Rhai error fails the run; cleanup sends the typed
`Exit` command and checks that the API port closes. The gate uses the current
HTTP envelope (`type = ExecuteCommand`) and was last verified against a
production build:

```bash
cd summer-space-school
cp .env.example .env       # edit LUNCOSIM_BIN if it is not on PATH
bash scripts/test_tutorials.sh
```

Verified 2026-08-28: all six tutorial sources preflight, all five public lesson
IDs execute their startup hooks and stop through the API, and the runtime log
has no Rhai/tutorial errors. Asset-backed programs and mission programs now
explicitly select `sourceAsset`, matching the engine's authoritative program
resolver. The scored lesson declares its objective sequence, samples its HUD
through the native task kernel, clears presentation state in `on_stop`, and uses
a physically reachable 1100 s easy-rover time budget. The Lunar Shift vertical
slice, Apollo Resource Recovery briefing/route gates, and the Lunokhod 2
physics gate also pass against the production binary; their observers read the
current rover-root electrical boundary and the separate `Thermal` network. The
Apollo bake was recreated from the surveyed 26.0371°N / 3.6584°E crop on the
same date.

## 4. State of the world — verified vs not

**Verified working (live, 18–19 Jul):** GeoTIFF-only terrain pipeline (bake
byte-identical to pre-migration, extent derives to exactly 1002.0 m) · twin
projection leak fixed (project iff mounted) · teleop policy prim mounts via
`@twin://…@` · link kernel emits real `link.aos`/`link.los` against the DEM ·
per-rover HUD tilt arcs (`rover_hud.rs`, tested) · blackout badge sourced from
the same registry the authorization gate reads · coach-card UI · unit tests:
lunco-geotiff (5), terrain-bake, rover_hud (4).

**Still open / intentionally outside this gate:** tier selection and per-tier
score calibration · scored-run integration with the communications objective ·
remote scoreboard transport · translated cards · map/draped-route/AOS-LOS UI ·
the historical tessellation-hole and low-FPS investigations. These are product
features or investigations, not silent fallbacks in the current lesson path.

The Lunar Shift radio now connects its carrier budget to the transmitter's
`available_rf_power_w`, so an unpowered amplifier cannot provide link capacity.
The shared LunCo models expose finite queue accounting and powered capture/RF
service; the engine's 67-check storage/power gate passes headless and windowed.
The full Lunar Shift mission is currently blocked during startup by
`solar-sample-unavailable: Sun direction unavailable: FrameUnavailable` and an
initial 0.45 m rover/support penetration. Those faults are not a downlink verdict;
rerun `scripts/test_lunar_shift_acceptance.sh` after their owning scene/frame
repair.

## 5. Event-day logistics (decided / undecided)

- **Delivery is native** (decided 18 Jul; web is not a fallback). Install the
  official package for the target OS; the handover gates accept that installed
  binary through `PATH` or the Twin-local `.env`. On Windows the wgpu backend
  must be DX12 (Vulkan panics on resize).
- **The twin travels alongside the binary**, including its materialised terrain
  (~40 MB under `.cache/`) — copy it, don't let 25 laptops
  download on venue Wi-Fi. The installed LunCoSim copy manages its own engine
  assets and user cache.
- **LAN only.** RBAC is not enforced: any connected peer can invoke any of
  ~212 commands including `Exit`. Accepted for an
  in-room workshop; the host must
  not be reachable from outside the room.
- 25-client load has never been tested; there is no `max_clients`.
- Instructor tooling: Teach Mode exists (lock/observe/share camera,
  consent-gated). No scoreboard — decide HTML-off-the-API or whiteboard.
- Tutorial progress persists in `settings.json`; in-world state does not
  survive reconnect.
- A tipped rover rights itself (`rescue_overturned_vessels`, ~78° for 3 s) —
  no manual reset exists and none is needed.

## 6. The remote-sensing loop, end to end

1. Send `REMOTE_SENSING_HANDOFF.md` + the materialized `heightmap.tif` from
   `.cache/terrain/apollo15/` (georeferenced, QGIS opens it
   directly). This is Twin-owned generated terrain, not the installed
   LunCoSim application's private cache.
2. They produce slope map (Horn 3×3 ≈ our 4 m baseline), sun-shadow
   (`r.sunmask`, az 95.7 el 8.1), radio-shadow (`r.viewshed` from the mast at
   (−395, −395), obs 10.6 m, target 1.5 m), and a route.
3. Route returns as `[[x, height, z], …]` scene-coordinates JSON (the Y↔Z
   sign flip is the classic error — checklist in the handoff doc).
4. It enters the sim as authored `Waypoint` prims under
   `/Traverse/Route/W0..Wn`. `route_check.rhai` and `ss2_follow_route.rhai`
   read those composed prims, so the check and the driving lesson consume the
   same route. The runtime route can still be overridden dynamically through
   the typed waypoint command for experiments; no lesson keeps a second
   coordinate list.

## 7. Priorities and decisions

Ranked six-day plan: `15 §8`. Open decisions (with the organisers: clause 6, mast
deviation, turn-radius substitution; ours: topology, scoreboard, language,
datum): `15 §9`.

## 8. Document index

| Doc | What |
|---|---|
| `01–13_*.md` | feasibility → roadmap → design series (see each header) |
| `design/14_SCENARIO_DESIGN.md` | scenario design vs requirements (coverage table superseded by 15) |
| `design/15_FULL_REVIEW_2026-07-19.md` | **the full review** — gaps, defects, UX, features, terrain |
| `HANDOVER.md` | this file |
| `REMOTE_SENSING_HANDOFF.md` | the remote-sensing interface (send this out) |
| `SURVEY.md` | canonical site numbers; slope ladder; **slope needs its baseline** |
| `TERRAIN_REPORT.md` | rover ladder derivations + open issues |
| `SMOKE_TEST.md` | the two-minute lesson verification |
| `Assets.toml` | DEM source URL + sha256; crop window; re-bake parameters |
| `design/17_LOCATION_CANDIDATES.md` | 18 future sites, all download-verified, direct URLs |
