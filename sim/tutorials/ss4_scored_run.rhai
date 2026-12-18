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

//! SS4 — The Scored Run (Space School track).
//!
//! The graded repeat (task §1.2): the same traverse, now with a clock and a score.
//! Points for reaching the POI and returning; a time bonus; a clean-finish bonus
//! for coming home upright (read via `is_tipped`, off the new `world_rotation`
//! accessor). Scoring is pure rhai — no engine primitive — and the total is
//! `emit`ted as a scoreboard event the instructor's dashboard reads.
//!
//! This is one authored rover and one score definition. Difficulty variants belong
//! on the rover reference in USD; a script-only tier would claim handling changed
//! while the physical vehicle stayed identical.
//!
//! ── The home point comes from the SCENE, never a literal ─────────────────────
//!
//! Home is read from the rover's own authored transform at load, so the return
//! objective stays attached to the USD-authored start when the active site changes.
//!
//! The authored route is about
//! 1.31 km each way (2.62 km round trip), and the easy rover's speed ceiling is
//! authored rather than accidental: about 2.75 m/s / 9.9 km/h, from
//! `lunokhod2.usda` → `Motor_*.lunco:motor:noLoadSpeed` with its 128:1 gearbox
//! and 0.255 m wheel radius. Even an ideal flat-out run therefore takes about
//! 950 s before steering, slopes, and settling. A 150 s budget was physically
//! impossible and made the time component meaningless.
//!
//! The current 1,100 s budget is the playable ceiling for this authored easy
//! rover: it leaves roughly two and a half minutes over the ideal kinematic
//! minimum for steering and terrain effects. It is a score policy, not a physics
//! constant.

const TIME_BUDGET = 1100.0;   // seconds for full marks; policy for the easy rover.

// Penalty per tip-over, subtracted from the total.
//
// The brief's §5 asks for a rover that "tips over" as a real hazard; without a
// cost, tipping was free — auto-righting picks you back up and the only trace was
// the one-shot upright bonus at the finish. Now every roll costs, so the awful
// tier's high centre of mass is felt during the run rather than judged at the end.
const TIP_PENALTY = 15.0;

// Tilt past which we call it a tip. Matches the finish-line `is_tipped` check.
const TIP_DEG = 30.0;

fn budget(me) {
    TIME_BUDGET
}

/// Where the rover was parked at the start of the run — the point `return_home`
/// homes on. Read from the scene, lazily: the rover has usually moved by the time
/// the return leg is judged, so this must be captured, not sampled.
fn home(me) {
    if this.home == () {
        let r = find("/Traverse/Rover");
        if r >= 0 { this.home = world_pos(r); }
    }
    this.home
}

fn on_start(me,ctx) {
    emit("school.lesson.started","ScoredRun");
    // PINNED to Apollo 15 — the score is only comparable across teams if every
    // run is on the same ground, and the time budget is tuned to this 2.62 km
    // route. A switched terrain variant would silently rescore.
    // The launcher requests this lesson's world through RunScenarioAsset before
    // this hook runs; this script only owns the lesson presentation and policy.
    this.home = ();
    this.t0 = ();
    this.tips = 0;
    this.was_tipped = false;
    // Last whole second published to the HUD line — see `update_hud`. -1 so the
    // first task sample after the clock starts always paints.
    this.last_sec = -1;

    // Paint the hazard the rover actually has. `cliff_deg` is the tier's SLIP LIMIT
    // (atan μ), so the terrain itself shows where THIS machine loses traction —
    // the difficulty ladder rendered on the ground rather than described in a card.
    // The HUD's own amber/red are fixed 20°/30° constants and cannot do this yet.
    // Read the limit off the rover rather than tabulating it per tier: the tier
    // selects a machine, the machine's tire states its μ, and atan(μ) follows.
    // A per-tier table here would go stale the first time a tire is retuned.
    // REFUSE rather than substitute: a scored run graded against a stand-in limit
    // is a wrong score reported as a real one.
    let cliff = slip_limit(find("/Traverse/Rover"));

    notify_kind("Space School · The Scored Run", "info");
    if cliff == () {
        notify_kind("Could not read the rover's tires — no slope paint this run. The score still stands on time and tips.", "warn");
        hint("Graded run. Reach the POI and return, fast and upright. The clock starts when you take control.");
    } else {
        let overlay = #{ enabled: true, safe_deg: 15.0, cliff_deg: cliff, opacity: 0.45 };
        cmd("SetTerrainOverlay", overlay);
        hint(`Graded run · red ground is past this rover's slip limit (${cliff.to_int()}°). Reach the POI and return, fast and upright. The clock starts when you take control.`);
    }

    this.task = forever(seq([
        once(|m| {
            let next = update_hud(m, this);
            if next != () { for key in next.keys() { this[key] = next[key]; } }
        }),
        wait(0.25),
    ]));
}

