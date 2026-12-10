# Point-Budget Rover Presets

These ten rover assets are the pickable configurations for the summer-school
competition. Every preset includes the free basic platform. Only its listed
upgrades consume points.

| Preset | Asset | Points | Upgrades |
|---|---|---:|---|
| Speedster | `config_01_speedster_final.usda` | 45 | high-torque drive, lightweight frame, hard tires |
| Climber | `config_02_climber.usda` | 45 | high-torque drive, cleated tires, advanced suspension |
| Endurance | `config_03_endurance.usda` | 25 | extended battery, redundant computer |
| Relay | `config_04_relay.usda` | 40 | long-range relay, extended battery, equipment mast |
| Mapper | `config_05_mapper.usda` | 35 | mapping camera, equipment mast, extended battery |
| Hauler | `config_06_hauler.usda` | 40 | cargo pack, high-torque drive, cleated tires |
| Armored | `config_07_armored.usda` | 45 | armor, redundant computer, high-torque drive |
| Scout | `config_08_scout.usda` | 35 | mapping camera, cleated tires, lightweight frame |
| All-Rounder | `config_09_all_rounder.usda` | 55 | high-torque drive, cleated tires, extended battery, mapping camera |
| Premium | `config_10_premium.usda` | 85 | advanced suspension, high-torque drive, cleated tires, extended battery, mapping camera, long-range relay |

The authoritative prices and preset compositions are defined in:

```text
assets/scripting/lib/workshop_point_budget.rhai
```

The team rule is:

```text
rover A points + rover B points <= 100
```

`config_01_speedster.usda` is an earlier 40-point development asset. Do not use
it for the workshop. `config_01_speedster_final.usda` is the canonical
45-point Speedster.
