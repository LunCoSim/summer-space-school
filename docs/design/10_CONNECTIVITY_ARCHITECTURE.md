# Connectivity — a composed, extensible subsystem over generic geometry

**Prepared:** 2026-07-11 · Supersedes the "core visibility substrate" framing of `07`
(see the banner there). Verified against the `usd` branch (existing query providers).

## 0. The principle

**LOS and "sun visibility" are not core concepts.** The core is a **geometry engine** that
answers generic world-state questions; **connectivity, access, and exposure are *composed*
from those answers as authored subsystems** — constraint sets + a swappable channel model —
and users extend them **without touching the core.** This is how SPICE / STK / GMAT /
Basilisk / ns-3 all structure it (§1).

## 1. How other sims do it (the pattern we adopt)

| System | Core provides | "Connectivity/access" is | Extend by |
|---|---|---|---|
| **SPICE** (JPL) | positions, ray–surface intercept (ellipsoid **+ DSK topography**), occultation (`gfoclt`), illumination (`ilumin`) | *composed by the user* — no link primitive | your own code over geometry |
| **STK** | positions, terrain (DTED), geometry | **"Access" = a set of constraints** (range, elevation, LOS+terrain, FOV, lighting, margin), AND-ed | add/configure **constraints** (plugins/scripts) |
| **GMAT** | geometry engine | `ContactLocator`/`EclipseLocator` **events** configured over geometry | configure locators; script |
| **Basilisk / 42** | position/message bus | an **access module** computes visibility | **add a module** |
| **ns-3 / RF** | node positions | a **swappable propagation/channel model** | swap/author the model |

**Common shape:** *core = geometry; access = constraints + channel model attached to objects;
extend by adding constraints/models/modules — never by editing the engine.*

## 2. What the core already exposes (generic, domain-free — verified)

Query providers, reachable from rhai/API/MCP via `query(name, params)`; none names a domain:
- **`Raycast`** `{origin,dir,max}` → `{hit,entity,distance,point,normal}` (`sensing.rs`) —
  world-space ray vs colliders.
- **`GroundHeight`** `{x,z}` → `{hit,height,normal}` — height by casting down.
- **Oracle terrain height/normal** (`terrain-surface/query.rs`) — samples the `DemHeightField`
  **ground-truth** oracle (`HeightSource::height_at/normal_at`), collider-independent,
  headless-safe.
- **Body positions** (ephemeris `global_position(id)`), **local up** (gravity),
  **analytic ellipsoid occultation** (`segment_hits_sphere`).

These are the geometry engine. Range, azimuth, elevation, incidence angle all derive from
positions + up in one line. **That is enough to compose any connectivity/exposure logic.**

### The one generic gap
`Raycast` hits *colliders*, which don't exist beyond resident terrain tiles or on the headless
server. So add **one generic query — `TerrainRaycast`** (`{origin,dir,max}` → hit) that
**marches the height oracle** (the same sampling the oracle height query already does).
Framed as generic geometry (reusable by AI, sensors, spawn, camera), **not** a comms/LOS
feature. This is the *only* core addition, and it stays domain-free.

> The *render* sun-shadow march (`horizon.rs` / WESL) stays where it is — a **rendering**
> optimization for pixels. Don't promote it to a sim "visibility substrate." The sim composes
> exposure from `TerrainRaycast` + occultation, at query cadence, in the subsystem.

## 3. Connectivity as a composed subsystem (the STK-Access model, authored)

A comms link between two antennas is **true iff all its constraints pass**. Each constraint is
a small function over generic geometry; the set is **open and user-extensible**.

```rhai
// space-school-twin/scripts/comms.rhai — the whole connectivity model lives here, over generic queries.
// A constraint: (a_pos, b_pos, cfg) -> bool. Ship a standard set; users add their own.
fn c_range(a, b, cfg)     { range(a, b) <= cfg.max_range }
fn c_elevation(a, b, cfg) { elevation(a, b) >= cfg.min_elev }          // uses gravity-up
fn c_body(a, b, cfg)      { !occulted_by_body(a, b) }                  // analytic sphere
fn c_terrain(a, b, cfg)   { let h = query("TerrainRaycast", #{origin:a, dir:dir(a,b), max:range(a,b)});
                            h.hit == false }                            // the rille wall
fn c_margin(a, b, cfg)    { friis_margin(range(a,b), cfg) > 0.0 }      // or defer to CommsLink.mo

fn link_up(a, b, cfg) {
    for c in cfg.constraints { if !this[c](a, b, cfg) { return false; } }
    true
}
```

- **Standard constraints ship** (range, elevation, body-occultation, terrain, margin); a
  scenario/user **adds a constraint by writing a rhai fn and naming it in `cfg.constraints`**
  — Fresnel-zone clearance, rain fade, a directional antenna-gain pattern, a keep-out cone,
  a duty-cycle window. **No core change.**
