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

//! SS2 — Follow the remote-sensing Route (Space School track).
//!
//! The teams don't invent a path — the remote-sensing section analyses the
//! slope map and hands them a route that stays inside the rover's safe angle
//! (task §3.3). This lesson: receive that route, sanity-check it, and drive it to
//! the POI and back.
//!
//! The route is READ FROM THE SCENE — the `/Traverse/Route/W*` waypoint prims,
//! authored per TERRAIN VARIANT in `traverse.usda`. Switch the site and the
//! route switches with it; this lesson drives whatever the active variant
//! supplies, and `route_check.rhai` judges the same points. That is also the
//! shape the remote-sensing handoff wants (they return waypoints; waypoints
//! become prims). A CSV/GeoJSON→prim converter is an optional small core add
//! later (see docs/design/06_CORE_VS_EXTERNAL_SPLIT.md §3); nothing here changes when it
//! lands.
//!
//! ── Ground points are [x, z] ONLY. Y comes from the terrain. ─────────────────
//!
//! Waypoint heights are authored from the surveyed DEM crop. Runtime checks use
//! the shared terrain oracle, so a re-crop must update the USD route and cannot
//! be hidden by a guessed height.
/// The remote-sensing route: start → out across the plain → into the cavity on its
/// gentlest radial, the one line whose grade a rover can hold.
///
/// Read from `/Traverse/Route/W0..Wn` — the scene's own waypoint prims, which
/// the active terrain variant supplies. Probed BY INDEX rather than by walking
/// `children()`: the order of these points IS the route, and entity-registry
/// order is not authored order. Stops at the first gap.
///
/// Ground [x, z]; height is re-taken from the terrain when used (`at`), so a
/// re-crop of the DTM moves the route with it. `route()[0]` is the rover's
/// authored start — the return leg homes on it, so keep W0 there in the scene.
///
/// AXES: +X = east, +Z = south (North = −Z).
///
/// Empty until the scene has loaded (the launcher mounts the lesson's declared
/// world asynchronously, just before this script runs) — every
/// caller must tolerate `[]`; the nav steps re-read the list each tick rather
/// than closing over it.
///
/// WHY IT DETOURS (apollo15 variant, 4 m baseline — the baseline is part of the
/// number; 2 m is adjacent-pixel noise on a 2 m/px DTM, see docs/SURVEY.md):
///   NW start → (-260,260)   651 m   15.9°   out on the plain
///   → (-65,374)             226 m   16.3°   swinging round to the SSW entry
///   → (121,87)              339 m   19.4°   onto the gentle radial
///   → floor (150,2)          90 m   19.8°   the descent — ON the 199° line
/// Route worst 19.8°; the naive straight NW→POI line is 25.5°.
///
/// (121,87) IS NOT DECORATIVE. It puts the descent on the crater's gentlest
/// radial — bearing 199° from the floor, the only line that grades 20.3°. An
/// earlier route entered the same SSW *sector* but not along that line, so its
/// descent measured 26.0° — STEEPER than the naive line it was meant to beat,
/// which inverted the whole lesson. Move that waypoint off the radial in the
/// scene and the exercise silently stops working. The change4 variant carries
/// the same structure on a gentler landform (9.6° entry vs a 19.0° naive line).
///
/// THE LADDER (slip limit = atan(mu)): on apollo15 the awful rover
/// (mu=0.4 ⇒ 21.8°) clears this route with 2.0° to spare and FAILS the naive
/// line by 3.7°. That is the point of §3.2: on the bad rover, the remote-sensing map is
/// what earns you the run.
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
/// `on_ground` is the only terrain-to-target conversion in the Rhai prelude: it
/// reads the analytic height field, returns absolute body-datum Y, and returns
/// `()` off-field so invalid authoring is visible instead of being masked.
fn at(p) {
    on_ground(p[0], p[1])
}

fn on_start(me,ctx) {
    emit("school.lesson.started","FlyTheRoute");
    // The launcher requests this lesson's world through RunScenarioAsset before
    // this hook runs; this script only owns the lesson presentation and policy.
    notify_kind("Space School · Fly the Route", "info");
    hint("The remote-sensing team authored a route in USD. It does NOT go straight at the target — it swings wide to enter on the one bearing a rover can hold. Take control, follow the route line down to the Point of Interest on the floor below, then bring it back out.");
}

fn route_has_control(me) { is_controlled(find("/Traverse/Rover")) }

fn route_lesson_started(me) {
    hint("Follow the authored route line. It marks a path the remote-sensing team checked against the slope map — stay on it and you stay inside the rover's safe angle. Sanity-check as you go: if a waypoint sits on ground that looks too steep for YOUR rover, trust your eyes.");
}

fn route_poi_reached(me) { notify_kind("You are down. Now the second half — and the half teams forget: get back OUT. Retrace the route; do not try to climb the near wall.", "info"); }
fn at_route_poi(me) { distance(find("/Traverse/Rover"), find("/Traverse/POI")) < 8.0 }
fn at_route_home(me) {
    let points = route();
    points.len() > 0 && arrived(find("/Traverse/Rover"), at(points[0]), 12.0)
}
fn route_lesson_finished(me) { notify_kind("There and back — a complete traverse.", "success"); }

fn mission(me) {
    [
        objective("possess", #{ text: "Take control of your rover", done: Fn("route_has_control"), on_complete: Fn("route_lesson_started") }),
        objective("reach_poi", #{ text: "Follow the route to the Point of Interest", requires: ["possess"], done: Fn("at_route_poi"), dwell: 0.5, on_complete: Fn("route_poi_reached") }),
        objective("return_home", #{ text: "Bring the rover back to the start", requires: ["reach_poi"], done: Fn("at_route_home"), dwell: 0.5, on_complete: Fn("route_lesson_finished") }),
    ]
}

fn on_event(me,evt,ctx) {
    if evt.name == "MISSION_COMPLETE" {
        hint("You flew the authored route to the POI and back. Next: what happens when the surface-base link drops.");
        notify_kind("Route flown 🎉 — on to Radio-Shadow", "success");
    }
}
