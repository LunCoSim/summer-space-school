# Apollo 15 site survey — canonical numbers

**This file is the single source of truth for the site's measured geometry.**
Everything else (Assets.toml, the rover variants, ss1/ss2, TERRAIN_REPORT.md)
quotes it. If you re-crop the DTM, re-run this and update here first.

Measured **2026-07-17** and revalidated **2026-08-27** directly on the tagged
heightmap at
`.cache/terrain/apollo15/materials/textures/heightmap.tif`,
not through the engine.

## Method

- Payload decoded straight from the TIFF: 512×512 float32, 2 strips
  (`RowsPerStrip=489`), uncompressed, `SampleFormat=3`. The tagged min/max are
  −1998.6095 / −1909.2244 m.
- GeoTIFF mapping: `x = -501 + col·1.960861`, `z = 501 - row·1.960861`.
  Row 0 = north, col 0 = west, so **north = −Z, east = +X**. The
  `RasterPixelIsPoint` tag makes the first and last samples the −501 and +501 m
  boundaries; the runtime consumes the same tags.
- Heights are **absolute body datum** (≈ −1918 on the plain). This is the frame
  `world_pos`, the entity `position_y`/`height` ports, `GroundHeight` and (since
  the 2026-07-17 fix) `TerrainHeight` all report.

### ⚠️ The baseline IS part of the slope number

Slope is measured as the **worst along-path grade over a baseline L** between
floor and rim. On a 2 m/px DTM, L=2 m is adjacent-pixel noise. The rover bridges
~2.4 m, so **L = 4 m is canonical here**. Same crater, same code, by baseline:

| L | gentlest way out | steepest single line |
|---|---|---|
| 2 m | 22.2° @ 199° SSW | 44.9° @ 336° NNW |
| **4 m** | **20.3° @ 199° SSW** | **39.9° @ 336° NNW** |
| 8 m | 18.6° @ 199° SSW | 33.0° @ 25° NNE |
| 16 m | 16.1° @ 202° SSW | 29.5° @ 256° WSW |

**Quoting a slope without its baseline is meaningless.** Two earlier survey
passes disagreed (23.6/36.8 vs 20.1/24.7/34.4) for exactly this reason — neither
recorded L. The gentlest bearing (**SSW ≈199°**) is stable across every baseline.

## Crater

| | |
|---|---|
| floor | **(150, 2)** — coincides with the authored POI |
| floor height | **−1967.26 m** |
| rim | median **−1921.04**, mean −1922.77 (range −1931.3 … −1917.0) |
| **depth** | **46.2 m** (floor → median rim); 44.5 m to mean rim |

§3.2 asks 40–50 m. ✅ Met. (Earlier "47.7 m" was the same crater with a different
rim definition — not a contradiction, but 46.2 is the number to quote.)

> `metadata.yaml`'s `elevation_min_m: −1998.61` is **NOT the crater** — it is the
> regional mare slope at grid corner (511, 0). The crater is a *local* depression.

## Wall slopes by sector — 4 m baseline, best line within each sector

| sector | bearing | slope | passable by |
|---|---|---|---|
| **SSW** | **199°** | **20.3°** | easy, medium, **awful** |
| SSE | 153° | 21.1° | easy, medium, **awful** |
| SW | 233° | 21.9° | easy, medium |
| WSW | 237° | 22.2° | easy, medium |
| S | 190° | 23.4° | easy, medium |
| WNW / NW | 304° | 23.9° | easy, medium |
| NNE | 15° | 25.7° | easy, medium |
| W | 264° | 25.9° | easy, medium |
| NE | 36° | 26.5° | easy, medium |
| SE | 146° | 26.8° | easy |
| ENE | 65° | 27.2° | easy |
| E | 82° | 28.4° | easy |
| NNW | 333° | 28.6° | easy |
| ESE | 102° | 29.2° | easy |
| **N** | **355°** | **31.1°** | easy |

- gentlest sector **SSW 20.3°**, steepest sector **N 31.1°**
- steepest *individual* line: **39.9° @ 336° (NNW)**

❌ **"34.4° WSW = the steepest wall" (was on record in the rover files until
2026-07-18) is WRONG.**
At the 4 m baseline the WSW sector's best line is **22.2°** — one of the *easier*
ways out. The steep side is **N/NNW**, not WSW.

## Routes

Worst along-path grade, 4 m baseline:

| | length | worst |
|---|---|---|
| **remote-sensing route** (4 legs, via 121,87) | 1307 m | **19.8°** |
| naive straight line NW start → POI | 653 m | **25.5°** |

Route legs: 15.9° → 16.3° → 19.4° → **19.8°** (descent on the 199° radial).

> **The route was fixed on 2026-07-17.** Its old leg 4 `(42,188)→(150,2)`
> measured **26.0° — steeper than the naive line**, so the "studied" route was
> worse than the dumb one and the awful rover could not drive either. The entry
> waypoint is now **(121, 87)**, on the gentlest radial. Keep it there.

## Rover ladder — checked against the above

Slip limit = **atan(μ)**. Tip limit = atan(half_track / CoM-above-contact).

| tier | μ | slip limit | remote-sensing route (19.8°) | naive (25.5°) | steep walls (28°+) |
|---|---|---|---|---|---|
| easy | 1.3 | 52.4° | PASS | PASS | PASS — drives everything |
| **medium** | **0.5** | **26.6°** | PASS | PASS (1.1° margin) | **FAIL** |
| awful | 0.4 | 21.8° | PASS (2.0° margin) | **FAIL** (by 3.7°) | FAIL |

This is the §3.2 exercise, and it only works with these three numbers:

- **easy** — the site is a sightseeing trip.
- **medium** — must not wander onto the N/E half; the map is advice.
- **awful** — the remote-sensing route is the *only* way in. The map is the mission.

> **medium was μ=0.6 (31.0°) until 2026-07-17.** That cleared 15 of 16 sectors'
> best lines, so the slope hazard was decorative. μ=0.5 fails the steep half
> while still holding the naive line.
>
> The *asset* lagged this table until **2026-07-18**: `worn.usda` still authored
> 0.6, so the shipped medium rover behaved like the old tier no matter what this
> file said. μ lives on the TIRE
> (`assets/components/mobility/tires/worn.usda`), which `rover_medium` is the
> only consumer of — change it there, and check this table has caught up.

⚠️ **These three numbers are `atan(μ)` arithmetic, not measurements.** Nothing in
the ladder has been checked against the physics engine — see `TERRAIN_REPORT.md`
§5, "drive the traverse end to end", still open. The medium tier's 1.1° margin on
the naive line is thin enough that real wheel behaviour could land either side of
it.

**Re-survey ⇒ re-check these three numbers, or the ladder goes decorative again.**
