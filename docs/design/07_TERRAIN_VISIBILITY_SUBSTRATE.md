# Generalizing `sun_visibility` → a terrain line-of-sight / exposure substrate

**Prepared:** 2026-07-11 · **Companions:** `06_CORE_FEATURES.md` (core feature #1/#2) ·
`04_IMPLEMENTATION_PLAN.md` · design docs `36-comms-connectivity-and-sky.md` (§2 component
model, §3 `Occlusion::Terrain`). Verified against the `usd` branch.

> ⚠️ **Superseded on the core-substrate point by `10_CONNECTIVITY_ARCHITECTURE.md`.**
> This doc proposed lifting the march into a core "visibility/geometry capability." The
> refined position: the **render** sun-shadow march stays a rendering optimization (pixels);
> the **simulation** does *not* get a core "LOS/visibility/sun_visibility" concept. Instead the
> core exposes **one generic query — `TerrainRaycast`** (march the height oracle), joining the
> existing generic `Raycast`/`GroundHeight`/oracle-height queries; **connectivity and exposure
> are authored subsystems** that compose those queries (constraints + a swappable channel
> `.mo`), extensible without core changes. Read `10` for the current model. The kernel-dedup
> and fidelity/analytical material below (§3/§3b) remains valid — it's the math the generic
> `TerrainRaycast` and the render march share.

## 0. Goal

Turn the sun-specific terrain ray-march into a **general "is direction *d* visible from point
*p* over the terrain" primitive**, and expose it as a **domain-free geometry capability**
(rhai host fns + the existing hook/port/cosim glue). Then **connectivity, solar, and thermal
are authored as subsystems** (USD sub-prim + Modelica + rhai) that *call* that geometry — the
core never gains a `comms`/`solar`/`vis` concept or tag. Assemble a vehicle by referencing
subsystem prims; their behaviour follows from placement — no per-vehicle Rust, no builtin
domain vocabulary. This is doc 36 §2 / doc 38 taken to its conclusion, with the missing
*geometry* piece filled in as the one reusable core capability.

The workshop's radio-shadow is the first consumer; solar-power and thermal are the next two,
and they fall out of the same primitive.

---

## 1. Current state (verified)

`sun_visibility` is a **48-step terrain-local ray-march** returning visibility 0..1
(`HeightField::sun_visibility`, `environment/src/horizon.rs:131`):

```rust
pub fn sun_visibility(&self, local_xz: Vec2, sun_local: Vec3, tan_sun_r: f32) -> Option<f32>
// steps outward along (sun_local.x, sun_local.z); ray height h0 + slope·t vs terrain h;
// occ = (h0 + slope·t − h)/(t·tan_sun_r)  → penumbra; smoothstep; h0 = terrain + 0.35 (eye)
```

It has **three copies that must stay in lockstep**, and one pure cousin:
- **render CPU** `HeightField::sun_visibility` (soft penumbra via `tan_sun_r`).
- **GPU** `assets/shaders/horizon_march.wesl::sun_visibility` (identical algorithm — a
  parity comment says "keep the two in sync").
- **pure** `ao_map` (`terrain-core/src/derive.rs`) — the *same inner march* (step outward,
  track max terrain elevation angle) but multi-direction, over the pure `HeightSource`.

Two frames/representations:
- **`HeightField`** (environment) — mesh/grid-baked, render-side, `Arc<Vec<f32>>`, terrain-local
  XZ bounds `min`/`size`. Carries the march today.
- **`HeightSource`** (`terrain-core/src/source.rs:22`, `height_at(x,z)->f64`) — pure,
  `Send+Sync`, **wasm/headless-safe**. Retained on the terrain entity as
  `DemHeightField(Arc<SurfaceOracle>)` + `GlobalTransform` (`stream_viz.rs`); `query.rs:61`
  already queries it headless. **This is the source the substrate must use** — comms and the
  server run headless, where the render `HeightField` may be absent.

**Hardcoded sun-isms to remove:** the direction is a "sun"; `tan_sun_r` is the sun's angular
radius; `h0 += 0.35` is a fixed eye height; `max_t` is the whole field.

---

## 2. Design principle

**One pure kernel, three mirrors.** Lift the march into a **pure, generic function over
`HeightSource` in `terrain-core`** — the lowest, wasm-safe crate. `ao_map`,
`HeightField::sun_visibility`, and (by parity) the WESL shader all become *callers/mirrors* of
it. Consumers (comms, thermal, solar, rhai) read it through the **port substrate**, never by
duplicating geometry. This is the house rule: **Rust = one reusable geometry substrate; USD =
which components exist; Modelica/rhai = dynamics/policy.**

---

## 3. The generalized primitive (`terrain-core`)

Two levels — a shared kernel and thin wrappers:

```rust
// ── shared kernel: how high does terrain rise along one azimuth? ──
/// Max terrain ELEVATION-ANGLE sine seen along direction `dir_xz` (unit, XZ) from
/// (x,z) at observer height `h0`, out to `max_dist`. 0 ⇒ nothing rises above the
/// observer. Pure; this is exactly ao_map's inner loop and sun_visibility's march.
pub fn horizon_rise<S: HeightSource>(
    src: &S, x: f64, z: f64, h0: f64, dir_xz: DVec2, max_dist: f64, steps: usize,
) -> f64;

// ── soft/penumbra visibility toward a 3D direction (the sun_visibility generalization) ──
/// Fraction 0..1 of a disc of angular radius `atan(tan_ang_r)` around `to_dir`
/// that clears the terrain horizon. `tan_ang_r → 0` ⇒ hard binary (LOS).
/// `eye_m` = observer height above local terrain. `None` outside the source region.
pub fn directional_visibility<S: HeightSource>(
    src: &S, region: &Square, x: f64, z: f64, eye_m: f64,
    to_dir: DVec3, tan_ang_r: f64, max_dist: f64,
) -> Option<f64>;

// ── hard LOS toward a FAR target (parallel-ray: Earth, Sun, distant sat) ──
/// True if `to_dir` clears the terrain horizon from (x,z)+eye. Compares to_dir's
/// elevation sine to `horizon_rise`. Exact when the target is effectively at
/// infinity (see §3b), which covers Earth/Sun/high orbiters.
pub fn los_clear_dir<S: HeightSource>(
    src: &S, x: f64, z: f64, eye_m: f64, to_dir: DVec3, max_dist: f64,
) -> bool;

// ── hard LOS toward a NEAR target (segment: relay in low orbit, beacon, peer rover) ──
/// True if the 3D segment (x,z,eye)→`target_local` stays above terrain the whole
/// way. This is the general form; `los_clear_dir` is its far-field limit. Optional
/// `curvature_r` subtracts the planetary-curvature drop d²/2R for multi-km spans.
pub fn los_clear_seg<S: HeightSource>(
    src: &S, origin_local: DVec3, target_local: DVec3, curvature_r: Option<f64>,
) -> bool;
```

- **Semantics preserved for the sun:** `sun_visibility(xz, sun_local, tan_sun_r)` ≡
  `directional_visibility(src, region, xz, 0.35, sun_local, tan_sun_r, region.size.len()*1.42)`
  → the render `HeightField` keeps its method as a one-line delegate (or samples the cache,
  §7); the WESL shader stays a mirror of the *same* constants (48 steps, 1.18 growth,
  texel·0.5) — factor those into shared `const`s referenced by a codegen/comment contract.
- **`ao_map` refactor:** its per-dir inner loop becomes `horizon_rise`; `ao_map = 1 −
  mean_dirs(horizon_rise)` — removes the duplicate march.
- **Hard vs soft:** hard LOS (comms/sensors) uses `tan_ang_r≈0`; sun/soft shadows use the
  penumbra form; thermal/solar use the 0..1 fraction.
- **Far vs near target:** far targets (Earth, Sun, high orbiters) → `los_clear_dir` (fixed
  direction, parallel rays); near targets (low relay, beacon, peer rover) → `los_clear_seg`
  (actual 3D segment). See §3b for why.
- **`eye_m` parameterized:** sun keeps 0.35; an antenna/panel passes its mount height above
  ground (matters for grazing links).
- **`max_dist` parameterized:** whole-field for a 1 km DEM; capped at the oracle horizon for
  large streamed terrains.

Frame contract: everything is in the **`HeightSource`'s local metric XZ** (metres from the
site origin). World↔local mapping is the wrapper's job (§4), never the kernel's.

