// ── Lunokhod 2 structure and flat-ground physics regression ─────────────────
//
// This is intentionally a real scene test, not a source-text assertion.  It
// checks the composed entity tree after the USD loader has projected it into
// physics, then settles and drives the actual raycast drivetrain.
//
// Guards:
//   * every wheel, motor, gearbox, battery, panel, and suspension carrier is
//     present at a sensible attachment location;
//   * the battery case stays inside the hull, and no two components'
//     visible parts intersect unless they are a declared mount
//     (composed geometry bounds of every part);
//   * the root remains bounded and upright while the suspension takes load;
//   * the rover travels under its authored drive ports;
//   * mounted descendants preserve their body-relative radius while driving,
//     catching a component that became an unjointed rigid body and fell away.

const SETTLE_S = 4.0;
const DRIVE_S = 8.0;
const DRIVE_SPEED = 1.2;
const ATTACH_TOL_M = 0.75;
const MAX_TILT_DEG = 30.0;

fn distance(a, b) {
    if a == () || b == () { return (); }
    vlen(vsub(a, b))
}

fn usd_attr(path, attr) {
    let result = query("QueryUsdPrim", #{ path: path, attrs: [attr] });
    if result == () || result.attrs == () { return (); }
    result.attrs[attr]
}

// Composed render-geometry AABB of one prim, in the stage frame.
fn geometry_bounds(path) {
    let result = query("QueryUsdPrim", #{ path: path, geometry_bounds: true });
    if result == () { return (); }
    result.geometry_bounds
}

fn bounds_inside(inner, outer, tolerance) {
    if inner == () || outer == () { return false; }
    for axis in 0..3 {
        if inner.min[axis] < outer.min[axis] - tolerance { return false; }
        if inner.max[axis] > outer.max[axis] + tolerance { return false; }
    }
    true
}

// Intended contact between components, by component family (the name before
// the first "_"): wheel stations, the drivetrain and the stacked mast parts
// are mounted into each other. Hull parts are mounted on by everything.
fn mount_pairs() {
    [
        ["SuspensionMounts", "Wheel"], ["SuspensionMounts", "Gearbox"],
        ["Gearbox", "Wheel"], ["Gearbox", "Motor"],
        ["Antenna", "AntennaBracket"],
        ["MastBracket", "MastFoot"], ["MastColumn", "MastFoot"], ["MastFoot", "MastHarness"],
        ["MastCollar", "MastColumn"], ["MastCollar", "MastHarness"],
        ["FrontInstrumentPanel", "Penetrometer"], ["Dosimeter", "FrontBlanket"]]
}
fn hull_families() { ["Chassis", "HullSkin", "HullRail", "HullRib"] }

fn component_family(rover, path) {
    let component = path.sub_string(rover.len()).split("/")[0];
    component.split("_")[0]
}

fn is_mount(a, b) {
    let hull = hull_families();
    if hull.contains(a) || hull.contains(b) { return true; }
    for pair in mount_pairs() {
        if (pair[0] == a && pair[1] == b) || (pair[0] == b && pair[1] == a) { return true; }
    }
    false
}

// The hidden motor collider and its suspended render sleeve describe one
// housing. A sleeve touching another station must still fail the pair scan.
fn same_housing(sleeve, body) {
    if sleeve.family != "Wheel" || body.family != "Motor" { return false; }
    let station = sleeve.component.sub_string("Wheel_".len());
    sleeve.path == sleeve.component + "/Assembly/MotorHousing"
        && body.path == "Motor_" + station + "/Body"
}

// Every pair of parts from different components whose bounds interpenetrate
// by more than 1 cm on all three axes is reported, unless the pair is a
// declared mount or both parts are hidden inside the hull. Parts are swept
// along x so only pairs whose x ranges overlap are compared, and the sweep is
// spread over the settle ticks to stay within the per-tick script budget.
fn overlap_scan_start(rover) {
    let hull = geometry_bounds(rover + "Chassis");
    let record = query("QueryUsdPrim", #{ path: rover.sub_string(0, rover.len() - 1),
        attrs: [], children: true, position: false });
    if hull == () || record == () || record.children == () || record.children.is_empty() {
        return #{ done: true, found: ["rover topology is unavailable"] };
    }
    #{ rover: rover, hull: hull, pending: record.children, parts: [], i: 0, j: 1, found: [], done: false }
}

// Bound both the returned strings and the work per tick. Querying a complete
// rigid body also returns joint and frame data that this check does not use.
fn collect_bounds(scan) {
    let paths = [];
    while !scan.pending.is_empty() && paths.len() < 24 {
        paths.push(scan.pending.pop());
    }
    let batch = query("QueryUsdPrims", #{ paths: paths, children: true,
        attrs: ["visibility"], schemas: true, position: false, geometry_bounds: true });
    if batch == () || batch.records == () || batch.records.len() != paths.len() {
        return #{ done: true, found: ["incomplete rover geometry batch"] };
    }
    let hull_parts = hull_families();
    for part in batch.records {
        for child in part.children { scan.pending.push(child); }
        let bounds = part.geometry_bounds;
        if bounds == () { continue; }
        if part.attrs.visibility == "invisible" && !part.api_schemas.contains("PhysicsCollisionAPI") {
            continue;
        }
        let family = component_family(scan.rover, part.path);
        if hull_parts.contains(family) { continue; }
        let path = part.path.sub_string(scan.rover.len());
        scan.parts.push(#{ path: path, family: family, component: path.split("/")[0],
            lo: bounds.min, hi: bounds.max, hidden: bounds_inside(bounds, scan.hull, 0.001) });
    }
    if scan.pending.is_empty() {
        if scan.parts.len() < 2 {
            return #{ done: true, found: ["insufficient geometry for rover overlap check"] };
        }
        scan.parts.sort(|a, b| if a.lo[0] < b.lo[0] { -1 } else if a.lo[0] > b.lo[0] { 1 } else { 0 });
    }
    scan
}

