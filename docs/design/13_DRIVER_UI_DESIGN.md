# 13 — Driver UI/UX Design

**Status:** design proposal, plan-only. Written 2026-07-17, for the 18-Jul scope decision. School ≈ 25-Jul (8 days).
**Fills:** the original brief's §6 "Simulation framing", which had no detailed spec; this doc proposes one.
**Supersedes:** the scattered UI line-items in `01 §2/§3.9` and `06_CORE_FEATURES.md §5` (route line, timer widget, scoreboard), which are listed there as "polish" with no design.

---

## 0. The two findings that shape everything

**(a) The instrument cluster is where the rover tier becomes legible.**
`SURVEY.md` sets the difficulty ladder with two per-rover numbers: slip limit `atan(μ)` (52.4° / 26.6° / 21.8°) and tip limit `atan(half_track / com_height)`. Today a student who flips the Hauler learns *"it flipped"*, not *"I exceeded a 21.8° limit that the Explorer LT does not have."* The scene, the route, and the tiers are all built; **the difficulty is invisible.** One gauge with a per-rover red arc turns the whole ladder from arithmetic into something a driver can see coming. This is the highest-value pixel in the workshop and it is nearly free — every input port exists.

**(b) The connectivity display has nothing to display at this site.**
`ss3_radio_shadow.rhai` already establishes it: at 26.0371 °N, Earth sits ≈63.7° up. Blocking that from 100 m needs ~200 m of relief above the antenna; the crater is 46.2 m deep. The link never drops. A connectivity panel built for `traverse.usda` as it stands would be a green light that is *always* green, next to coach text narrating a blackout — i.e. it would actively teach a falsehood. **Connectivity UI is blocked on a scene decision, not on UI work.** See §6 for the three ways out.

---

## 1. What we have (verified in code, 2026-07-17)

Everything below is wired unless marked.

| Need | Status | Anchor |
|---|---|---|
| Panel system, perspectives | ✅ `register_panel` / `register_perspective` | `lunco-workbench/src/panel.rs:110`, `lib.rs:2013` |
| Closest thing to a cockpit | ✅ `CommandDeck` — possess/release, autopilot engage, read-only route list | `lunco-sandbox-edit/src/ui/command_deck.rs:118` |
| Telemetry panel | ✅ `AvatarStatusPanel`, titled "Telemetry" — already shows lat/lon/alt for *anchored* entities | `lunco-avatar/src/ui/mod.rs:91` |
| Rover state ports | ✅ 32 AvianGroup ports: `roll`/`pitch`/`yaw`, `quat_*`, `angvel_*`, `velocity_*`, `height`, `mass`, `com_*` | `lunco-cosim/src/avian.rs:76` |
| Possession signal | ✅ `piloted` port (1.0 iff owned) | `lunco-cosim/src/ports.rs:317` |
| Chase camera | ✅ `SpringArmCamera`, authored `lunco:cameraFollow="heading"` | `lunco-avatar/src/lib.rs:205`, `assets/vessels/control_profiles.usda:23` |
| Driving | ✅ two-stage: `keybindings.json` → `UserIntent` → `ControlBinding` → `throttle`/`steer`/`brake` ports | `lunco-controller/src/lib.rs:543` |
| Waypoint authoring | ✅ Ctrl+LMB in viewport → `ApplyUsdOp` ⇒ journaled, undoable, saved, replicated | `checkpoint_click.rs:6-19` |
| Waypoint overlay | ✅ screen-space egui markers, distance-sized, green when selected | `checkpoint_click.rs:835` |
| Autopilot commands | ✅ `EngageAutopilot` / `Disengage` / `SetAutopilotBehavior` / `ClearPatrol` | `lunco-autopilot/src/lib.rs:1592+` |
| Link kernel | ✅ range/elevation/body-occlusion/**live terrain occlusion**/occluder OBB; `link.aos`/`link.los`; per-peer `range_m`, `elevation_deg`, **`light_time_s`** | `lunco-celestial/src/link.rs` |
| Link 3D viz | ✅ green/red lines in-world, `ToggleLinkViz` | `lunco-render-bevy/src/link_viz.rs` |
| Link routing | ✅ rhai BFS: `can_reach(rover, "earth")`, `link_path` | `assets/scripting/prelude/links.rhai` |
| HUD text surface | ✅ `hint()`, `objectives_hud()`, `spotlight()`, `coach()`, `notify_kind()` | `assets/scripting/prelude/hud.rhai` |
| Objectives/scoring | ✅ pure rhai (`mission.rhai` + `ss4_scored_run.rhai`), `emit("SCORE", n)` | — |
| Plot widget | ✅ `time_series_plot(ui, id, &[ChartSeries])` — but only Modelica uses it | `lunco-ui/src/diagrams/time_series.rs:51` |
| Geodetic math | ✅ `body_fixed_to_geodetic`, `body_rotation` (IAU), `LocalTangentFrame` (ENU) | `lunco-celestial/src/geo.rs:116/77/130` |
| Site frame pins world origin to a geodetic point | ✅ `world = R·(solar − p_site)`, ENU-aligned | `lunco-celestial/src/placement.rs:73` |

