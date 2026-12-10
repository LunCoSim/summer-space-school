// ── Lunar Shift mission acceptance ──────────────────────────────────────────
//
// Runs against sim/scenes/missions/lunar_shift.usda. This is a player-facing
// mission with an automated engineering verdict for CI and classroom use.
//
// One compact sortie exercises the proposed game loop through production
// mechanisms:
//
//   solar charge at rest
//     → autonomous drive under electrical load + motor heating
//     → geometry-caused loss of link
//     → CameraPayload.mo capture power + generated science data
//     → science data accumulated by CommsLink.mo
//     → autonomous return to AOS
//     → Transmitter.mo electrical demand + Modelica downlink drain
//     → shift summary + numerical verdict
//
// Rhai owns only phases, objectives, and assessment. Battery, photovoltaic,
// motor-load, payload, transmitter, thermal, RF, Shannon rate, and buffer
// integration remain Modelica.
// Vehicle motion and occlusion remain their production Rust mechanisms.

const TITLE = "LUNAR SHIFT ACCEPTANCE";
const CHANNEL = "LUNAR_SHIFT_ACCEPTANCE";

fn read_or_none(entity, port) {
    if entity == () || entity < 0 { return (); }
    get(entity, port)
}

fn max_value(a, b) {
    if a == () { return b; }
    if b == () { return a; }
    if a > b { a } else { b }
}

fn add_value(a, b) {
    if a == () { b } else if b == () { a } else { a + b }
}

fn min_value(a, b) {
    if a == () { return b; }
    if b == () { return a; }
    if a < b { a } else { b }
}

fn transition(name) {
    print("[shift] objective complete: " + name);
    emit("OBJECTIVE_COMPLETE", name);
    emit("SS_MISSION_OBJECTIVE", name);
}

fn equipment_input(entity, name, value) {
    let result=write_ports(entity,[[name,value]]);
    if !result.ok {throw "Mission equipment command rejected: "+result;}
}

fn set_radio_active(electrical, active) {
    if electrical != () && electrical >= 0 {
        equipment_input(electrical, "radio_tx_active", active);
    }
}

fn simulation_dependencies(me, ctx) {
    let root = find_path("/LunarShiftAcceptance");
    let rover=find_path("/LunarShiftAcceptance/Rover");
    let reads = [root,rover,find_path("/LunarShiftAcceptance/Mast/Antenna/YawJoint"),find_path("/LunarShiftAcceptance/Mast/Antenna/ElevationJoint")];
    for part in vessel_descendants(rover) {reads.push(part);}
    for part in vessel_descendants(root) { reads.push(part); }
    #{modelica_entities: [find_path("/LunarShiftAcceptance/Rover"),
        find_path("/LunarShiftAcceptance/Rover/Thermal"),
        find_path("/LunarShiftAcceptance/Rover/Comms/YawHead/DishGimbal/DishHead/LinkAperture")],
      entity_reads: reads, entity_writes: [find_path("/LunarShiftAcceptance/Rover")],
      query_reads: ["Links"], required_inputs: []}
}

