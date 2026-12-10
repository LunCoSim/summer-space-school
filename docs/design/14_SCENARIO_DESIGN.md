# Scenario design — against the original requirements

**Status:** design proposal, 2026-07-18 (scope-decision day). Nothing here is
built. Maps the original brief clause by clause onto what exists, what is
missing, and what to author in the seven days to the school.

Companions: `SURVEY.md` (canonical site numbers), `TERRAIN_REPORT.md` (rover
ladder + open issues), `05_SEMINAR_TUTORIALS.md` (the S1–S8 lesson spec),
`13_DRIVER_UI_DESIGN.md` (driver HUD, still plan-only).

---

## 1. Requirement coverage

| Clause | Requirement | State |
|---|---|---|
| 1.2 | Sim = practice, **different inputs**, 2–3 variants simple→hard, scored | ⚠ tiers not selectable; `ss4` re-runs `ss2`'s identical route |
| 1.3 | The sim briefing is **authored by the remote-sensing section** | ❌ route is hardcoded in `ss2`'s `route()` |
| 2.3 | 25 concurrent clients, 10–11 teams, 1–2 drivers each | ⚠ one shared world, per-client identity + possession arbitration real; **no rooms, no `max_clients`, never load-tested** |
| 3.1 | Export of scene relief for GIS | ⚠ no exporter — but see §3, satisfiable as a spec |
| 3.2 | 1000×1000 m, 40–50 m crater, low ESE sun, rover NW, POI on floor | ✅ met — see `SURVEY.md` |
| 3.2 | Earth low in the east ⇒ floor in **radio shadow** | ❌ physically impossible at 26.04 °N (Earth ≈63.7°); deliberately replaced by a base mast (`traverse.usda:33-40`) |
| 3.3 remote-sensing | Shadow + radio-shadow analysis, slope map, optimal route | ⚠ all four are **QGIS-side**; engine exports none of them |
| 3.3 driver | Sanity-check the route against rover params, then drive it | ⚠ driving works; the sanity-check step is not a lesson |
| 5 | 2–3 rovers differing in CoM, motor power, controllability | ⚠ CoM/torque/grip differ; **turn radius collapsed** — see §6 |
| 5 bonus | Battery limit, shadow cooling, motor overheat | ⚠ battery exists; **thermal absent entirely** |

**Lessons:** see §5 — the coverage is better than the twin alone suggests,
because the workshop spine lives in the workspace, not here.

---

## 2. Blockers — these break shipped lessons, fix before authoring anything new

1. **`ss3`'s dynamics never run for participants.** `sync_comms_flag` is called
   only from `task()`, which returns immediately unless the autopilot gate is
   open. The one lesson about a dynamic phenomenon does not run its dynamics —
   participants read about radio-shadow instead of losing the link.

   Two notes, both from 2026-07-26:
   - That gate is now **`is_unattended()`**, not `is_debug()`. It asks whether a
     window exists, not whether this is a debug build — because the old spelling
     was true for every `cargo run`, so every lesson auto-played itself in front
     of the student. Any twin lesson adding an autopilot must use the new verb;
     `is_debug()` no longer exists and calling it fails at runtime, silently,
     only when that branch is first reached.
   - This blocker now reproduces **in development too**. Previously a windowed
     dev build had `is_debug()` true, so the dynamics ran for the author and only
     participants saw the dead lesson. Under the new gate a windowed run is a
     participant run, so the defect is visible to whoever opens it. Good — but it
     means the fix cannot be deferred behind "works on my machine".

   The fix is unchanged and is not about the gate: lesson **dynamics** do not
   belong inside an autopilot `task()` at all. `sync_comms_flag` is what the
   lesson teaches, so it belongs on `on_tick`, ungated; the autopilot should only
   contain the part that substitutes for a student's hands. (No `sync_comms_flag`
   exists in `sim/tutorials/` today — this blocker predates the current scripts
   and needs re-confirming against them before it is actioned.)
2. **`teleop_policy.rhai` is not mounted.** Its header claims a `LunCoPolicy`
   prim in `space-school-twin/sim/scenes/traverse.usda`; that scene contains no policy prim. The
   tele-op refusal — ss3's payoff — is dead code. Its comments also still say
   `can_reach(radio, "earth")`, stale since the mast rework.
