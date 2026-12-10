# Retiring `comms.rs` — comms as authored subsystem over generic geometry

**Prepared:** 2026-07-12 · **Decision:** full retire (no `comms.rs`, no `lunco:comms:*`).
**Companions:** `10` (connectivity arch), `08` (modeling), `11` (build order).

## The target

Core knows only **generic geometry** (domain-free). "Comms" exists only as **authored
content** — rhai + USD subsystem prims + `CommsLink.mo`. No comms Rust module, no
`lunco:comms:*` vocabulary, no endpoint role/class tag. Params are ordinary authored
attributes the rhai reads generically.

## What's generic (keep / extract) vs domain (delete)

| In `comms.rs` today | Verdict | Destination |
|---|---|---|
| `segment_hits_sphere` | generic geometry | `Occultation` query (core, domain-free) |
| pose resolution (geodetic/Kepler/scene → solar + up) | generic **celestial placement** | `SolarPose` query; `lunco:anchor:*`/`lunco:orbit:*` stay (celestial, not comms) |
| range / elevation / direction | trivial from positions + up | computed in rhai |
| `CommsAntenna`, `lunco:comms:*` | domain schema | **delete** → authored attrs |
| pairwise loop, verdict, Earth-route BFS, AOS/LOS, `comms:*` ports | domain policy + glue | **delete** → `comms.rhai` |

## Two real plumbing gaps (must build first — this is the actual work)

1. **Endpoint enumeration.** rhai has `find(name)→one`, `query(name,params)`; there is **no
   `find_all(marker)`**. Authored comms must iterate every endpoint → need a generic
   entities-with-marker primitive (a query or host fn, keyed on a generic tag/subsystem
   marker, NOT a comms component).
2. **Generic signal output Modelica can read.** Today Modelica `simWires`/`get` read the
   `comms:route_earth:connected` **ports**. Authored comms must publish link state as a
   **generic signal/port** the same consumers read (event/signal system + `PortRegistry`),
   replacing `comms:*`.

## Blast radius (rewrite on removal)

`CommsPlugin` registration (`lunco-sandbox/lib.rs`) · inspector "Comms & Orbit" panel
(`lunco-sandbox-edit`, keep geodetic/Kepler = generic, drop comms) · `comms_connectivity.rs`
test · scenes `assets/components/comms/{antenna,ground_station}.usda`,
`assets/vessels/satellites/relay_sat.usda`, `scenes/sandbox/comms_demo_test.usda` ·
`comms_demo.rhai`, `comms_link.rhai`.

## Staged execution (build stays green each stage; `comms.rs` lives until parity)

- **S1 — Generic geometry core (additive).** New `lunco-celestial/src/queries.rs`:
  `Occultation` (wrap `segment_hits_sphere`), `SolarPose` (extract pose resolution, generic),
  `BodyPosition` (ephemeris+registry). Reuse `geo.rs`/`kepler.rs`. `comms.rs` may call these;
  nothing removed yet. Unit-tested.
- **S2 — Enumeration primitive** (gap 1). Generic marker + `find_all`/`EntitiesWith`.
- **S3 — Generic signal output** (gap 2). Link state → generic signals; parity with the
  `comms:*` ports for Modelica/API/MCP consumers.
- **S4 — Author `comms.rhai`.** Enumerate → resolve poses → pairwise constraint composition
  (range, elevation, `Occultation`, `TerrainRaycast`, margin) → routing (reachability) →
  publish signals + AOS/LOS. Params from generic authored attrs.
- **S5 — Migrate USD** to generic subsystem prims (no `lunco:comms:*`).
- **S6 — Parity + delete.** Runtime-verify identical verdicts vs `comms.rs`; then remove
  `comms.rs` / `CommsAntenna` / bridge / ports / `CommsPlugin`; fix inspector + test.

**Critical path for the workshop is unaffected:** `comms.rs` keeps working through S1–S5; the
switch happens only at S6 once the authored path matches.