fn on_start(me,ctx) {
    this.phase = "wait";
    this.done = false;
    this.t = 0.0;
    this.phase_t0 = 0.0;

    this.rover = find("/LunarShiftAcceptance/Rover");
    this.electrical = find("/LunarShiftAcceptance/Rover");
    this.thermal = find("/LunarShiftAcceptance/Rover/Thermal");
    this.radio = find("/LunarShiftAcceptance/Rover/Comms/YawHead/DishGimbal/DishHead/LinkAperture");
    this.rover_ant = find("/LunarShiftAcceptance/Rover/Comms");
    this.base_ant = find("/LunarShiftAcceptance/Mast/Antenna");
    this.mast_yaw = find("/LunarShiftAcceptance/Mast/Antenna/YawJoint");
    this.mast_elevation = find("/LunarShiftAcceptance/Mast/Antenna/ElevationJoint");

    // Mission policy reads the rover's authored electrical boundary. Generated
    // Modelica member identifiers are compiler internals and must never enter Rhai.
    this.soc_port = "soc";
    this.solar_port = "solar_power";
    this.motor_port = "motor_fl_power";
    this.motor_fr_port = "motor_fr_power";
    this.motor_rl_port = "motor_rl_power";
    this.motor_rr_port = "motor_rr_power";
    this.camera_power_port = "science_power";
    this.camera_data_port = "science_data_bps";
    this.tx_power_port = "transmitter_power";

    this.start = ();
    this.target = ();
    this.prev_pos = ();
    this.path_m = 0.0;
    this.drive_seconds = 0.0;

    this.soc_initial = ();
    this.soc_after_solar = ();
    this.soc_min = ();
    this.soc_before_science = ();
    this.soc_after_science = ();
    this.soc_before_downlink = ();
    this.soc_after_downlink = ();
    this.soc_final = ();
    this.solar_power = ();
    this.motor_draw_peak = 0.0;
    this.camera_power_peak = 0.0;
    this.camera_data_peak = 0.0;
    this.tx_power_peak = 0.0;
    this.mast_yaw_peak = 0.0;
    this.mast_elevation_peak = 0.0;
    this.battery_net_min = ();
    this.battery_net_max = ();
    this.downlink_net_power_min = ();
    this.camera_bus_load_peak = 0.0;
    this.radio_bus_load_peak = 0.0;

    this.temp_initial = ();
    this.temp_peak = ();
    this.temp_final = ();

    this.buffer_initial = ();
    this.buffer_peak = 0.0;
    this.buffer_final = ();
    this.lost_peak = 0.0;
    this.rate_peak = 0.0;
    this.science_started = 0.0;
    this.downlink_started = 0.0;
    this.downlink_seconds = ();

    this.saw_clear_start = false;
    this.saw_shadow = false;
    this.saw_restore = false;
    this.link_up = ();

    print("[shift] ── integrated power / thermal / science / comms sortie ──");
    print("[shift] gids rover=" + this.rover +
          " electrical=" + this.electrical +
          " thermal=" + this.thermal);
    print("[shift] gids radio=" + this.radio +
          " rover_ant=" + this.rover_ant +
          " base_ant=" + this.base_ant);
    print("[shift] mast joints yaw=" + this.mast_yaw +
          " elevation=" + this.mast_elevation);

    this.task = forever(act_for(|m| {
        let next = shift_step(m, this);
        if next != () { for key in next.keys() { this[key] = next[key]; } }
    }, 1.0));
}

fn on_stop(me,ctx) {
    if this.rover != () && this.rover >= 0 { brake(this.rover); }
    if this.electrical != () && this.electrical >= 0 {
        equipment_input(this.electrical, "science_active", 0.0);
        set_radio_active(this.electrical, 0.0);
    }
}

fn fail_run(reason, rover, electrical) {
    if rover >= 0 { brake(rover); }
    if electrical >= 0 {
        equipment_input(electrical, "science_active", 0.0);
        set_radio_active(electrical, 0.0);
    }
    fail_fast(reason, global::TITLE, global::CHANNEL);
}

fn trace_phase(name, now) {
    print("[shift] phase -> " + name + " at t=" + r2(now));
}