3. **`TIME_BUDGET = 150.0` is stale** for a 2.7 km route, so the time bonus
   floors at 0 and **every tier scores identically**. Needs a measured run (§7).
4. **Tiers are not selectable.** `traverse.usda:157` hardcodes `rover_medium`;
   switching tier means editing the scene. Clause 1.2 needs this to be a choice.
5. **No lesson teaches the controls.** Participants meet a 2.7 km traverse having
   never been taught throttle, steering or camera.

---

## 3. The remote-sensing handoff — the centrepiece, and it is authorable today

Clause 1.3 is what makes this a *joint* activity rather than two sections running
pre-baked content side by side. It needs a real artifact crossing between them.

**No engine work is required.** Do not build an exporter.

### 3.1 What the remote-sensing section receives — the "handoff pack"

Everything below already exists in this twin; the work is *publishing* it as one
document, not producing it.

| Item | Source |
|---|---|
| `heightmap.tif` — 512×512 float32, 0 % nodata | `space-school-twin/terrain/apollo15/materials/textures/heightmap.tif` |
| Full-resolution source + checksum | `space-school-twin/Assets.toml` (public LROC NAC DTM URL + sha256) |
| Centre, extent, resolution, elevation range | `space-school-twin/terrain/apollo15/metadata.yaml` |
| **Grid ↔ scene mapping** `x=(col−W/2)·sp`, `z=(row−H/2)·sp`, `sp=1.9570` m/px; north=−Z, east=+X; heights absolute datum | `SURVEY.md` §Method |
| Sun vector: az **110°**, elev **8°** | `traverse.usda:29-30` (authored as the single source of truth *for exactly this purpose*) |
| Base mast position + height (10.6 m at −395, −395) | `traverse.usda:208` |
| Per-tier slope envelope: **52.4° / 26.6° / 21.8°** | `SURVEY.md` ladder |
| Rover envelope: ~3 m wide, bridges ~2.4 m ⇒ **4 m slope baseline** | `SURVEY.md` |

The last row is the one that is easy to omit and fatal to omit: a slope quoted
without its baseline is meaningless, and two earlier survey passes already
disagreed for precisely that reason.

### 3.2 What the remote-sensing section hands back

A waypoint list in scene coordinates:

```json
[[-380, -1917.8, -380], [ ... ], [150, -1967.2, 2], [ ... ]]
```

Consumed **as-is** by `SetAutopilotBehavior { vessel, spec_json }` —
`BehaviorSpec::Patrol` accepts the bare `[[x,y,z], ...]` form
(`crates/lunco-autopilot/src/lib.rs:333-338`). A QGIS route exported as CSV
converts with a few lines of arithmetic using the mapping above.

Alternative, more USD-native: a `.usda` chain of waypoint prims referencing
`assets/vessels/markers/waypoint.usda`, loaded via `LoadScene`
(`docs/waypoints-in-usd-design.md`).

### 3.3 Why this satisfies clause 3.1 without an exporter

The requirement is that the remote-sensing section can work the relief in GIS. They can:
the DEM is a *public product*, the crop is reproducible from `metadata.yaml`, and
the shipped `heightmap.tif` is directly QGIS-loadable. What was missing was never
a file format — it was the **georeferencing contract and the sun vector**, so
that their analysis and the sim agree. Publish the pack and the clause is met.

> **Written** — see `REMOTE_SENSING_HANDOFF.md`, which carries the full QGIS workflow
> (slope via Horn 3×3, cast shadows via `r.sunmask`, radio shadow via
> `r.viewshed` from the mast) and the route return format. Send it to the remote-sensing
> section this week; it is the long-lead item.

### 3.4 One defect found while writing the pack

The shipped `heightmap.tif` is a **plain TIFF with no georeferencing whatsoever**
— no `ModelPixelScale`, no `ModelTiepoint`, no GeoKey directory. Loaded raw,
QGIS treats it as a 512×512 grid in pixel units and every computed slope is wrong
by the 1.957 m/px factor, silently. A hand-written `heightmap.tfw` worldfile now
ships beside it. **It lives in a pipeline-managed folder** — if the terrain is
ever re-processed, check the sidecar survived.

