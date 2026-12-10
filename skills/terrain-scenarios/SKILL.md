---
name: terrain-scenarios
description: >
  Author, verify and extend this twin's multi-terrain scenario scene — the
  `terrain` variantSet in traverse.usda, its per-site routes and placements,
  the UsdShade layer-map network, and the rhai lessons that read them. Use
  when adding a landing site, moving a POI or route, retuning a terrain
  overlay, or debugging "the scene looks like the wrong site".
---

# Terrain scenarios — one scene, N sites

This twin runs **one scenario scene** (`sim/scenes/traverse.usda`) over
**several real lunar sites**, selected by a USD `variantSet` called `terrain`.
Everything the site decides lives inside a variant; everything else is authored
once.

> Terrain **data** (downloading DTMs, baking heightmaps/ortho/normal/slope) is
> the engine's `geo-assets` skill, in the LunCoSim repo at
> `skills/geo-assets/SKILL.md`. This skill is about the **scene** that
> consumes it. You will usually need both.

---

## 1. The model, and why it is this one

| option | verdict |
|---|---|
| a scene per (scenario × terrain) | ✗ combinatorial copies; scenario logic (tutorials, comms, rover rig, policy) drifts between them |
| a scene per terrain, scenarios referenced in | ✗ inverts ownership — routes and waypoints belong to the scenario, not the ground |
| **one scene, `variantSet "terrain"`** | ✓ one copy of the logic; switching is a single journaled op; the set states which sites a scenario supports |

Switching sites is `UsdOp::SetVariantSelection` — networked, undoable, and it
triggers a whole-scene rebuild (`op_needs_rebuild`), which is correct: a
variant re-composes the subtree wholesale. The same mechanism ships in
production for the rover `drivetrain` variantSet.

**In the app:** select the `/Traverse` prim → Inspector → **⎇ Variants**. The
picker lists each set and its options, highlights the composed one, and
dispatches the op on click. It reads options from the *authored* layers
(`lunco_usd_bevy::variants`), because a composed stage can only ever show one
selection — that is also what makes the list correct when you have a wrapper
scene open, since the set lives in the layer it references.

The set is also a **support matrix**. Not every scenario makes sense
everywhere — a Hadley Rille traverse route is meaningless at Chang'e-4 — and
variants make that sparsity explicit instead of pretending any scenario runs on
any DEM.

---

## 2. What goes in a variant, and what must not

**Inside the variant** (site-coupled):

- `lunco:anchor:lat` / `lon` — on the root *and* on `Terrain` (the root anchor
  establishes the scene's site frame; the `Terrain` one georeferences the DEM
  crop — both are needed, deliberately)
- `lunco:sun:azimuthDeg` / `elevationDeg` **and** the matching `Sun` prim's
  `xformOp:rotateXYZ` — keep them in step; the sun attrs are what a QGIS
  analysis pass reads
- `Terrain/Ground`: `lunco:layer:demSource`, `windowM`, `targetRes`
- `Looks/TerrainLook/Surface`: the `inputs:<role>_map` + `inputs:weight_<role>` set
- placements: `POI`, `Rover`, `Base`, `Avatar` (+ its `lunco:cameraLookAt`)
- `lunco:description` — the site's own prose
- a `Route` scope of `W0..Wn` waypoint prims

**On the base prim** (site-agnostic): the Terrain/Material structure, the
overzoom + rocks layers, `Rover/Comms`, `TeleopPolicy`, the shader's
`info:wesl:sourceAsset`, `lunco:anchor:body`.

> ### ⚠ The one mistake that matters: LIVRPS
>
> A **local** opinion is STRONGER than a **variant** opinion. Author a
> site-specific attribute directly on the prim and *every* variant silently
> loses to it — no error, no warning, just one site's numbers everywhere.
>
> This is why the base prims carry no `xformOp:translate`, no `demSource`, no
> anchor lat/lon. If you add a site-specific attribute, it goes in the
> variants — **all** of them — never on the base.