**Gaps, precisely:**

1. **No rover lat/lon.** `body_fixed_to_geodetic` has *zero production callers* — tests only. The conversion is a 3-call compose of tested functions (§3.1), ~10 lines. Not new math.
2. **No `speed` port** — derive from `velocity_x/y/z`.
3. **No tilt/limit gauge, no mission clock widget, no scoreboard, no map view.**
4. **No connectivity panel.** Zero `LinkState`/`link.aos` refs in any UI crate.
5. **`query("Links")` is lossy for a panel** — up-links only, no `elevation_deg`, no `connected` flag (`queries.rs:281-291`). A panel needs `LinkState` per entity (it is `Reflect`, so this works).
6. **`PanelSlot::Floating` is declared but unimplemented** ("placeholder", `panel.rs:62`). Every floating HUD today is a raw `egui::Area` — the pattern used by `view_mode.rs:47`, `draw_notifications`, `draw_waypoint_overlay`. **Follow that pattern; do not implement `Floating`.**
7. **Datum is 1737.0 km, not the IAU mean 1737.4 km** (`registry.rs:178`) — a flat ~400 m bias in any height-above-datum readout. Decide before printing a number to students.
8. **`TerrainGeoref` is write-only** (`georef.rs:21`, no readers; header says lat/lon↔XZ reprojection is deferred). **Do not build on it** — the site-frame path (§3.1) reaches the same answer through tested code.

---

## 2. Design principles

**From real mission ops** (what makes it *realistic*):
- **Two frames, always both.** MER/MSL ops ran site frame + rover frame simultaneously; nobody navigated in lat/lon alone. Our teams get a remote-sensing map in site metres and a mission brief in selenographic degrees — so show both, labelled, never one silently converted into the other.
- **AOS/LOS, RTLT.** Standard DSN vocabulary. `light_time_s` is already per-peer in `LinkPeer`.
- **Plan, then execute.** MER's "blind drive vs autonav" is exactly our manual drive vs `EngageAutopilot`. Same distinction, same words.
- **Limits are published, not discovered.** Flight rules exist *before* the drive. The tilt gauge shows the red arc from the start.
- **Lunokhod is the direct ancestor** and the honest reference: its crew drove on roll/pitch indicators, heading, odometer, motor current, and a slow TV picture. That instrument list is almost exactly what our ports expose — and it operationally topped out ~32° (45° auto-brake), which brackets our 20–40° walls. Cite it in the UI copy; it earns the realism for free.

**From KSP** (what makes it *usable*):
- **One glanceable instrument** answering "where am I pointing and am I about to die" — the navball. Ours is the tilt/attitude gauge.
- **Map view ⇄ flight view**, same world, one key. Ours is Tab → the remote-sensing slope map.
- **Maneuver nodes** = plan visibly, commit deliberately. Ours are waypoints (already USD prims with a gizmo).
- **Resources always visible**, never in a submenu.
- **Instant retry.** F9 ⇒ `RestartScene`. Students will flip the Hauler; make that a 2-second lesson, not a 2-minute reload.

**Non-negotiable:** the UI must not lie. If the link cannot drop at this site, no UI shall imply it can (§0b).

---

## 3. The design

One new perspective, **`rover_drive`** (joining `sandbox_view` and `rover_build`). Boots as the school default.