The worldfile is a stopgap. The real fix is that the raster should carry GeoTIFF
tags and the scene should stop re-authoring what the raster knows — written up in
the workspace as `docs/architecture/57-dem-georeferencing.md`. **Not blocking the
school**, but this twin is the evidence for it: the first time an outside team
touches our DEM is the first time the missing tags bite.

---

## 4. Scenario variants (clause 1.2)

Three variants, escalating, **each with different briefings** so the sim is transfer
rather than repetition. All three are pure USD/rhai authoring — no Rust.

The variant levers, all authored attributes: POI position · start corner · rover
tier · sun azimuth/elevation · mast position · time budget · link on/off.

### V1 · "Training" — the taught case
Same site, same route the seminar walked. Medium rover, link up, generous clock.
Purpose: prove the toolchain end to end, let a team fail safely.
**Scored, but the score does not count.**

### V2 · "Nominal" — the real exercise
**New POI and new start corner**, so the seminar's route does not apply and the
remote-sensing section must produce a fresh one. Medium rover. Radio-shadow live: the floor
loses the mast, tele-op refuses, the rover finishes the leg autonomously.
Sun moved (az ~150°) so the shadow pattern differs from the taught case.
Purpose: **this is clause 3.3, both halves, for real.**

### V3 · "Emergency" — the hard case
Awful rover (μ=0.4 ⇒ 21.8°): the remote-sensing route is now the *only* way in and out, and
a route that was fine for medium may be undriveable. Tighter clock. Battery
budget enabled (§5). Purpose: the route must be checked **against rover
parameters**, which is the clause-3.3 driver task that no current lesson exercises.

> V3 is where §5's "deliberately very awkward" rover earns its place, and where
> the remote-sensing↔driver negotiation becomes real: the driver can legitimately reject the
> route and demand a re-plan.

---

## 4a. The SITE axis — one scene, N terrains (shipped 2026-07-20)

§4's V1/V2/V3 vary the *briefings* on one site. **Which site** is a second,
orthogonal axis, and it is a USD `variantSet` — not a scene per terrain, and not
a scene per (scenario × terrain).

### Why a variantSet and not more scenes

A scene per (scenario × terrain) is a combinatorial copy explosion in which the
scenario logic — tutorial wiring, comms, the rover rig, the tele-op policy —
drifts between copies. That is the failure the event-driven tutorial refactor
existed to stop. Inverting it (a scene per terrain, scenarios referenced in) is
also wrong: routes and waypoints belong to the scenario, not to the ground.

`variantSet "terrain"` on `/Traverse` puts every site-coupled opinion in one
place and leaves one copy of everything else. Switching is a single journaled
op (`UsdOp::SetVariantSelection`) — networked, undoable, and already proven in
production by the rover `drivetrain` variantSet.

The set also states, honestly, **which sites a scenario supports**. Not every
scenario makes sense everywhere: a Hadley Rille traverse route is meaningless at
Chang'e-4. Variants make that sparsity explicit instead of pretending any
scenario runs on any DEM.

### What lives in a variant

Everything the site decides: `lunco:anchor:lat/lon`, sun az/el, the DEM
(`demSource` / `windowM` / `targetRes`), the `TerrainLook` map inputs and
weights, the placements (POI · Rover · Base · Avatar), the prose
`lunco:description`, and the `Route` waypoint prims. Everything else — the
comms node, the tele-op policy, the overzoom/rocks layers, the Material network
itself — is authored once on the base prim.

Switching site in the app: select `/Traverse` → Inspector → **⎇ Variants**,
which lists every set's options, marks the composed one, and dispatches
`SetVariantSelection` on click (`lunco-sandbox-edit/src/ui/usd_variants.rs`).
Options are read from the authored layers, not the composed stage — a composed
stage only ever shows one selection.

> ⚠ **LIVRPS footgun.** A local opinion is STRONGER than a variant opinion.
> Author a site-specific attribute directly on the prim and *every* variant
> silently loses to it. That is why the base prims carry no translate, no
> `demSource`, no anchor lat/lon. `cargo run -p lunco-usd --example
> variant_probe -- <scene.usda>` composes the scene once per variant and dumps
> these values side by side; two variants reporting the same number is the
> symptom.

### Shipped sites

