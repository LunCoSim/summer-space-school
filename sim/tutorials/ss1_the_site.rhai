fn simulation_dependencies(me, ctx) {
    let root = find_path("/Traverse");
    let rover=find_path("/Traverse/Rover");
    let reads = [root,rover];
    for part in vessel_descendants(rover) {reads.push(part);}
    // Name the stage entities a lesson reads: the whole stage is far larger
    // than one vessel_descendants walk admits.
    for path in ["/Traverse/Base", "/Traverse/POI"] { reads.push(find_path(path)); }
    for part in vessel_descendants(find_path("/Traverse/Route")) { reads.push(part); }
    #{modelica_entities: [find_path("/Traverse/Rover"), find_path("/Traverse/Rover/Electrical")],
      entity_reads: reads, entity_writes: [find_path("/Traverse/Rover")],
      query_reads: ["TerrainHeight", "Links"], required_inputs: []}
}

//! SS1 — The Site (Space School track).
//!
//! The mission briefing. A coach tour over the event traverse that frames the
//! specific task the teams run: cross the mare from the NW corner, get DOWN into
//! a real 46.2 m crater, reach the point of interest on its floor, and get back
//! OUT — on real Apollo 15 relief, watching your grade. Sets up the three lessons
//! that follow (route, radio-shadow, the scored run).
//!
//! ── Every geographic claim below is checked against the shipped crop ─────────
//! ── Canonical numbers: docs/SURVEY.md. All slopes at a 4 m baseline. ──────────────
//!
//! Site: center 26.0371 N / 3.6584 E, 1 km window (§3.2's "Size 1000×1000
//! metres"), 100% real LROC NAC DTM — no synthetic relief anywhere.
//!   * Rover starts at XZ (-380, -380). With North = −Z that IS the NW corner.
//!   * The POI at XZ (150, 2) is the crater FLOOR, y = -1967.26 — 46.2 m BELOW the
//!     median rim (§3.2: "at the bottom of the rille"). Getting out again is the task.
//!   * Ways out run 20.3° (SSW radial, 199°) to 31.1° (N sector); the worst
//!     individual line is 39.9° (336° NNW). The naive straight NW→POI line is
//!     25.5°. That spread is the whole exercise.
//!   * Scene-wide: p50 5.0°, p90 16.0°, 88.5% ≤15° — a kind plain, one unkind hole.
//!
//! ⚠ THE RADIO LINK IS TO THE BASE MAST, NOT TO EARTH — AND THAT IS DELIBERATE.
//! The Moon is tidally locked, so Earth's elevation is fixed by LATITUDE alone
//! (≈ 90° − angular distance from the sub-Earth point at 0,0). At 26.04 N that is
//! **≈63.7°** — nearly overhead. Cutting a 63° sight-line from 100 m away needs
//! ~200 m of relief ABOVE the antenna; the whole crop holds 89 m across 1 km. So
//! terrain can never shadow Earth here, in any window, at any epoch (libration is
//! only ±8°) — this is Apollo 15's LATITUDE, not this crater's fault.
//! So the link home is `/Traverse/Base`, a 10.6 m comms mast on the NW plain: from
//! the crater floor its sight line passes ~36 m BELOW the rim, and the shadow is
//! real, DEM-computed, and recovers on the climb out. The card below now describes
//! THAT. If you ever move this lesson to a polar site (MALAPERT02, −85.4°, Earth at
//! 4.3° — its real engineering fame is this exact effect), an Earth endpoint
//! becomes honest too; here it would not be. See ss3_radio_shadow.rhai.

