# Placement Analysis — what moves to core, and the two-tutorial structure

**Prepared:** 2026-07-11 · Supersedes the symlink idea in `05_SEMINAR_TUTORIALS.md §C`.

Decision from the user: **no symlinks.** Instead, move what is genuinely general into **core**
(the workdir product), and keep only truly event-bespoke *data* external. Ship **two tutorials:
Basic (general) → Space School (event-specific).**

---

## 1. The principle

A tutorial's **scripts, generic scenes and reusable assets are product content** — they belong in
core, where every user gets them and there's no loading trick. Only **heavy, event-bespoke data** (the
real DEM terrain, the remote-sensing route exports) is worth keeping external, and that already has a first-class,
symlink-free loading path: the **external-twin / dem-layer site** (proven by moonbase's
`connecting_ridge`). So the split is not "event stuff vs main" — it's **"lightweight reusable content →
core" vs "bulky bespoke data → external twin."**

---

## 2. Placement table

| Item | General or event? | Home | Note |
|---|---|---|---|
| Rover variants `rover_{easy,medium,awful}` | General teaching assets | **CORE** `assets/vessels/rovers/variants/` | reusable well beyond IKI |
| Driving-basics scene (flat + ramp) | General | **CORE** `assets/tutorials/basic/` | tiny primitive scene |
| Generic traverse scene (placeholder relief) | General | **CORE** `assets/tutorials/school/` | layout only; real relief comes from the twin |
| Basic lessons (drive / read / tip-over / join) | General onboarding | **CORE** `assets/tutorials/basic/` | the **Basic** tutorial |
| Space-School lessons (site / route / radio-shadow / scored run) | Event-specific but lightweight rhai | **CORE** `assets/tutorials/school/` | the **Space School** tutorial; parameterised, small |
| **Real DEM terrain** (offline float32 GeoTIFF + `metadata.yaml`) | Event data, heavy | **EXTERNAL** `summer_space_school/sim/terrain/<site>/` | loaded as a dem-layer twin, moonbase-style — no symlink |
| remote-sensing route exports (CSV/GeoJSON) | Event data | **EXTERNAL** `summer_space_school/sim/routes/` | imported at runtime |
| Planning docs (00–06) | Meta | **EXTERNAL** | stay here |

**Net:** the `summer_space_school/` folder keeps the **docs + the bulky DEM/route data**; everything
that is a *tutorial* moves into the workdir as one of the two tracks. No symlink, no `--content-dir`.

---

## 3. What (if anything) becomes a core *feature*

Analysing the ⬢ roadmap items for "is this a reusable core feature, or event-only content?":

| ⬢ item | Reusable? | Verdict |
|---|---|---|
| `world_up(gid)` rhai host fn (tip-over) | Yes — any tilt/rollover logic wants it | **CORE**, ~5 lines. The one clear engine add. Mirrors `world_forward`. |
| Route import CSV/GeoJSON → waypoints | Yes — any mission wants imported routes | **CORE** small importer *or* pure-rhai coord array. Recommend a tiny core importer; rhai array works day-1. |
| Scoring (points / penalties / timer) | Yes, but expressible in rhai | **rhai** in the Space-School script; promote shared `score()/penalty()` prelude helpers to core only if a second app needs them. |
| Radio-shadow autonomy | The `piloted` gate is **already core** | **Compose** existing: author a zone in the scene + rhai forces `piloted=false`. No new feature. |
| DEM crater/rille relief | Offline data | **EXTERNAL data**, not code. The `Craters` modifier already exists if we ever author in-engine. |
| Battery / thermal | modelica + cosim (already wired pattern) | **EXTERNAL `.mo`** + USD wiring; no new Rust. |

**Only genuine core-engine add: `world_up`** (and optionally a route importer). Everything else is
content or composition of existing systems. This keeps the workdir touch minimal and honest.

---

## 4. The two tutorials

### Basic (core, default first-run) — `assets/tutorials/basic/`
General product onboarding; every user benefits; zero event coupling.
- **B1 Moon Driving Basics** — possess, throttle/steer/brake, camera, ramp climb. ✅
- **B2 Reading the Terrain** — slope / sun-shadow / radio-shadow concepts (coach). ✅
- **B3 Slopes & Tip-Over** — climb a grade; why a top-heavy rover rolls; righting. ⬢ `world_up`
- **B4 Rover Variants** — feel Explorer LT vs Standard vs Hauler. ✅ (variants in core)
- **B5 Join a Team Session** — connect, possess, telemetry (coach). ✅
Chain: B1→B2→B3→B4→B5, and B5 `next` → the Space-School track's first lesson.

### Space School (core scripts, external data) — `assets/tutorials/school/`
Event-specific; lightweight scripts that load the external event twin for real relief.
- **SS1 The Site** — load the event twin (real DEM when baked, placeholder till then); read start/POI/hill/sun/Earth. ✅ (placeholder) / external DEM later
- **SS2 Follow the remote-sensing Route** — import the remote-sensing route; reach POI + return; validate vs rover. ⬢ route import (rhai array day-1)
- **SS3 Radio-Shadow & Autonomy** — floor drops the Earth link → autopilot only. compose `piloted`
- **SS4 The Scored Run** — objectives, timer, penalties, scoreboard; 3 difficulty tiers. rhai scoring (+`world_up` for tip penalty)

---

## 5. Migration of the slice already authored
The files under `summer_space_school/sim/` (3 rovers, 2 scenes, S1/S2/S8, manifest) were authored for
the symlink model. Under this split they **move into the workdir**:
- `space-school-twin/sim/rovers/*` → `assets/vessels/rovers/variants/`
- `space-school-twin/sim/scenes/driving_basics.usda` → `assets/tutorials/basic/`
- `space-school-twin/sim/scenes/traverse.usda` → `assets/tutorials/school/` (placeholder; DEM twin swaps in)
- `space-school-twin/sim/tutorials/s1,s2` → `assets/tutorials/basic/` (as B1, B2)
- `space-school-twin/sim/tutorials/s8` → `assets/tutorials/basic/` (as B5)
- fix `load_scene`/reference paths to the new core locations (drop the twin-mount assumption)
Keep in `summer_space_school/`: docs + (to come) the DEM terrain site + route exports.