fn overlap_scan_step(scan, budget) {
    if !scan.pending.is_empty() { return collect_bounds(scan); }
    let tolerance = 0.01;
    let parts = scan.parts;
    let count = parts.len();
    let i = scan.i;
    let j = scan.j;
    while budget > 0 && i < count {
        let a = parts[i];
        if j >= count || parts[j].lo[0] >= a.hi[0] - tolerance {
            i += 1;
            j = i + 1;
            continue;
        }
        let b = parts[j];
        j += 1;
        budget -= 1;
        if a.component == b.component || (a.hidden && b.hidden) { continue; }
        if min(a.hi[1], b.hi[1]) - max(a.lo[1], b.lo[1]) <= tolerance { continue; }
        if min(a.hi[2], b.hi[2]) - max(a.lo[2], b.lo[2]) <= tolerance { continue; }
        if min(a.hi[0], b.hi[0]) - b.lo[0] <= tolerance { continue; }
        if is_mount(a.family, b.family) { continue; }
        if same_housing(a, b) || same_housing(b, a) { continue; }
        scan.found.push(a.path + " x " + b.path);
    }
    scan.i = i;
    scan.j = j;
    scan.done = i >= count;
    scan
}

fn near_vec3(actual, expected, tolerance) {
    if actual == () || actual.len() < 3 { return false; }
    let x_ok = (actual[0] - expected[0]).abs() <= tolerance;
    let y_ok = (actual[1] - expected[1]).abs() <= tolerance;
    let z_ok = (actual[2] - expected[2]).abs() <= tolerance;
    x_ok && y_ok && z_ok
}

fn boxes_touch(a, ah, b, bh, tolerance) {
    let x_ok = (a[0] - b[0]).abs() <= ah[0] + bh[0] + tolerance;
    let y_ok = (a[1] - b[1]).abs() <= ah[1] + bh[1] + tolerance;
    let z_ok = (a[2] - b[2]).abs() <= ah[2] + bh[2] + tolerance;
    x_ok && y_ok && z_ok
}