fn steps() {
    [
        #{ anchor: "",                title: "Your mission",        body: "This is the site your team will be scored on — real Apollo 15 ground, from the LROC survey. The job is simple to state and hard to do: from the NW corner, reach the Point of Interest on the crater floor, and return — without tipping, without stalling on a slope, and inside your rover's limits." },
        #{ anchor: "panel.center",    title: "Start and goal",      body: "You start in the NW corner, on open mare. The POI marker sits near the middle of the scene, on the floor of a real impact crater 46 m below the plain. A full run is down there AND back out — returning is half the score, and it is the half the crater takes from you." },
        #{ anchor: "panel.center",    title: "The hazard: slope",   body: "The plain is kind — 88% of this scene is under 15°. The crater is not. Grade is what ends runs: too steep and you either tip or your motors stall halfway up. The hazard overlay is now ON: red ground is past your rover's slip limit. Orbit the crater and look before you read the next card — where would YOU go in?" },
        #{ anchor: "panel.center",    title: "The hazard: the wall", body: "You have seen it: the crater does not have one slope, it has many. The gentlest way in is 20.3° on the SSW radial (bearing 199°). The steep side is N — 31.1°, with one NNW line at 39.9°. Drive straight at the crater from your start and you get 25.5°, survivable-looking and the wrong answer on the lower tiers. Which bearing you enter on decides whether you come out." },
        #{ anchor: "panel.center",    title: "The hazard: shadow",   body: "The sun is low from the ESE, so the crater's own east wall throws its floor into deep shadow — exactly where you are going. Hard to see into; and in the bonus rounds, cold and battery-hungry. Note where the shade lies — light is a resource here, not scenery." },
        #{ anchor: "panel.center",    title: "The hazard: radio",    body: "Your link home is the base mast on the surface. Radio does not bend over a rim: drive onto the crater floor and the wall cuts the line, and there you cannot tele-operate — the rover runs autonomously until it climbs back into view. Knowing where you lose the link, and planning for it, is part of the job." },
        #{ anchor: "",                title: "What comes next",     body: "Next you'll: check the remote-sensing team's route against your rover and accept or reject it; fly it to the POI and back; handle the radio-shadow hand-off to autonomy; then put it together in the scored run. Let's go." },
    ]
}

fn show(s, i) {
    let step = s[i];
    coach(i, s.len(), step.anchor, step.title, step.body);
}

// Card index that turns the hazard overlay on — "The hazard: slope".
//
// The overlay is the remote-sensing slope map, rendered on the ground the student is looking
// at. It exists in the engine already (`SetTerrainOverlay`) and no lesson used it,
// so the one exercise about reading terrain was delivered entirely as prose.
const OVERLAY_CARD = 2;

fn overlay(on) {
    if on {
        // `cliff_deg` is THIS rover's slip limit, derived from its authored tire —
        // so red ground means "past what this machine holds", not a generic
        // steepness, and retuning the tire moves the paint with no edit here.
        //
        // REFUSE rather than substitute. If the wheels have not loaded, `slip_limit`
        // answers `()`; painting a stand-in number here would teach the student a
        // threshold this rover never had, and say nothing about it. Better a bare
        // slope they are told about than a confident wrong colour.
        let cliff = slip_limit(find("/Traverse/Rover"));
        if cliff == () {
            notify_kind("Could not read the rover's tires — slope paint is off for now. Page back and forward once the rover has loaded.", "warn");
            return;
        }
        cmd("SetTerrainOverlay", #{ enabled: true, safe_deg: 15.0, cliff_deg: cliff, opacity: 0.45 });
    } else {
        cmd("SetTerrainOverlay", #{ enabled: false });
    }
}

fn on_start(me,ctx) {
    emit("school.lesson.started","TheSite");
    // PINNED to Apollo 15 — every card below quotes Hadley's own numbers (the
    // 46.2 m crater, the 20.3° SSW radial on 199°, the low ESE sun). The plain
    // `traverse.usda` is multi-site and its `terrain` variant can be switched
    // by anyone, which would leave this narration describing ground that is
    // not there. The wrapper references the scene and selects the site.
    // The launcher requests this lesson's world through RunScenarioAsset before
    // this hook runs; this script only owns the lesson presentation and policy.
    this.i = 0;
    // Start clean: the first two cards are about the mission, not the terrain, and
    // an overlay already on would give away the answer the student should find.
    overlay(false);
    // No ordinal here: the lesson's position lives in `catalog.json` alone, so
    // inserting or reordering a lesson cannot leave a stale "1/4" behind.
    notify_kind("Space School · The Site", "info");
    show(steps(), 0);
}

// Leave nothing behind. The overlay is global render state, so a student who quits
// mid-tour would otherwise carry a red crater into every later lesson — including
// the scored run, which sets its own threshold per tier.
fn on_stop(me,ctx) {
    overlay(false);
}

fn on_event(me,evt,ctx) {
    let s = steps();
    if evt.name == "cmd:GuidedNext" { this.i += 1; }
    else if evt.name == "cmd:GuidedBack" { if this.i > 0 { this.i -= 1; } }
    else if evt.name == "cmd:GuidedSkip" { this.i = s.len(); }
    else { return; }

    // Reveal on arrival at the slope card, and hide again if they page back before
    // it — the discovery only works if the ground is bare until they are asked to look.
    overlay(this.i >= global::OVERLAY_CARD);

    if this.i >= s.len() {
        overlay(false);
        end_tour();
        notify_kind("Briefed — on to the route", "success");
        emit("MISSION_COMPLETE", 0);
    } else {
        show(s, this.i);
    }
}