---

## 3b. Fidelity — does the ground-station position matter? (yes; and the precise part is free)

Split "precise" into **what direction to march** vs **how to march**:

- **Direction — matters, already exact.** A specific DSN dish sits on Earth's disc, which
  subtends `atan(R⊕/384,400 km) ≈ 0.95°` from the Moon; Earth's spin swings stations across
  it. So rover→station az/el differs from rover→Earth-centre by **up to ~1°**, and near a
  terrain horizon ~1° flips occluded↔clear — it matters. **The comms substrate already
  computes the exact rover→station vector** (`solar_position_of_geodetic`: geodetic lat/lon →
  body-fixed → rotated by Earth spin at epoch → ephemeris), per station. So "account for the
  station position" = feed *that* per-peer direction into the march. No ray-bending, no extra
  work — the precision lives in the direction.
- **March — target is at infinity, so a straight parallel-ray march is exact.** Parallax to a
  384,400 km target over a ~1 km march is `~3 µrad (0.0002°)`. So `los_clear_dir` (fixed
  elevation) is exact for Earth/Sun/high orbiters. **Do not curve the ray**; and there is **no
  refraction** — the Moon is airless (Earth's atmosphere only bends the ray at the far/Earth
  end, irrelevant to the Moon-terrain occluder).
- **Only near targets need the segment form.** A low lunar relay (~100 km slant) with the
  occluder at ~500 m gives parallax `~0.3°` — non-negligible near grazing. Use `los_clear_seg`
  (march the real 3D segment) for relays/beacons/peer rovers; it degrades to `los_clear_dir`
  as range→∞.