fn finish_run(now, s, state, me) {
    brake(state.rover);
    equipment_input(state.electrical, "science_active", 0.0);
    set_radio_active(state.electrical, 0.0);

    let solar_gain = state.soc_after_solar - state.soc_initial;
    let drive_drop = state.soc_after_solar - state.soc_min;
    let recovery_gain = s.soc - state.soc_after_downlink;
    let science_drop = state.soc_before_science - state.soc_after_science;
    let downlink_drop = state.soc_before_downlink - state.soc_after_downlink;
    let thermal_rise = state.temp_peak - state.temp_initial;
    let heat_rate = if state.drive_seconds > 0.0 {
        thermal_rise / state.drive_seconds
    } else { 0.0 };
    let buffer_generated = state.buffer_peak - state.buffer_initial;
    let fill_rate = buffer_generated / param(me, "science_seconds", 3.0);

    // A transparent game-like score. The test verdict below remains the
    // engineering authority; this score only proves the mission policy can turn
    // the same measurements into participant feedback.
    let score = 100;
    if state.lost_peak < 1000.0 { score += 25; }
    if s.soc >= 0.40 { score += 25; }
    if state.temp_peak <= 270.0 { score += 25; }
    if state.downlink_seconds != () && state.downlink_seconds <= 12.0 { score += 25; }

    print("[shift] ── SHIFT SUMMARY ────────────────────────────────────");
    print("[shift] elapsed_s              " + r2(now));
    print("[shift] path_m                 " + r2(state.path_m));
    print("[shift] clear/shadow/restored  " + state.saw_clear_start + "/" +
          state.saw_shadow + "/" + state.saw_restore);
    print("[shift] solar_power_W          " + r2(state.solar_power));
    print("[shift] solar_soc_gain         " + r4(solar_gain));
    print("[shift] loaded_soc_drop        " + r4(drive_drop));
    print("[shift] recovery_soc_gain      " + r4(recovery_gain));
    print("[shift] science_soc_drop       " + r4(science_drop));
    print("[shift] downlink_soc_drop      " + r4(downlink_drop));
    print("[shift] motor_draw_peak_W      " + r2(state.motor_draw_peak));
    print("[shift] payload_power_peak_W   " + r2(state.camera_power_peak));
    print("[shift] payload_data_peak_bps  " + r2(state.camera_data_peak));
    print("[shift] tx_power_peak_W        " + r2(state.tx_power_peak));
    print("[shift] battery_net_min_W      " + r2(state.battery_net_min));
    print("[shift] downlink_net_min_W      " + r2(state.downlink_net_power_min));
    print("[shift] downlink_clean_net_min_W " + r2(state.downlink_clean_net_power_min));
    print("[shift] mast_yaw_peak_rad      " + r4(state.mast_yaw_peak));
    print("[shift] mast_elevation_peak_rad " + r4(state.mast_elevation_peak));
    print("[shift] thermal_rise_K         " + r4(thermal_rise));
    print("[shift] heating_rate_K_per_s   " + r4(heat_rate));
    print("[shift] buffer_peak            " + r4(state.buffer_peak));
    print("[shift] buffer_fill_per_s      " + r4(fill_rate));
    print("[shift] buffer_final           " + r4(s.buffer));
    print("[shift] downlink_seconds       " + r2(state.downlink_seconds));
    print("[shift] lost_bits              " + r2(state.lost_peak));
    print("[shift] score                   " + score);

    let f = [];
    // Structural and anti-trivial checks.
    f.push(t_moved(state.path_m, 18.0,
        "round-trip rover path"));
    f.push(t_true(state.motor_draw_peak > 300.0,
        "the four-motor electrical island published no meaningful load under drive " +
        "(peak " + r2(state.motor_draw_peak) + " W)"));
    f.push(t_true(state.mast_yaw_peak > 0.001,
        "mast yaw joint never slewed (peak |angle| " +
        r4(state.mast_yaw_peak) + " rad); its EarthTracker wire did not actuate it"));
    f.push(t_true(state.mast_elevation_peak > 0.001,
        "mast elevation joint never slewed (peak |angle| " +
        r4(state.mast_elevation_peak) + " rad); its EarthTracker wire did not actuate it"));

    // Power: same authored system must show opposite signs at rest and loaded.
    f.push(t_true(state.solar_power > 25.0,
        "solar panel power_out never exceeded 25 W (peak " +
        r2(state.solar_power) + " W)"));
    f.push(t_true(solar_gain > 0.00005,
        "parked solar phase did not raise SoC (delta " + r4(solar_gain) + ")"));
    f.push(t_true(drive_drop > 0.003,
        "loaded traverse did not lower SoC (drop " + r4(drive_drop) + ")"));
    f.push(t_true(recovery_gain > 0.00005,
        "parked recovery did not resume solar charging (delta " +
        r4(recovery_gain) + ")"));
    f.push(t_true(state.camera_power_peak > 100.0,
        "active Modelica payload did not become a meaningful EPS load (peak " +
        r2(state.camera_power_peak) + " W)"));
    f.push(t_true(state.camera_data_peak > 3900000.0,
        "payload Modelica output did not generate the authored 4 Mbit/s (peak " +
        r2(state.camera_data_peak) + " bit/s)"));
    f.push(t_true(state.camera_bus_load_peak > 100.0,
        "payload demand did not appear in the solar/battery/motor power balance (" + r2(state.camera_bus_load_peak) + " W)"));
    f.push(t_true(state.tx_power_peak > 100.0,
        "active transmitter did not become a meaningful EPS load (peak " +
        r2(state.tx_power_peak) + " W)"));
    f.push(t_true(state.radio_bus_load_peak > 100.0,
        "transmitter demand did not appear in the solar/battery/motor power balance (" + r2(state.radio_bus_load_peak) + " W)"));

    // Thermal.
    f.push(t_true(thermal_rise > 0.20,
        "motor thermal model did not heat under the driven duty cycle (rise " +
        r4(thermal_rise) + " K)"));
    f.push(t_range(state.temp_peak, 250.20, 270.0,
        "peak motor temperature (K)"));

    // Geometry, RF, buffer, and delivery.
    f.push(t_true(state.saw_clear_start,
        "the clear start link never came up — the shadow result would be trivial"));
    f.push(t_true(state.saw_shadow,
        "the rover reached the target without the wall severing the base link"));
    f.push(t_true(state.saw_restore,
        "the base link did not return after the rover cleared the wall"));
    f.push(t_true(state.rate_peak > 1000.0,
        "CommsLink.mo never produced a usable downlink rate (peak " +
        r2(state.rate_peak) + " bit/s)"));
    f.push(t_true(buffer_generated > 0.20,
        "science phase did not fill at least 20% of the buffer (delta " +
        r4(buffer_generated) + ")"));
    f.push(t_true(s.buffer <= 0.02,
        "data was not delivered after AOS (final buffer " +
        r4(s.buffer) + ")"));
    f.push(t_true(state.lost_peak < 1000.0,
        "the nominal science dwell overflowed the buffer (lost " +
        r2(state.lost_peak) + " bits)"));
    f.push(t_true(state.downlink_seconds != () && state.downlink_seconds <= 12.0,
        "downlink did not finish within 12 s (measured " +
        r2(state.downlink_seconds) + " s)"));

    // Stable final samples for the instructor dashboard and exported black-box
    // record. Continuous plots still read subsystem ports; these events make
    // the mission outcome queryable without replaying every sample.
    emit("SS_MOBILITY_PATH_M", state.path_m);
    emit("SS_POWER_SOC_FINAL", s.soc);
    emit("SS_THERMAL_MOTOR_TEMP_PEAK_K", state.temp_peak);
    emit("SS_COMMS_LINK_LOST_BITS", state.lost_peak);
    emit("SS_COMMS_DOWNLINK_SECONDS", state.downlink_seconds);
    emit("SS_POINTING_MAST_YAW_PEAK_RAD", state.mast_yaw_peak);
    emit("SS_POINTING_MAST_ELEVATION_PEAK_RAD", state.mast_elevation_peak);
    emit("SCORE", score);
    report_verdict(f, global::TITLE, global::CHANNEL);
}

