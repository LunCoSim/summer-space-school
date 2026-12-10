# What is modeled where — Rust vs Modelica vs rhai vs USD

**Prepared:** 2026-07-11 · **Companions:** `06_CORE_FEATURES.md`, `07_TERRAIN_VISIBILITY_SUBSTRATE.md`.
Verified against the `usd` branch (shipped `.mo` set + cosim wiring).

The reference for "which layer owns each physical/behavioural concern." It answers *what to
build in Rust, what to model in Modelica,* and where rhai/USD/data sit — with a rule you can
apply to anything new.

---

## 1. The rule (four questions, in order)

1. **Is it replayed by network prediction every fixed tick, or a heavy shared engine**
   (multibody contact, terrain geometry, ephemeris)? → **Rust mechanism.** Determinism +
   performance + reuse; never per-vehicle.
2. **Is it continuous lumped-parameter dynamics of a subsystem** — an ODE/DAE over
   energy / thermal / electrical / RF / resource / actuator / GNC state? → **Modelica**, one
   subsystem per prim, coupled to the body through ports.
3. **Is it discrete / event / mission / arbitration / verdict logic?** → **rhai policy.**
4. **Is it identity, structure, wiring, or a parameter?** → **USD** (or offline **data** for a
   heightmap/asset). Not "modeled" at all.

The load-bearing line is **mechanism vs policy vs dynamics**: per-tick actuation & contact are
mechanism (Rust); resource/energy evolution is dynamics (Modelica); "should this happen"
is policy (rhai).

---

## 2. The Rust ↔ Modelica boundary (the part people get wrong)

**Rigid-body motion, contacts, wheels, and the actuation force laws are Rust (Avian) — NOT
Modelica.** Multibody contact with networked prediction/rollback must be the deterministic
fixed-tick engine; Modelica/rumoca produces *causal ODE systems solved per-vehicle*, not a
multi-body contact solver. The codebase already commits to this — and uses Modelica as the
**declarative reference** for those laws, not the live solver:

- `QuarterCar.mo` — *"declarative reference for the Rust wheel force law."*
- `DrivenChassis.mo` — *"declarative reference for drive_force_mag + contact_friction."*

So the wheel/suspension/traction physics **runs in Rust**; the `.mo` documents the law in
inspectable form. Meanwhile the **energy/resource/GNC subsystems are live Modelica**:

- `Battery.mo` — SoC integrator. · `RocketEngine.mo` — thrust/mass-flow. · `Lander.mo` — GNC
  + actuator (yields to the wired `piloted`). · `SunTracker.mo` — panel pointing.

**Coupling:** Modelica models read/write the body through the cosim port substrate
(`AvianGroup`: `position_*`, `velocity_*`, `quat_*`, `angvel_*` out; `force_*`, `torque_*`
in) and each other through standard USD `inputs:`/`outputs:` connections. A thruster/motor
model writes a force; Avian integrates the motion. **Modelica influences the body; Rust
integrates it.**

Two composition rules (engine docs 34/54):
- **One solver per independently connected network.** A domain `Scope` applies
  `CollectionAPI:components` and includes the reusable part facets (`Battery.mo`, every
  motor model, and so on). The runtime projects that composed USD working set into one
  generated Modelica wrapper; do not hand-author an assembly-specific `Electrical.mo`.
- **Acausal within a domain, causal across.** Electrical pins connect through
  `connectors:*`; causal `inputs:`/`outputs:` cross the network boundary. Separate
  disconnected electrical subsystems get separate collection scopes and therefore
  separate solvers.

---

## 3. Master allocation — everything in the workshop

| Concern | Layer | Why | Artifact |
|---|---|---|---|
| Rover rigid body, contacts, tip-over | **Rust (Avian)** | networked multibody, per-tick | engine + USD params |
| Wheel traction / friction cone / slip | **Rust (mobility)** | per-tick force law | `wheel_spin.rs`; `QuarterCar.mo`/`DrivenChassis.mo` = *reference* |
| Drivetrain actuation (throttle/steer→torque, driveMix) | **Rust mechanism + USD** | per-tick, deterministic, networked | drive kernel + `lunco:driveMix` etc. |
| Suspension | **Rust (Avian) + USD** | per-tick contact | `physxVehicleSuspension:*` params |
| Terrain heightfield, LOS/visibility, occlusion, sun-shadow march | **Rust (geometry substrate)** | heavy, reusable, deterministic | `07` terrain-visibility kernel |
| Sun/Earth/relay positions (ephemeris, Kepler) | **Rust (celestial)** | shared generic geometry | `ephemeris`, `kepler.rs` |
| Analytic body-sphere occlusion | **Rust** | closed-form geometry | `segment_hits_sphere` |
| Time / epoch clock | **Rust** | shared spine | `lunco-time` |
| **Battery / state of charge** | **Modelica** | energy integral (ODE) | `Battery.mo` (reuse) |
| **Electrical bus / EPS** (solar+loads+battery) | **Modelica** (1 acausal DAE) | Kirchhoff network | USD component collection → generated wrapper |
| **Solar array power** | **Modelica** | `P=P0·vis·cosθ` from geometry | `SolarArray.mo` (author) |
| **Thermal** (radiative T) | **Modelica** | `der(T)` balance | `RoverThermal.mo` (author) |
| **Comms link dynamics** (range→rate→buffer) | **Modelica** | continuous link budget | `CommsLink.mo` (author) |
| Motor electrical/thermal (back-EMF, heat) | **Modelica** *(optional upgrade)* | energy-domain motor | `Motor.mo` (later) |
| Terramechanics (soil sinkage, Bekker/Wong) | **Modelica** *(optional upgrade)* | constitutive law → force port | `Terramech.mo` (later) |
| Descent GNC (if lander scene) | **Modelica** | continuous control law | `Lander.mo` (reuse) |
| **Comms link verdict** (connected? routing/relay, handover) | **rhai policy** | discrete/geometry-gated | `comms.rhai` over generic geometry |
| **Control authority / autonomy in radio-shadow** | **rhai policy** + Rust `piloted` | discrete handover | `rover_autopilot.rhai` pattern |
| **Waypoint / path-following autopilot** | **rhai** | guidance policy | mission rhai |
| **Mission, scoring, tip-over detect, timer, penalties** | **rhai** | discrete logic; reads ports | scoring rhai (reads `roll`/`pitch`) |
| Subsystem structure, wiring, params, identity | **USD** | authored composition | collection scopes + property connections + attrs |
| Terrain DEM, route, meshes | **offline data** | not "modeled" | GeoTIFF, USD waypoints |