- **Planetary curvature:** the surface drops `≈ d²/2R` below the tangent (≈0.3 m over 1 km on
  the Moon — negligible for a rille, include for multi-km sites via `curvature_r`). No
  atmospheric-refraction `k` term (airless).
- **Ignore** one-way light-time (~1.28 s Earth–Moon) and aberration (~20″) at this fidelity.

### Analytical vs numerical
- **Body occlusion → analytic.** Ray/segment-vs-sphere is closed-form (`segment_hits_sphere`,
  already used). Always prefer it for smooth bodies (the Moon limb, Earth behind the Moon).
- **Terrain LOS → no closed form** over a discrete DEM; you march (the GIS "viewshed"). The
  right acceleration is a **horizon-angle map** (Dozier–Frew 1990 / GRASS `r.horizon`): per
  cell, precompute the max terrain elevation angle in each **azimuth bin**. Then any LOS query
  = compare the target's elevation to the stored horizon at that cell+azimuth → **O(1)**, no
  per-query march. One structure unifies four products: runtime LOS (O(1) per peer), the remote-sensing
  **radio-shadow raster** (threshold vs Earth elevation), **sun-shadow** (threshold vs Sun
  elevation), and **AO** (already this shape). `bake_visibility_cache` is the single-direction
  special case; the azimuth-binned horizon map is the general one — build it once many
  antennas / moving bodies query repeatedly.