```
┌──────────────────────────────────────────────────────────────────┐
│              MET 00:04:17   ·   SCORE 100   ·   [Tier: Standard] │  ← clock pill (egui::Area, CENTER_TOP)
│                                                                  │
│                                                                  │
│                     3D viewport (spring-arm chase)               │
│                     waypoint markers overlaid (exists)           │
│                                                                  │
│ ┌───────────────┐                              ┌───────────────┐ │
│ │ LINK          │                              │ NAV           │ │
│ │ ● EARTH  AOS  │                              │ 26.0371 °N    │ │
│ │   RTLT 2.56 s │                              │  3.6584 °E    │ │
│ │   el 63.7°    │                              │ −1921.4 m     │ │
│ │   1 hop       │                              │ ───────────── │ │
│ │               │                              │ site XZ       │ │
│ │ ○ RELAY  LOS  │                              │ −380, −380 m  │ │
│ │   out of rng  │                              │ hdg 118°      │ │
│ └───────────────┘                              │ ───────────── │ │
│                                                │ WP 3 of 5     │ │
│                  ┌──────────────┐              │ 412 m @ 199°  │ │
│                  │   ATTITUDE   │              │ xtrack 6 m    │ │
│                  │   roll  −4°  │              └───────────────┘ │
│                  │   pitch −19° │                                │
│                  │  [tilt arc]  │   ← RED past this rover's      │
│                  │   slope 20°  │      tip limit                 │
│                  │  ▮▮▮▮▯ 0.7   │      throttle                  │
│                  │  spd 0.9 m/s │                                │
│                  └──────────────┘                                │
└──────────────────────────────────────────────────────────────────┘
                    Tab → MAP VIEW (slope raster + route + rover)
```

### 3.1 NAV panel — the coordinate question

**What coordinate system do we use? Answer: two, both labelled, and here is the standard.**

**Primary (mission-realistic): selenographic**, IAU/WGCCRE mean-Earth/polar-axis frame, **east-positive longitude**, height above a **spherical datum**. This is what `geo.rs` already implements — `Geodetic { lat_deg, lon_deg, height_m }` (`geo.rs:34`), spherical by design (`geo.rs:18`), no ellipsoid. It matches how LROC products and the customer's Apollo-15 framing are expressed.

**Secondary (operational): site-local ENU metres** — East +X, Up +Y, North −Z (`geo.rs:130`). This is the frame the remote-sensing map, `SURVEY.md`, the route waypoints `[[-380,-380] … [150,2]]`, and every measured slope are already in. **This is the frame teams will actually navigate in.** Showing it is not a convenience — it is the frame of the deliverable they were handed.

The composition (all tested calls, no new math):

```
solar = solar_tangent_frame(desc, site_geo, body_center, jd).to_frame(rover_world)
fixed = body_rotation(desc, jd).inverse() * (solar − body_center)
geo   = body_fixed_to_geodetic(fixed, desc.radius_m)     // lat, lon, AND height_m
```

`.inverse()` in this pattern is already used at `placement.rs:381` and `trajectories.rs:542`. Wrap as **one helper `world_to_geodetic(world_pos, jd) -> Geodetic`** in `lunco-celestial`. Height comes out of the same call (`geo.rs:123` returns `r − radius_m`) — so **do not** build the `anchor_height_m + oracle + curvature` path; one call, one datum, no drift between the two numbers.

⚠️ **Decide the datum first** (§1 gap 7). 1737.0 vs 1737.4 km is a 400 m shift in every altitude on screen. `SURVEY.md` heights (≈ −1918 on the plain, −1967.24 crater floor) are *absolute body datum* as the engine reports it — the readout must agree with `SURVEY.md` or students will see two different "elevations" for the same rock. **Recommendation: keep 1737.0 (match the engine and SURVEY.md), and say "height above 1737.0 km sphere" in the UI.** Changing the constant late is a bigger risk than an unusual datum, and the label makes it honest.

⚠️ **A plain rover is not pose-tracked.** `SolarFramePose` is only computed for entities with `GeodeticAnchor`/`KeplerOrbit`/`LinkNode`/`SolarTracked` (`pose.rs:65-71`). Either author `lunco:solarTracked` on the rover prim (zero Rust — and it likely already has `lunco:linkNode` for the comms lesson, which tracks it anyway) or resolve on demand in the panel.

Also in NAV: **heading** (from `yaw`), **next waypoint bearing + range**, **cross-track error** from the planned leg. Cross-track is the number that makes "the map is the mission" concrete for the Hauler tier — drift off the 199° radial and you are on a 26° wall.

### 3.2 ATTITUDE cluster — the navball analogue, and the point of the whole design

