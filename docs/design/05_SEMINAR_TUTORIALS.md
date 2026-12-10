# IKI Summer Space School — Seminar Tutorial Plan

**Prepared:** 2026-07-11 · **School:** ~25 Jul · **Companions:** the original brief (not published) ·
`01_FEASIBILITY_AND_ROADMAP.md` · `04_IMPLEMENTATION_PLAN.md`

The 2-hour **seminar is delivered as guided LuncoSim lessons**; the scored sim is the graded repeat.
This file is the tutorial list only (the *what* and *order*), not engine work. Content lives **in this
folder** (`summer_space_school/`); only core-engine essentials touch the workdir.

Two lesson kinds (both rhai): **coach tour** (Next/Back cards, always completable) and **objective
mission** (advances on real actions: possess, **distance-to-target** (`world_pos`+`arrived` — NOT
Sensor enter-zone, which the rover collider doesn't reliably trip), comms events). Copy is **English**.

---

## A. Seminar track — the event lessons (this folder)

Chained in order; a team that finishes S1→S6 is ready for the scored run. ⬢ = needs a roadmap build
item (author the lesson now against the planned interface; it runs once the item lands).

| # | Lesson | Kind | Teaches (task ref) | Assets it needs | Ready? |
|---|---|---|---|---|---|
| **S1** | **Moon Driving Basics** | mission | possess; throttle/steer/brake; camera; wheel slip on a gentle ramp (§5) | 1 rover + a flat plot with a ramp | ✅ now |
| **S2** | **Reading the Terrain** | coach tour | slope, sun-shadow, radio-shadow — *interpret before you drive*; the remote-sensing slope map (§3.3) | the event scene (rille/crater) | ✅ now (visual + live comms link readout); no raster needed |
| **S3** | **Slopes & Tip-Over** | mission | climb a borderline slope; why the "awful" rover tips; righting; the safe-slope limit (§5) | 3 rover variants; a sloped test bowl | ⬢ tip-over detector (P1.5) — variants ready |
| **S4** | **Follow the Route** | mission | the imported remote-sensing waypoints; reach the floor **POI** and return; sanity-check the route vs rover limits (§3.3) | event scene + waypoint markers | ⬢ route import (P0.3) |
| **S5** | **Radio-Shadow & Autonomy** | mission | driving into the floor drops the live Earth link (`comms.los`) → autopilot only; plan the traverse around it (§3.2) | event scene + comms antennas (DSN + rover [+relay]) | ⬢ comms terrain occlusion + `piloted`/autopilot gate (P1.4) — comms substrate ready |
| **S6** | **The Scored Run** | mission | the graded practice: objectives, run timer, penalties, scoreboard; 3 difficulty tiers = same scene + harder rover + stricter scoring (§1.2) | event scene + all rovers | ⬢ scoring rhai layer (P1.5) |
| **S7** | **Battery & Thermal** *(bonus)* | mission | energy budget; cool-in-shadow / overheat from sustained torque (§5 bonus) | rover + `Battery.mo` / `RoverThermal.mo` | ⬢ cosim wiring (P2) |
| **S8** | **Join a Team Session** | coach tour | connect to the server; possess your team's rover; what the instructor sees (§2) | any scene, networked | ✅ now |

**Buildable immediately (zero roadmap deps):** S1, S8, and the *variants* + *scene* that S2–S6 reuse.
The remaining S3–S7 lesson scripts get authored now against the planned verbs and simply light up when
the engine item lands — that is the "co-dev" choice.

---

## B. General product lessons (workdir sandbox — NOT event content)

These are ordinary product onboarding / new-feature intros. They help seminar attendees too but are
general, so they stay in the workdir `assets/tutorials/sandbox/`. Keep the existing spine
(`sandbox-intro → first-drive → build-scene → build-base → script-a-rover → inspect-sim → cosim`) and
add UI tours for features shipped since Bevy 0.19:

| # | Tour | New feature it introduces | Ready? |
|---|---|---|---|
| U1 | **Terrain Tools** | crater brush, dig/flatten, band-limited edit scaling | ✅ |
| U2 | **Object Builder** | canvas + USD mounting/snapping | ✅ |
| U3 | **Rhai Editor & REPL** | in-app script panel + live REPL + USD param hints | ✅ |
| U4 | **Save & Share** | SaveScenario (live rhai → USD attrs), share links | ✅ |
| U5 | **Inspector & Plots** | telemetry ports → plots, API readback (extend `inspect-sim`) | ✅ |

---

## C. Enabling essentials (workdir core — small, greenlight-gated)

Confirmed against the code, not assumed:
- **Anchor vocabulary is already data-driven.** `HelpAnchors::set(key, rect)` is called from panel
  render fns; the main regions resolve today (`panel.center`, `panel.side_browser`,
  `panel.right_inspector`, `panel.bottom`). Fine-grained tours (a specific tab, the gizmo) need the
  relevant panel to publish its rect under a stable key — a **one-line `.set()` per widget**, not a new
  system. Author U-tours against the four existing anchors first; add widget anchors only where a tour
  points at something without one.
- **`world_up(gid)` rhai host fn** (~5 lines) — only if S3's tip-over detector is done in pure rhai.
  Avoidable via a cosim orientation port. **Do not write until S3 build is greenlit.**
- **External-content loading** — how the app discovers this folder's lessons/scenes without copying
  them into the workdir. Options (pick at wiring time, all keep content here):
  1. **Symlink** `assets/tutorials/school → summer_space_school/tutorials` + one
     `TutorialPlugin{app:"school"}` registration line. Zero new subsystem.
  2. **`--content-dir <path>` CLI** that registers an extra asset source + scans its manifest. Cleaner,
     but net-new Rust — only if we want it reusable beyond this event.
  Recommend (1) for the event; (2) later if external content becomes a product feature.

---

## D. What to build first
1. Scaffold this folder: `space-school-twin/terrain/` (DEM or crater scene), `rovers/` (easy/medium/awful `.usda`),
   `scenarios/` (scored-run rhai), `tutorials/` (S1–S8 + `tutorials.json`), `models/` (`.mo` bonuses).
2. Author **S1 + S8** (run today) and the **3 rover variants** (S3/S6 reuse them).
3. Author **S2–S6 scripts against the planned interfaces**; mark each `// NEEDS: <roadmap item>`.
4. Wire loading via the symlink + one plugin line (greenlight), playtest S1/S8, screenshot.
5. General U1–U5 tours land in the workdir spine in parallel (independent of the event).