- **Validation:** body geometry vs SPICE (`gfoclt`, `subpnt`); terrain LOS vs a GIS viewshed
  (GRASS `r.viewshed` / QGIS) — which *is* the remote-sensing exercise, so validation is free.

---

## 4. The world/ECS wrapper (headless-safe)

A thin layer maps world space → the terrain's local frame and calls the kernel, so every
consumer shares one mapping:

```rust
/// Resolve the active terrain's height source + frame once (there is one site DEM in the
/// sandbox; multi-terrain picks by containing region).
struct TerrainVis<'a> { src: &'a dyn HeightSource, region: Square, to_local: Affine3 }
impl TerrainVis<'_> {
    fn sun_visibility_world(&self, world_p: DVec3, sun_world: DVec3) -> f64;   // maps + kernel
    fn los_clear_world(&self, world_p: DVec3, to_world_dir: DVec3) -> bool;
}
```

- Built from `(&DemHeightField, &GlobalTransform)` (the pattern already in `query.rs:61`) —
  **works on the headless server**, where comms lives.
- Directions from the ephemeris (Earth 399, Sun 10) are already available to comms in the
  solar frame; the wrapper rotates them into terrain-local via the site tangent frame
  (`LocalTangentFrame`, which comms already computes).

---

## 5. The core stays domain-free — geometry as a capability, domains as subsystems

> **Correction to an earlier cut, per house rule (doc 38 "domains as packages").** Do **not**
> add builtin domain tags — no `lunco:vis:sun`, no `lunco:vis:target`, and don't grow the
> `lunco:comms:*` vocabulary. The core must not know "comms" / "solar" / "thermal." It exposes
> **generic geometry**; the domains are **subsystems authored in USD + rhai + Modelica**.

The split:

- **Core (Rust) — generic geometry only, no domain concept.** It answers questions about
  *points, directions, terrain, and bodies* — never about antennas or panels:
  - the §3 kernel (`horizon_rise` / `directional_visibility` / `los_clear_*`),
  - the §4 world wrapper,
  - body positions/directions (already generic: `global_position(id)`),
  - analytic body-sphere occlusion (generic).
  Exposed through the mechanisms the engine **already** has for anything generic: **rhai host
  fns** and the **hook/port/cosim glue** — not a new tagged backend.

- **Domains (comms/solar/thermal/sensor) — authored subsystems, zero new Rust.** A
  causal subsystem is a `LunCoProgramAPI` prim whose standard `info:sourceAsset` names its
  Modelica model and whose standard USD `inputs:` connections supply geometry results.
  A multi-part acausal domain instead uses `CollectionAPI:components`; runtime projection
  generates one Modelica wrapper for the connected working set. Policy is a separate
  `LunCoPolicy`/rhai asset. The core never learns the word "antenna."

```usda
# A causal comms model. Geometry publishes the values; Modelica owns the dynamics.
def Scope "Comms" (
    prepend apiSchemas = ["LunCoProgramAPI"]
) {
    uniform token info:implementationSource = "sourceAsset"
    uniform asset info:sourceAsset = @lunco://models/LunCo/Comms/CommsLink.mo@
    double inputs:link_connected.connect = </Traverse/LinkGeometry.outputs:up>
    double inputs:link_range_m.connect = </Traverse/LinkGeometry.outputs:range>
}

# Electrical example: Battery/SolarArray/loads are reusable program facets included
# in one CollectionAPI:components scope, so one generated DAE enforces Kirchhoff.
```

```rhai
// space-school-twin/scripts/comms.rhai — the domain lives HERE, over generic geometry host fns (§5b).
fn on_tick(this) {
    let me = world_pos(parent(this));
    for p in peers(this) {                                   // authored rel, generic reader
        let clear = los_clear(me, world_pos(p)) && !body_occludes(me, world_pos(p));
        let up = clear && range(me, world_pos(p)) < max_range(this);
        set_port(this, "u_up", if up {1.0} else {0.0});      // → CommsLink.mo input
    }
}
```