Reads `roll`, `pitch` (ports exist), plus terrain slope under the rover.

- **Tilt arc** with a **per-rover red zone at `atan(half_track / com_height)`** and an **amber zone at `atan(μ)`** (slip). Both numbers are already per-tier in `SURVEY.md`; both derive from authored USD attrs (`com_*` and `mass` are even live ports). Same gauge, three different red arcs — **this is the difficulty ladder, rendered.**
- **Speed** — derive `sqrt(vx²+vy²+vz²)`; there is no `speed` port.
- **Throttle/steer bars** — echo the commanded ports, so a student can see the Hauler saturating.
- Optional: **motor current / draw** (Lunokhod had it; pairs with the P2 battery bonus).

### 3.3 LINK panel — see §6 first

Per-peer rows from `LinkState` (`Reflect`, readable): **AOS/LOS**, `range_m`, `elevation_deg`, **RTLT = 2 × light_time_s**. Route to Earth via `can_reach(rover, "earth")` + `link_path` (`links.rhai`). Colour matches the existing 3D `link_viz` (green up / faded red down) so the panel and the world agree.

`link.aos`/`link.los` already fire on transition edges (`link.rs:458-463`) → drive a toast via the existing `notify_kind`, no new plumbing.

**Do not build this panel until the site question (§6) is settled.**

### 3.4 MAP VIEW (Tab) — the pedagogical bridge

Top-down orthographic: **slope raster** (`slope_map`, `terrain-core/derive.rs:59`) + **planned route** + **rover position + trail** + **waypoints**.

This is the piece that closes the loop the *customer actually asked for*: remote-sensing analyses slope → proposes a route → drivers "check for sanity" and drive it. Right now the drivers have no way to see the remote-sensing artefact in-sim; they'd be handed a QGIS PNG on a second screen. Putting the slope map behind Tab is what makes the two sections one exercise.

Cheapest honest version: **remote-sensing exports a PNG; we display it as an egui image with a rover dot and route polyline drawn over it**, using the `SURVEY.md` grid→scene mapping (`x=(col−W/2)·1.9570`, north = −Z) which is validated to **rms 0.33 m** against live engine probes. No terrain-crate work, no `directional_shadow_map`, no DEM export command — all three of which the docs say **do not build**.

### 3.5 Clock / score pill

`elapsed_seconds()` exists; `emit("SCORE", n)` exists. Follow `view_mode.rs:47` (`egui::Area`, CENTER_TOP). Label it **MET** (mission elapsed time) — standard, and free realism.

⚠️ **Scoring is currently broken and no UI fixes it.** `ss4_scored_run.rhai` flags it itself: `TIME_BUDGET = 150 s` against a **2.7 km round trip** ⇒ the time bonus floors at 0 ⇒ **all three tiers score identically.** Displaying that faithfully just shows every team the same number. **Re-time against a real run before the pill means anything** — which needs §7.

---

## 4. What is Rust vs authored

Per `08_MODELING_ARCHITECTURE.md`'s rule and `feedback_less_rust_more_dynamic_registries`:

**Rust (small, generic, reusable — nothing domain-tagged):**
1. `world_to_geodetic()` helper in `lunco-celestial` — compose of existing calls. **Generic; not "rover".**
2. The panels themselves (egui is Rust). Keep them **pure readers over a view-model**, per `PanelCtx`'s deliberate narrowing (`panel.rs:93-108`) — derivation goes in a `ViewModelSet` producer, mutation via `defer()`.
3. Nothing else. No new commands, no new ports, no new schema.

**Authored (USD/rhai):**
- `lunco:solarTracked` on rover prims (one attr).
- Tier limits (`μ`, CoM, track) — already authored USD attrs; the gauge *reads* them, it does not hardcode them.
- Objectives/score/timer logic — already rhai.
- Coach copy — already rhai.

**Explicitly not building** (docs already say so; this design does not resurrect them): route `BasisCurves` renderer, DEM export command, rille primitive, `directional_shadow_map`, `PanelSlot::Floating`, a scoring engine primitive.

---

## 5. Scope tiers — for the 18-Jul decision

Estimates are coarse and assume the panels are readers over view-models.