fn required_missing(state) {
    state.rover < 0 || state.electrical < 0 ||
    state.thermal < 0 ||
    state.radio < 0 || state.rover_ant < 0 || state.base_ant < 0 ||
    state.mast_yaw < 0 || state.mast_elevation < 0
}

fn wait_phase(state, me, now) {
    equipment_input(state.electrical, "science_active", 0.0);
    set_radio_active(state.electrical, 0.0);

    let soc = read_or_none(state.electrical, state.soc_port);
    let solar = read_or_none(state.electrical, state.solar_port);
    let motor = read_or_none(state.electrical, state.motor_port);
    let camera_power = read_or_none(state.electrical, state.camera_power_port);
    let camera_data = read_or_none(state.electrical, state.camera_data_port);
    let tx_power = read_or_none(state.electrical, state.tx_power_port);
    let mast_yaw = read_or_none(state.mast_yaw, "angle");
    let mast_elevation = read_or_none(state.mast_elevation, "angle");
    let temp = read_or_none(state.thermal, "motor_temp_left");
    let buffer = read_or_none(state.radio, "buffer_frac");
    let rate = read_or_none(state.radio, "rate_bps");
    let graph = links();
    let clear = graph != () && linked(graph, state.rover_ant, state.base_ant);
    let power_ready = soc != () && solar != () && motor != () &&
        camera_power != () && camera_data != () && tx_power != ();
    let mission_ready = temp != () && buffer != () && rate != ();
    let mast_ready = mast_yaw != () && mast_elevation != ();

    if !power_ready || !mission_ready || !mast_ready || !clear {
        if now < param(me, "max_wait_seconds", 30.0) { return state; }
        state.done = true;
        print("[shift] readiness soc=" + soc + " solar=" + solar);
        print("[shift] readiness motor=" + motor + " temp=" + temp);
        print("[shift] readiness camera/tx=" + camera_power + "/" + tx_power);
        print("[shift] readiness buffer=" + buffer + " rate=" + rate);
        print("[shift] readiness mast yaw/elevation=" + mast_yaw + "/" + mast_elevation);
        print("[shift] readiness clear=" + clear);
        fail_run("systems did not become ready within the deadline",
                 state.rover, state.electrical);
        return state;
    }

    state.start = world_pos(state.rover);
    state.target = [
        param(me, "target_x", 0.0),
        state.start[1],
        param(me, "target_z", 20.0),
    ];
    state.prev_pos = state.start;
    state.soc_initial = soc;
    state.soc_min = soc;
    state.temp_initial = temp;
    state.temp_peak = temp;
    state.buffer_initial = buffer;
    state.saw_clear_start = true;
    state.last_log_sec = ();
    transition("systems_ready");
    state.phase = "solar_control";
    state.phase_t0 = now;
    trace_phase(state.phase, now);
    state
}

