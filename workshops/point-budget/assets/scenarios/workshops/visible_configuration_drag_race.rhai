// Close-up race for ten visible point-budget configurations.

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
        if this.rovers[i] < 0 { throw "[visible-race] missing " + this.names[i]; }
        brake(this.rovers[i]);
    }
}

fn start_race(me) {
    this.start_s = elapsed_seconds();
    notify_kind("GO: visible configuration race", "success");
    print("[visible-race] GO");
    for rover in this.rovers { drive(rover, 0.60, 0.0); }
}

// One rover drives until it crosses the finish line, then brakes.
fn lane(i) {
    seq([
        wait_until(|me| world_pos(this.rovers[i])[2] <= -6.0),
        once(|me| {
            this.finish_times[i] = elapsed_seconds() - this.start_s;
            brake(this.rovers[i]);
            print("[visible-race] FINISH " + this.names[i] + " " + this.finish_times[i]);
        }),
    ])
}

fn finish_race(me) {
    for rover in this.rovers { brake(rover); }
    emit("VISIBLE_CONFIGURATION_RACE_COMPLETE", true);
}

fn task(me, ctx) {
    let lanes = [];
    for i in 0..10 { lanes.push(lane(i)); }
    seq([
        wait(6.0),
        once(Fn("start_race")),
        par_race([par_all(lanes), wait(14.0)]),
        once(Fn("finish_race")),
    ])
}

fn on_stop(me, ctx) {
    for rover in this.rovers {
        if rover != () && rover >= 0 { brake(rover); }
    }
}