Elevations are **absolute body-datum metres**. The DEM pipeline never rebases
(`TerrainGeoref::anchor_height_m` is recorded, not applied), so a prim authored
at `y ≈ 0` sits kilometres in the sky. Apollo 15 is ≈ −1920 m; Chang'e-4 is
≈ −5925 m.

---

## 3. Verify — always, after any variant edit

```bash
# Run from the LunCoSim source checkout when using the maintainer-only probe.
cd /path/to/luncosim-source
cargo run -p lunco-usd --example variant_probe -- \
  /path/to/summer-space-school/sim/scenes/traverse.usda
```

It composes the scene **once per variant** (auto-discovering the variant names
from the layer, so a variant you forgot to mention is still probed) and dumps
every site-coupled value side by side, plus the route and a structural-prim
check.

Read it for:

- **two variants reporting the same number** → that opinion leaked onto the
  base prim (the LIVRPS trap above)
- `COMPOSE FAILED` → a broken reference; note the probe composes from inside
  the engine's `assets/` root, because `lunco://` refs only resolve there
- `⚠ MISSING structural prim` → a variant clobbered shared structure
- waypoint count / positions → what the lessons will actually drive

Add `[set]` as a second argument to probe a different variantSet (it works on
any scene, e.g. the rover `drivetrain` set).

### The lessons parse

**Nothing in either repo compiles this twin's rhai.** The engine's
`prelude_parses.rs` covers the prelude and *bundled* tutorials only; these live
in the twin, are loaded from disk at runtime, and a syntax error in one is
invisible to `cargo check` and to every Rust test — it surfaces as a lesson
that silently does not run.

A throwaway checker closes that, and must use the **same engine limits as
production** (a bare `Engine::new()` rejects scripts that run fine):

```rust
let mut engine = rhai::Engine::new();
engine.set_max_expr_depths(128, 128);   // matches world_bridge.rs
for path in std::env::args().skip(1) {
    engine.compile(&std::fs::read_to_string(&path)?)?;   // report, don't panic
}
```

Run it over `sim/tutorials/*.rhai` after any lesson edit. It catches stray
braces, bad map literals and `while`/`loop` typos. It does **not** check that
the host functions exist (`find`, `query`, `world_pos` are runtime bindings) or
that closure capture does what you meant — those still need a real run.

---

## 4. Adding a site

1. **Get the data** — add the DTM (and any co-registered map/normalmap
   siblings) to `Assets.toml`, then `/geo-assets`:
   ```bash
   cd /path/to/luncosim-source
   cargo run -p lunco-assets -- download --twin <twin> -a <key>
   cargo run -p lunco-assets -- process  --twin <twin> -a <key>
   ```
   Baked output is **git-ignored by policy** — never commit it.

2. **Survey the crop for real numbers.** Never invent placements. You need:
   elevation range, the depression's floor and depth, radial escape grades, a
   flat start disc, and the naive-line grade to beat. The teaching only works
   if the routed line genuinely beats the naive one.

3. **Author the variant** — the block in §2, including a `Route` scope whose
   `W0` sits on the rover's start (the return leg homes on it) and whose last
   waypoint is the POI.

4. **Probe it** (§3) and confirm every value differs from its neighbours.

5. **Check the lessons** (§6) — a site-specific lesson must not narrate over
   the new ground.

---

## 5. Layer maps — the UsdShade network

Maps bind through a stock Material network, the **only** authoring path (the
old flat `lunco:terrain:layer:*` attributes are gone, not deprecated):

```
Terrain.material:binding → Material.outputs:surface.connect → Shader
Shader: asset inputs:<role>_map + float inputs:weight_<role>
```

Roles: `albedo`, `normal`, `mineral`, `surface` (packed R=rough G=AO
B=rockDens). Asset paths are **scene-root-relative** and resolve via `twin://`.

- Every input is a **live-tunable journaled knob** — networked and undoable —
  and the whole network is inspectable in usdview/Blender.
- `mineral` composites **UNLIT, after lighting**: a slope or classification
  drape stays readable inside a crater's shadow, which is its entire job.
  Weight 0 by default so the ground reads as ground; raise to 1 for a
  briefing/debrief drape.
