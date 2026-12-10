# IKI School Sim — Deep Research on Two Gaps

**Prepared 2026-07-05 · partially revised 2026-07-11.** Companion to
`01_FEASIBILITY_AND_ROADMAP.md`; current build plan is `04_IMPLEMENTATION_PLAN.md`. Research
only — no implementation. Covers (A) sourcing a real Hadley Rille DEM (still valid), and
(B) reusing the sun horizon-march for slope/sun-shadow (valid) and radio-shadow — where the
"bake a raster" conclusion is **superseded** by the live comms substrate (see banner in §B).

---

## A. Real Apollo-15 / Hadley Rille DEM — available, importer-compatible

Two published LROC NAC DTMs cover the exact site in the inspiration photo. Both are
**32-bit float GeoTIFF** — the format `lunco-terrain-bake/src/dem.rs` already imports
(moved from `terrain-surface` since 5 Jul). Both tagged feature "Rille". Source: LROC/ASU,
Henriksen et al. 2016 (Icarus).

| Product | Res | Center | Extent | Notes |
|---|---|---|---|---|
| **NAC_DTM_APOLLO15** (primary) | **2 m/px** | 26.1 N, 3.6 E | landing site + rille segment | best detail; matches Scott/rover photo |
| **NAC_DTM_APOLLO15_2** (surrounding) | 5 m/px | 25.99 N, 3.57 E | 25.11–26.87 N / 3.29–3.84 E (~53×17 km) | wide context, coarser |

Each site ships as separate GeoTIFFs: DTM, **color slope map**, shaded relief, confidence
map, orthophotos (0.5/2 m). Landing pages:
- https://wms.lroc.asu.edu/lroc/view_rdr/NAC_DTM_APOLLO15  (2 m/px)
- https://data.lroc.im-ldi.com/lroc/view_rdr/NAC_DTM_APOLLO15_2  (5 m/px, surrounding)
- https://astrogeology.usgs.gov/search/map/Moon/LMMP/Apollo15/LRO_NAC_DEM_Apollo_15_26N004E_150cmp

### Two caveats that decide how we use it