- **The verdict is the existing hook** `comms.link.connected` (`register_hook` overrides it
  live — the shipped `comms_demo.rhai` already does this for a "solar storm"). So the
  extensibility mechanism already exists.
- **Routing/relay** (multi-hop to Earth) is policy too — a small reachability pass in rhai
  over the per-pair verdicts. (Keep the current Rust BFS as a convenience if perf needs it,
  but it is policy by nature.)

## 4. The channel model is a swappable Modelica subsystem

The *dynamics* of a live link — Friis budget → data-rate → buffer, or a fancier fade model —
live in a **swappable `.mo`** (`CommsLink.mo`), wired as a `def Scope` subsystem. Free-space,
two-ray, or a user's custom model: swap the file, no core change (the ns-3 pattern). The rhai
constraints gate *availability*; the `.mo` computes *quality/throughput*.

## 5. Sun exposure, solar, thermal — same recipe

Not a special path. A solar/thermal subsystem composes exposure from the same generic queries:
`exposure = TerrainRaycast(pos → sun_dir).clear && !occulted_by_body(pos, sun)`; then
`SolarArray.mo` / `RoverThermal.mo` consume it. Cool-in-shadow **emerges** from exposure→0.
The core learns nothing about "sun exposure."

## 5b. Satellites (LEO / lunar orbit) — the same composition, no core change

A satellite is **just another positioned endpoint.** The constraint fns take `(a_pos, b_pos, cfg)`
and don't care whether an endpoint is a ground station, a rover, or an orbiting relay. Position
already comes from `kepler.rs::position_bevy_m` (`celestial.rs` projects `lunco:orbit:*` prims),
and the dominant orbital constraint — limb/horizon occultation — is the closed-form
`segment_hits_sphere` we already have. `TerrainRaycast` is **not** used for space links (terrain
only gates a *surface* endpoint's local horizon), so **orbital/relay connectivity works before
the core `TerrainRaycast` even lands** (`11`, Phase 0).

The only per-link difference is the authored **constraint SET** (the STK model):

| Link | `cfg.constraints` |
|---|---|
| surface ↔ surface | range, **terrain**, (elevation) |
| surface ↔ orbit | range, elevation, **body-occultation** |
| orbit ↔ orbit / ↔ Earth | range, **body-occultation** (occulting body = param) |

Occulting body is a param (Moon for lunar-orbit links, Earth for Earth-LEO-to-farside); relay
routing (rover→sat→Earth) is the same multi-hop reachability pass; orbital-specific constraints
(keep-out cone, field-of-regard, eclipse, pass window) are added as rhai fns. **Invariant:** keep
constraint fns endpoint-type-agnostic, apply `c_terrain` only to surface endpoints, resolve
positions generically (anchor **or** orbit **or** transform) — then LEO/lunar relays drop in as
*scenes*, not code.

## 6. Why this is better

- **No domain concept in core.** The engine has geometry queries; "comms", "access",
  "exposure", "link" are authored. Matches doc 38 and the "less Rust, more dynamic registries"
  directive.
- **Users improve it without a rebuild.** A new constraint = a rhai fn; a new channel = a
  `.mo`; new params = USD. The hard geometry (raycast, oracle, ephemeris) is reused, never
  re-touched.
- **It's how the field works.** Constraint-based access (STK), modular access (Basilisk),
  swappable channel (ns-3), geometry-only kernel (SPICE) — this is the consensus architecture.
- **Fidelity is a ladder of authored constraints/models**, not core versions: start with
  range+elevation+terrain+body; add Fresnel/rain/pattern/light-time as constraints when wanted.

## 7. What to build (revises `09` items A3–A4)

- **Core (generic, minimal):** one `TerrainRaycast` query provider marching the height oracle
  (reuses the oracle sampler; headless; collider-independent). Optionally expose
  `occulted_by_body` and `elevation`/`range` as query helpers if not already trivial from
  positions. **Nothing named comms/LOS/visibility.**
- **Authoring (the actual connectivity):** `comms.rhai` — the constraint set + verdict over
  the generic queries (ship standard constraints; document how to add one); a `Comms`
  `def Scope` referencing `CommsLink.mo`; per-antenna params in USD (`max_range`, `min_elev`,
  `constraints`).
- **Keep, don't extend:** the existing `comms.rs`/`lunco:comms:*` works for the workshop as a
  fast built-in, but the *proper, extensible* path is the authored subsystem above. New work
  adds no domain tag and no core LOS.

## 8. Summary

Make the core a **geometry engine** (it nearly is — add one generic `TerrainRaycast`). Model
**connectivity as an authored subsystem**: a **set of constraints** over generic geometry,
composed in the `comms.link.connected` rhai hook, with a **swappable Modelica channel model**.
Sun/solar/thermal exposure compose the same way. Users extend by adding a constraint (rhai) or
swapping a channel (`.mo`) — never by touching the core. This is the STK/SPICE/Basilisk/ns-3
consensus, and it fits LunCoSim's "generic mechanism in Rust, domains authored" rule exactly.