- A **connected** input is skipped by the binder — a connected port is fed by a
  producer node (bake nodes, `docs/design/18_VIZ_NODEGRAPH_DESIGN.md` Tier B), not a file.
- Layers bind on the static-mesh path (`terrain_layered.wesl`). Streamed LOD
  tiles (`lodViz = true`) derive normal/AO from the DEM at runtime and use
  procedural albedo; the derived bake only fills slots an authored map left
  empty. Authored albedo on streamed tiles is doc 18 step 4, **open**.
- A site with no baked ortho/slope simply authors fewer inputs (Chang'e-4
  authors only `normal_map`). That is data, not a gap.

---

## 6. How the lessons see the site

**Terrain-agnostic — these follow the variant automatically:**

`route_check.rhai` and `ss2_follow_route.rhai` read the route from the scene:

```rhai
fn route() {
    let pts = [];
    let i = 0;
    while i < 64 {
        let id = find(`/Traverse/Route/W${i}`);
        if id < 0 { break; }          // find returns -1, NOT ()
        let p = world_pos(id);
        pts.push([p[0], p[2]]);
        i += 1;
    }
    pts
}
```

An entity's `Name` **is** its full USD prim path, which is what makes
`find("/Traverse/Route/W0")` work. Probe **by index**, not by walking
`children()` — the order of these points *is* the route, and entity-registry
order is not authored order.

Two timing rules this cost real debugging to learn:

- **`load_scene` is asynchronous.** In `on_start` the Route prims do not exist
  and `route()` returns `[]`. Anything that needs waypoints belongs in
  `on_tick` behind a once-flag (that is why the beads are dropped there), or
  inside a per-tick closure.
- **`task(me)` is built once on the Start hook**, before the scene loads, so a
  plan's *length* cannot depend on `route()`. Walk the route with a shared
  cursor inside lazily-reading steps instead of emitting one step per waypoint
  against fixed indices — fixed indices silently skip the last waypoint of any
  longer route.

Every caller must tolerate an empty route. `route_check` **refuses** rather
than reporting a verdict: `grade_along` returns 0.0 for a sub-two-point route,
and "worst grade 0° — ACCEPT" is the most dangerous thing this lesson could
tell a student. Its `run_check` returns whether it actually delivered a
verdict, so a refusal leaves the once-flag clear and can retry.

**Site-specific — these PIN their site:**

`ss1_the_site`, `ss3_radio_shadow` and `ss4_scored_run` quote Apollo 15's own
numbers (the 46.2 m crater, the 199° SSW radial, the ESE sun, a time budget
tuned to a 1 km site). Run those cards over Chang'e-4's gentler 2 km bowl and
every one is a confident lie, with nothing to say so.

They load `traverse_apollo15.usda` instead — a **wrapper scene**, three lines
of USD and no engine support at all:

```usda
def Xform "Traverse" (
    prepend references = @./traverse.usda@</Traverse>
    variants = { string terrain = "apollo15" }
)
{ }
```

A variant selection authored on the **referencing** prim outranks the
referenced layer's own (LIVRPS), so this holds regardless of what the base file
defaults to or what a user last picked in the Variants picker. It is the same
arc `sandbox_scene.usda` uses to select a rover's `drivetrain`.
`traverse_change4.usda` is the farside twin of it, and proves the override:
it composes as Chang'e-4 while the base still defaults to `apollo15`.

Nothing else belongs in a wrapper. An opinion authored *there* is local, and
would beat the very variant it is meant to select. **Adding a site does not
require a wrapper** — only pin when a lesson's narration is site-specific.

---

## 7. Shipped sites

| variant | window | source | authored maps | landform |
|---|---|---|---|---|
| `apollo15` (default) | 1 km @ 2 m/px | LROC NAC DTM, Hadley mare | ortho · normal · slope | 46.2 m crater; 20.3° SSW radial (199°) in, 31.1° N wall, 25.5° naive |
| `change4` | 2 km @ 5 m/px | LROC NAC DTM, Von Kármán / Statio Tianhe | normal | 13 m depression; 9.6° SE radial (135°) in, 18.8° N wall, 19.0° naive |

