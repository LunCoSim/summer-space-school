# Remote-sensing handoff pack — Apollo 15 traverse site

Everything the remote-sensing section needs to analyse this site in QGIS, and the
exact format the route comes back in. **No engine export step exists or is
needed** — the DEM is the interchange format, and the sim reads back a plain
waypoint list.

Canonical numbers live in `SURVEY.md`. This file is the *interface*, not a second
source of truth.

---

## 1. The raster

The logical asset is `terrain/apollo15/materials/textures/heightmap.tif`; the
materialized file is under
`.cache/terrain/apollo15/`. This is generated terrain owned
by the Twin and distributed with it; it is not the private cache managed by a
local LunCoSim installation.

| | |
|---|---|
| Size | 512 × 512, float32, single band, uncompressed |
| Values | **absolute elevation in metres**, lunar body datum (≈ −1918 on the plain) |
| Range | −1998.6095 … −1909.2244 |
| nodata | **none — 0 %** |
| Ground sample | **1.960861 m/px** (1002 m across 511 intervals — node-based) |

Full-resolution source (LROC NAC DTM, 2 m/px, public) with URL and sha256 is in
this repository's `Assets.toml`. The crop is reproducible from the raster's own tags.

### The TIFF is georeferenced — just open it

`heightmap.tif` carries real GeoTIFF tags: `ModelPixelScale`, `ModelTiepoint` and
a GeoKey directory declaring a lunar equirectangular projection whose origin is
the crop centre. QGIS reads it directly; there is no sidecar and no worldfile.

**Verify after loading:** the layer extent must read **−501 … +501 m** on both
axes and the pixel size **1.960861 m**. If it reads 0…512, the tags were not
applied and nothing downstream is valid.

Two details that matter if you compute slope:

- **Pixel-is-point, not pixel-is-area.** The samples ARE the grid nodes: sample 0
  sits exactly on −501 and sample 511 exactly on +501, so 511 intervals span
  1002 m and the ground sample is `1002/511 = 1.960861` m — *not* `1002/512`. The
  file declares this (`GTRasterTypeGeoKey = RasterPixelIsPoint`); a tool that
  assumes area-registration will be off by half a pixel.
- **The projection origin is the site.** Central meridian 3.6584°E, standard
  parallel 26.0371°N, sphere radius 1737 km. Near the origin projected metres ARE
  the sim's local metres, so no reprojection is needed — and none should be done.

### Axes

The file's frame **is** the sim's frame:

```
QGIS X  =  scene X   (east positive)
QGIS Y  = −scene Z   (north positive; scene Z is SOUTH positive)
raster value = scene Y  (height, absolute datum)
```

**That Y↔Z sign flip is the single easiest way to hand back a mirrored route.**
Check it on a known point before exporting anything: the crater floor / POI sits
at scene `(150, −1967.24, 2)`, i.e. QGIS `(150, −2)` with value ≈ −1967.24.

---

## 2. Published constants — the sim uses exactly these

| Quantity | Value | Authored in |
|---|---|---|
| Sun azimuth | **95.7°** (E) | `traverse.usda` Apollo 15 variant |
| Sun elevation | **8.1°** (low) | `traverse.usda` Apollo 15 variant |
| Base mast position | scene **(−395, −1918.7, −395)**, QGIS (−395, +395) | `traverse.usda` Apollo 15 variant |
| Base mast height | **10.6 m** above local ground | `comms_mast.usda` |
| Rover antenna height | asset-defined articulated mount | `components/comms/antenna.usda` |
| Rover start | scene **(−380, −1917.8, −380)** — NW plain | `traverse.usda` Apollo 15 variant |
| POI (crater floor) | scene **(150, −1967.26, 2)** | `traverse.usda` Apollo 15 variant |

The sun vector is authored in the scene *specifically* so this analysis and the
sim agree. If it changes for a scenario variant, it changes there first.

### Slope baseline — quote it or the number is meaningless

Slope depends on the baseline it is measured over. **4 m is canonical here** (the
rover bridges ~2.4 m; at 2 m/px a 2 m baseline is adjacent-pixel noise). Same
crater, same code: the gentlest way out reads 22.2° at 2 m, **20.3° at 4 m**,
16.1° at 16 m.

Convenient: QGIS's Slope tool uses Horn's 3×3 method, an effective baseline of
2 × 1.960861 = **3.92 m** — close enough to canonical to compare directly. Do not
smooth or resample the raster first; that silently changes the baseline.

---

## 3. The four products (task §3.3)

### 3.1 Slope map
`Raster ▸ Analysis ▸ Slope` on `heightmap.tif`. Verify the pixel size is 1.960861 m
first. Classify against the rover envelope below.

### 3.2 Sun-shadow map
Hillshade is **not** a shadow map — it shades by surface orientation and does not
cast. For real cast shadows use `GRASS ▸ r.sunmask` (in the Processing toolbox)
with azimuth **95.7**, elevation **8.1**. At 8.1° the shadows are long: a 46 m crater
casts roughly 46 / tan(8.1°) ≈ **324 m**.

