# IKI School Sim — Core (Rust) features to add

**Prepared:** 2026-07-11 · **Companions:** `04_IMPLEMENTATION_PLAN.md` (the how) ·
`01_FEASIBILITY_AND_ROADMAP.md`. Verified against the `usd` branch.

The distilled answer to *"what must go in the core (Rust) to make everything work."* The house
rule holds: **Rust = reusable substrate, never per-vehicle.** After verification, the workshop
needs **essentially one new core capability** (plus a couple of small correctness/polish items).
Most of what looked like Rust is already built or is authoring/rhai/modelica.

---

## The headline

**There is one real core feature: make *terrain* occlude a line-of-sight.** Today the engine
occludes LOS only against smooth celestial-body spheres (comms) and shades the ground for
rendering — but nothing lets a *gameplay/physics consumer* ask "is the Sun / Earth blocked by
the local terrain at this point?" That single primitive is the keystone: it makes radio-shadow
in the rille real (comms) **and** drives radiative thermal (cool-in-shadow). Build it once.

---

## 1. MUST-HAVE — Terrain line-of-sight visibility (the keystone)

> **Full design: `07_TERRAIN_VISIBILITY_SUBSTRATE.md`** — generalizing `sun_visibility` into a
> pure `HeightSource` kernel, exposing it via the port substrate + rhai, and making it the
> geometry under USD-authored visibility components (antenna/solar/thermal/sensor).

**Feature:** a reusable service that, for a surface point over the active terrain, answers
"what fraction of the Sun is visible, and is direction *d* (to Earth / to Sun) blocked by
terrain?" — by reusing the existing horizon ray-march.

- **Reuse:** `HeightField::sun_visibility(local_xz, dir, tan_r)`
  (`lunco-environment/src/horizon.rs:131`) already marches the heightfield toward an arbitrary
  direction and returns occlusion. The CPU truth is already mirrored by the shadow shader.
- **Add:** publish it as substrate — per surface entity (or queried by position):
  - `terrain:sun_visibility` (0..1) — sun-shadow fraction at the entity,
  - `terrain:los_blocked(dir)` / a horizon-elevation lookup toward a target azimuth —
    "does terrain occlude this direction."
  Expose as a `PortRegistry` backend (like the comms/avian backends) and/or a small resource,
  reading the active terrain via the `DemHeightField`/`HeightField` handle.
- **Where:** `lunco-terrain-*` or `lunco-environment` (owns the march) + a thin port backend.
- **Consumers:** feature #2 (comms) and the thermal `.mo` (§8 of `04`).
- **Size:** small–moderate — the algorithm exists; this is wiring it as a queryable/portable
  service rather than a render-only bake.
- **Unblocks:** dynamic radio-shadow (with #2), radiative thermal.

## 2. MUST-HAVE — Terrain occlusion in the comms link verdict (`Occlusion::Terrain`)

**Feature:** the comms connectivity layer must let *local terrain* (the rille wall), not just
the Moon's smooth limb, cut a link. This is **already in the design** (doc 36 §3 lists
`Occlusion::Terrain`) — just unbuilt.

- **Reuse:** the built comms substrate (`lunco-celestial/src/comms.rs` `update_comms_links`)
  and #1's terrain LOS lookup.
- **Add:** in `update_comms_links`, for surface/scene-local antennas over terrain, compute the
  terrain-horizon elevation toward each peer's azimuth (via #1); mark the peer
  terrain-occluded when its elevation is below it. Surface it in the `comms.link.connected`
  hook `ctx` (e.g. `terrain_occluded`, `horizon_elev_a`) so `comms_link.rhai` can use it.
- **Where:** `lunco-celestial/src/comms.rs` + `assets/scripting/policy/comms_link.rhai`.
- **Size:** small (extends an existing system + hook contract).
- **Unblocks:** the rille wall dropping the Earth link as the rover descends — the task's
  radio shadow, fully dynamic (Earth libration + relay motion + rover position).

> #1 and #2 are really **one work item**: "terrain occludes line-of-sight," consumed by comms
> now and thermal next. Everything else below is optional or already exists.

---

## 3. SHOULD-HAVE — Ephemeris-driven Sun & Earth direction