Chang'e-4 is **farside** — Earth never rises, so the base mast is the only link
home. Neither site authors `lunco:earth:*`, deliberately: at Apollo 15's
latitude Earth sits near-overhead and terrain can never shadow it, and on the
farside there is nothing to shadow. An authored Earth elevation would license a
fiction.

---

## 8. Geolocation and billboards

### Where is this thing, on the Moon?

Anything with a position can report its geodetic coordinates:

```rhai
let g = geolocation(find("/Traverse/Rover"));
// #{ lat: 26.0371, lon: 3.6584, height: -1917.8 }  — degrees, metres
```

`()` when the scene has no `SiteAnchor`. Works for rovers, waypoints, masts,
markers — anything positioned. The conversion is
`lunco_celestial::geo::local_to_geodetic`, and its inverse
`geodetic_to_local` turns a coordinate back into a scene position (useful when
the remote-sensing team hands back lat/lon instead of scene XZ).

Horizontal offsets convert as **arc lengths**, which is the exact inverse of how
the DEM was cropped (a pixel window around the target lat/lon of an
equirectangular mosaic), so one local metre is one metre of ground. Longitudes
wrap correctly across the antimeridian — Chang'e-4 sits at 177.6°E and its
eastern edge crosses 180°.

> ⚠ **big_space.** Positions MUST come from `lunco_core::coords::world_position`
> (`cell × edge + local`), never `Transform.translation`. A grid-direct prim's
> transform is grid-absolute only on the first frame and only while it stays in
> cell 0 — read it later and it is short by `cell × edge` (2 km per cell). A
> moving rover's readout would freeze at the first cell boundary and
> under-report by kilometres. `geolocation()` and the billboard renderer both go
> through the correct path; anything new must too.

### Billboards — the prim says what to show

A prim declares its own screen-facing label:

```usda
custom bool   lunco:billboard = true
custom string lunco:billboard:text = "{index}\n{lat:.5}, {lon:.5}\n{height:.1} m"
custom float  lunco:billboard:offsetY = 4.0
custom float  lunco:billboard:fadeEnd = 900.0
```

Placeholders: `{name}` (prim leaf), `{index}` (trailing digits — `W3` → `3`),
`{label}` (`lunco:label`, falling back to the name), `{lat}` `{lon}` `{height}`.
Numeric tokens take an optional precision, `{lat:.5}`. Geo tokens resolve
**live**, so a label follows both a moving rover and a switched terrain variant.

- Opt-in — a prim without `lunco:billboard = true` gets nothing, so the schema
  cannot make an existing scene sprout labels.
- An unknown token renders verbatim (`{latt}`), so a typo is visible rather
  than silently blank.
- With no site anchor, geo tokens render `—`, never a fabricated `0`.
- Labels are drawn in screen space (egui), nearest-last, and dropped past
  `fadeEnd`. There is **no depth test**: a label whose subject is behind a ridge
  still draws. The distance cut and backdrop chip are the mitigation.

The twin authors these on every route waypoint (number + coordinates + height,
inside the variants, so each site labels its own route) and on POI / Rover /
Base (on the *base* prims — the template is site-agnostic and the coordinates
resolve from wherever the active variant placed them).

## 9. Gotchas

- **Polar sites are download-only.** Every south-pole NAC DTM and the PGDA LOLA
  products are polar-stereographic; `resolve_roi` refuses them, because the
  equirectangular affine cannot crop them. They stay unbakeable until a polar
  projection lands in `lunco-geotiff`.
- **`windowM`/`targetRes` must match the manifest**'s `window_m` /
  `target_resolution`, or the runtime re-windows the baked crop.
- **`targetRes` is an `int`.** Reading it with a float accessor returns `None`
  for a perfectly good value — the terrain loader goes through `get_i64`.
- **Never commit baked terrain.** `.gitignore` covers
  `terrain/*/materials/` and `terrain/*/.bakekey`.
- **The overzoom layer is the one synthetic contribution** to an otherwise 100%
  real LROC surface. Keep `density` low (0.25) — at the default 0.9 the
  synthetic pocking buries the real relief, and these scenes exist to be read
  for slope.
