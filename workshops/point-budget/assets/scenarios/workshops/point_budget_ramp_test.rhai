// Extended 42 m comparison with a shared ascent, crest, and descent ramp.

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
            print("[ramp-test] ERROR missing " + this.names[i]);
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
        notify_kind("GO: 42 m ramp test", "success");
        print("[ramp-test] GO");
    }

    let race_time = this.t - 6.0;
    for i in 0..10 {
        let rover = this.rovers[i];
        if this.finish_times[i] >= 0.0 {
            brake(rover);
        } else if world_pos(rover)[2] <= -28.0 {
            this.finish_times[i] = race_time;
            brake(rover);
            print("[ramp-test] FINISH " + this.names[i] + " " + race_time);
        } else {
            drive(rover, 0.60, 0.0);
        }
    }

    if race_time >= 30.0 {
        for i in 0..10 {
            brake(this.rovers[i]);
            if this.finish_times[i] < 0.0 {
                print("[ramp-test] DNF " + this.names[i]);
            }
        }
        emit("POINT_BUDGET_RAMP_TEST_COMPLETE", true);
        this.finished = true;
    }
}

fn on_stop(me) {
    for rover in this.rovers {
        if rover != () && rover >= 0 { brake(rover); }
    }
}
