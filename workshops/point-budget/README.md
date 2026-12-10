# Rover Point-Budget Workshop

This folder contains a simulator-ready summer-school workshop in which each
team selects two complete rover configurations under a shared 100-point budget.

The basic rover platform is free. Teams spend points only on mission upgrades
such as high-torque drive, extended battery, mapping camera, relay equipment,
armor, cargo capacity, or advanced suspension.

## Workshop format

1. Each team receives 100 points.
2. The team chooses two of the ten complete rover presets.
3. The combined preset cost must be 100 points or less.
4. The two rovers are assigned complementary mission roles.
5. The instructor launches the authored scenario.
6. Mission performance and design trade-offs are reviewed after the run.

The current demonstration is a ten-rover drag race on a flat plane. It makes
the configurations visible and verifies that all presets can run together.

## Final presets

| Preset | Points | Role emphasis |
|---|---:|---|
| Speedster | 45 | fast lightweight traversal |
| Climber | 45 | traction and suspension |
| Endurance | 25 | battery and redundancy |
| Relay | 40 | communications support |
| Mapper | 35 | mapping and observation |
| Hauler | 40 | cargo transport |
| Armored | 45 | survivability |
| Scout | 35 | light reconnaissance |
| All-Rounder | 55 | balanced exploration |
| Premium | 85 | high-capability single rover |

The exact upgrade prices and combinations are defined in
[`assets/scripting/lib/workshop_point_budget.rhai`](assets/scripting/lib/workshop_point_budget.rhai).

## Folder contents

```text
workshops/point-budget/
  README.md
  install-workshop.ps1
  docs/                # build report, ramp test and validation reports
  assets/
    scripting/lib/
      workshop_point_budget.rhai
    scenarios/workshops/
      visible_configuration_drag_race.rhai
    scenes/workshops/
      point_budget_drag_race.usda
      visible_configuration_drag_race_v2.usda
      visible_configuration_drag_race_v3.usda
      visible_configuration_drag_race_v4.usda
    vessels/rovers/workshop/
      competition_scout_climber.usda
      competition_support_mobile.usda
      drag/
      configurations/
```

[`docs/REPORT.md`](docs/REPORT.md) documents how the workshop was built, the camera failure and fix,
validation evidence, current limitations, and the recommended non-UI mission
workflow.

## Install into the packaged simulator

Use the installer from the repository root:

```powershell
.\workshops\point-budget\install-workshop.ps1 `
  -SimulatorDirectory "C:\path\to\sandbox-windows-x86_64"
```

The installer copies the complete `workshops/point-budget/assets/` tree over the simulator's
`assets/` directory, checks that the required core rover assets exist, and
validates the all-rover scene. Copying or opening only the scene layers will
show the course without rovers because their `lunco://` references resolve
through the simulator asset root.

To install manually, copy the contents of `workshops/point-budget/assets/` over the
simulator's `assets/` directory while preserving the directory structure.

The authored workshop files reference core simulator assets using `lunco://`
URIs. A compatible LunCoSim sandbox installation must already provide:

- `vessels/rovers/rocker_bogie.usda`;
- `vessels/rovers/skid_rover.usda`;
- `environment/lunar_surface.usda`;
- the standard physics and Rhai runtime APIs.

## Validate

Run from the packaged simulator directory:

```powershell
.\sandbox.exe --validate assets/scripting/lib/workshop_point_budget.rhai
.\sandbox.exe --validate assets/scenarios/workshops/visible_configuration_drag_race.rhai
.\sandbox.exe --validate scenes/workshops/point_budget_drag_race.usda
```

The packaged scene validator resolves scene paths from the asset root, so its
scene path begins with `scenes/`, not `assets/scenes/`.

## Render the comparison

```powershell
$env:WGPU_BACKEND = "vulkan"
.\sandbox.exe `
  --scene scenes/workshops/point_budget_drag_race.usda `
  --offscreen `
  --record-offline logs/point_budget_drag_race.mp4 `
  --record-frames 480 `
  --record-fps 30 `
  --record-size 1280x720
```

This generates a 16-second, 1280 × 720, 30 fps comparison video.

## Current non-UI workflow

The simulator already supports loading the presets, checking a two-rover
budget, placing rovers at authored start positions, controlling them with Rhai,
and recording the result. Until the selection UI is added, an instructor can
prepare a team scenario by referencing the two selected configuration assets.

The next recommended addition is a small scenario configuration containing two
preset IDs and start positions, plus JSON or CSV result export for mission
completion, timing, failures, communication coverage, and remaining energy.
