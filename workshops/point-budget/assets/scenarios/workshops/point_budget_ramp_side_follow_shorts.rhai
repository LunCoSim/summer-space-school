// Immediate-action drive for the keyframed side-tracking camera.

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
    this.t = 0.0;
    this.finished = false;

    for rover in this.rovers {
        if rover < 0 {
            print("[side-follow-shorts] ERROR missing rover");
            this.finished = true;
        }
    }

    play_animation();
    print("[side-follow-shorts] GO");
}

fn on_tick(me) {
    if this.finished { return; }
    this.t += dt();

    for rover in this.rovers {
        if world_pos(rover)[2] <= -14.0 {
            brake(rover);
        } else {
            drive(rover, 0.60, 0.0);
        }
    }

    if this.t >= 16.0 {
        for rover in this.rovers { brake(rover); }
        emit("POINT_BUDGET_SIDE_FOLLOW_SHORTS_COMPLETE", true);
        this.finished = true;
    }
}

fn on_stop(me) {
    for rover in this.rovers {
        if rover != () && rover >= 0 { brake(rover); }
    }
}