---

## 4. The workshop Modelica shopping list

**Reuse:** `Battery.mo` (SoC), `Lander.mo` (GNC, only if the lander-delivery scene is used),
`SunTracker.mo` (panel pointing, if a tracked array), and `QuarterCar.mo`/`DrivenChassis.mo`
as *references* for the Rust wheel/drive laws (no runtime role).

**Author reusable part models and compose them through USD:**
- `SolarArray.mo` — `P = P0 · sun_visibility · cos(incidence)`; `sun_visibility` fed from the
  Rust geometry (via the subsystem's rhai, `07 §5`).
- `RoverThermal.mo` — `der(T) = absorbed_solar − εσT⁴A + motor_heat(torque)`; cool-in-shadow
  emerges from `sun_visibility→0`.
- `CommsLink.mo` — Friis `range→margin→data-rate→buffer`; consumes range/LOS from geometry,
  `u_up` from the rhai verdict.
- *(optional)* electrical collection — include `SolarArray`, loads, motors and `Battery`
  in one `CollectionAPI:components` scope. LunCoSim generates the assembly wrapper and
  Modelica enforces Kirchhoff's laws; there is no hand-maintained `Electrical.mo`.

**Not Modelica for the rover baseline:** driving, wheels, suspension, contact, tip-over — all
Rust+USD. Motor and terramechanics models are *fidelity upgrades*, not required.

---

## 5. Fidelity ladder (baseline → upgrades)

The baseline is **Rust mechanism + USD params**; Modelica is the **energy-domain / fidelity
layer** you add per subsystem:

1. **Baseline (ships):** Avian rover, USD-tuned variants, rhai mission/scoring, generic
   geometry. No Modelica required to drive and score.
2. **+ Resource domains (workshop bonus):** `Battery.mo`, `RoverThermal.mo`, `SolarArray.mo`,
   `CommsLink.mo` — each a subsystem reading geometry/ports.
3. **+ Higher fidelity (later):** expand the electrical component collection with
   back-EMF/heat motor facets; add `Terramech.mo` feeding the wheel force port; full GNC loops.

Each rung is an *authored* subsystem — no core changes, no domain tags (`07 §5`).

---

## 6. Anti-patterns (what NOT to do)

- **Don't model rigid-body/contact in Modelica.** It's not a multibody contact solver and it
  breaks networked prediction. Couple to Avian via force/torque ports instead.
- **Don't move per-tick actuation math into rhai.** Determinism/perf → Rust mechanism.
- **Don't build N co-simulated per-component circuits.** Put every connected electrical
  part in one USD component collection so runtime projection produces one acausal DAE;
  use causal scalars across domains.
- **Don't put a domain concept in Rust or as a USD tag** (`lunco:comms:*`, `lunco:vis:*`).
  Core = generic mechanism/geometry; domains = authored subsystems (`07 §5`, doc 38).
- **Don't over-model.** No full RF propagation/multipath, CFD, or FEA — geometric LOS +
  lumped-parameter energy domains only. Gain patterns, atmosphere, soil detail live in the
  `.mo` if/when wanted, not the core.

---

## 7. One-paragraph answer

**Rust** builds the reusable, deterministic, networked mechanism — rigid-body/contact/wheel
physics (Avian), the terrain-geometry & visibility substrate, ephemeris, time — and the
actuation force laws (with `QuarterCar.mo`/`DrivenChassis.mo` as declarative references).
**Modelica** models the continuous lumped-parameter subsystems that ride on top — battery,
electrical bus, solar, thermal, comms link budget, GNC. Reusable part models are composed
in USD; each connected domain collection becomes one generated solver model, acausal within
the domain and causal across domains, coupled to the body through ports. **rhai** owns
the discrete policy — comms verdict/routing, control authority/autonomy, mission, scoring.
**USD** owns structure, wiring, parameters, and identity; **offline data** owns the DEM and
assets. Add fidelity by authoring more subsystems, never by growing the core or its tags.
