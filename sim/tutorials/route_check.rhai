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

//! Check the Route (Space School track).
//!
//! Clause 3.3 of the brief gives the driving team TWO duties, as two separate
//! bullets:
//!
//!   * check the route for sanity and against the rover's parameters
//!     — check the route for sanity and against the rover's parameters
//!   * drive the rover along the route
//!
//! This is a 3-5 minute analysis with its own pass/fail — and in the team
//! exercise it is the handoff moment, where you accept the remote-sensing team's
//! plan or send it back.
//!
//! ── The number is MEASURED, not asserted ─────────────────────────────────────
//!
//! `worst_grade()` walks each leg sampling the shared terrain oracle — analytic,
//! answers anywhere on the crop whether a collider is streamed there or not —
//! and takes `atan(rise/run)`. So re-crop the DTM or move a waypoint and this
//! lesson reports the new truth rather than a stale constant.
//!
//! ── The route comes from the SCENE, not from this file ──────────────────────
//!
//! `route()` reads the `/Traverse/Route/W*` waypoint prims. Those are authored
//! per TERRAIN VARIANT in `traverse.usda`, so switching the site switches the
//! route with it and this check measures the line the driving lesson actually
//! flies. It is also the shape the remote-sensing handoff wants: they return
//! waypoints, waypoints become prims.
//!
//! This replaced two hand-mirrored copies of the coordinate list (here and in
//! `ss2_follow_route.rhai`) that could — and did — drift apart. The reader
//! below is still duplicated between the two lessons (rhai scenarios have no
//! include mechanism), but the DATA has one home now, which is the part that
//! could silently disagree.

/// The route as sent by the remote-sensing team: XZ waypoints, start → POI.
///
/// Read from `/Traverse/Route/W0..Wn` — the scene's own waypoint prims, which
/// the active terrain variant supplies. Probed BY INDEX rather than by walking
/// `children()`: the order of these points IS the route, and entity-registry
/// order is not authored order. Stops at the first gap.
///
/// Empty until the scene has loaded (the launcher mounts the lesson's declared
/// world asynchronously, just before this script runs) — every
/// caller must tolerate `[]` rather than assume 5 points.
fn route() {
    let pts = [];
    let i = 0;
    // Bounded: a runaway loop in a lesson script hangs the sim, and no authored
    // route is anywhere near this long.
    while i < 64 {
        let id = find(`/Traverse/Route/W${i}`);
        // `find` returns -1 when the prim is absent (world_bridge.rs) — NOT ().
        if id < 0 { break; }
        let p = world_pos(id);
        pts.push([p[0], p[2]]);
        i += 1;
    }
    pts
}

/// A route point as a 3-D target ON the surface, using the shared DEM oracle.
/// This small reader is repeated because authored Rhai has no include mechanism;
/// the terrain conversion itself has one owner in the prelude.
fn at(p) {
    on_ground(p[0], p[1])
}

/// This run's slip limit, from the rover itself.
///
/// Named for the rover, not `limit()`: a bare `limit` reads as a local, and
/// `let limit = rover_slip_limit();` at a call site is the kind of line that survives review
/// and then confuses whoever edits it next.
/// `()` when the wheels have not loaded — callers MUST refuse rather than
/// substitute, or the lesson delivers a verdict the rover never justified.
fn rover_slip_limit() {
    slip_limit(find("/Traverse/Rover"))
}

/// The slip limit AS CARD TEXT, `()`-safe.
///
/// `rover_slip_limit()` returns `()` until the rover's wheels have streamed in.
/// An honest "not yet readable" is the right answer to "what is the limit"
/// before the machine that has the limit exists.
fn slip_limit_text() {
    let v = rover_slip_limit();
    if v == () { return "not yet readable"; }
    `${v.to_int()}°`
}

// Baseline for the slope walk, in metres. **A slope without its baseline is
// meaningless** — docs/SURVEY.md measures at 4 m (the rover bridges ~2.4 m; at 2 m/px
// anything shorter is adjacent-pixel noise). Change this and the student's number
// stops matching the survey's.
const SLOPE_BASELINE_M = 4.0;

