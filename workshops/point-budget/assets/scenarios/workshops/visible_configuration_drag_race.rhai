// Close-up race for ten visible point-budget configurations.

fn on_start(me) {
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
    this.t = 0.0;
    this.started = false;
    this.finished = false;

    for i in 0..10 {
        if this.rovers[i] < 0 {
            print("[visible-race] ERROR missing " + this.names[i]);
            this.finished = true;
        } else {
            brake(this.rovers[i]);
        }
    }
}

fn on_tick(me) {
    if this.finished { return; }
    this.t += dt();

    if this.t < 6.0 {
        for rover in this.rovers { brake(rover); }
        return;
    }

    if !this.started {
        this.started = true;
        notify_kind("GO: visible configuration race", "success");
        print("[visible-race] GO");
    }

    let race_time = this.t - 6.0;
    for i in 0..10 {
        let rover = this.rovers[i];
        if this.finish_times[i] >= 0.0 {
            brake(rover);
        } else if world_pos(rover)[2] <= -6.0 {
            this.finish_times[i] = race_time;
            brake(rover);
            print("[visible-race] FINISH " + this.names[i] + " " + race_time);
        } else {
            drive(rover, 0.60, 0.0);
        }
    }

    if race_time >= 14.0 {
        for rover in this.rovers { brake(rover); }
        emit("VISIBLE_CONFIGURATION_RACE_COMPLETE", true);
        this.finished = true;
    }
}

fn on_stop(me) {
    for rover in this.rovers {
        if rover != () && rover >= 0 { brake(rover); }
    }
}
