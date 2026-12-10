# Terrain & rover report — Summer Space School

What we surveyed, what the numbers actually are, and what is still open.
Everything below is measured on **real LRO elevation data**. No synthesised relief.

---

## 1. Terrains

### 1.1 Apollo 15 — Hadley (SHIPPED, this twin)

The site the school scene uses today.

| | |
|---|---|
| Centre | **26.0371 °N, 3.6584 °E** (planetocentric) |
| Crop | 1002 × 1002 m, 512 × 512 samples (**≈2 m/px**) |
| Elevation | **−1998.6 … −1909.2 m** (range 89.4 m), absolute body datum |
| nodata | **0.00 %** |
| Source | LROC NAC DTM, 2 m/px float32 |

**Links**
- Product page: <https://data.lroc.im-ldi.com/lroc/view_rdr/NAC_DTM_APOLLO15>
- Download (2555 × 14311 mosaic, PDS3 equirectangular):
  <https://pds.lroc.im-ldi.com/data/LRO-L-LROC-5-RDR-V1.0/LROLRC_2001/DATA/SDP/NAC_DTM/APOLLO15/NAC_DTM_APOLLO15.TIF>
- sha256 `adfc695c4cc5ccfc40db3fbed585f66259e60ab545c4d1451b20ebabb9725104`
- Fetch: `cargo run -p lunco-assets -- download --twin <this folder>` then `process --twin <this folder>`

**The feature.** A real 46 m impact crater on the southern Hadley mare — the
*"crater with fairly steep walls, but one you can still drive into and out of"* that §3.2 asks for, in place of the rille itself.

- depth **46.2 m** (§3.2 asks 40–50) — floor **−1967.26 at (150, 2)**, median rim −1921.0
- whole scene: p50 slope **5.0°**, p90 **16.0°**, 88.5 % ≤ 15 %
- i.e. a drivable plain plus **one genuinely dangerous cavity** — which is the exercise

✅ **The two disagreeing survey passes are RESOLVED** (2026-07-17). Re-measured
straight off the shipped heightmap — canonical numbers now in **`SURVEY.md`**.

The passes disagreed because **neither recorded its measurement baseline**, and
slope is meaningless without one. Same crater, same code: gentlest way out reads
**22.2° at a 2 m baseline, 20.3° at 4 m, 16.1° at 16 m**. On a 2 m/px DTM, a 2 m
baseline is adjacent-pixel noise; the rover bridges ~2.4 m, so **4 m is canonical**.

Verified numbers (4 m baseline):

| | |
|---|---|
| gentlest way out | **20.3° @ bearing 199° (SSW)** — stable across every baseline |
| steepest sector | **31.1° (N)** |
| worst individual line | **39.9° @ 336° (NNW)** |
| naive straight line | **25.5°** |

❌ **One claim on record was simply wrong.** The rover files called the **WSW wall
the steepest at 34.4°**. It is not: WSW's best line is **22.2°**, one of the
*easier* ways out. The steep side is **N/NNW**. Corrected in all files.

The crop is centred on the surveyed crater frame at 26.0371°N / 3.6584°E. The
source window is fully valid, and the tagged output is the only georeferencing
contract consumed by QGIS and the runtime; no metadata sidecar or manual offset
is part of the pipeline.

**Resolution ceiling — do NOT swap in the `*_50CM` products.** They are
**orthophotos** (0.5 m/px brightness: M111571816 / M111578606, ~2.18 GB .IMG each),
not elevation; their own product pages read *"DTM Scale: 2.00 m/px"*. Feeding one
to `kind = "dem"` encodes albedo as height and produces nonsense relief. **2 m/px is
the finest elevation published for this site.** Rover-scale detail comes from the
`overzoom` layer in `sim/scenes/traverse.usda`, not from a larger download.

### 1.2 Connecting Ridge — Shackleton / de Gerlache (available, different twin)

A polar alternative, already baked in the moonbase twin
(the LunCo moonbase twin). Much larger, much more dramatic.