So a vehicle is assembled by **referencing subsystem prims** (a `Comms.usda`, a `Solar.usda`,
a `Thermal.usda`), each a self-contained USD+rhai+Modelica unit that reads the generic
geometry capability. Dropping one onto any vehicle "just works" — and the core carries **no
domain vocabulary**. This is doc 36 §2's component model taken to its conclusion: the geometry
substrate is generic; connectivity, power, and thermal are *authored*, not built in.

## 5b. The generic geometry host fns (what subsystems call)

Registered next to `world_pos`/`world_forward` in `lunco-scripting` — all **domain-free**:
```rhai
sun_visibility(pos)          // 0..1 terrain sun-exposure at a world point
terrain_visibility(from,dir) // 0..1 toward a world direction (soft)
los_clear(from, to)          // bool: clear line over terrain between two world points
body_occludes(from, to)      // bool: a celestial body sphere blocks the segment
sun_direction()              // Vec3 world (env/ephemeris)
body_direction(id)           // Vec3 world toward body `id` (399=Earth) — composes with LOS
range(a, b)                  // metres between two world points/entities
elevation(from, dir)         // deg above local horizon
```
These are the *only* additions to the scripting surface, and none names a domain. Modelica
models receive the same values via `simWires` from a subsystem's rhai (or via a generic
geometry query the cosim resolves) — never a `vis:*` domain port.

> **Existing `lunco:comms:*` (comms.rs).** It predates this rule and can keep working for the
> workshop, but it is the pattern to *stop growing*: over time, re-express comms as the
> authored `Comms` subsystem above, and keep the reusable geometry (LOS, occlusion, ephemeris)
> as the generic core it calls. Crucially, the **new** visibility work adds **no** domain tag.

---

## 6. The workshop driver — terrain LOS for the comms subsystem

Radio-shadow needs terrain to occlude the Earth link. Two equivalent ways, both **without a
domain tag**:

- **Subsystem-authored (preferred, domain-free):** the `Comms` subsystem's rhai calls
  `los_clear(rover, station) && !body_occludes(rover, station)` (§5b) each throttled tick and
  gates its own `u_up`/verdict. The core only ran generic geometry.
- **Or, if keeping the current `comms.rs` for now:** add the terrain check inside
  `update_comms_links` and expose `terrain_occluded`/`horizon_elev` in the existing
  `comms.link.connected` hook `ctx` so `comms_link.rhai` decides. This finishes doc 36 §3's
  `Occlusion::Terrain` but stays on the older tagged path — fine as an interim, not the model
  to extend.

Either way the result is the same: the rille wall cuts the live Earth link, dynamic with Earth
libration, relay motion, and rover position.

---

## 7. Caching, throttling, determinism

- **Sun exposure reuses the existing bake.** The render path already bakes an `R8Unorm`
  visibility texture (`HeightField::bake_visibility_cache`, refreshed on sun move). The
  `sun_visibility` host fn **samples that cache** (O(1)) when present; marches on demand
  otherwise (wasm/flat/headless).
- **Arbitrary directions (Earth, relay)** march on demand at the subsystem's throttled tick
  (comms already recomputes at 0.25 s / topology change). A horizon-angle map (§3b) collapses
  repeated queries to O(1) once several subsystems query each tick.
- **Determinism/parity:** the kernel is pure and `f64` on the source; the render mirror and
  the WESL shader share the step constants. A golden test pins CPU-kernel == WESL for a fixed
  heightfield+direction (extend the existing "keep in sync" contract into an actual test).
- **Headless:** everything above `HeightField` uses `HeightSource`, so the server computes
  comms/solar/thermal visibility with no render assets.

---

## 8. Migration (each step shippable, low blast-radius)

1. **Extract the kernel** into `terrain-core`: `horizon_rise` + `directional_visibility` +
   `los_clear_dir`/`los_clear_seg` over `HeightSource`; port the exact `sun_visibility`
   constants. Unit tests vs the current outputs.