/// Worst along-path grade over a list of XZ points, in degrees.
///
/// ONE walker, used for both the proposed route and the naive line — they must be
/// measured identically or the comparison the lesson draws is meaningless. (This
/// was two copies of the same thirty lines; the second had a dead variable, which
/// is how copies announce themselves.)
fn grade_between(a, b) {
    let dx = b[0] - a[0];
    let dz = b[2] - a[2];
    let leg = hypot(dx, dz);
    if leg < 0.001 { return 0.0; }
    let steps = (leg / global::SLOPE_BASELINE_M).to_int();
    if steps < 1 { steps = 1; }
    let worst = 0.0;
    let prev = a;
    for s in 1..(steps + 1) {
        let fraction = s.to_float() / steps.to_float();
        let x = a[0] + dx * fraction;
        let z = a[2] + dz * fraction;
        let p = at([x, z]);
        let run = hypot(p[0] - prev[0], p[2] - prev[2]);
        if run > 0.001 {
            let rise = p[1] - prev[1];
            if rise < 0.0 { rise = -rise; }
            let grade = (rise / run).atan() * 57.29577951308232;
            if grade > worst { worst = grade; }
        }
        prev = p;
    }
    worst
}

fn grade_along(points) {
    if points.len() < 2 { return 0.0; }
    let worst = 0.0;
    let previous = at(points[0]);
    for i in 1..points.len() {
        let current = at(points[i]);
        let grade = grade_between(previous, current);
        if grade > worst { worst = grade; }
        previous = current;
    }
    worst
}

/// Worst along-path grade of the proposed route, in degrees.
fn worst_grade() {
    grade_along(route())
}

/// Straight-line grade from the start to the POI — the route NOT to take.
/// Measured by the same walker, so the comparison is honest rather than quoted.
fn naive_grade() {
    let r = route();
    // An unloaded scene yields no waypoints; `r[r.len() - 1]` would throw on
    // the empty list, which in a lesson reads as the sim dying mid-card.
    if r.len() < 2 { return 0.0; }
    grade_along([r[0], r[r.len() - 1]])
}

fn steps() {
    [
        #{ anchor: "",             title: "A plan arrived",      body: "The remote-sensing team has sent a route: a line of waypoints from your start down to the Point of Interest on the floor below. Before you drive a metre of it, your job is to decide whether it is flyable BY YOUR ROVER. A route that is fine for one machine ends another on its roof." },
        #{ anchor: "panel.center", title: "What makes it flyable", body: `One number decides it: the worst grade anywhere along the path. Your rover slips when the ground is steeper than atan(μ) — for this machine, ${slip_limit_text()}. The hazard overlay is on: red ground is past that limit. Look at where the route runs, then measure it.` },
        #{ anchor: "panel.center", title: "Measure it",           body: "Now run the check. It walks every leg at a 4 m baseline — the distance this rover bridges — and reports the steepest stretch it finds. Quoting a slope without its baseline is meaningless: the Hadley crater reads 22.2° at a 2 m baseline and 16.1° at 16 m. Same ground, same day, two different answers." },
        #{ anchor: "",             title: "Accept or send it back", body: "If the worst grade exceeds your slip limit, you do not drive it. You say so, and you ask for a re-plan — that refusal is a real part of the job, not a failure. If it fits, note your margin: that margin is what you spend when the ground turns out worse than the map." },
    ]
}

fn show(s, i) {
    let step = s[i];
    coach(i, s.len(), step.anchor, step.title, step.body);
}

const CHECK_CARD = 2;