| | |
|---|---|
| Centre | **−89.4632 °, −137.4896 °** (≈0.5° from the south pole) |
| Crop | 16 000 × 16 000 m, 3200 × 3200 (**5 m/px**) |
| Elevation | **−523.2 … +1959.5 m** (range **2482.7 m**) |
| Source tag | `nasa_pgda_78` — NASA PGDA (<https://pgda.gsfc.nasa.gov/>) |

⚠️ The twin records only the tag `nasa_pgda_78`; **no source URL or checksum is
stored**, unlike Apollo 15. Fill that in before relying on it for the school.

**Trade-off vs Apollo 15:** 16 km at 5 m/px is a *landscape*, not a traverse site —
2.5 km of relief and an Artemis-candidate polar setting with real long shadows and
grazing sun. But it has **no single 40–50 m crater** framing a "drive in and out"
task, and at 5 m/px the rover-scale detail is coarser. Better for a
"choose a base site / lighting" exercise than for §3.2's traverse.

### 1.3 Rejected candidate — crater at 26.2309 °N / 3.6074 °E

Also real, also on this DTM. **Rejected: ≈79 m deep** — well outside §3.2's
40–50 m window, and its walls put it beyond a Lunokhod-class envelope.
Recorded here so nobody re-proposes it.

---

## 2. Reference vehicle

§3.2's *"nominally a Lunokhod"*. Real Lunokhod-1 drove up to **~32°** operationally
(45° auto-brake cut-out). So Apollo 15's walls (≈24–37°) sit **inside** a
Lunokhod-class envelope — meaning the **rover tier**, not the terrain, is what
sets the difficulty.

---

## 3. Rover tiers (§5)

Shared base: `vessels/rovers/six_wheel_rover.usda` — six-wheel **skid-steer**
(`PhysxVehicleTankDifferentialAPI`), `physics:mass = 1400 kg`. Variants override
only the handling knobs.

Slip limit = **atan(μ)**. Tip limit = atan(half_track / CoM-above-contact).

| tier | file | μ | slip limit | CoM y | tip limit | torque | remote-sensing route (19.8°) | naive (25.5°) | steep N/E (28°+) |
|---|---|---|---|---|---|---|---|---|---|
| **Easy** "Explorer LT" | `rover_easy.usda` | 1.3 | **52.4°** | −0.25 | 73° | 900 | PASS | PASS | PASS — drives everything |
| **Medium** "Standard" | `rover_medium.usda` | **0.5** | **26.6°** | −0.05 | 63° | 650 | PASS | PASS (1.1° margin) | **FAIL** |
| **Awful** "Hauler" | `rover_awful.usda` | **0.4** | **21.8°** | **+0.45** | **45°** | 380 | PASS (2.0° margin) | **FAIL** by 3.7° | FAIL |

There is no steer-lock column: the base is skid-steer, so the tier ladder is
**grip, mass/CoM and torque only**. Tip limit above is `atan(1.0 / (CoM_y + 0.55))`
— wheels sit at x=±1.0, y=−0.15, radius 0.4, so contact is y=−0.55
(`six_wheel_rover.usda:66-177`). Verified against the assets 2026-07-18.

**This is the §3.2 exercise, and it only works with these three numbers.** On the
awful rover the remote-sensing map is not advice — it is the only way in. Three bugs were
fixed to get here:

1. **The remote-sensing route was worse than the naive line it was meant to beat.** Its old
   descent `(42,188)→(150,2)` graded **26.0°** vs the naive line's 25.5°, so the
   "studied" route was pointless and **the awful tier could drive neither**. The
   entry waypoint is now **(121, 87)**, on the gentlest radial → route worst
   **19.8°**. The `SSW is the gentle way` claim on record was right all along
   (the sector's best line grades **20.3°**); the route just never followed it.
2. **μ was 1.3 / 1.0 / 0.7 ⇒ 52° / 45° / 35°** — every tier beat the site's worst
   wall, so the slope hazard was decorative. Medium then sat at 0.6 (31.0°), which
   still cleared **15 of 16 sectors**. Now **0.5 (26.6°)**: fails the steep half,
   holds the naive line.

   > The asset only caught up on **2026-07-18**. μ is authored on the TIRE, so the
   > value that matters lives in `assets/components/mobility/tires/worn.usda`, not
   > in the rover variants — retuning the variants alone would have changed
   > nothing. `rover_medium` is that tire's only consumer.
3. **The steer lock was RADIANS, authored as degrees.** All three variants once
   authored `custom float lunco:maxSteerAngle` in degrees (25 / 18 / 30 ⇒
   1432° / 1031° / 1719°) — fully saturated, so the §5 steering tier meant
   nothing. Fixed to 0.44 / 0.31 / 0.52 rad. Only the Omniverse Kit authoring
   wizard's UI field is in degrees; a value copied out of it is 57× too large.

   > **Resolved twice over, as of 2026-07-18.** The variants now author no steer
   > angle at all — the shared base became a SKID rover
   > (`PhysxVehicleTankDifferentialAPI`, `six_wheel_rover.usda:29`) that yaws by
   > driving its sides at different speeds, and whose wheels do not turn. And the
   > custom `lunco:maxSteerAngle` is gone from the engine: the property is
   > PhysX-native `physxVehicleAckermannSteering:maxSteerAngle`, a `float` in
   > radians on the vehicle prim (pinned in `crates/lunco-usd/src/schema.rs:600`,
   > read in `lunco-usd-sim/src/lib.rs:1427`), and PhysX deprecated the per-wheel
   > `physxVehicleWheel:maxSteerAngle` in favour of it. It survives on the
   > unrelated `ackermann_rover.usda` only. **There is no steering tier.**

**Re-survey the site ⇒ re-check these numbers, or the ladder goes decorative
again.** Keep `route()`'s entry waypoint on the 199° radial — move it off and the
exercise silently stops working.

---

## 4. Open issues — read before the event

**The traverse has never been driven end to end.** The tier numbers above are
arithmetic (`atan(μ)`), not measured runs. A scripted autopilot was written and
did **not** complete the route; root cause found and fixed (below), but the
full drive was not re-verified before this report.

- **FIXED — `TerrainHeight` returned the wrong frame.** It pushed an
  already-absolute DEM height through the terrain's *render* `GlobalTransform`,
  which under big_space carries a whole cell of Y. It reported **+81 m** for
  ground that `world_pos`, the entity's own `position_y`/`height` ports, and the
  `GroundHeight` raycast all call **−1918 m**. A scripted `nav_to` built from it
  was aiming ~2 km overhead, so `arrived` could never fire.
  (`crates/lunco-terrain-surface/src/query.rs`)
- **Know this when scripting:** `ground_height` (prelude) is a physics **raycast**,
  and this terrain streams a collider **ring** around the rover — so it returns `()`
  for any point off that ring, i.e. most of the route. Building `[x, (), z]` makes
  `arrived`'s 3-D distance throw and **kills the behaviour tree silently**
  (possession fires, throttle stays 0.00, rover never moves). Use **`TerrainHeight`**
  — analytic, answers anywhere on the crop, collider or not.
- **FIXED — editing a `.usda` and re-opening the twin used to replay the OLD
  scene** (restart required). The stale text lived in the **document registry**:
  a re-open called `find_doc_for_abs`, found the document from the previous open
  and reused it *with its old text*, so the freshly-read source was thrown away.
  That is upstream of both the twin overlay and the asset store — which is why
  clearing either never helped through five earlier attempts. Now, on an
  authoritative session (Standalone/Host), the drain re-reads the file from disk
  and refreshes the resident document's base layer, keeping its `DocumentId` so
  workspace/journal/tab bindings stay valid. **A document with unsaved edits is
  never clobbered** — it keeps them and logs a warning.
  (`lunco-usd`: `twin_projection.rs` + `UsdDocument::reload_base`)
  Verified live: open → edit `150 → 190` on disk → re-open → **190**; revert →
  re-open → **150**. Tracks disk both ways, same process, no restart.

---

## 5. Recommendation

**Use Apollo 15 (§1.1) for the school.** It is the only surveyed site that
actually satisfies §3.2: a real 40–50 m crater with a genuine
*only-some-bearings-go* wall spread, 0 % nodata, at the finest elevation
published for the site. Connecting Ridge is the better *scenery* and the better
"pick a base site" exercise, but it has no crater that frames the traverse task
and it needs its provenance filled in first.

Before the event:
1. ~~Reconcile the two wall-slope survey passes.~~ **Done** — see `SURVEY.md`.
2. **Drive the route end to end, on all three tiers, and confirm the ladder is real.**
   Still outstanding, and it is the one thing that would turn `SURVEY.md`'s
   arithmetic into a demonstrated fact.
