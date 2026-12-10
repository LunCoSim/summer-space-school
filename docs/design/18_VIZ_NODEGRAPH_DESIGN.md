# Visualization as a UsdShade network — design

Goal: every visualization texture on a terrain (color, normals, slope
classification, hillshade, analysis products) is authored, wired and re-wired
through **stock UsdShade** — `Material` / `Shader` prims, typed `inputs:*`,
`.connect` arcs — controllable at runtime, with shader outputs usable as other
shaders' inputs, and with overlays composited **unlit** (no shadow).

Everything in §1 is verified against `luncosim-workspace/usd` (2026-07-20),
with file references. §§2–4 are the design. §5 is the migration order.

---

## 1. What already exists (do not rebuild)

| Piece | Where | State |
|---|---|---|
| UsdShade binding | `lunco-usd-sim/src/shader.rs` `bound_shader_prim` | **Works.** `rel material:binding` → Material → `outputs:surface.connect` → Shader → `info:wesl:sourceAsset`. Composed reads, reference-safe. |
| Typed shader params | same, `read_shader_inputs` | **Works** for scalars/colors: every `inputs:foo` lands by snake-case name in the reflected WESL `Material` struct (`lunco-render-bevy/src/shader_material.rs` — 256-byte dynamic block, schema reflected from shader source, `//!@ui` annotations drive inspector widgets). **Connected inputs are deliberately skipped** — "this pipeline binds a single shader, not a graph". That skip is the seam this design fills. |
| Connection authoring, live | `lunco-usd/src/document.rs` `UsdOp::SetConnection` (~352); `lunco-usd/src/live_consume.rs` (~106); `rewire_usd_connections` in `lunco-usd-sim/cosim` | **Works.** Connections are journaled ops — distributed, undoable, editable on a not-yet-materialised port. Live rewiring infrastructure exists today. |
| Texture slots | `ShaderMaterial`: `albedo_map`(2/3) `mineral_map`(4/5) `surface_map`(6/7) `normal_map`(8/9) `shadow_cache`(10/11), `height_map`(1) | **Exists**, but filled only by engine systems (derived bakes, `bind_terrain_layers`, horizon cache) — **never from USD**. |
| Flat layer attrs | ~~`lunco-sandbox` `read_authored_layer_maps`~~ | **Deleted 2026-07-20.** Was the ad-hoc `lunco:terrain:layer:<role>:map` namespace, static-mesh path only. Fully replaced by the UsdShade network (`read_material_network_layer_maps`); no adapter, no fallback. |
| Analysis overlay | `lunco-terrain-surface/src/overlay.rs`; `terrain_geomorph.wesl` ~452 | **Already unlit-correct**: uniform-driven (`overlay_mode/opacity/safe_rad/cliff_rad`), composited **after** PBR + shadow, live-synced onto resident tiles (`sync_terrain_overlay`). The model to generalize. |
| Live WESL reload | `lunco-scene-commands/src/commands.rs` ~2315/2432 | Shader source hot-swap into `Assets<Shader>` works. |
| Content-addressed bakes | `lunco-terrain-core/src/derive.rs`, `lunco-terrain-surface/src/derived_layers.rs` | CPU-derived normal/surface maps are pure functions of the height source — `hash(source, region, res)` keyed, re-derivable on any peer. The caching model GPU bakes must copy. |
| Render-to-texture | — | **Absent.** Nothing in the tree renders a material to an `Image`. This is the one new engine primitive. |
| Node-graph UI substrate | `lunco-canvas` | Exists precisely for "future node-graph editors" (its own words). The editor lands there, not in this design. |

---

## 2. The target authoring model

One `Material` per terrain look, a node graph under it, everything stock
UsdShade. Example of where `traverse.usda` is headed:

```usda
def Xform "Terrain" ( prepend apiSchemas = ["LunCoTerrainAPI"] ) {
    rel material:binding = </Traverse/Looks/TraverseLook>
}

def Scope "Looks" {
    def Material "TraverseLook" {
        token outputs:surface.connect  = </Traverse/Looks/TraverseLook/Surface.outputs:surface>
        # A SECOND, parallel terminal — the unlit plane (see §4):
        token outputs:lunco:overlay.connect = </Traverse/Looks/TraverseLook/SlopeDrape.outputs:rgba>

        def Shader "Surface" {
            uniform asset info:wesl:sourceAsset = @lunco://shaders/terrain_layered.wesl@
            # File-fed texture input (Tier A):
            asset  inputs:albedo_map  = @space-school-twin/terrain/apollo15/materials/textures/ortho.png@
            float  inputs:weight_albedo = 1.0
            # Node-fed texture input (Tier B) — a baked producer's output:
            asset  inputs:normal_map.connect = </Traverse/Looks/TraverseLook/DemNormals.outputs:rgba>
            float  inputs:weight_normal = 0.5
        }

        # Built-in DATA node: CPU derive from the site's height oracle
        # (exposes derive.rs products as graph nodes).
        def Shader "DemNormals" {
            uniform token info:lunco:id = "lunco:normal_map"
            int    inputs:resolution = 512
            asset  outputs:rgba
        }

        # GPU bake node: any WESL with @fragment, rendered offscreen over
        # the site's planar UV, output consumable by other nodes.
        def Shader "SlopeDrape" {
            uniform asset info:wesl:sourceAsset = @twin://SummerSpaceSchool/shaders/slope_classes.wesl@
            asset  inputs:src.connect = </Traverse/Looks/TraverseLook/DemNormals.outputs:rgba>
            float  inputs:safe_deg  = 15.0
            float  inputs:limit_deg = 21.8      # rover-tier limit, live-tunable
            int    inputs:resolution = 512
            asset  outputs:rgba
        }
    }
}
```

Three input classes on any `Shader` node, uniform rules for all nodes:

1. **Value inputs** (`float`/`color`/`int`) → reflected uniform params.
   Already work; already live-editable; already get UI from `//!@ui`.
2. **File inputs** (`asset inputs:<name>` = `@path@`) → texture slots by
   reflected name. *New but small* (§3 step 2).
3. **Connected inputs** (`inputs:<name>.connect = </Node.outputs:rgba>`) →
   the producing node's baked `Image`. *The graph part* (§3 step 4–5).

---

## 3. Engine design

### 3.1 Tier A — USD-fed textures (retire the flat attrs)

Extend `read_shader_inputs`' pass over `inputs:*`:

- `asset`-typed input, **unconnected** → resolve the path the same way
  `demSource` resolves (scene-root/twin-relative), load through the existing
  `twin://`/`lunco://` sources, assign to the `ShaderMaterial` texture slot
  whose field name matches (`albedo_map`, `normal_map`, …). Unknown names:
  warn once, skip — same tolerance the param path has.
- The `lunco:terrain:layer:*` flat attrs were kept briefly as a deprecation
  adapter and **deleted 2026-07-20** once this twin migrated — there were no
  other users. `bind_terrain_layers` now reads the network and nothing else.

Live control for free: a texture input is a plain attr, so `SetAttribute`
ops journal it, the canonical stage changes, and the existing
`apply_usd_shader_materials` re-resolve (drop the `UsdShaderResolved` marker
on stage-edit notify, the same re-scan trigger the layer binder uses) swaps
the handle. No new sync machinery.

### 3.2 Tier B — bake nodes (shader output → shader input)

The one new primitive: **`BakeNode`** — an offscreen evaluation of a producer
into an `Image`.

- **What qualifies as a producer**: a `Shader` prim that (a) is the target of
  someone's `inputs:*.connect`, and (b) has either `info:wesl:sourceAsset`
  (GPU bake: fullscreen-triangle pass over the site's planar UV domain into a
  `RenderTarget::Image`) or `info:lunco:id` naming a built-in CPU derive
  (`lunco:normal_map`, `lunco:slope_map`, `lunco:ao_map` — direct exposure of
  `derive.rs`, which stays the headless/deterministic authority).
- **Scheduling**: bake **on change, never per frame**. Key =
  `hash(shader source hash | value inputs | upstream image versions | resolution | site id)`
  — the same content-addressable contract `derived_layers` already
  establishes, so results are re-derivable on any networked peer and never
  transferred.
