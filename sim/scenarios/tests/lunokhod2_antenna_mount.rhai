// Positive production regression for the Lunokhod 2 communications host.
// QueryUsdPrim observes the composed source and world_pos confirms the mounted
// assembly is carried by each rover instance at runtime.

const EPS = 0.001;

fn query_ok(record) {
    record != () && record.ok != false
}

fn close_vec(actual, expected) {
    if actual == () || actual.len() != expected.len() { return false; }
    for i in 0..actual.len() {
        if (actual[i] - expected[i]).abs() > EPS { return false; }
    }
    true
}

fn attr(path, name) {
    let record = query("QueryUsdPrim", #{ path: path, attrs: [name] });
    if !query_ok(record) || record.attrs == () { return (); }
    record.attrs[name]
}

fn present(path) {
    let record = query("QueryUsdPrim", #{ path: path });
    query_ok(record) && find(path) >= 0
}

fn separation(a, b) {
    if a == () || b == () { return (); }
    vlen(vsub(a, b))
}

fn mount_failures(root, variation) {
    let failures = [];
    let antenna = root + "/Antenna";
    let mast = antenna + "/Mast";
    let yaw = antenna + "/YawHead";
    let dish = yaw + "/DishGimbal/DishHead";
    let feed = dish + "/FeedArm";
    let aperture = dish + "/LinkAperture";
    let wifi = root + "/WifiRadio";

    let antenna_pos = attr(antenna, "xformOp:translate");
    let mast_pos = attr(mast, "xformOp:translate");
    let mast_radius = attr(mast, "radius");
    let mast_height = attr(mast, "height");
    let yaw_pos = attr(yaw, "xformOp:translate");
    let dish_scale = attr(dish, "xformOp:scale");
    let wifi_pos = attr(wifi, "xformOp:translate");

    failures.push(t_true(close_vec(antenna_pos, [-0.42, 0.26, 1.25]),
        variation + " antenna rear bracket mount is missing or moved"));
    failures.push(t_true(close_vec(mast_pos, [0.0, 0.25, 0.0])
        && mast_radius != () && (mast_radius - 0.02).abs() <= EPS
        && mast_height != () && (mast_height - 0.5).abs() <= EPS,
        variation + " mast/rod is not seated on the antenna base"));
    failures.push(t_true(close_vec(yaw_pos, [0.0, 0.5, 0.0]),
        variation + " dish support is disconnected from the mast"));
    failures.push(t_true(close_vec(dish_scale, [0.45, 0.45, 0.45]),
        variation + " dish/feed scale contract changed"));
    failures.push(t_true(present(feed) && present(aperture),
        variation + " dish feed or link endpoint is missing"));
    failures.push(t_true(close_vec(wifi_pos, [0.42, 0.0, 0.96])
        && present(wifi + "/RadioHousing") && present(wifi + "/Whip"),
        variation + " rear bracket communications hardware is missing or floating"));
    failures.push(t_true(present(root + "/Motor_L0"),
        variation + " rover variation did not compose"));
    failures
}

fn simulation_dependencies(me,ctx) {
    #{modelica_entities:[find_path("/Lunokhod2AntennaMount/RoverEasy"),find_path("/Lunokhod2AntennaMount/RoverAuthentic")],
      entity_reads:[find_path("/Lunokhod2AntennaMount/RoverEasy/Antenna"),find_path("/Lunokhod2AntennaMount/RoverAuthentic/Antenna")],
      entity_writes:[],query_reads:["QueryUsdPrim"],required_inputs:[]}
}

fn on_start(me,ctx) {
    this.done = false;
    this.t = 0.0;
    this.phase = "settle";
    this.rover = find_or_none("/Lunokhod2AntennaMount/RoverEasy");
    this.antenna = find_or_none("/Lunokhod2AntennaMount/RoverEasy/Antenna");
    this.start_pos = ();
    this.start_separation = ();
}

fn on_tick(me,ctx) {
    if this.done { return; }
    this.t += dt();

    if this.rover == () || this.antenna == () {
        this.done = true;
        report_verdict(["easy rover or antenna runtime entity is missing"],
            "LUNOKHOD2 ANTENNA MOUNT", "LUNOKHOD2_ANTENNA_MOUNT");
        return;
    }

    if this.phase == "settle" {
        brake(this.rover);
        if this.t < 4.0 { return; }
        this.start_pos = world_pos(this.rover);
        this.start_separation = separation(world_pos(this.antenna), this.start_pos);
        let goal = [this.start_pos[0], this.start_pos[1], this.start_pos[2] - 8.0];
        let command=modelica_waypoint(this.rover, goal, 0.6, 1.0, 0.0);
        if !command.ok {this.done=true;report_verdict(["waypoint admission rejected: "+command],"LUNOKHOD2 ANTENNA MOUNT","LUNOKHOD2_ANTENNA_MOUNT");return;}
        this.phase = "drive";
        this.t = 0.0;
        return;
    }

    if this.t < 8.0 { return; }
    print("[antenna drive] active="+get(this.rover,"program_active")+" auto="+get(this.rover,"autopilot_enable")+" throttle="+get(this.rover,"guidance_throttle")+" drive="+get(this.rover,"drive_left"));
    modelica_waypoint_stop(this.rover);
    let failures = [];
    let easy_root = "/Lunokhod2AntennaMount/RoverEasy";
    let authentic_root = "/Lunokhod2AntennaMount/RoverAuthentic";
    for failure in mount_failures(easy_root, "easy") { failures.push(failure); }
    for failure in mount_failures(authentic_root, "authentic") { failures.push(failure); }

    // The source contract is necessary but not sufficient: the runtime must
    // carry the host child with the rigid-body instance after a real drive.
    let end_pos = world_pos(this.rover);
    let end_separation = separation(world_pos(this.antenna), end_pos);
    failures.push(t_true(separation(end_pos, this.start_pos) > 1.0,
        "easy rover did not move during the antenna retention run"));
    failures.push(t_true(this.start_separation != () && end_separation != ()
        && (end_separation - this.start_separation).abs() < 0.2,
        "easy antenna was not carried with its rover body"));

    let authentic = find(authentic_root);
    let authentic_antenna = find(authentic_root + "/Antenna");
    if authentic >= 0 && authentic_antenna >= 0 {
        let delta = separation(world_pos(authentic_antenna), world_pos(authentic));
        failures.push(t_true(delta < 1.5, "authentic antenna is not carried by its rover body"));
    } else {
        failures.push("authentic rover or antenna runtime entity is missing");
    }

    this.done = true;
    report_verdict(failures, "LUNOKHOD2 ANTENNA MOUNT", "LUNOKHOD2_ANTENNA_MOUNT");
}

fn on_stop(me,ctx) {
    if !this.done {
        this.done = true;
        report_verdict(["Lunokhod antenna mount regression stopped before its composed observations"],
            "LUNOKHOD2 ANTENNA MOUNT", "LUNOKHOD2_ANTENNA_MOUNT");
    }
}