2. **Delegate the render path**: `HeightField::sun_visibility` calls the kernel (or keep its
   fast copy but add a parity test kernel≈HeightField≈WESL). Refactor `ao_map` onto
   `horizon_rise`. *No behavior change; removes duplication.*
3. **World wrapper** (`TerrainVis`) over `DemHeightField`+`GlobalTransform` (reuse `query.rs`
   pattern). Headless test.
4. **Generic geometry host fns** (§5b) — `sun_visibility`/`los_clear`/`body_occludes`/
   `body_direction`/`range`/`elevation`, all domain-free, next to `world_pos`. → scripts &
   subsystems can query space-school-twin/terrain/body LOS.
5. **Radio-shadow via the comms subsystem** (§6) — the `Comms` subsystem's rhai gates its link
   on `los_clear`/`body_occludes` (or, interim, wire `Occlusion::Terrain` into the existing
   `comms.rs` + `comms_link.rhai` ctx). → radio-shadow lands, **no domain tag added**.
6. *(Optional)* **Horizon-angle map** (§3b) for O(1) repeated queries + the remote-sensing radio-shadow /
   sun-shadow rasters from the same structure.
7. **Solar/thermal subsystems** — author `SolarArray.mo` / `RoverThermal.mo` as `def Scope`
   subsystems whose rhai feeds `sun_visibility(...)` into the model. No `vis:*` ports.

Steps 1–5 are the workshop-critical path; 6–7 generalize it into the assembly substrate.

---

## 9. Non-goals / risks

- **LOD / streaming edges.** The march is only as good as the retained `DemHeightField`
  resolution; cap `max_dist` at the oracle horizon and document that far-field occlusion
  beyond the retained tiles falls back to the analytic body-sphere test (comms already has it).
- **Multi-terrain / big_space.** The wrapper assumes one active site DEM (true for the
  sandbox). Under a moving floating origin, map through the terrain's grid frame, not raw
  world — reuse `world_position_seeded` like comms does. Multi-site selection = pick the
  source whose `region` contains the point.
- **Not a full RF/optics model.** This is *geometric* visibility (terrain + body sphere).
  Atmosphere, diffraction, multipath, antenna gain patterns stay in the Modelica link layer
  (`CommsLink.mo`) and are out of scope — the substrate only answers "is the line clear."
- **Parity drift** between CPU kernel and WESL is the main maintenance hazard → the golden
  test in step 2 is mandatory, not optional.

---

## 10. Summary

Lift `sun_visibility` into **one pure `HeightSource` kernel** (`horizon_rise` +
`directional_visibility` + `los_clear_dir`/`los_clear_seg`), delegate the render CPU/GPU
copies to it, wrap it in a headless world-frame helper, and expose it as a **domain-free
geometry capability** — rhai host fns (`sun_visibility`, `los_clear`, `body_occludes`,
`body_direction`, `range`, …) plus the geometry the ephemeris/occlusion already provide. The
core gains **no** `comms`/`solar`/`vis` concept or tag. Connectivity, solar, and thermal are
**authored subsystems** (USD `def Scope` + Modelica + rhai) that *call* that geometry: comms
gates its link on `los_clear`/`body_occludes` (radio-shadow); solar/thermal read
`sun_visibility` (power, cool-in-shadow). Fidelity (§3b): the exact ground-station direction
already comes from the ephemeris and is fed to a parallel-ray march (exact for far targets);
near targets use the segment form; body occlusion stays analytic; a horizon-angle map gives
O(1) queries and the remote-sensing rasters. The result is **one reusable geometry substrate + authored
subsystems** — vehicles assembled by referencing antenna/panel/radiator/sensor subsystem prims
get correct, terrain-aware behaviour for free, on native and headless alike, with no builtin
domain vocabulary.