fn sample_systems(state) {
    let pos = world_pos(state.rover);
    let temp_l = read_or_none(state.thermal, "motor_temp_left");
    let temp_r = read_or_none(state.thermal, "motor_temp_right");
    let motor_fl = read_or_none(state.electrical, state.motor_port);
    let motor_fr = read_or_none(state.electrical, state.motor_fr_port);
    let motor_rl = read_or_none(state.electrical, state.motor_rl_port);
    let motor_rr = read_or_none(state.electrical, state.motor_rr_port);
    #{
        pos: pos,
        soc: read_or_none(state.electrical, state.soc_port),
        solar: read_or_none(state.electrical, state.solar_port),
        motor: add_value(add_value(motor_fl, motor_fr),
                         add_value(motor_rl, motor_rr)),
        motor_fl: motor_fl,
        motor_fr: motor_fr,
        motor_rl: motor_rl,
        motor_rr: motor_rr,
        battery_net: read_or_none(state.electrical, "battery_net_power"),
        camera_power: read_or_none(state.electrical, state.camera_power_port),
        camera_data: read_or_none(state.electrical, state.camera_data_port),
        tx_power: read_or_none(state.electrical, state.tx_power_port),
        mast_yaw: read_or_none(state.mast_yaw, "angle"),
        mast_elevation: read_or_none(state.mast_elevation, "angle"),
        temp: max_value(temp_l, temp_r),
        buffer: read_or_none(state.radio, "buffer_frac"),
        lost: read_or_none(state.radio, "lost_bits"),
        rate: read_or_none(state.radio, "rate_bps"),
    }
}

fn record_sample(state, s) {
    if s.camera_power > 100.0 {
        state.camera_bus_load_peak=max_value(state.camera_bus_load_peak,s.solar-s.battery_net-s.motor-s.tx_power);
    }
    if s.tx_power > 100.0 {
        state.radio_bus_load_peak=max_value(state.radio_bus_load_peak,s.solar-s.battery_net-s.motor-s.camera_power);
    }

    state.path_m += seg(state.prev_pos, s.pos);
    state.prev_pos = s.pos;
    state.soc_min = min_value(state.soc_min, s.soc);
    state.solar_power = max_value(state.solar_power, s.solar);
    state.motor_draw_peak = max_value(state.motor_draw_peak, s.motor);
    state.battery_net_min = min_value(state.battery_net_min, s.battery_net);
    state.battery_net_max = max_value(state.battery_net_max, s.battery_net);
    state.camera_power_peak = max_value(state.camera_power_peak, s.camera_power);
    state.camera_data_peak = max_value(state.camera_data_peak, s.camera_data);
    state.tx_power_peak = max_value(state.tx_power_peak, s.tx_power);
    state.mast_yaw_peak = max_value(state.mast_yaw_peak, s.mast_yaw.abs());
    state.mast_elevation_peak = max_value(state.mast_elevation_peak, s.mast_elevation.abs());
    state.temp_peak = max_value(state.temp_peak, s.temp);
    state.buffer_peak = max_value(state.buffer_peak, s.buffer);
    state.lost_peak = max_value(state.lost_peak, s.lost);
    state.rate_peak = max_value(state.rate_peak, s.rate);
    state
}