fn station_failures(side, sign, i, rail_pos, rail_half, tolerance) {
    let failures = [];
    let z = [-0.86, -0.29, 0.29, 0.86][i];
    let suffix = side + ("" + i);
    let strut = "/Lunokhod2Physics/Rover/SuspensionMounts/Strut_" + suffix;
    let wheel = "/Lunokhod2Physics/Rover/Wheel_" + suffix;
    let assembly = wheel + "/Assembly";
    let housing = assembly + "/MotorHousing";
    let motor = "/Lunokhod2Physics/Rover/Motor_" + suffix;
    let reducer = "/Lunokhod2Physics/Rover/Gearbox_" + suffix;
    let strut_pos = usd_attr(strut, "xformOp:translate");
    let strut_height = usd_attr(strut, "height");
    let wheel_pos = usd_attr(wheel, "xformOp:translate");
    let motor_pos = usd_attr(motor, "xformOp:translate");
    let motor_radius = usd_attr(housing, "radius");
    let aligned = near_vec3(strut_pos, [sign * 0.60, -0.4175, z], 0.001);
    failures.push(t_true(aligned, strut + " is not aligned under its rail"));
    let centered = near_vec3(wheel_pos, [sign * 0.80, -0.635, z], 0.001);
    failures.push(t_true(centered, wheel + " axle position drifted"));
    // Rest offsets come from USD. The render group already carries suspension
    // travel when the live attachment test samples its world-space pose.
    let offset = usd_attr(housing, "xformOp:translate");
    let rotation = usd_attr(assembly, "xformOp:rotateXYZ");
    let inboard = if side == "L" { rotation == () } else {
        near_vec3(rotation, [0.0, 180.0, 0.0], 0.001)
    };
    let registered = centered && inboard && near_vec3(offset, [0.22, 0.0, 0.0], 0.001);
    if registered {
        let expected = [wheel_pos[0] - sign * offset[0], wheel_pos[1], wheel_pos[2]];
        registered = near_vec3(motor_pos, expected, 0.001);
    }
    failures.push(t_true(registered, housing + " must align with its drive at rest"));
    let render_group = usd_attr(assembly, "purpose") == "render";
    render_group = render_group && usd_attr(wheel, "proxyVisibility") == "invisible";
    render_group = render_group && usd_attr(motor + "/Body", "visibility") == "invisible";
    render_group = render_group && usd_attr(reducer + "/Housing", "visibility") == "invisible";
    failures.push(t_true(render_group, wheel + " needs one moving render group"));
    let tire_ok = usd_attr(assembly + "/Tread", "radius") == usd_attr(wheel, "radius");
    failures.push(t_true(tire_ok, wheel + " tire must match the rolling radius"));
    let complete = aligned && motor_pos != () && rail_pos != ();
    complete = complete && strut_height != () && motor_radius != ();
    if complete {
        let half = [0.055, strut_height * 0.5, 0.055];
        let mounted = boxes_touch(strut_pos, half, rail_pos, rail_half, tolerance);
        let motor_half = [0.07, motor_radius, motor_radius];
        mounted = mounted && boxes_touch(strut_pos, half, motor_pos, motor_half, tolerance);
        failures.push(t_true(mounted, strut + " must bridge rail and housing"));
    } else {
        failures.push(strut + " missing carrier geometry");
    }
    failures
}

fn side_failures(side, sign, origin, chassis_half, tolerance) {
    let failures = [];
    let rail = "/Lunokhod2Physics/Rover/SuspensionMounts/Rail_" + side;
    let rail_pos = usd_attr(rail, "xformOp:translate");
    let rail_scale = usd_attr(rail, "xformOp:scale");
    let rail_half = [0.0, 0.0, 0.0];
    if rail_scale != () {
        rail_half[0] = rail_scale[0] * 0.5;
        rail_half[1] = rail_scale[1] * 0.5;
        rail_half[2] = rail_scale[2] * 0.5;
    }
    let rail_shape = near_vec3(rail_scale, [0.08, 0.07, 2.04], 0.001);
    failures.push(t_true(rail_shape, rail + " does not span every wheel station"));
    let rail_expected = [sign * 0.60, -0.31, 0.0];
    let rail_aligned = near_vec3(rail_pos, rail_expected, 0.001);
    failures.push(t_true(rail_aligned, rail + " is not at the hull-side carrier station"));
    if rail_pos != () && rail_scale != () {
        let rail_mounted = boxes_touch(rail_pos, rail_half, origin, chassis_half, tolerance);
        failures.push(t_true(rail_mounted, rail + " does not overlap the chassis body"));
    }
    for i in 0..4 {
        let station = station_failures(side, sign, i, rail_pos, rail_half, tolerance);
        for failure in station { failures.push(failure); }
    }
    failures
}

