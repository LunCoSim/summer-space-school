// Immediate-action drive for the keyframed side-tracking camera.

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

    for rover in this.rovers {
        if rover < 0 { throw "[side-follow-shorts] missing rover"; }
    }

    play_animation();
    for rover in this.rovers { drive(rover, 0.60, 0.0); }
    print("[side-follow-shorts] GO");
}

fn lane(i) {
    seq([
        wait_until(|me| world_pos(this.rovers[i])[2] <= -14.0),
        once(|me| brake(this.rovers[i])),
    ])
}

fn finish_drive(me) {
    for rover in this.rovers { brake(rover); }
    emit("POINT_BUDGET_SIDE_FOLLOW_SHORTS_COMPLETE", true);
}

fn task(me, ctx) {
    let lanes = [];
    for i in 0..10 { lanes.push(lane(i)); }
    // The take always lasts 16 s; rovers that arrive early stay braked.
    seq([
        par_all([par_all(lanes), wait(16.0)]),
        once(Fn("finish_drive")),
    ])
}

fn on_stop(me, ctx) {
    for rover in this.rovers {
        if rover != () && rover >= 0 { brake(rover); }
    }
}