/// Live readout — MET, running score, tip count.
///
/// Authored in rhai on purpose: `hint()` is a persistent HUD line and
/// `elapsed_seconds()` is in the prelude, so a running clock needs no engine work.
/// Without it the participant drove 2.62 km against a clock they could not see and
/// learned their score in a single toast after it was too late to spend effort on.
/// Live readout, sampled by the native task kernel at 4 Hz rather than by a
/// script-level `on_tick` loop. The task leaf receives the host gid and commits
/// this reducer's returned state into the scenario's persistent `this` map.
fn update_hud(me, state) {
    let rover = find("/Traverse/Rover");
    if rover < 0 { return state; }

    // Edge-triggered tip counter — one penalty per roll, not one per tick.
    let tipped = is_tipped(rover, global::TIP_DEG);
    if tipped && !state.was_tipped {
        state.tips += 1;
        notify_kind(`Rolled over (-${global::TIP_PENALTY.to_int()}). Auto-righting…`, "warn");
    }
    state.was_tipped = tipped;

    if state.t0 == () { return state; }
    let met = elapsed_seconds() - state.t0;

    // ONCE PER WHOLE SECOND, not once per tick.
    //
    // `hint()` is `cmd("SetHint")` — a full command dispatch, which journals and
    // syncs to peers. Calling it every frame would push ~60 commands/second per
    // client onto the wire for a readout whose smallest visible unit is one
    // second. The first version of this did exactly that.
    let sec = met.to_int();
    if sec == state.last_sec { return state; }
    state.last_sec = sec;

    let bonus = budget(me) - met;
    if bonus < 0.0 { bonus = 0.0; }
    hint(`MET ${sec}s · time bonus ${bonus.to_int()} · tips ${state.tips} (-${(state.tips * global::TIP_PENALTY).to_int()})`);
    state
}

// The slope overlay and hint line are global presentation state. A student who
// exits the scored run must not carry its red terrain or clock into a later
// lesson.
fn on_stop(me,ctx) {
    cmd("SetTerrainOverlay", #{ enabled: false });
    clear_hint();
}

fn scored_run_started(me) {
    home(me);
    this.t0 = elapsed_seconds();
    hint("Clock running. Drive to the POI and bring it home.");
}

fn scored_rover_controlled(me) {
    let rover = find("/Traverse/Rover");
    rover >= 0 && controller(rover) != ()
}

fn at_scored_poi(me) {
    distance(find("/Traverse/Rover"), find("/Traverse/POI")) < 8.0
}

fn scored_poi_reached(me) {
    notify_kind("POI reached (+50). Now get back.", "success");
}

fn at_scored_home(me) {
    let h = home(me);
    h != () && arrived(find("/Traverse/Rover"), h, 12.0)
}

fn finish_scored_run(me) {
    score_run(me, this, find("/Traverse/Rover"));
}
fn score_run(me, state, rover) {
    let elapsed = elapsed_seconds() - state.t0;
    let base = 100.0;                                   // POI (50) + return (50)
    let time_bonus = budget(me) - elapsed;
    if time_bonus < 0.0 { time_bonus = 0.0; }
    let upright = if is_tipped(rover, global::TIP_DEG) { 0.0 } else { 25.0 };
    let tip_cost = state.tips * global::TIP_PENALTY;
    let total = base + time_bonus + upright - tip_cost;
    if total < 0.0 { total = 0.0; }
    state.total = total;
    emit("SCORE", total);                               // → instructor scoreboard
    let tstr = elapsed.to_int();
    let upmsg = if upright > 0.0 { "clean +25" } else { "tipped +0" };
    clear_hint();
    notify_kind(`Run complete — ${total.to_int()} pts (base 100, time +${time_bonus.to_int()}, ${upmsg}, ${state.tips} rolls -${tip_cost.to_int()}) in ${tstr}s`, "success");
}

fn mission(me) {
    [
        objective("start_run", #{
            text: "Take control of the rover",
            done: Fn("scored_rover_controlled"),
            on_complete: Fn("scored_run_started"),
        }),
        objective("reach_poi", #{
            text: "Reach the Point of Interest",
            requires: ["start_run"],
            done: Fn("at_scored_poi"),
            dwell: 0.5,
            on_complete: Fn("scored_poi_reached"),
        }),
        objective("return_home", #{
            text: "Return the rover to the start",
            requires: ["reach_poi"],
            done: Fn("at_scored_home"),
            dwell: 0.5,
            on_complete: Fn("finish_scored_run"),
        }),
    ]
}

fn on_event(me,evt,ctx) {
    if evt.name == "MISSION_COMPLETE" {
        hint("That's a scored traverse: to the POI and home, timed and judged for a clean finish. Re-run on a harder rover for the next tier — same site, less forgiving machine. That's the whole workshop.");
        notify_kind("Space School complete 🎉", "success");
    }
}