| variant | window | source | authored maps | the lesson's landform |
|---|---|---|---|---|
| `apollo15` (default) | 1 km @ 2 m/px | LROC NAC DTM, Hadley mare | ortho (albedo) · normal · slope (unlit drape) | 46.2 m crater; 20.3° SSW radial in, 31.1° N wall, 25.5° naive line |
| `change4` | 2 km @ 5 m/px | LROC NAC DTM, Von Kármán / Statio Tianhe | normal only | 13 m depression; 9.6° SE radial in, 18.8° N wall, 19.0° naive line |

`change4` has no co-registered ortho or slope product baked, so albedo stays
procedural and the drape slot is empty. That is a data fact, not a gap in the
model — the variant simply authors fewer maps.

### What follows the site automatically, and what does not

`route_check.rhai` and `ss2_follow_route.rhai` read the route from the
`/Traverse/Route/W*` prims, so they measure and drive whatever the active
variant supplies. Their card copy is site-neutral.

`ss1_the_site`, `ss3_radio_shadow` and `ss4_scored_run` are **written for
Apollo 15** — they quote the 46.2 m crater, the 199° radial, the ESE sun, and a
time budget tuned to a 1 km site. That specificity is what makes them good
teaching, so they **pin** their site rather than being genericised: they load
`space-school-twin/sim/scenes/traverse_apollo15.usda`, a wrapper that references `traverse.usda`
and authors `variants = { string terrain = "apollo15" }`.

