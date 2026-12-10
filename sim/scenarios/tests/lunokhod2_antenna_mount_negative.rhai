// Negative production fixture for the host-owned mount contract.
// A shared antenna has no semantic default placement; omitting the host
// transform must be observable as a rejection condition, not hidden by a
// runtime offset.

fn simulation_dependencies(me,ctx) {
    #{modelica_entities:[],entity_reads:[],entity_writes:[],query_reads:["QueryUsdPrim"],required_inputs:[]}
}

fn on_start(me,ctx) {
    this.done = false;
}

fn on_tick(me,ctx) {
    if this.done { return; }
    let path = "/Lunokhod2AntennaMountNegative/Rover/Antenna";
    let record = query("QueryUsdPrim", #{ path: path, attrs: ["xformOp:translate"] });
    let missing_mount = record != () && record.ok != false
        && record.attrs != () && record.attrs["xformOp:translate"] == ();
    this.done = true;
    report_verdict([
        t_true(missing_mount, "negative fixture unexpectedly supplied a default antenna mount")
    ], "LUNOKHOD2 ANTENNA MOUNT NEGATIVE", "LUNOKHOD2_ANTENNA_MOUNT_NEGATIVE");
}

fn on_stop(me,ctx) {
    if !this.done {
        this.done = true;
        report_verdict(["negative antenna mount fixture stopped before its rejection observation"],
            "LUNOKHOD2 ANTENNA MOUNT NEGATIVE", "LUNOKHOD2_ANTENNA_MOUNT_NEGATIVE");
    }
}