// Check the authored visual load path, not only whether the ECS descendants
// survived. A scene can keep every prim in the hierarchy while a rail, strut,
// or axle still has a millimetre-scale air gap. QueryUsdPrim reads the composed
// USD attributes used to build the live scene, so this remains a real runtime
// regression rather than a source-text check.
fn structural_failures(overlap_scan) {
    let failures = [];
    let chassis_scale = usd_attr("/Lunokhod2Physics/Rover/Chassis", "xformOp:scale");
    let battery_pos = usd_attr("/Lunokhod2Physics/Rover/Battery", "xformOp:translate");
    let panel_pos = usd_attr("/Lunokhod2Physics/Rover/SolarPanel", "xformOp:translate");
    let panel_scale = usd_attr("/Lunokhod2Physics/Rover/SolarPanel", "xformOp:scale");
    let rear_pos = usd_attr("/Lunokhod2Physics/Rover/RearCap", "xformOp:translate");
    let rear_scale = usd_attr("/Lunokhod2Physics/Rover/RearCap", "xformOp:scale");

    failures.push(t_true(near_vec3(chassis_scale, [1.50, 0.59, 1.70], 0.001),
        "chassis final dimensions are not the authored Lunokhod envelope"));
    failures.push(t_true(near_vec3(battery_pos, [0.0, 0.0, 0.0], 0.001),
        "battery is not centred inside the chassis"));
    failures.push(t_true(near_vec3(panel_pos, [0.0, 0.298, 0.0], 0.001),
        "solar panel is not seated on the chassis deck"));
    failures.push(t_true(near_vec3(panel_scale, [0.24, 0.20, 0.48], 0.001),
        "solar panel is not the full deck-sized collecting surface"));
    failures.push(t_true(near_vec3(rear_pos, [0.0, 0.0, 0.86], 0.001),
        "rear cap is not seated on the chassis rear face"));
    failures.push(t_true(near_vec3(rear_scale, [1.42, 0.50, 0.08], 0.001),
        "rear cap does not close the equipment body"));

    if chassis_scale == () {
        return failures;
    }
    let chassis_half = [chassis_scale[0] * 0.5, chassis_scale[1] * 0.5, chassis_scale[2] * 0.5];
    let origin = [0.0, 0.0, 0.0];
    let tolerance = 0.01;

    // The pack's case is sized through its Body prim; its composed geometry,
    // not an authored scale, must stay inside the hull.
    let rover = "/Lunokhod2Physics/Rover/";
    let chassis_bounds = geometry_bounds(rover + "Chassis");
    failures.push(t_true(bounds_inside(geometry_bounds(rover + "Battery/Body"), chassis_bounds, 0.001),
        "battery case protrudes from the chassis body"));
    failures.push(t_true(overlap_scan != () && overlap_scan.done,
        "part overlap scan did not finish during settling"));
    if overlap_scan != () {
        failures.push(t_true(overlap_scan.found.is_empty(), `parts intersect: ${overlap_scan.found}`));
    }

    if rear_pos != () && rear_scale != () {
        let rear_half = [rear_scale[0] * 0.5, rear_scale[1] * 0.5, rear_scale[2] * 0.5];
        failures.push(t_true(boxes_touch(rear_pos, rear_half, origin, chassis_half, tolerance),
            "rear cap has an air gap at the chassis end face"));
    }

    for side in ["L", "R"] {
        for i in 0..4 {
            let suffix = side + ("" + i);
            let motor = "/Lunokhod2Physics/Rover/Motor_" + suffix;
            let gearbox = "/Lunokhod2Physics/Rover/Gearbox_" + suffix;
            let motor_rotation = usd_attr(motor, "xformOp:rotateXYZ");
            let gearbox_rotation = usd_attr(gearbox, "xformOp:rotateXYZ");
            failures.push(t_true(near_vec3(motor_rotation, [0.0, 90.0, 0.0], 0.001),
                motor + " housing axis is not aligned with its X axle"));
            failures.push(t_true(near_vec3(gearbox_rotation, [0.0, 90.0, 0.0], 0.001),
                gearbox + " housing axis is not aligned with its X axle"));
        }
    }

    for side in ["L", "R"] {
        let sign = 1.0;
        if side == "L" { sign = -1.0; }
        let side_results = side_failures(side, sign, origin, chassis_half, tolerance);
        for failure in side_results { failures.push(failure); }
    }
    failures
}

