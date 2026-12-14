// Extended 42 m comparison with a shared ascent, crest, and descent ramp.

fn on_start(me, ctx) {
    this.rovers = [
        find("/VisibleConfigurationRace/Speedster"),
        find("/VisibleConfigurationRace/Climber"),
        find("/VisibleConfigurationRace/Endurance"),
        find("/VisibleConfigurationRace/Relay"),
        find("/VisibleConfigurationRace/Mapper"),
        find("/VisibleConfigurationRace/Hauler"),
        find("/VisibleConfigurationRace/Armored"),
        find("/VisibleConfigurationRace/Scout"),
        find("/VisibleConfigurationRace/AllRounder"),
        find("/VisibleConfigurationRace/Premium"),
    ];
    this.names = ["Speedster", "Climber", "Endurance", "Relay", "Mapper", "Hauler", "Armored", "Scout", "All-Rounder", "Premium"];
    this.finish_times = [-1.0, -1.0, -1.0, -1.0, -1.0, -1.0, -1.0, -1.0, -1.0, -1.0];

    for i in 0..10 {
        if this.rovers[i] < 0 { throw "[ramp-test] missing " + this.names[i]; }
        brake(this.rovers[i]);
    }
}

fn start_race(me) {
    this.start_s = elapsed_seconds();
    notify_kind("GO: 42 m ramp test", "success");
    print("[ramp-test] GO");
    for rover in this.rovers { drive(rover, 0.60, 0.0); }
}

// One rover drives until it crosses the finish line, then brakes.
fn lane(i) {
    seq([
        wait_until(|me| world_pos(this.rovers[i])[2] <= -28.0),
        once(|me| {
            this.finish_times[i] = elapsed_seconds() - this.start_s;
            brake(this.rovers[i]);
            print("[ramp-test] FINISH " + this.names[i] + " " + this.finish_times[i]);
        }),
    ])
}

fn finish_race(me) {
    for i in 0..10 {
        brake(this.rovers[i]);
        if this.finish_times[i] < 0.0 { print("[ramp-test] DNF " + this.names[i]); }
    }
    emit("POINT_BUDGET_RAMP_TEST_COMPLETE", true);
}

fn task(me, ctx) {
    let lanes = [];
    for i in 0..10 { lanes.push(lane(i)); }
    seq([
        wait(6.0),
        once(Fn("start_race")),
        par_race([par_all(lanes), wait(30.0)]),
        once(Fn("finish_race")),
    ])
}

fn on_stop(me, ctx) {
    for rover in this.rovers {
        if rover != () && rover >= 0 { brake(rover); }
    }
}