A selection on the *referencing* prim outranks the referenced layer's own
(LIVRPS), so the pin holds whatever the base defaults to and whatever a user
last picked — the same arc `sandbox_scene.usda` uses for a rover's
`drivetrain`. `traverse_change4.usda` is the farside counterpart and proves it
(composes as Chang'e-4 while the base defaults to `apollo15`). No engine change
was needed; an earlier note here claiming a `SetSceneVariant` command was
required was wrong.

Wrappers carry **nothing but the reference and the selection** — an opinion
authored in one is local and would beat the variant it selects. Adding a site
does not need a wrapper; only a site-specific lesson does.

### Adding a site

1. Add the DTM (and any map/normalmap siblings) to `space-school-twin/Assets.toml`; `download` +
   `process --twin`. Baked output is git-ignored.
2. Survey the crop for real numbers — elevation range, the depression, radial
   grades, a flat start. Placements must use absolute body-datum metres.
3. Add a variant authoring the site block above, including a `Route` scope.
4. Run `variant_probe` and confirm every value differs from its neighbours.

---

## 5. Lesson coverage — the spine is in the workspace, not this twin

**Correction, 2026-07-18.** An earlier reading of this gap counted only the
twin's `ss1`–`ss4` and concluded that S1, S3 and S8 were missing. They are not.
A four-lesson `basic/` track already ships in the workspace —
`b1_driving_basics`, `b3_slopes_tipover`, `b4_rover_variants`, `b5_join_team` —
and `assets/tutorials/CURRICULUM_ANALYSIS.md` is written for **this event by
name** (25 laptops, 10–11 teams, 2 h seminar). The twin's lessons sit *on top* of
that spine; they were never meant to carry it.

| Spec | Covered by | Where |
|---|---|---|
| S1 Driving Basics | `b1_driving_basics` | workspace `basic/` |
| S2 Reading the Terrain | `ss1_the_site` | twin |
| S3 Slopes & Tip-Over | `b3_slopes_tipover` | workspace `basic/` |
| S4 Follow the Route | `ss2_follow_route` | twin |
| S5 Radio-Shadow & Autonomy | `ss3_radio_shadow` — **partial**, see blocker 1 | twin |
| S6 The Scored Run | `ss4_scored_run` — **partial**, no penalties, no tier switch | twin |
| S7 Battery & Thermal | — | **absent** |
| S8 Join a Team Session | `b5_join_team` | workspace `basic/` |

> A workspace lesson must never `load_scene` a twin asset — that coupling was
> removed on 17 Jul. The spine teaches skills on stock scenes; the twin teaches
> *this site*.

### Genuinely still to author

| # | Lesson | Why | Cost |
|---|---|---|---|
| **1** | **Route Sanity-Check** | Clause 3.3's driver task — *"check the route for sanity and against the rover's parameters"* — is a **first-class requirement with no lesson anywhere**. Compare a proposed route's worst grade against the tier's slip limit and reject it. Needs the slope query (§9). | mission, no new scene |
| **2** | **Tier switch inside S6** | Clause 1.2 wants 2–3 variants simple→hard. Today that is a manual scene edit (blocker 4). | mechanism + `ss4` rework |
| 3 | **S7 · Battery** (bonus) | `Battery.mo` is real — SoC integrator, wired in two assemblies. **Drop thermal**: no winding temperature, no radiator, no derating exists, and `SolarPanel`'s `irradiance` input has no cosim producer, so shadow-cooling cannot be driven by sun geometry. | cosim wiring + mission |

Fixing blockers 1 and 2 (§2) counts as lesson work too: S5 is authored but does
not run for participants.

**Do not attempt thermal.** There is no winding temperature, no heat capacity, no
radiator, and no derating anywhere in `LunCo.Electrical`; `DCMotor.mo` is purely
an electrical load. Shadow-cooling is further blocked: `SolarPanel` takes an
`irradiance` input with **no cosim producer**, so it is authored, not driven by
sun geometry. That is a subsystem, not a lesson.

---

## 5a. Delivery — native, decided 2026-07-18

Clause 2 of the brief allows a remote server; `01 §6` decision 2 asked native vs
browser. **Native is chosen.** That removes the largest web risk: the asset HTTP
plane is native-only, so web clients fall back to in-session chunk transfer that
"queues without bound and stalls on multi-MB twins" — 25 browsers pulling this
twin at once was the most likely event-day failure. It is now moot.

What native inherits instead:

- **There is no packaged binary.** `space-school-twin/scripts/build_native.sh` exists; an installer,
  a release workflow and a bundled app do not. Twenty-five laptops need a built
  artifact and a way to receive it — decide the mechanism (USB stick, LAN share,
  pre-imaged machines) and who builds for which OS.
- **Windows GPU backend.** If the laptops are Windows, narrow wgpu to DX12 — the
  Vulkan path panics on window resize. This is known and fixed in the engine's
  `RenderPlugin` setup, but it must actually be the shipped configuration.
- **The twin must travel with the binary**, including its materialised terrain
  (`.cache/NAC_DTM_APOLLO15.TIF` is ~40 MB). Copying is fine; downloading it 25×
  over the venue's link on the day is not.

Server side is ready: there is a full ops guide, with
`deploy_server.sh`, a systemd unit and an nginx config in `space-school-twin/scripts/deploy/`.

### ⚠ Run it on the room's network only

RBAC is **not enforced**. Any connected peer can invoke any of 212 command types,
including `Exit`, and the server listens on all interfaces.
This is explicitly accepted for an in-room
workshop — everyone is in the room, and locking it down is not workshop work —
but the host must not be reachable from outside that network.

### Two things already solved, worth not re-solving

- **A tipped rover recovers itself.** `rescue_overturned_vessels`
  (`crates/lunco-terrain-surface/src/collider_ring.rs:676`) rights any
  `KeepUpright` body resting past ~78° for 3 s, moves the whole joint assembly
  together, and reseats it clear of the DEM. `b3_slopes_tipover` teaches it. No
  manual reset command exists and none is needed.
- **Tutorial progress survives a restart** — persisted in `settings.json` under
  `tutorial_progress`. In-world run state (rover pose, score) does **not**; a
  reconnect hard-teleports to server authority.

### Instructor tooling is better than expected

Teach Mode already exists (`lunco-networking/src/ui/mod.rs:123-400`): the tutor
picks a target client by display name, clients show "Tutorial Mode (Locked by
Tutor)" or "Student Mode (Tutor is observing you)", `SharePerspective` pushes the
tutor's camera, and freezing requires the peer's `follow_opt_in` consent. Mission
Control lists rovers with their owning session.

Absent: kick/ban, admin console, per-participant progress dashboard. For 10–11
teams the gap that bites is progress visibility, which is the same gap as the
scoreboard (§7 case 9).

## 6. §5's third axis — turn radius

The brief names three differentiators: CoM, motor power, **controllability (turn
radius, grip)**. We differentiate CoM, torque and grip. Turn radius has
**collapsed**: all three variants share a skid-steer base
(`PhysxVehicleTankDifferentialAPI`) that yaws in place, so the turn radius is
≈0 for every tier and the axis carries no information.

Options:

1. **Differentiate yaw authority instead.** `physxRigidBody:angularDamping`
   already differs (3.0 / 2.0 / 0.8) — the honest skid-steer analogue of "turn
   radius". Document the substitution. *No work.*
2. **Give one tier an Ackermann base.** `ackermann_rover.usda` exists with a real
   `physxVehicleAckermannSteering:maxSteerAngle = 0.5`. Restores a literal turn
   radius, but the tiers stop sharing a base, so the ladder no longer isolates
   one variable at a time.

**Recommend (1)** — and say so out loud in the tier briefing, because a
participant who reads §5 will look for a steering difference and needs to know
where it went.

---

## 7. Cases to try — validation matrix

Nothing below is checked today. The ladder is `atan(μ)` arithmetic; the reports
say so.

**Tier 0 — must pass before the school:**

| # | Case | Proves |
|---|---|---|
| 1 | Drive the remote-sensing route end to end, **each tier** (3 runs) | The route is driveable; produces the **real time budget** (fixes blocker 3) |
| 2 | Drive the **naive** line, each tier (3 runs) | Medium clears it by 1.1° and awful fails by 3.7° — the ladder's central claim |
| 3 | Awful rover, deliberate across-slope steer on a 25°+ wall | Tip-over actually happens; unblocks the S3 lesson |
| 4 | Traverse in a plain windowed session (autopilot gate closed — this is now the default, no release build needed) | Blocker 1 — does the participant ever see the blackout? |
| 5 | Attempt to drive while the link is down | Blocker 2 — does the policy refuse, or is it dead code? |
| 6 | remote-sensing round-trip: QGIS route → JSON → `SetAutopilotBehavior` → rover drives it | Clause 1.3 works at all |

**Tier 1 — before committing to the format:**

| # | Case | Proves |
|---|---|---|
| 7 | 25 headless clients, staggered joins | Clause 2.3. **No `max_clients` exists in code**; this is untested and unbounded |
| 8 | Two drivers, one rover, possession handoff | The 1–2 per team model |
| 9 | Score emitted on client A visible to instructor | It is **not** — `TelemetryEvent` never enters `lunco-networking`. Confirms the scoreboard must be built or dropped |

Case 1 is the keystone: it unblocks the time budget, which unblocks scoring,
which is the only thing distinguishing the three tiers that clause 1.2 asks for.

---

## 9. Planning a mission in-engine — what it would take

Distinct from §3, which is the *remote-sensing team* planning in QGIS. This is
the engine doing it from the same GeoTIFF. **Not proposed for this school** — the
remote-sensing section *is* the planner, and that is the exercise. Recorded
because the gap is small and keeps being rediscovered.

Every kernel exists. What is missing is that they are not **queryable**:

| Need | State |
|---|---|
| Raster ↔ scene mapping at runtime | **Missing** — `docs/architecture/57-dem-georeferencing.md`; today it is split across `metadata.yaml` and USD and the raster carries none of it |
| Height at an arbitrary point | **Exists** — `TerrainHeight`, analytic, answers anywhere on the crop |
| Slope at a point / along a segment, **with baseline** | **Render view only** — `derive.rs:317`: "Hazard is now a *view*, not baked data". No query returns it |
| Sun visibility at a point | **Absent** — `los_hit` is the right kernel and the sun vector is authored; nothing sweeps one against the other |
| Link visibility from an **arbitrary** point to the mast | **Pairwise only** — `can_reach` works between existing entities; "would a rover standing *here* reach base?" is unaskable |
| Cost surface + planner | **Absent** |
| Execute a route | **Exists** — `SetAutopilotBehavior` / `BehaviorSpec::Patrol` |

So: three point-queries plus a planner. The three queries are each a thin wrapper
over a kernel that already runs.

**The one piece worth building for the school is the smallest**: walk a proposed
route, sample the worst grade, compare against the tier's slip limit. That is
clause 3.3's driver task, it needs only the slope query, and without it the
driver's "sanity check" is eyeballing a bead line.

## 10. UI/UX backlog

Ranked by value per hour. Everything above the line is authoring; everything below
needs Rust, which is why none of it happened for the school.

