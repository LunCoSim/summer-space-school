// Graphics acceptance for the authored Lunokhod 2 antenna mount.
const TEST_KIND = "graphics";
const ROOT = "/Lunokhod2AntennaMountVisual/RoverEasy";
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

fn attrs(path, names) {
    let record = query("QueryUsdPrim", #{ path: path, attrs: names });
    if !query_ok(record) || record.attrs == () { return (); }
    record.attrs
}

fn present(path) {
    query_ok(query("QueryUsdPrim", #{ path: path })) && find(path) >= 0
}

fn simulation_dependencies(me,ctx) {
    #{modelica_entities:[],entity_reads:[],entity_writes:[],query_reads:["QueryUsdPrim"],required_inputs:[]}
}

fn on_start(me,ctx) {
    this.done = false;
    this.t = 0.0;
}

fn on_tick(me,ctx) {
    if this.done { return; }
    this.t += dt();
    if this.t < 0.5 { return; }

    let failures = [];
    let antenna = attrs(ROOT + "/Antenna", ["xformOp:translate"]);
    let mast = attrs(ROOT + "/Antenna/Mast", ["xformOp:translate", "radius", "height"]);
    let yaw = attrs(ROOT + "/Antenna/YawHead", ["xformOp:translate"]);
    let dish = attrs(ROOT + "/Antenna/YawHead/DishGimbal/DishHead", ["xformOp:scale"]);
    failures.push(t_true(antenna != () && close_vec(antenna["xformOp:translate"], [-0.42, 0.26, 1.25]),
        "close view has no seated antenna rear bracket mount"));
    failures.push(t_true(mast != () && close_vec(mast["xformOp:translate"], [0.0, 0.25, 0.0])
        && (mast["radius"] - 0.02).abs() <= EPS
        && (mast["height"] - 0.5).abs() <= EPS,
        "close view has a detached mast or rod"));
    failures.push(t_true(yaw != () && close_vec(yaw["xformOp:translate"], [0.0, 0.5, 0.0]),
        "close view has a detached dish support"));
    failures.push(t_true(dish != () && close_vec(dish["xformOp:scale"], [0.45, 0.45, 0.45]),
        "close view dish/feed scale changed"));
    failures.push(t_true(present(ROOT + "/Antenna/YawHead/DishGimbal/DishHead/FeedArm")
        && present(ROOT + "/Antenna/YawHead/DishGimbal/DishHead/LinkAperture"),
        "close view is missing the dish feed or link endpoint"));
    failures.push(t_true(present(ROOT + "/WifiRadio/RadioHousing")
        && present(ROOT + "/WifiRadio/Whip"),
        "close view is missing the rear bracket radio"));
    this.done = true;
    report_verdict(failures, "LUNOKHOD2 ANTENNA MOUNT VISUAL", "LUNOKHOD2_ANTENNA_MOUNT_VISUAL");
}

fn on_stop(me,ctx) {
    if !this.done {
        this.done = true;
        report_verdict(["Lunokhod antenna visual stopped before its composed observations"],
            "LUNOKHOD2 ANTENNA MOUNT VISUAL", "LUNOKHOD2_ANTENNA_MOUNT_VISUAL");
    }
}
