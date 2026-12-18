// Run against the settled Apollo 15 workshop before driving the rover.
// Native contact must retain the same centimetre-scale relief as the oracle.
fn simulation_dependencies(me, ctx) {
    #{modelica_entities: [], entity_reads: [find_path("/Traverse/Rover"), find_path("/Traverse/Terrain")],
      entity_writes: [], query_reads: ["QueryEntity", "QueryUsdPrim", "TerrainHeight", "Raycast"], required_inputs: []}
}

// Probe the centre, edge midpoints and corners of the upright station pad.
fn pad_seated() {
    let pad = query("QueryUsdPrim", #{path: "/Traverse/Base/FootPad", geometry_bounds: true}).geometry_bounds;
    if pad == () { return false; }
    for x in [pad.min[0], pad.center[0], pad.max[0]] {
        for z in [pad.min[2], pad.center[2], pad.max[2]] {
            let ground = query("TerrainHeight", #{x: x, z: z}).height;
            if ground == () || ground < pad.min[1] || ground >= pad.max[1] { return false; }
        }
    }
    true
}

fn on_start(me, ctx) { this.done = false; }

fn on_tick(me, ctx) {
    if this.done { return; }
    let rover = query("QueryEntity", #{id: find_path("/Traverse/Rover")});
    let hits = 0;
    let worst = 0.0;
    // Outside the chassis and its wheel colliders, within the body-driven ring.
    for ix in 0..21 {
        for iz in 0..21 {
            let x = rover.position[0] - 3.3 + ix * 0.05;
            let z = rover.position[2] - 0.5 + iz * 0.05;
            let analytic = query("TerrainHeight", #{x: x, z: z});
            let contact = query("Raycast", #{origin: [x, analytic.height + 0.5, z],
                dir: [0.0, -1.0, 0.0], max: 1.0, solid: false, exclude_sensors: true});
            if contact.hit {
                hits += 1;
                worst = max(worst, abs(contact.point[1] - analytic.height));
            }
        }
    }
    let x = rover.position[0] - 3.0;
    let z = rover.position[2];
    let height = query("TerrainHeight", #{x: x, z: z}).height;
    let short = query("Raycast", #{origin: [x, height + 0.5, z],
        dir: [0.0, -1.0, 0.0], max: 0.1, solid: false, exclude_sensors: true});
    print("TERRAIN CONTACT: samples=" + hits + ", maximum error (m)=" + worst);
    this.done = true;
    report_verdict([
        t_true(pad_seated(), "Base Camp footing meets the slope with its top face clear"),
        t_true(hits == 441, "native terrain covers the complete near-rover probe patch"),
        t_true(worst < 0.01, "native contacts retain sub-DEM crater relief within 10 mm"),
        t_true(!short.hit, "a ray ending above the terrain does not fabricate contact")
    ], "TERRAIN CONTACT", "TERRAIN_CONTACT");
}