/// Returns TRUE when the overlay was actually applied, so a cold-start caller
/// knows to retry rather than assuming the bands are up.
fn overlay(on) {
    if on {
        // Same `()` window as `slip_limit_text`. Drawing hazard bands against a
        // limit that does not exist yet would paint the ground red or green on the
        // strength of a unit value — refuse, and let the task retry.
        let lim = rover_slip_limit();
        if lim == () { return false; }
        cmd("SetTerrainOverlay", #{ enabled: true, safe_deg: 15.0, cliff_deg: lim, opacity: 0.45 });
    } else {
        cmd("SetTerrainOverlay", #{ enabled: false });
    }
    true
}

fn on_start(me,ctx) {
    emit("school.lesson.started","CheckTheRoute");
    // The launcher requests this lesson's world through RunScenarioAsset before
    // this hook runs; this script only owns the lesson presentation and policy.
    this.i = 0;
    this.checked = false;
    // May refuse on a cold start (no wheels ⇒ no slip limit yet); the task retries.
    this.overlay = overlay(true);
    // Task leaves take an anonymous closure. The helper stays named and is
    // called from that closure so the native task compiler owns the callback
    // contract rather than interpreting a legacy function pointer.
    this.task = wait_until(|me| overlay_ready(me));

    notify_kind("Space School · Check the Route", "info");
    show(steps(), 0);
}

fn overlay_ready(me) {
    // The hazard bands are drawn against the ROVER's slip limit, which does not
    // exist until its wheels have loaded. A task predicate retries this only
    // until the authored rover can answer; it does not install a script tick
    // loop in the production lesson.
    if rover_slip_limit() == () { return false; }
    overlay(true)
}

// The overlay is global render state — leave it as we found it, or a student who
// quits here carries a red crater into every later lesson.
fn on_stop(me,ctx) {
    overlay(false);
}

// Plain helper, not a hook or task leaf: `this` is intentionally unavailable
// here. The lifecycle hook owns the once-only flag and passes only the host gid.
//
// Returns TRUE only if a verdict was actually delivered. A refusal (route or
// rover not loaded yet) returns false so the caller leaves the flag clear and
// the check can retry — otherwise a student who reached this card a second too
// early would have their one check silently consumed by a warning.
fn run_check(me) {
    // REFUSE on an empty route for the same reason as the missing slip limit
    // below: `grade_along` returns 0.0 for a route with under two points, and
    // "worst grade 0° — ACCEPT" is the most dangerous verdict this lesson could
    // possibly hand a student.
    let r = route();
    if r.len() < 2 {
        notify_kind("The route has not loaded yet — no waypoints to check.", "warn");
        hint("The scene's route waypoints have not appeared yet. Give it a moment, then page back and forward to re-run the check — a verdict against an empty route would be a verdict about nothing.");
        return false;
    }

    let g = worst_grade();
    let n = naive_grade();
    let limit = rover_slip_limit();
    // REFUSE rather than substitute: ACCEPT/REJECT against a stand-in limit is a
    // verdict this rover never justified, delivered with the same confidence as a
    // real one.
    if limit == () {
        notify_kind("Could not read the rover's tires — no slip limit to check the route against. Reload the lesson once the rover has loaded.", "warn");
        hint("The route check needs the rover's tires to state their friction. They have not loaded, so there is no verdict to give.");
        return false;
    }

    if g > limit {
        notify_kind(`REJECT: worst grade ${g.to_int()}° exceeds your ${limit.to_int()}° slip limit.`, "error");
        hint(`This route is not flyable by this rover — ${g.to_int()}° against a ${limit.to_int()}° limit. Send it back and ask for a line that stays under the limit.`);
    } else {
        let margin = limit - g;
        notify_kind(`ACCEPT: worst grade ${g.to_int()}°, limit ${limit.to_int()}° — ${margin.to_int()}° of margin.`, "success");
        hint(`Checked and accepted: ${g.to_int()}° worst, ${margin.to_int()}° of margin. The straight line to the POI would have been ${n.to_int()}° — that is why the route swings wide instead of driving straight at the cavity.`);
    }
    true
}

fn on_event(me,evt,ctx) {
    let s = steps();
    if evt.name == "cmd:GuidedNext" { this.i += 1; }
    else if evt.name == "cmd:GuidedBack" { if this.i > 0 { this.i -= 1; } }
    else if evt.name == "cmd:GuidedSkip" { this.i = s.len(); }
    else { return; }

    // Run the measurement when the student reaches the card that asks for it —
    // once, so paging back and forth does not spam the verdict.
    if this.i >= global::CHECK_CARD && !this.checked {
        // Assigned from the RETURN VALUE, not set before the call: `this` is
        // bound here and not inside `run_check`, and a refusal must leave the
        // flag clear so the check can retry on the next page.
        this.checked = run_check(me);
    }

    if this.i >= s.len() {
        overlay(false);
        end_tour();
        notify_kind("Route checked — now fly it", "success");
        emit("MISSION_COMPLETE", 0);
    } else {
        show(s, this.i);
    }
}