fn descendants(root) {
    let out = [];
    let stack = [];
    for c in children(root) { stack.push(c); }
    let guard = 0;
    while stack.len() > 0 {
        guard += 1;
        if guard > 500 { break; }
        let e = stack.pop();
        out.push(#{ id: e, label: name(e) });
        for c in children(e) { stack.push(c); }
    }
    out
}

fn simulation_dependencies(me, ctx) {
    let root = "/Lunokhod2Physics/Rover";
    let rover = find_path(root);
    let reads = [rover];
    for part in descendants(rover) { reads.push(part.id); }
    #{ modelica_entities: [rover, find_path(root + "/Electrical")],
       entity_reads: reads, entity_writes: [rover],
       query_reads: ["QueryUsdPrim", "QueryUsdPrims"], required_inputs: [] }
}

fn on_start(me, ctx) {
    this.rover = find_or_none("/Lunokhod2Physics/Rover");
    this.electrical = find_or_none("/Lunokhod2Physics/Rover/Electrical");
    this.t = 0.0;
    this.phase = "settle";
    this.start_pos = ();
    this.baseline = [];
    this.samples = 0;
    this.max_tilt = 0.0;
    this.solar_power_peak = 0.0;
    this.solar_available_power_peak = 0.0;
    this.drive_power_samples = 0;
    this.solar_incidence = ();
    this.soc = ();
    this.structural_failures = [];
    this.overlap_scan = ();

    this.required_paths = [
        "/Lunokhod2Physics/Rover/Chassis",
        "/Lunokhod2Physics/Rover/RearCap",
        "/Lunokhod2Physics/Rover/SolarPanel",
        "/Lunokhod2Physics/Rover/Battery",
        "/Lunokhod2Physics/Rover/Electrical",
        "/Lunokhod2Physics/Rover/SuspensionMounts",
        "/Lunokhod2Physics/Rover/SuspensionMounts/Rail_L",
        "/Lunokhod2Physics/Rover/SuspensionMounts/Rail_R",
    ];
    this.sides = ["L", "R"];
    for side in ["L", "R"] {
        for i in 0..4 {
            let suffix = side + ("" + i);
            let motor = "/Lunokhod2Physics/Rover/Motor_" + suffix;
            let gearbox = "/Lunokhod2Physics/Rover/Gearbox_" + suffix;
            let wheel = "/Lunokhod2Physics/Rover/Wheel_" + suffix;
            this.required_paths.push(motor);
            this.required_paths.push(gearbox);
            this.required_paths.push(wheel);
        }
    }

    print("[lunokhod2] structure + flat-ground physics test started");
}