### 3.3 Radio-shadow map
This is a **viewshed**, and it mirrors exactly what the sim computes.
`GRASS ▸ r.viewshed`:
- observer at the mast, scene (−395, −395) → QGIS (−395, 395)
- observer elevation **10.6 m**
- target elevation **1.5 m** (the rover's antenna)

The output is where the rover can see the mast. The sim's link kernel does the
same single-ray line-of-sight test against the same heightfield
(`lunco-celestial/src/link.rs:581` → `lunco_terrain_core::los_hit`), so your
viewshed and the sim's blackout should agree. **Where they disagree, say so** —
that is a finding, not a mistake.

### 3.4 Optimal route
There and back, avoiding slope hazard, minimising time in shadow and radio
shadow. The site's answer is real and non-obvious: the gentle way in is
**20.3° on the SSW radial (bearing 199°)**, while the N sector runs to **31.1°**
and one NNW line hits 39.9°. The naive straight NW→POI line peaks at **25.5°** —
which is survivable-looking and a trap for the lower tiers.

---

## 4. Rover envelope — the route must be checked against it

Slip limit = `atan(μ)`. A route whose worst grade exceeds the tier's limit is
undriveable *for that tier*, and the driver is expected to reject it.

| tier | μ | max sustained slope | notes |
|---|---|---|---|
| Easy "Explorer LT" | 1.3 | **52.4°** | drives any line on this site |
| Medium "Standard" | 0.5 | **26.6°** | clears the naive line by only 1.1° |
| Awful "Hauler" | 0.4 | **21.8°** | the remote-sensing route is the *only* way in |

Also: rover ≈ 3 m wide, bridges ~2.4 m, tips on across-slope steering (tip limits
73° / 63° / 45° by tier). Prefer routes that cross slopes **along** the fall line,
not across it.

> These are `atan(μ)` arithmetic, not measured runs — see `TERRAIN_REPORT.md` §4.

---

## 5. What comes back

A waypoint list **in scene coordinates**, `[x, height, z]`:

```json
[[-380, -1918.825, -380], [-260, -1916.319, 260], [-65, -1917.427, 374],
 [121, -1950.560, 87], [150, -1967.260, 2]]
```

The sim loads this directly — `SetAutopilotBehavior { vessel, spec_json }` with
`BehaviorSpec::Patrol`, which accepts the bare `[[x,y,z], ...]` form
(`crates/lunco-autopilot/src/lib.rs:333-338`). No conversion step in the engine.

### QGIS → this format

1. Digitize the route as a line layer (or place ordered points).
2. `Vector ▸ Geometry Tools ▸ Extract vertices` if you drew a line.
3. `Processing ▸ Raster analysis ▸ Sample raster values` against `heightmap.tif`
   — this fills in the height for each vertex.
4. Export as CSV with geometry (`XY`).
5. Convert each row `(X, Y, value)` → `[X, value, −Y]`.

**Step 5 is where the sign flip lives.** Sanity-check the first waypoint against
the rover start (−380, −1917.8, −380) and the last against the POI
(150, −1967.26, 2) before sending.

### Where the route actually lives (since 2026-07-20)

The scene owns the route. `sim/scenes/traverse.usda` authors a `Route` scope of
`W0..Wn` `Xform` prims **inside the site's `terrain` variant**, and both lessons
read them (`route_check.rhai` judges, `ss2_follow_route.rhai` drives) via
`find("/Traverse/Route/W{i}")`. There is no coordinate list in the rhai any
more, so the check and the drive can no longer disagree.

So a returned route is applied by authoring those prims:

```usda
def Scope "Route"
{
    def Xform "W0" {
        double3 xformOp:translate = (-380.0, -1918.8, -380.0)
        uniform token[] xformOpOrder = ["xformOp:translate"]
    }
    # W1, W2, … in drive order; the last one is the POI
}
```

Rules: **W0 sits on the rover's start** (the return leg homes on it), the last
waypoint is the POI, indices are contiguous (the reader stops at the first
gap), and heights are absolute body-datum metres sampled from that site's
`heightmap.tif`. Adding a site means adding its own `Route` inside its own
variant — see `skills/terrain-scenarios/SKILL.md`.

The JSON form above still works for a quick autopilot patrol
(`SetAutopilotBehavior`), but it does not change what the lessons teach.

### Route legs, for reference

The current taught route is 4 legs, 1307 m each way, worst grade **19.8°** —
15.9° → 16.3° → 19.4° → 19.8°, entering on the 199° radial via **(121, 87)**.
Move that entry waypoint off the radial and the descent jumps to 26.0°, steeper
than the naive line it is meant to beat.

---

## 6. Checklist before sending a route back

- [ ] Layer extent reads −501 … +501, pixel size 1.960861 m
- [ ] Slope map computed on the unsmoothed raster
- [ ] Route's worst grade stated, **with its baseline**
- [ ] Worst grade compared against the intended tier's slip limit
- [ ] First/last waypoints match the start and POI after the Y→Z flip
- [ ] Return leg included — getting back is half the task