**T0 — the ladder becomes visible (~1.5–2 d). Recommended floor.**
- ATTITUDE cluster with per-tier tilt/slip arcs + speed + throttle echo.
- MET/score pill.
- Boot into a `rover_drive` perspective.
*Without this the three rovers are indistinguishable in play and the entire tier design is invisible. This is the single best return in the doc.*

**T1 — navigation (~1.5–2 d).**
- `world_to_geodetic` + NAV panel (selenographic + site ENU + heading).
- Next-waypoint bearing/range + cross-track.
*Makes "check the route for sanity" an actual in-sim act.*

**T2 — the map (~2–3 d).**
- Tab map view: remote-sensing PNG + route + rover dot + trail.
*Highest pedagogical value; joins the two sections. Cheapest version needs no terrain work.*

**T3 — connectivity (~1–1.5 d, BLOCKED on §6).**
- LINK panel + AOS/LOS toasts + RTLT.
*Do not start until the site decision lands.*

**T4 — polish / bonus.**
- Instructor scoreboard = static HTML/JS off the HTTP API (`01 §3.9`, no Rust).
- Battery/thermal gauges (P2 bonus, needs the `.mo` consumers).
- Signal-delay driving (see below).

**Deliberate omission worth flagging: signal-delay teleop.** `light_time_s` is per-peer already, and 2.6 s RTLT is *the* authentic Lunokhod experience — the single most evocative realism feature available to us. It is also a driving-feel change 8 days out, on a route never driven end to end, with a scoring system that can't yet distinguish tiers. **Recommend: design it, don't ship it for this school.**

---

## 6. The site decision (blocks T3, and it is not a UI decision)

At 26 °N the Earth link cannot drop. Three options:

1. **Move the site to a polar/near-limb location** (e.g. MALAPERT02, −85.4°, Earth at 4.3°, where 7.5 m of relief blocks it — already identified in `ss3_radio_shadow.rhai`). Buys a *real* radio shadow. Costs: re-survey ⇒ **re-derive the entire rover ladder** (`SURVEY.md`: "Re-survey ⇒ re-check these three numbers, or the ladder goes decorative again"), re-time the route, re-author the scene. **Not viable in 8 days.**
2. **Keep the site; retire the radio-shadow lesson.** Fix the SS1/SS3 coach text so nothing narrates a blackout. Ship T3 as an honest *link-health* readout (AOS, elevation, RTLT — all true and all interesting) with no blackout mechanic. Optionally add a **relay-based** blackout that *is* geometrically real (a relay sat with pass windows via `KeplerOrbit` — the kernel already handles orbit endpoints).
3. **Keep the site; make the blackout an authored fiction** — an explicit `LinkOccluder` box (`lunco:occluder`, `link.rs:139`) in the crater. It's a one-attr scene edit and the kernel already honours OBB occluders live. It is a *stated* game rule, not a physics claim.

**Recommendation: (2), plus (3) only if the blackout lesson is contractually required** — and if so, label it in the coach copy as a scenario constraint, not lunar geometry. Option 1 is right and too late.

---

## 7. Risks

| Risk | Note |
|---|---|
| **The traverse has never been driven end to end** | `TERRAIN_REPORT.md` open item #1. Tier numbers are `atan(μ)` arithmetic, not measured. **The tilt gauge's red arcs are only as true as this.** One real drive per tier validates the gauge, the budget, and the ladder at once — do it before or alongside T0. |
| **TIME_BUDGET stale** ⇒ tiers score identically | Re-time from the drive above. No UI fixes it. |
| **Datum 1737.0 vs 1737.4** | Decide before any altitude reaches a student (§3.1). |
| **SS1 coach card quotes "WSW 34°"** | Wrong per `SURVEY.md` (WSW is 22.2°, an *easy* way; steep is N/NNW). A map view (T2) makes the contradiction visible to students. Fix the copy with T2. |
| **25-client scale never tested** | Orthogonal to UI, still open. Per-team sessions sidestep. |
| **wasm clients skip long-shadow bake** | Prefer native for drivers; browser for spectating (`01 §6.3`). |
| **`query("Links")` lossy** | Panel must read `LinkState` per entity, not the provider. Known, cheap. |

---

## 8. Recommendation in one line

**Take T0 + T1 + T2, settle §6 as option (2), drive the route end to end this week, and re-time the budget.** That delivers a driver experience where the rover tier is visible, the position is real and dual-framed, and the remote-sensing map is in the cockpit — which is exactly the exercise the customer specified — without a single new command, port, or schema.
