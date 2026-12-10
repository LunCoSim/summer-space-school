// Run against the authored Apollo 15 traverse through RunScenarioAsset.
fn simulation_dependencies(me, params) {
    #{ modelica_entities: [], entity_reads: [], entity_writes: [],
       query_reads: ["CosimStatus", "GetBrokenConnections"], required_inputs: [] }
}
fn on_start(me, params) { this.done = false; this.ticks = 0; }
fn on_tick(me, params) {
    if this.done { return; }
    this.ticks += 1;
    let report = query("CosimStatus");
    let paths = ["/Traverse/Rover", "/Traverse/Rover/Electrical"];
    let participants = [];
    for path in paths {
        for entity in report.entities {
            if entity.name == path { participants.push(entity); }
        }
    }
    if participants.len() != paths.len() {
        this.done = true;
        report_verdict(["Missing authored Modelica participant"], "SUMMER MODELICA STARTUP", "SUMMER_MODELICA_STARTUP");
        return;
    }
    let failures = [];
    let settled = true;
    for entity in participants {
        if entity.modelica_error != () {
            failures.push(entity.name + ": " + entity.modelica_error);
        }
        if entity.status != "Running" || entity.modelica_current_time < 1.0 { settled = false; }
    }
    if failures.len() == 0 && !settled && this.ticks < 3600 { return; }
    failures.push(t_true(settled, "Both authored Modelica networks advance beyond one second"));
    let electrical = participants[1];
    failures.push(t_true(electrical.outputs.solar_available_power != () && electrical.outputs.solar_available_power > 0.0,
        "Panel receives physical irradiance through the network boundary"));
    failures.push(t_true(electrical.outputs.solar_current != () && electrical.outputs.solar_current > 0.0,
        "Panel delivers current to the electrical bus"));
    failures.push(t_true(electrical.outputs.soc != () && electrical.outputs.soc >= 0.0 && electrical.outputs.soc <= 1.0,
        "Battery state of charge is a solved bounded value"));
    failures.push(t_true(electrical.inputs.link_range_m != () && electrical.inputs.link_range_m > 0.0,
        "Radio receives sampled base-link range through the electrical network"));
    failures.push(t_true(electrical.outputs.link_capacity_bps != () && electrical.outputs.link_capacity_bps > 0.0 && electrical.outputs.downlink_bps > 0.0,
        "Powered radio supplies capacity and delivers stored camera traffic"));
    let wiring = query("GetBrokenConnections");
    failures.push(t_true(wiring.broken_count == 0 && wiring.pending_count == 0 && wiring.runtime_fault == ()
        && electrical.pending_initial_inputs.len() == 0 && electrical.initial_input_sources.len() == 0,
        "The admitted electrical network has no broken or pending runtime connections"));
    this.done = true;
    report_verdict(failures, "SUMMER MODELICA STARTUP", "SUMMER_MODELICA_STARTUP");
}