1. **Real Hadley Rille does NOT fit the "drive in and out" gameplay.** It is ~1.2–1.5 km
   wide and ~300 m deep. A 1000×1000 m crop captures one wall, not a traversable 40–50 m
   channel; centered, it is a canyon no rover drives out of. So the real DTM is ideal as
   **visual backdrop + genuine GIS-analysis practice for remote-sensing**, but the *scored traverse*
   (borderline slopes, reach floor + return) needs either the **synthetic tunable rille**
   or a **smaller real crater** with drive-in/out walls (the client's "a crater instead of
   the rille" option; a separate DTM search — look for a fresh <500 m crater with <25° walls).
   *Update 11 Jul:* a **synthetic** crater scene now needs zero Rust — parametric
   `Craters`/`CraterField` height modifier landed (`lunco-terrain-core/src/crater.rs`) plus
   an interactive crater brush tool, so a tunable guaranteed-solvable bowl can be authored
   directly without sourcing a real crater DTM.

2. **Import needs a crop + square + resample step.** NAC DTMs are not square; the importer
   requires square float32. Hand workflow (no exporter tool needed):
   `gdalwarp`/`gdal_translate` a square window over the target → resample to ~1 m/px
   (513² or 1025²) → hand-write `metadata.yaml` (site_id, lat/lon, size_x/y_m,
   elevation_min/max_m) → drop as a site dir like `moonbase/twin/terrain/connecting_ridge/`.
   `lunar_terrain_exporter` automates this, but it is a handful of gdal commands.

**Recommendation:** synthetic rille for the scored task; pull the 2 m/px APOLLO15 GeoTIFF
now as a real-data testbed to validate the full DEM→QGIS→route→import loop this week
(reuses the proven `connecting_ridge` code path).

---

## B. Slope / sun-shadow / radio-shadow rasters — mostly already in code

> ⚠️ **Updated 2026-07-11 — partially superseded.** This section (Jul 5) treats **radio-shadow
> as a static baked raster/zone**. That is wrong for the *sim*: radio visibility is dynamic
> (Earth libration, rotating DSN, orbiting relay, per-position terrain occlusion), and the
> engine now has a **live comms connectivity substrate** (`lunco-celestial/comms.rs`) that
> computes it — see `04_IMPLEMENTATION_PLAN.md §4`. **What stays valid:** the *slope* and
> *sun-shadow* reuse notes, and the key primitive `HeightField::sun_visibility` — which is
> exactly what the proper solution reuses for **terrain occlusion** in the comms verdict
> (`Occlusion::Terrain`) and for thermal solar input. So the analysis below is still the right
> substrate; only the "bake a radio-shadow raster + TriggerZone" *conclusion* is replaced by
> "feed the march into the comms link verdict, live." Remote-sensing still produces its own slope/shadow/
> Earth-viewshed maps in QGIS from the shared DEM.

The remote-sensing activity (slope map, shadow zones) is computed CPU-side from the heightfield in QGIS.
The reuse machinery exists and is unit-tested in `lunco-terrain-core`. Two height
representations exist; the pure one is the right base:

- **`HeightSource`/`HeightGrid`** (`terrain-core/src/source.rs:22`,
  `obstacle-field/src/field.rs:19`) — pure, deterministic, wasm-safe. Carries the analysis
  layers (slope/normal/AO) that already emit `Vec<f32>` + RGBA8 packers. **Export base.**
- **`HeightField`** (`environment/src/horizon.rs:80`) — mesh-baked, GPU-mirrored. Carries
  the CPU sun ray-march. Not a `HeightSource`.

### The reusable primitive

`HeightField::sun_visibility(local_xz, sun_local: Vec3, tan_sun_r) -> Option<f32>`
(`horizon.rs:131`) is a **CPU ray-march against the heightfield**: steps outward along
`sun_local.xz`, bilinear-samples height, tests occlusion, soft penumbra. **The direction
is a plain argument** — feed a to-Earth vector and the same march yields Earth-LOS. No
change to the march.

`ao_map(src, region, res, radius, dirs, steps)` (`terrain-core/src/derive.rs:79`) already
loops every texel × N azimuths × steps tracking the horizon elevation angle — ~90% of a
shadow/LOS rasterizer. A directional shadow marches **one** azimuth and compares the
accumulated horizon `sin` to the target body's `sin(elevation)`.

### Gap ranking (already-there vs net-new)

1. **Slope raster — ~100% done.** `slope_map(src, region, res) -> Vec<f32>`
   (`derive.rs:59`, = `acos(normal.y)` rad) and `normal_map` (`derive.rs:44`) exist.
   Net-new: only a GeoTIFF/`.asc` writer.

2. **Sun-shadow raster — ~70% done.** March exists twice (`sun_visibility` per-point;
   `ao_map` per-texel). Net-new: one `directional_shadow_map(src, region, res, az, el)` in
   `derive.rs` reusing `ao_map`'s loop but single-azimuth, comparing horizon `sin` to
   `sin(el)` (~30–40 lines; inherits purity/tests/packers). Sun az/el from
   `compute_local_solar` (`environment/src/solar.rs:59`) / `pick_sun` (`horizon.rs:415`).

3. **Radio-shadow (Earth-LOS) raster — ~65% done.** Same rasterizer as #2 with a **hard**
   occlusion test (terrain crosses the ray to Earth at any step) instead of soft penumbra —
   a one-line variant. Net-new: the Earth direction. Simplest glue (no ephemeris wiring):
   read the existing `EarthRoot` marker's `GlobalTransform` relative to the terrain frame,
   exactly as `pick_sun` does for the sun → to-Earth Vec3 → terrain-local → march.
   (Full path exists too: `EphemerisProvider::global_position(399) − global_position(301)`
   via `ecliptic_to_bevy`, but those helpers are `pub(crate)` and the default NoOp provider
   returns zero — not worth it for the workshop.)

### Net-new work, total (all in `lunco-terrain-core` + a writer)

- One `derive.rs` fn `directional_shadow_map(src, region, res, az, el, hard: bool)` —
  serves both sun-shadow and Earth-LOS.
- A raster → GIS exporter (GeoTIFF; seed = test-only `encode_tiff_f32`,
  `lunco-terrain-bake/src/dem.rs:220`).
- An Earth-direction accessor (`EarthRoot` transform, or expose `pub` ephemeris).
- Active grid is reachable on CPU: `DemHeightField(Arc<HeightGrid>)` component on the
  terrain entity (`terrain-surface/src/stream_viz.rs:49`); `region = Square { center:[0,0],
  half: grid.half_extent }`.

Everything else — sampling, marching, slope, normals, RGBA packing, caching — already
exists and is tested. This means **all three remote-sensing raster products (slope, shadow,
radio-shadow) collapse to one small pure function + a GeoTIFF writer**, not a new
subsystem. This materially shrinks P0.1 and P1.4 in the roadmap.

### Roadmap impact (revised 11 Jul)
- P0.1 (DEM): authored **offline as a GeoTIFF** and imported — no in-engine export command;
  remote-sensing gets the source file. Slope map = their `gdaldem slope`.
- P1.4 (radio shadow): **NOT a raster.** The comms substrate is built and dynamic; the only
  net-new is **terrain occlusion** — feed `HeightField::sun_visibility` (the primitive this
  section identified) into the comms link verdict (`Occlusion::Terrain`), so the rille wall
  cuts the live Earth link. The same march also serves thermal. `directional_shadow_map` +
  GeoTIFF writer are **optional** (only if in-engine raster baking is ever wanted).
  See `04_IMPLEMENTATION_PLAN.md`.