**Done 2026-07-18, no Rust:** hazard overlay in the lessons (`SetTerrainOverlay`
existed and no lesson used it) · live MET/score/roll readout via `hint()` ·
per-tier `cliff_deg` so the ground shows *this* rover's slip limit · route check
with a measured verdict.

### TODO — route line must DRAPE, not span

The route is drawn as beads only. `lunco-autopilot` mirrors
`AutopilotBehaviorSpec` onto the vessel in three places specifically so "the
UI / **path-line gizmo** can read the waypoints" (`lib.rs:1254`, `:1639`,
`:1693`) — that gizmo was never written. The only `linestrip` in the tree is
`cinematic.rs:136`, the camera-path preview.

**The line must follow the ground, not connect the waypoints.** A straight
segment between two waypoints 651 m apart cuts *through* the crater wall: it
would render underground for most of its length and, worse, would draw a path
that is not the path — the student would read a chord where the rover drives an
arc over relief. Drape it: sample `TerrainHeight` along each segment at a fixed
step (the survey's 4 m baseline is the natural choice, since that is the interval
everything else about this site is measured at) and emit a polyline through those
points, lifted a small constant above the surface so it does not z-fight.

`cinematic.rs:136` already proves the pattern; `TerrainHeight` answers anywhere
on the crop, collider or not. This is an afternoon, not a subsystem.

> Body curvature is a separate effect and is small here but not zero: over the
> 1 km scene the Moon's surface falls ≈0.29 m below a straight chord
> (`d²/2R`, R = 1737 km). Terrain relief dominates at this scale, so draping on
> the DEM subsumes it — but the same code at moonbase scale must not assume a
> flat datum.

### TODO — the rest, needs Rust

| Item | Why it matters | Note |
|---|---|---|
| **Overhead map view** | The real navigational gap: beads and a line still do not say *where you are relative to the crater and the hazard zones*. `13` calls this T2, "highest pedagogical value" | `slope_map` exists (`terrain-core/derive.rs:59`) and is unused by any UI |
| **Per-tier HUD arcs** | `rover_hud.rs` amber/red are fixed 20°/30° constants. Against our ladder that is *inverted*: the awful rover slips at 21.8° (barely amber) while the easy rover screams red at 30° with 22° of margin | The code invites the fix — "a rover that wants its own arcs should publish them". Needs the rover to author limits AND the HUD to read them |
| **Score aggregation** | `emit("SCORE")` fires a local in-process event; `TelemetryEvent` appears nowhere in `lunco-networking`, so a score never leaves the client that earned it | Blocks any leaderboard; instructor sees nothing today |
| **Tier variantSet on `/Traverse/Rover`** | `ss4`'s `tier` param moves the scoring but not the machine | USD authoring, not Rust — but it must not orphan `/Traverse/Rover/Comms` |

## 8. Recommended scope for 25 July

**Commit to:** the handoff pack (§3) sent this week · blockers 1–4 · V1 and V2 ·
validation cases 1–6 · a native build reaching 25 laptops (§5a).

**Stretch:** V3 · route-sanity-check lesson · case 7 (25-client load).

**Drop:** thermal · illumination/coverage rasters · terrain exporter · in-engine
planner (§9) · the T2 map view in `13_DRIVER_UI_DESIGN.md`.

**Settled 2026-07-18:** delivery is **native** (§5a) — web is not a fallback, and
the browser asset-streaming risk is off the table.

**Decide explicitly** (these are not technical calls):
- Earth radio-shadow vs the base mast (clause 3.2 deviation — already made in
  code, never ratified)
- **Topology.** `01 §6` decision 3 recommends per-team sessions; **no room or
  lobby concept exists in the codebase.** Either drop the recommendation and run
  one shared world, or accept net-new Rust in the final week
- **Language.** There is no i18n system at all — no framework, no locale field on
  `TutorialMeta`, and every shipped lesson is English. The participants are
  Russian-speaking. Either translate the lesson strings, or accept the friction
  and brief in Russian over English screens
- whether the instructor scoreboard ships, given scores do not currently leave
  the client that emits them (`TelemetryEvent` never enters `lunco-networking`)
- T0 driver UI yes/no — without it the tier ladder is invisible in play
  (`13 §0a`), and the ladder is the exercise

**Open:** clause 6, *"Simulation framing"*, has no agreed spec yet; `13_DRIVER_UI_DESIGN.md`
proposes one.