fn on_tick(me, ctx) {
    if this.phase == "done" { return; }
    if this.rover == () {
        fail_fast("/Lunokhod2Physics/Rover was not composed", "LUNOKHOD2 PHYSICS", "LUNOKHOD2_PHYSICS");
        this.phase = "done";
        return;
    }

    this.t += dt();
    let p = world_pos(this.rover);
    let tilt = tilt_deg(this.rover);
    if tilt >= 0.0 && tilt > this.max_tilt { this.max_tilt = tilt; }
    if this.electrical != () && this.electrical >= 0 {
        let solar = get(this.electrical, "solar_power");
        let available = get(this.electrical, "solar_available_power");
        let incidence = get(this.electrical, "solar_incidence");
        let soc = get(this.electrical, "soc");
        if solar != () && solar > this.solar_power_peak { this.solar_power_peak = solar; }
        if available != () && available > this.solar_available_power_peak {
            this.solar_available_power_peak = available;
        }
        // The live panel is illuminated during this fixture. Its surplus can
        // offset the traction load after the patrol reaches its goal, so the
        // flat-ground test only requires the solved battery boundary to remain
        // observable. Lunar Shift owns the separate loaded-traverse SoC and
        // discharge acceptance where a shadowed drive is authored.
        if this.phase == "drive" && get(this.electrical, "battery_net_power") != () {
            this.drive_power_samples += 1;
        }
        if incidence != () { this.solar_incidence = incidence; }
        if soc != () { this.soc = soc; }
    }

    if this.phase == "settle" {
        brake(this.rover);
        if this.overlap_scan == () {
            this.overlap_scan = overlap_scan_start("/Lunokhod2Physics/Rover/");
        } else if !this.overlap_scan.done {
            this.overlap_scan = overlap_scan_step(this.overlap_scan, 400);
        }
        if this.t < SETTLE_S { return; }

        this.start_pos = p;
        this.structural_failures = structural_failures(this.overlap_scan);
        let all = descendants(this.rover);
        for part in all {
            let r0 = distance(world_pos(part.id), p);
            let entry = #{};
            entry.id = part.id;
            entry.label = part.label;
            entry.r0 = r0;
            this.baseline.push(entry);
        }
        // Publish the goal once; the authored Modelica guidance law drives it.
        let goal = [this.start_pos[0], this.start_pos[1], this.start_pos[2] - 12.0];
        let command = modelica_waypoint(this.rover, goal, DRIVE_SPEED, 1.0, 0.0);
        if command == () || command.ok == false {
            fail_fast("Modelica waypoint command was rejected", "LUNOKHOD2 PHYSICS", "LUNOKHOD2_PHYSICS");
            this.phase = "done";
            return;
        }
        this.phase = "drive";
        this.t = 0.0;
        print("[lunokhod2] settled; descendants baselined=" + this.baseline.len());
        return;
    }

    this.samples += 1;
    if this.t >= DRIVE_S {
        modelica_waypoint_stop(this.rover);
        this.phase = "done";
        verdict(this);
    }
}