**Feature:** set the Sun `DistantLight` and the earthshine/Earth-render direction from the
**ephemeris at the scene epoch** (body 10 / 399), not the current v1 fixed values
(`environment/lib.rs:434`). Then rendered shadows, remote-sensing QGIS analysis, and comms geometry all
use the *same* real Sun/Earth vectors.

- **Reuse:** `compute_local_solar` (`environment/src/solar.rs:59`), ephemeris
  `global_position(10/399, jd)`, `ecliptic_to_bevy`.
- **Size:** small (values exist; this wires them into the light/earthshine).
- **Unblocks:** space-school-twin/sim/analysis consistency; "low ESE Sun, low E Earth" as a real lunar moment.
- *Not strictly required* — a hand-authored `DistantLight` angle also works — but it's the
  correct, low-cost version.

---

## 4. VERIFY / OPTIONAL — Motor electrical-power port (for battery/thermal)

The battery/thermal `.mo`s need motor draw. `AvianGroup` already exposes body rates and the
drive ports carry torque; electrical power = f(torque, ω) is computable **inside the `.mo`**.
**Verify** the per-wheel/aggregate torque + wheel-speed are readable ports; if a clean
`motor:power`/`motor:torque` aggregate is missing, add it to the drive port group (small,
reusable). Do this only when wiring the P2 bonuses.

---

## 5. OPTIONAL / POLISH (not blockers)

| Feature | Why | Instead-of (zero-core) | When |
|---|---|---|---|
| **Route polyline renderer** (USD `BasisCurves`→mesh) | a clean route line on terrain | rhai marker beads snapped to height | polish |
| **Run-timer / scoreboard HUD widget** (first-class) | nicer scored-run UI | text via `objectives_hud`/`hint` | polish |
| **DomeLight skybox + Earth-in-sky disk** (doc 36 §7) | a visible low-E Earth + stars | black sky; comms uses geometry not pixels | cosmetic |

---

## 6. CONDITIONAL — 25-client scaling (validate first, build only if it fails)

Not a feature to build up front — a **load test that may surface core work**:
- spawn/despawn is still **broadcast-to-all** (AOI phase-2 pending) — 11 rovers × 25 peers may
  need interest-managed replication;
- lightyear default client cap (unverified);
- cold-join asset backpressure (stagger joins).

**Run the 25-client test → fix only what breaks.** Per-team server sessions (11 × ~2 conns)
sidestep most of this and need no core work (just run N processes).

---

## 7. Explicitly NOT core (already built or authoring) — do not add

| Tempting "core" item | Reality |
|---|---|
| Tip-over detector | **Already portable** — `AvianGroup` exposes `roll`/`pitch`/`quat_*`; read in rhai. Zero Rust |
| DEM/slope GeoTIFF export command | Author DEM **offline**; remote-sensing gets the source file. No command |
| Rille trough `HeightModifier` | Author offline (or use the shipped `Craters`/`CraterField` modifier) |
| `directional_shadow_map` raster | remote-sensing does slope/shadow in QGIS from the DEM |
| Comms subsystem / LOS / ports / AOS-LOS | **Built** (`comms.rs`), with a working scene template |
| Keplerian relay propagator | **Built** (`kepler.rs`) |
| USD comms/anchor/orbit vocabulary | **Built** (`celestial.rs`) |
| Battery model | `assets/models/Battery.mo` exists; wire via cosim (authoring) |
| Radio-shadow trigger zone + `piloted` lock | Policy: rhai reacts to `comms.los`; `piloted` signal exists |

---

## Summary

- **Build:** #1 **terrain line-of-sight visibility** + #2 **comms terrain occlusion** — one
  coherent substrate item, the only hard core work. It makes radio-shadow real and feeds
  thermal.
- **Should:** #3 ephemeris-driven Sun/Earth direction (small, correctness).
- **Verify:** #4 motor-power port (probably already derivable).
- **Later/if-needed:** polish widgets, sky visuals, 25-client scaling (validate first).

Everything else the workshop needs is **authoring (USD/DEM), rhai, or Modelica**, or already
ships. The core touch is deliberately tiny and reusable — every future lunar-surface mission
gets correct terrain-gated comms and thermal for free.
