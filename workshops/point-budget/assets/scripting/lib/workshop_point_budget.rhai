// Authoritative summer-school point budget.
// Basic platform systems are free; only mission upgrades consume points.

fn workshop_free_basics() {
    [
        "chassis",
        "standard_wheels",
        "standard_motors",
        "standard_battery",
        "onboard_computer",
        "short_range_radio",
    ]
}

fn workshop_upgrade_costs() {
    #{
        high_torque_drive: 20,
        hard_tires: 10,
        cleated_tires: 10,
        extended_battery: 15,
        mapping_camera: 10,
        equipment_mast: 10,
        long_range_relay: 15,
        cargo_pack: 10,
        armor: 15,
        redundant_computer: 10,
        lightweight_frame: 15,
        advanced_suspension: 15,
    }
}

fn workshop_configuration_presets() {
    #{
        speedster: #{ cost: 45, upgrades: ["high_torque_drive", "lightweight_frame", "hard_tires"] },
        climber: #{ cost: 45, upgrades: ["high_torque_drive", "cleated_tires", "advanced_suspension"] },
        endurance: #{ cost: 25, upgrades: ["extended_battery", "redundant_computer"] },
        relay: #{ cost: 40, upgrades: ["long_range_relay", "extended_battery", "equipment_mast"] },
        mapper: #{ cost: 35, upgrades: ["mapping_camera", "equipment_mast", "extended_battery"] },
        hauler: #{ cost: 40, upgrades: ["cargo_pack", "high_torque_drive", "cleated_tires"] },
        armored: #{ cost: 45, upgrades: ["armor", "redundant_computer", "high_torque_drive"] },
        scout: #{ cost: 35, upgrades: ["mapping_camera", "cleated_tires", "lightweight_frame"] },
        all_rounder: #{ cost: 55, upgrades: ["high_torque_drive", "cleated_tires", "extended_battery", "mapping_camera"] },
        premium: #{ cost: 85, upgrades: ["advanced_suspension", "high_torque_drive", "cleated_tires", "extended_battery", "mapping_camera", "long_range_relay"] },
    }
}

fn workshop_team_cost(first_id, second_id) {
    let presets = workshop_configuration_presets();
    if !(first_id in presets) || !(second_id in presets) { return -1; }
    presets[first_id].cost + presets[second_id].cost
}

fn workshop_team_valid(first_id, second_id) {
    let cost = workshop_team_cost(first_id, second_id);
    cost >= 0 && cost <= 100
}