fn log_sample(state, now, s) {
    let sec = now.to_int();
    if state.last_log_sec != () && sec == state.last_log_sec { return state; }
    state.last_log_sec = sec;
    print("[shift] t=" + sec + " phase=" + state.phase);
    print("[shift] pos=" + s.pos + " soc=" + r4(s.soc));
    print("[shift] solar_W=" + r2(s.solar) + " motor_W=" + r2(s.motor));
    print("[shift] payload_W=" + r2(s.camera_power) + " data_bps=" + r2(s.camera_data));
    print("[shift] tx_W=" + r2(s.tx_power));
    print("[shift] battery_net_W=" + r2(s.battery_net));
    print("[shift] temp_K=" + r2(s.temp) + " buffer=" + r4(s.buffer));
    print("[shift] rate_bps=" + r2(s.rate) + " lost_bits=" + r2(s.lost));
    state
}

fn phase_solar_control(state, now, s) {
    brake(state.rover);
    equipment_input(state.electrical, "science_active", 0.0);
    set_radio_active(state.electrical, 0.0);
    if now - state.phase_t0 < 3.0 { return state; }
    state.soc_after_solar = s.soc;
    transition("solar_charge_confirmed");
    state.phase = "drive_to_shadow";
    state.phase_t0 = now;
    trace_phase(state.phase, now);
    state
}

fn phase_drive_to_shadow(state, me, now, s, linked_now) {
    state.drive_seconds += dt();
    set_radio_active(state.electrical, 0.0);
    nav_to(state.rover, state.target, 0.65, 2.0);
    if !linked_now { state.saw_shadow = true; }

    if arrived(state.rover, state.target, 2.0) && !linked_now {
        brake(state.rover);
        transition("radio_shadow_reached");
        state.science_started = now;
        state.soc_before_science = s.soc;
        equipment_input(state.electrical, "science_active", 1.0);
        state.phase = "science";
        state.phase_t0 = now;
        trace_phase(state.phase, now);
        return state;
    }
    if now - state.phase_t0 > param(me, "max_wait_seconds", 30.0) {
        state.done = true;
        print("[shift] timeout pos=" + s.pos + " linked=" + linked_now);
        fail_run("rover did not reach an occluded science target in time",
                 state.rover, state.electrical);
    }
    state
}

fn phase_science(state, me, now, s, linked_now) {
    brake(state.rover);
    equipment_input(state.electrical, "science_active", 1.0);
    set_radio_active(state.electrical, 0.0);
    if linked_now {
        state.done = true;
        fail_run("science target regained the base link while stationary",
                 state.rover, state.electrical);
        return state;
    }
    if now - state.phase_t0 < param(me, "science_seconds", 3.0) { return state; }
    state.soc_after_science = s.soc;
    equipment_input(state.electrical, "science_active", 0.0);
    transition("science_acquired");
    state.phase = "return_to_aos";
    state.phase_t0 = now;
    trace_phase(state.phase, now);
    state
}

fn phase_return_to_aos(state, me, now, s, linked_now) {
    state.drive_seconds += dt();
    equipment_input(state.electrical, "science_active", 0.0);
    set_radio_active(state.electrical, 0.0);
    // Back out along the surveyed blind leg. A point-turn here adds a large,
    // irrelevant skid-steer circle to this systems gate and can keep the rover
    // behind the ridge long after the power/RF behavior has been exercised.
    drive(state.rover, -0.65, 0.0);
    if linked_now { state.saw_restore = true; }

    if arrived(state.rover, state.start, 2.0) && linked_now {
        brake(state.rover);
        state.soc_before_downlink = s.soc;
        state.downlink_started = now;
        transition("link_restored");
        state.phase = "downlink";
        state.phase_t0 = now;
        trace_phase(state.phase, now);
        return state;
    }
    if now - state.phase_t0 > param(me, "max_wait_seconds", 30.0) {
        state.done = true;
        print("[shift] return timeout pos=" + s.pos + " linked=" + linked_now);
        fail_run("rover did not return to the clear start in time",
                 state.rover, state.electrical);
    }
    state
}

