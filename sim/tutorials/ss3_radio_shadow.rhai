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

//! SS3 — Radio-Shadow & Autonomy (Space School track).
//!
//! The lesson: where terrain hides the BASE MAST, the link home drops. There the
//! team cannot tele-operate — the rover must run autonomously until it climbs
//! back into line of sight.
//!
//! ── The shadow is REAL, and so is the refusal ────────────────────────────────
//!
//! This script does not fake either half. It READS the live link graph
//! (`can_reach(radio, "base")` — real range/elevation/occlusion computed by the
//! generic link kernel, doc 49) and states what that MEANS for this mission:
//!
//!   1. the live link indicator backed by `LinkState`, and
//!   2. `SetControlPath` — "commands cannot reach this vessel", which
//!      `teleop_policy.rhai` (a `LunCoPolicy` prim in this twin's scene) turns into
//!      an actual refusal at the authorization gate.
//!
//! Nothing in Rust concludes "no link ⇒ no control": that is a mission's call, and a
//! store-and-forward mission would say otherwise. The kernel computes geometry, this
//! script decides meaning, the policy enforces it.
//!
//! ── WHY THE LINK IS TO A MAST AND NOT TO EARTH ──────────────────────────────
//!
//! We took the second. `/Traverse/Base` is a 10.6 m comms mast on the NW plain,
//! 21 m from the rover start. From the crater floor the sight line to it passes
//! ~36 m BELOW the rim (numbers in traverse.usda). That shadow is real, it is
//! computed by the kernel marching the actual DEM, and it recovers exactly when
//! the rover climbs back out on the 199° radial. The coach text below now
//! describes what the geometry does — no fiction left to trust.
//! All three former blockers are cleared in traverse.usda:
//!   1. The rover carries a link node — `/Traverse/Rover/Antenna`, the chassis's
//!      own dish, with `radio.usda` composed onto it in the scene to re-author
//!      `lunco:linkNode` + `class = "rover"` (the component omits the node) and to
//!      add the CommsLink.mo budget. It was briefly a SEPARATE `.../Comms` child,
//!      back when the tier chassis was `six_wheel_rover` and carried no antenna;
//!      on `rocker_bogie` that drew a second dish and stood two link nodes on one
//!      rover. Nothing here resolves the prim by path — the kernel's `link.aos` /
//!      `link.los` events are what this lesson reacts to — so the move is invisible
//!      to the code below and visible only in the scene.
//!   2. The scene root `/Traverse` now carries `lunco:anchor:lat/lon/body`, so the
//!      USD bridge inserts `SiteAnchor` and `update_solar_poses` has a site frame.
//!      The anchor on `/Traverse/Terrain` stays — that one georeferences the DEM.
//!   3. The endpoint is `/Traverse/Base` (`class = "base"`), not Earth.

fn steps() {
    [
        #{ anchor: "",             title: "The link drops",       body: "The base mast sits across the crater rim. When terrain rises across that line, it cuts it: radio-shadow. Watch the comms indicator." },
        #{ anchor: "panel.bottom", title: "What a lost link means", body: "A command takes about 1.3 seconds to arrive — when it can arrive at all. With no line of sight there is no link, and a real rover behind that ground is on its own until it moves. Nothing about the rover broke; the geometry changed." },
        #{ anchor: "panel.center", title: "Hand off to autonomy", body: "So before you lose the link, you hand the rover a plan: reach the POI, do its task, and drive back out until the link returns. Take the rover down the SSW radial now and watch the indicator — when it drops, your controls stop answering. That refusal is the lesson, not a bug." },
        #{ anchor: "panel.center", title: "Drive back into the link",  body: "Line of sight returns the moment the rover clears the rim — no waiting, no retry. The way out of a radio-shadow is to MOVE, and here the gentle way out is the same 199° SSW radial you drove in on. Notice the indicator recover as it climbs." },
        #{ anchor: "",             title: "Plan for the dark",     body: "Radio-shadow means a stretch you script rather than steer. In the scored run, time spent unable to act still counts — so a good route minimises the blackout. Next: put it all together and get scored." },
    ]
}

fn show(s, i) {
    let step = s[i];
    coach(i, s.len(), step.anchor, step.title, step.body);
}

fn on_start(me,ctx) {
    emit("school.lesson.started","RadioShadow");
    // PINNED to Apollo 15 — this lesson's geometry IS Hadley's: a 46 m rim
    // between the rover and the local base mast, which is what makes the link
    // genuinely die on the floor. Another site's numbers would not support the claim.
    // The launcher requests this lesson's world through RunScenarioAsset before
    // this hook runs; this script only owns the lesson presentation and policy.
    this.i = 0;
    this.linked = true;   // last-seen link state, for edge-triggered notifications
    // The rover's start pose — captured from the SCENE at run time, never hardcoded.
    //
    // Link consequences are driven by the kernel's edge events; no mission-local
    // target or polling loop is needed here.
    // EVENT-DRIVEN, not polled. The link kernel already emits `link.aos` /
    // `link.los` on the edge it computes; subscribing reuses that instead of
    // re-deriving it here. Event delivery keeps this policy independent of the
    // native task leaf's entity-id and persistent-state arguments.
    subscribe("link.aos");
    subscribe("link.los");
    notify_kind("Space School · Radio-Shadow & Autonomy", "info");
    show(steps(), 0);
}

fn on_event(me,evt,ctx) {
    // The link edge, straight from the kernel. `on_event` is where `me` is bound,
    // so the consequence is decided here rather than in a background tick.
    if evt.name == "link.aos" || evt.name == "link.los" {
        let linked = evt.name == "link.aos";
        if linked == this.linked { return; }
        this.linked = linked;
        let rover = find("/Traverse/Rover");
        if rover >= 0 { cmd("SetControlPath", #{ target: rover, down: !linked }); }
        notify_kind(
            if linked { "Link to base restored — control is yours" }
            else { "LINK LOST — radio-shadow, autonomy only" },
            if linked { "info" } else { "warn" });
        return;
    }

    let s = steps();
    if evt.name == "cmd:GuidedNext" { this.i += 1; }
    else if evt.name == "cmd:GuidedBack" { if this.i > 0 { this.i -= 1; } }
    else if evt.name == "cmd:GuidedSkip" { this.i = s.len(); }
    else { return; }

    if this.i >= s.len() {
        release(me);
        end_tour();
        notify_kind("Autonomy understood — on to the Scored Run", "success");
        emit("MISSION_COMPLETE", 0);
    } else {
        show(s, this.i);
    }
}

// Hand the wheel back, unconditionally.
//
// A blackout is a REFUSAL: left set, it would follow the rover into the Scored Run
// and silently refuse to drive there, with the cause three lessons behind you. The
// policy prim retracts with the scene, but the control-path entry is keyed by gid and
// would outlive it — so clear it on every way out, not only the happy one.
fn release(me) {
    let rover = find("/Traverse/Rover");
    if rover >= 0 { cmd("SetControlPath", #{ target: rover, down: false }); }
}

// Fired when the scenario is stopped (StopScenario) — a student quitting the lesson
// mid-blackout must not be left with a rover that refuses to move.
fn on_stop(me,ctx) {
    release(me);
}
