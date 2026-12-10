# Build order — how to bring the connectivity architecture into being

**Prepared:** 2026-07-11 · **Companions:** `09` (what), `10` (connectivity arch), `08` (modeling).
Answers *what to build first* and *how orbital/satellite links drop in without core changes.*

## The principle: prove the composition, then add the one core query

The keystone is **not** the Rust. It is proving the STK-Access **composition pattern** with the
geometry the engine *already* exposes. The single core addition (`TerrainRaycast`) comes *after*
the design is validated, because the design is validated by composition — not by the raycast.

---

## Phase 0 — connectivity over existing geometry (ZERO core changes)

Author `comms.rhai` as a **constraint set + verdict** using only queries that exist today:
`range`, `elevation` (gravity-up), `c_body` (`segment_hits_sphere`), positions (ephemeris/Kepler).
Verdict lives in the already-live `comms.link.connected` hook (the shipped `comms_demo.rhai`
overrides it at runtime — the extensibility mechanism already works).

**Why first:**
- Validates the whole architecture (`10`) end-to-end with **no engine change**.
- Becomes the **interface** every later piece (terrain constraint, channel `.mo`, mission rhai)
  plugs into.
- **Already delivers orbital + relay connectivity** (§ Satellites) — no terrain needed.
- Lets USD/rhai/Modelica authoring proceed in parallel against a real interface.

*If Phase 0 doesn't feel right, no amount of Rust fixes it.*

## Phase 1 — the ONE core query: `TerrainRaycast`

Add the generic, domain-free `TerrainRaycast` (`{origin,dir,max}`→hit) that **marches the height
oracle** (`DemHeightField`, ground-truth, headless, collider-independent; reuses the oracle
sampler + shared march kernel, `07 §3`). It slots into `comms.rhai` as **one more constraint** —
`c_terrain` — and the rille **radio-shadow** lights up.

**Why after Phase 0:** it's the only thing that *can't* be authored, so isolate it and let it
land independently. Everything else (sensors, AI pathing, spawn, sun-exposure) reuses it for
free. No "LOS"/"comms"/"visibility" name (`10 §2`).

## Phase 2 — channel model + resource domains (bonuses, authored)

- **`CommsLink.mo`** — swappable channel: range→margin→data-rate→buffer (quality/throughput;
  constraints gate *availability*, the `.mo` computes *quality*). ns-3 pattern.
- **Battery / Solar / Thermal** Modelica subsystems (`08 §4`) — reusable part facets
  composed through USD ports; each connected domain collection becomes one generated solver
  model. Sun-exposure composes the same way (`10 §5`).

---

## Dependency graph (what unblocks what)

```
existing geometry (range/elevation/body-occult/positions)
        │
        ▼
[P0] comms.rhai constraint composition ──────────────► orbital + relay links (already work)
        │                                                       ▲
        │  (needs one new generic query)                        │ same code path, endpoint-agnostic
        ▼                                                       │
[P1] TerrainRaycast (core) ──► c_terrain ──► rille radio-shadow ┘
        │
        ▼
[P2] CommsLink.mo (quality)   Battery/Solar/Thermal (energy)   ← all authored, optional
```

The critical path to a scored surface demo is **P0 → P1**. Everything in P2 is bonus/fidelity.

---

## Satellites (LEO / lunar orbit) — already generalized, delivered in Phase 0

The payoff of domain-free composition: **a satellite is just another positioned endpoint.** The
constraint fns take `(a_pos, b_pos, cfg)` and don't care whether an endpoint is a ground station,
a rover, or an orbiting relay.

- **Position source exists** — `kepler.rs::position_bevy_m` + `celestial.rs` projects
  `lunco:orbit:*` prims; a moving relay is already positioned. Scene already contemplates an
  "optional Kepler relay."
- **The orbital workhorse constraint exists** — `c_body`/`segment_hits_sphere` (limb/horizon
  occultation) is *the* dominant space-link constraint, closed-form.
- **`TerrainRaycast` is NOT needed for space links** — terrain only gates the *surface* endpoint's
  local horizon. So **orbital connectivity works in Phase 0**, before the core addition.

The only per-link difference is the **constraint SET**, authored in `cfg.constraints` (the STK
model exactly):

| Link | `cfg.constraints` |
|---|---|
| surface ↔ surface | range, **terrain**, (elevation) |
| surface ↔ orbit | range, elevation, **body-occultation** |
| orbit ↔ orbit / ↔ Earth | range, **body-occultation** (occulting body = param) |

- **Occulting body is a param** — Moon occults lunar-orbit links; Earth occults Earth-LEO-to-
  farside. `segment_hits_sphere` already takes the body.
- **Constellation relay** (rover → sat → Earth) = the reachability pass over per-pair verdicts —
  already policy, already multi-hop, works for constellations.
- **Orbital-specific constraints** (antenna keep-out cone, field-of-regard, eclipse-for-own-power,
  pass/access window) are added as rhai fns — no core change, same as terrestrial.
- **Light-time / long range** (Earth-LEO) is a `range`/margin concern in the constraint + the
  `.mo`, not a core concept.

**Invariant to preserve so orbit keeps working:** keep constraint fns **endpoint-type-agnostic**;
apply `c_terrain`/local-horizon **only** to surface endpoints; resolve every endpoint position
generically (anchor **or** orbit **or** body transform). Hold that line and LEO/lunar-orbit relays
drop in as *scenes*, not code. **Nothing in the core changes for orbit.**

---

## One-line answer

Build **`comms.rhai` constraint composition over existing geometry first** (Phase 0, zero core —
and it already gives you orbital/relay links); add the **one generic `TerrainRaycast` query**
next (Phase 1) so `c_terrain` lights the rille radio-shadow; layer the **swappable `CommsLink.mo`
channel and the energy-domain `.mo`s** last (Phase 2, bonus). Satellites need no new core — a sat
is just another Kepler-positioned endpoint whose link uses the body-occultation constraint that
already exists.