fn phase_downlink(state, now, s, linked_now) {
    brake(state.rover);
    equipment_input(state.electrical, "science_active", 0.0);
    let transmit = linked_now && s.rate != () && s.rate > 0.0 &&
        s.buffer != () && s.buffer > 0.02;
    set_radio_active(state.electrical, if transmit { 1.0 } else { 0.0 });
    state.downlink_net_power_min = min_value(state.downlink_net_power_min, s.battery_net);
    if !linked_now {
        state.done = true;
        fail_run("base link dropped during the stationary downlink control",
                 state.rover, state.electrical);
        return state;
    }
    if s.buffer != () && s.buffer <= 0.02 {
        state.soc_after_downlink = s.soc;
        state.downlink_seconds = now - state.downlink_started;
        transition("science_delivered");
        state.phase = "recovery";
        state.phase_t0 = now;
        trace_phase(state.phase, now);
        return state;
    }
    if now - state.phase_t0 > 12.0 {
        state.done = true;
        print("[shift] downlink fill=" + r4(s.buffer) + " rate=" + r2(s.rate));
        fail_run("buffer did not drain within 12 s after AOS",
                 state.rover, state.electrical);
    }
    state
}

fn dispatch_phase(state, me, now, s, linked_now) {
    if state.phase == "solar_control" {
        return phase_solar_control(state, now, s);
    }
    if state.phase == "drive_to_shadow" {
        return phase_drive_to_shadow(state, me, now, s, linked_now);
    }
    if state.phase == "science" {
        return phase_science(state, me, now, s, linked_now);
    }
    if state.phase == "return_to_aos" {
        return phase_return_to_aos(state, me, now, s, linked_now);
    }
    if state.phase == "downlink" {
        return phase_downlink(state, now, s, linked_now);
    }
    if state.phase == "recovery" {
        brake(state.rover);
        set_radio_active(state.electrical, 0.0);
        if now - state.phase_t0 < 3.0 { return state; }
        state.done = true;
        finish_run(now, s, state, me);
    }
    state
}

fn shift_step(me, state) {
    if state.done { return state; }
    state.t += dt();
    let now = state.t;

    if required_missing(state) {
        state.done = true;
        print("[shift] missing rover/electrical: " +
              state.rover + "/" + state.electrical);
        print("[shift] missing radio/rover/base antennas: " +
              state.radio + "/" + state.rover_ant + "/" + state.base_ant);
        print("[shift] missing mast yaw/elevation joints: " +
              state.mast_yaw + "/" + state.mast_elevation);
        fail_run("one or more required prims are missing",
                 state.rover, state.electrical);
        return state;
    }
    if state.phase == "wait" {
        let next = wait_phase(state, me, now);
        for key in next.keys() { state[key] = next[key]; }
        return state;
    }

    let s = sample_systems(state);
    let recorded = record_sample(state, s);
    for key in recorded.keys() { state[key] = recorded[key]; }
    let logged = log_sample(state, now, s);
    for key in logged.keys() { state[key] = logged[key]; }
    let graph = links();
    let linked_now = graph != () && linked(graph, state.rover_ant, state.base_ant);
    // The beam colour is useful in a 3D view, but a groupable event makes the
    // change unambiguous in a plot window, dashboard, or black-box record.
    if state.link_up == () || state.link_up != linked_now {
        state.link_up = linked_now;
        if linked_now {
            print("[shift] comms -> AOS");
            emit("SS_COMMS_LINK_STATE", "AOS");
        } else {
            print("[shift] comms -> LOS");
            emit("SS_COMMS_LINK_STATE", "LOS");
        }
        emit("SS_COMMS_LINK_CONNECTED", linked_now);
    }
    let next = dispatch_phase(state, me, now, s, linked_now);
    for key in next.keys() { state[key] = next[key]; }
    state
}