fn verdict(s) {
    let fails = [];
    let root_end = world_pos(s.rover);
    let travelled = distance(root_end, s.start_pos);
    let delta_x = root_end[0] - s.start_pos[0];
    let delta_z = root_end[2] - s.start_pos[2];
    let easy_no_load_speed = usd_attr("/Lunokhod2Physics/Rover/Motor_L0", "inputs:no_load_speed");
    fails.push(t_moved(travelled, 3.0, "rover travel"));
    fails.push(t_true(easy_no_load_speed != () && (easy_no_load_speed - 1389.15).abs() < 0.01,
        "default rover variation is not easy (no-load speed " +
        r2(easy_no_load_speed) + " rad/s)"));
    fails.push(t_true(delta_z < -1.0,
        "autopilot drove away from its -Z goal (delta z " + r2(delta_z) + " m)"));
    fails.push(t_true(delta_x.abs() < 1.5,
        "autopilot introduced an unexplained lateral drift (delta x " + r2(delta_x) + " m)"));
    fails.push(t_bounded(root_end, 100.0, "rover final position"));
    fails.push(t_range(s.max_tilt, 0.0, MAX_TILT_DEG, "maximum body tilt"));
    fails.push(t_true(s.samples > 100, "drive phase did not run enough physics ticks"));
    fails.push(t_true(s.baseline.len() > 20, "composed rover descendants were not measured"));
    fails.push(t_true(s.solar_power_peak > 25.0,
        "solar panel did not generate meaningful power (peak " +
        r2(s.solar_power_peak) + " W)"));
    fails.push(t_true(s.solar_available_power_peak > 25.0,
        "solar panel did not expose incident-light production (peak " +
        r2(s.solar_available_power_peak) + " W)"));
    fails.push(t_true(s.drive_power_samples > 100,
        "battery power was not observable during the drive phase"));
    fails.push(t_present(s.solar_incidence, "solar panel incidence"));
    fails.push(t_range(s.solar_incidence, 0.0, 1.0, "solar panel incidence"));
    fails.push(t_range(s.soc, 0.0, 1.1, "battery SOC"));
    for failure in s.structural_failures { fails.push(failure); }

    let missing = 0;
    for path in s.required_paths {
        let id = find_or_none(path);
        if id == () {
            missing += 1;
            fails.push(path + ": missing composed prim");
        }
    }
    fails.push(t_true(missing == 0, "required wheel, actuator, battery, panel, or carrier prims missing"));

    // Check that each motor-to-reducer-to-wheel load path is physically near
    // its intended neighbour.  A co-located origin part or a wrong axle side
    // fails here even if it happens to remain in the root hierarchy.
    for side in s.sides {
        for i in 0..4 {
            let suffix = side + ("" + i);
            let motor = "/Lunokhod2Physics/Rover/Motor_" + suffix;
            let gearbox = "/Lunokhod2Physics/Rover/Gearbox_" + suffix;
            let wheel = "/Lunokhod2Physics/Rover/Wheel_" + suffix;
            let a = find_or_none(motor);
            let b = find_or_none(gearbox);
            let c = find_or_none(wheel);
            if a == () || b == () || c == () {
                let missing_msg = motor + " -> " + gearbox;
                missing_msg += " -> " + wheel;
                missing_msg += ": attachment endpoint missing";
                fails.push(missing_msg);
                continue;
            }
            let hub = find_or_none(wheel + "/Assembly");
            let housing = find_or_none(wheel + "/Assembly/MotorHousing");
            let case_entity = find_or_none(wheel + "/Assembly/ReductionCase");
            if hub == () || housing == () || case_entity == () {
                fails.push(wheel + " moving drive assembly missing");
            } else {
                let moving_gap = distance(world_pos(hub), world_pos(housing));
                let reducer_gap = distance(world_pos(hub), world_pos(case_entity));
                let connected = moving_gap != () && (moving_gap - 0.22).abs() < 0.001;
                connected = connected && reducer_gap != () && (reducer_gap - 0.125).abs() < 0.001;
                fails.push(t_true(connected, wheel + " drive case separated under load"));
            }
            let motor_gap = distance(world_pos(a), world_pos(b));
            let wheel_gap = distance(world_pos(b), world_pos(c));
            if motor_gap == () || motor_gap > 0.16 {
                let motor_msg = motor + " -> " + gearbox;
                motor_msg += ": gap " + r2(motor_gap) + " m";
                fails.push(motor_msg);
            }
            if wheel_gap == () || wheel_gap > 0.18 {
                let wheel_msg = gearbox + " -> " + wheel;
                wheel_msg += ": gap " + r2(wheel_gap) + " m";
                fails.push(wheel_msg);
            }
        }
    }

    let detached = 0;
    let worst = 0.0;
    let worst_label = "";
    for part in s.baseline {
        if part.r0 == () { continue; }
        let r1 = distance(world_pos(part.id), root_end);
        if r1 == () {
            fails.push(part.label + ": lost world pose during drive");
            continue;
        }
        let delta = (r1 - part.r0).abs();
        if delta > worst { worst = delta; worst_label = part.label; }
        if delta > ATTACH_TOL_M {
            detached += 1;
            fails.push(part.label + ": moved " + r2(delta) + " m relative to root");
        }
    }

    print("[lunokhod2] travel=" + r2(travelled) + " m max_tilt=" + r2(s.max_tilt) +
          " deg detached=" + detached + " worst=" + r2(worst) + " m (" + worst_label + ")");
    report_verdict(fails, "LUNOKHOD2 PHYSICS", "LUNOKHOD2_PHYSICS");
}
