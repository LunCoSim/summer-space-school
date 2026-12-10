// Apollo 15 Resource Recovery — first playable-slice contract.
//
// This is intentionally only the briefing gate. It proves that the participant
// scene has one real rover and its electrical, solar and thermal systems
// are live before later slices ask players to make decisions with them.

const CHANNEL = "APOLLO15_RESOURCE_READY";
const ROUTE_CHANNEL = "APOLLO15_ROUTE_READY";
const ROOT = "/Apollo15ResourceRecovery/ResourceRover";
const POI = "/Apollo15ResourceRecovery/POI";
const HOME = "/Apollo15ResourceRecovery/Route/W0";

fn ready(id) { id != () && id >= 0 }

fn fail(reason, state) {
    print("[apollo15-resource] FAIL: " + reason);
    emit(global::CHANNEL, "FAIL");
    state.done = true;
}

fn simulation_dependencies(me, ctx) {
    #{modelica_entities: [find_path(global::ROOT), find_path(global::ROOT + "/Thermal")],
      entity_reads: [find_path(global::ROOT), find_path(global::POI), find_path(global::HOME)],
      entity_writes: [], query_reads: ["QueryPhysicsState"], required_inputs: []}
}

fn route_has_control(me) { is_controlled(find(global::ROOT)) }

fn on_start(me,ctx) {
    this.done = false;
    this.t0 = elapsed_seconds();
    this.rover = find(global::ROOT);
    // The production skid rover publishes its generated electrical boundary on
    // the rover root. It has no child Electrical prim; only Thermal is a
    // separate network scope.
    this.electrical = find(global::ROOT);
    this.thermal = find(global::ROOT + "/Thermal");
    this.poi = find(global::POI);
    this.home = find(global::HOME);
    this.soc_port = "soc";
    this.solar_port = "solar_power";
    this.temp_port = "motor_temp_left";

    hint("Apollo 15 Resource Recovery · take the rover, follow the surveyed route to the crater-floor POI, then return to the start.");

    this.task = forever(act_for(|m| {
        let next = probe_briefing(m, this);
        if next != () { for key in next.keys() { this[key] = next[key]; } }
    }, 1.0));
}

// The event starts with a human-driven traverse. These are physical objectives:
// the route, target and home live in USD; Rhai only states completion policy.
fn route_control_taken(me) {
    hint("Follow the surveyed waypoints to the crater-floor POI. Preserve battery and motor temperature for the climb home.");
}

fn at_route_poi(me) {
    distance(find(global::ROOT), find(global::POI)) < 8.0
}

fn route_poi_reached(me) {
    hint("POI reached. Turn back onto the surveyed route; the return climb is part of the mission.");
}

fn at_route_home(me) {
    distance(find(global::ROOT), find(global::HOME)) < 12.0
}

fn route_returned(me) {
    notify_kind("Traverse complete — the resource phases will make the return decision matter.", "success");
}

fn mission(me) {
    [
        objective("take_control", #{
            text: "Take control of the resource rover",
            done: Fn("route_has_control"),
            on_complete: Fn("route_control_taken"),
        }),
        objective("reach_poi", #{
            text: "Reach the Point of Interest on the crater floor",
            requires: ["take_control"],
            done: Fn("at_route_poi"),
            dwell: 0.5,
            on_complete: Fn("route_poi_reached"),
        }),
        objective("return_home", #{
            text: "Return the rover to the Apollo 15 start",
            requires: ["reach_poi"],
            done: Fn("at_route_home"),
            dwell: 0.5,
            on_complete: Fn("route_returned"),
        }),
    ]
}

fn probe_briefing(me, state) {
    if state.done { return state; }
    let physical=query("QueryPhysicsState",#{id:state.rover});
    if physical.physics_initialization_invalid || physical.physics_object_paused {
        fail("resource rover physics rejected its authored initial pose",state);
        return state;
    }
    // The generated rover island is only usable once its published interface answers.
    // Entity presence alone would let a half-compiled electrical system pass.
    let soc = if ready(state.electrical) { get(state.electrical, state.soc_port) } else { () };
    let solar = if ready(state.electrical) { get(state.electrical, state.solar_port) } else { () };
    let temperature = if ready(state.thermal) { get(state.thermal, state.temp_port) } else { () };
    if physical.physics_state_ready && ready(state.rover) && soc != () && solar != () && temperature != () {
        hint("Briefing ready · plan the route, energy and blackout before departure.");
        // The opening is human-driven, but mission control still receives the
        // actual resource state that made the briefing ready.
        emit("SS_APOLLO_SOC_INITIAL", soc);
        emit("SS_APOLLO_SOLAR_POWER_W", solar);
        emit("SS_APOLLO_MOTOR_TEMP_K", temperature);
        emit("OBJECTIVE_READY", "briefing");
        emit(global::CHANNEL, "PASS");
        if ready(state.poi) && ready(state.home) && distance(state.rover, state.home) < 12.0 {
            emit(global::ROUTE_CHANNEL, "PASS");
        } else {
            emit(global::ROUTE_CHANNEL, "FAIL");
        }
        state.done = true;
        return state;
    }
    if elapsed_seconds() - state.t0 > 20.0 {
        fail("resource rover did not publish its briefing interface", state);
    }
    state
}