- **Graph shape**: DAG, topologically ordered from the Material's terminals;
  a cycle or a missing producer logs one warning and binds the fallback image
  (the `has_*`-guard contract every slot already has — degrade, don't die).
- **Resolution**: per-node `inputs:resolution`, default the site's
  `targetRes`. Outputs are plain `Image`s, so a bake node's product is
  equally bindable to terrain slots, UI (briefing map in the driver UI), or
  export.
- **Perf boundary (non-goal)**: this is not a per-frame post-processing
  graph. Anything that must animate every frame stays a uniform in one
  shader; the graph re-bakes only when an input *changes* (slider drag =
  bake per drag tick at 512² — cheap).

### 3.3 Realtime ("wind everything live")

All three input classes are attrs/connections → every edit is a journaled
`UsdOp` (`SetAttribute` / `SetConnection`): networked, undoable, scriptable
from Rhai hooks, and drivable by the inspector. Cheap knobs (weights,
overlay angles) are already live uniforms (`sync_terrain_overlay` pattern);
expensive edits (file swap, rewire) invalidate the bake key and re-resolve.
The node-graph *editor* is a `lunco-canvas` projector (its declared purpose)
— out of scope here, but the data model it edits is exactly this network.

---

## 4. Overlays are UNLIT — a second material terminal

Principle: the network has **two planes** and every visualization product
must pick one:

- **Surface plane** (`outputs:surface`) — feeds PBR *before* lighting:
  albedo, normals, roughness. Real materials. Gets sun, CSM shadows, horizon
  shadow-cache. This is physical and should stay physical.
- **Overlay plane** (`outputs:lunco:overlay`) — data visualization composited
  **after** lighting and **after** `shadow_fill`, exactly where
  `terrain_geomorph.wesl` already composites the slope-hazard ramp (~line
  452). Never multiplied by sun visibility, cascade shadows, or the shadow
  cache. A slope-class drape must be readable inside the crater's shadow —
  that is its entire job (the remote-sensing lesson: *the map answers where the ground
  is dangerous, independent of the light*).

Concretely:

1. `terrain_layered.wesl`: **move the mineral/classification drape from the
   albedo tint (pre-lighting, currently shadowed — the bug) to a post-lit
   composite**, and give it the same `overlay_*` uniforms geomorph has. One
   shader edit + param parity; immediate fix for "overlays must not have
   shadow".
2. The Material's `outputs:lunco:overlay` terminal binds to the overlay
   texture slot (`mineral_map` slot can be reused; rename in the shader to
   `overlay_tex` when migrating) with `overlay_opacity` as its weight.
3. Overlay *geometry* (route ribbons, markers, decal quads) — not this
   material system, but same rule: author `primvars:doNotCastShadows = true`
   (already read by both shader paths) and the engine adds
   `NotShadowReceiver` for prims flagged `lunco:overlay = true`.
4. Analysis overlays that are *functions of terrain data* (slope hazard)
   stay uniform-driven in-shader (the existing `Data → Transfer → Blend`
   plane) — the network only supplies *texture* overlays (authored rasters,
   bake-node products). Both composite at the same post-lit point, so they
   stack correctly.

---

## 5. Migration (each step shippable, in order)

| # | Change | Where | Size |
|---|---|---|---|
| 1 | ✅ **SHIPPED 2026-07-20** — mineral drape moved to a post-lit composite in both `terrain_layered` variants (unlit; same composite point as geomorph's analysis overlay) | 1 shader + param defaults | S — ships the no-shadow-overlay guarantee |
| 2 | ✅ **SHIPPED 2026-07-20** — `asset inputs:*` → `ShaderLook.textures` by reflected name (`read_shader_texture_inputs`), root-relative paths resolved against the scene's source root (`scene_base_uri`); terrain prims excluded from the generic pass (their material is engine-authored — the layer binder consumes the network instead) | `lunco-usd-sim/shader.rs` | S/M |
| 3 | ✅ **SHIPPED 2026-07-20** — `bind_terrain_layers` reads the bound Material network (`read_material_network_layer_maps`) and nothing else — the flat-attr adapter is deleted; traverse.usda authors `/Traverse/Looks/TerrainLook` + `material:binding`, with the map inputs per terrain variant | sandbox + this twin | S |
| 4 | Streamed geomorph tiles honour the Material's albedo/overlay textures (slots already exist on `ShaderLook`; add `albedo_tex` binding to `terrain_geomorph.wesl`, weight-gated like the rest) | terrain-surface + 1 shader | M — closes the "streamed tiles ignore authored color" gap |
| 5 | `BakeNode`: RTT primitive + content-hash cache + DAG walk; built-in `info:lunco:id` nodes exposing `derive.rs` | new module in `lunco-render-bevy` / terrain-surface | L |
| 6 | Node-graph editor projector | `lunco-canvas` | L, independent |

Steps 1–3 need no new rendering machinery and deliver the user-visible
contract (USD-authored, live-tunable textures; unlit overlays). Steps 4–5
deliver composability (shader → shader). Nothing here invents a scheme
namespace: every arc is stock UsdShade, so usdview/Blender/Houdini can at
least *inspect* the network even where they can't run the WESL.

## Open questions

- **Terminal name**: `outputs:lunco:overlay` (namespaced custom terminal) vs
  a second Material under a purpose token — namespaced terminal preferred,
  it stays one Material per look.
- **Slot growth**: WebGPU binding limits are why `surface_map` packs four
  scalars; bake nodes that produce scalar fields should pack through the
  existing `ChannelMap` routing rather than each claiming a slot.
- **Moon-radius datum** (doc 13 §1 gap 7 / TERRAIN_REPORT §4) is orthogonal
  but resurfaces here: bake nodes that read `height_map` inherit whatever
  datum the DEM carries — reconcile before anyone bakes absolute-elevation
  color ramps.
