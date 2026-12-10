# Final Rover Point-Budget Workshop Report

## Outcome

The simulator contains ten visibly different, pickable rover presets for a
summer-school competition. Teams receive a free basic platform and choose two
complete presets whose combined upgrade cost is no more than 100 points.

The system works now without UI. Instructors can compose the chosen USD assets
into a scenario, and the simulator can validate, drive, compare, and record
them. A clean canonical scene shows all ten configurations in a flat-course
drag race.

**Final validation status: pass.**

## Competition model

The free basic platform includes:

- chassis;
- standard wheels;
- standard motors;
- standard battery;
- onboard computer;
- short-range radio.

Only these upgrades consume points:

| Upgrade | Points |
|---|---:|
| High-torque drive | 20 |
| Hard tires | 10 |
| Cleated tires | 10 |
| Extended battery | 15 |
| Mapping camera | 10 |
| Equipment mast | 10 |
| Long-range relay | 15 |
| Cargo pack | 10 |
| Armor | 15 |
| Redundant computer | 10 |
| Lightweight frame | 15 |
| Advanced suspension | 15 |

The team rule is:

```text
rover A points + rover B points <= 100
```

The authoritative machine-readable definition is:

```text
assets/scripting/lib/workshop_point_budget.rhai
```

It provides the free-parts list, upgrade prices, preset definitions,
`workshop_team_cost`, and `workshop_team_valid`.

## Ten final rover presets

| Preset | Points | Cost calculation | Main visible modules |
|---|---:|---|---|
| Speedster | 45 | 20 + 15 + 10 | lightweight fairing |
| Climber | 45 | 20 + 10 + 15 | suspension braces |
| Endurance | 25 | 15 + 10 | extended battery, backup computer |
| Relay | 40 | 15 + 15 + 10 | battery, mast, relay dish |
| Mapper | 35 | 10 + 10 + 15 | battery, camera mast |
| Hauler | 40 | 10 + 20 + 10 | cargo bay |
| Armored | 45 | 15 + 10 + 20 | top armor, side armor, backup computer |
| Scout | 35 | 10 + 10 + 15 | compact camera mast |
| All-Rounder | 55 | 20 + 10 + 15 + 10 | battery, camera mast |
| Premium | 85 | 15 + 20 + 10 + 15 + 10 + 15 | suspension, battery, camera, mast, relay dish |

The final asset filenames and exact upgrade lists are documented in:

```text
assets/vessels/rovers/workshop/configurations/README.md
```

Use `config_01_speedster_final.usda` for Speedster.
`config_01_speedster.usda` is an obsolete 40-point development asset.

Example choices:

| Rover A | Rover B | Total | Valid |
|---|---|---:|---|
| Speedster | Climber | 90 | yes |
| Relay | All-Rounder | 95 | yes |
| Endurance | All-Rounder | 80 | yes |
| Scout | Armored | 80 | yes |
| All-Rounder | All-Rounder | 110 | no |
| Premium | Endurance | 110 | no |

Premium cannot currently be paired with another preset because the cheapest
second rover costs 25 points.

## Implementation

### Rover assets

Each preset is a small USD asset that references a validated existing
four-wheel or six-wheel rover assembly. The presets reuse the simulator's
drivetrain, rigid bodies, wheels, and physics instead of duplicating them.

Each asset then authors its relevant physical configuration and adds simple,
color-coded geometry for the important upgrades. Examples include Relay's dish,
Hauler's cargo bay, Armored's plates, and Endurance's battery. The visual
modules make configuration trade-offs understandable in a classroom recording.

### Budget logic

Prices and preset compositions are kept in Rhai rather than embedded in the
scene. This gives the future UI one catalogue to read and prevents the visual
assets from becoming the source of truth for scoring.

### Race behavior

The race scenario:

- locates the ten rover prims;
- brakes them for a six-second lineup;
- starts all ten simultaneously;
- commands throttle `0.60` and steering `0.0`;
- prints finish events and times;
- brakes each rover after the finish line;
- ends after fourteen seconds of race time.

Behavior:

```text
assets/scenarios/workshops/visible_configuration_drag_race.rhai
```

Canonical scene:

```text
assets/scenes/workshops/point_budget_drag_race.usda
```

The versioned scene layers below the canonical file are retained only as the
camera-fix history. Workshop operators should load
`point_budget_drag_race.usda`.

## Camera failure and correction

The first offscreen video did not show the rover field correctly. Six referenced
six-wheel presets inherited rover-mounted `MappingCamera` prims. The recorder
selected one of those cameras instead of the intended race camera.

The final scene:

1. uses a close fixed race camera;
2. places lanes five metres apart;
3. applies the validated lunar-surface camera configuration;
4. disables the redundant avatar camera;
5. disables the six inherited rover-mounted cameras in this race scene.

This leaves one unambiguous offscreen camera while preserving camera hardware
on the standalone rover assets.

## Reproduction

Run from the packaged `sandbox-windows-x86_64` directory.

### Validate

```powershell
.\sandbox.exe --validate assets/scripting/lib/workshop_point_budget.rhai
.\sandbox.exe --validate assets/scenarios/workshops/visible_configuration_drag_race.rhai
.\sandbox.exe --validate scenes/workshops/point_budget_drag_race.usda
```

The packaged scene validator resolves paths from its asset root. Therefore the
scene validation path begins with `scenes/`, not `assets/scenes/`.

Validate each of the ten canonical preset USD files individually after changing
its geometry or physical configuration.

### Render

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

## Verified evidence

Delivered media:

```text
logs/visible_point_configuration_drag_race_v1.mp4
logs/visible_point_configuration_drag_race_v1_poster.png
```

| Check | Result |
|---|---|
| Canonical budget Rhai | pass |
| Canonical race Rhai | pass |
| Ten final rover USD assets | pass |
| Canonical composed race scene | pass |
| Codec | H.264 |
| Resolution | 1280 × 720 |
| Frame rate | 30 fps |
| Frames and duration | 480, 16.0 seconds |
| Full video decode | pass |
| Fatal simulator patterns | none |
| Colored pixels in poster | 60,245 |
| Visible rover-field bounds | x 0–1279, y 196–659 |
| Motion check, 2 s versus 14 s | 12.90 dB PSNR |

The motion check confirms the video is not a static lineup. The poster bounds
confirm that the colored rover configurations occupy the main image.

## Available now without UI

The simulator can already:

- load any of the ten complete presets;
- calculate and reject an over-budget two-rover team;
- compose selected rovers into instructor-authored scenes;
- assign different starting positions;
- control them with Rhai mission logic;
- run the repeatable comparison race;
- print finish events and times;
- record an offscreen workshop video.

The instructor can therefore prepare team scenarios before the workshop. The
future UI only needs to display the catalogue, select two preset IDs, total the
cost, reject totals above 100, and launch a corresponding scene.

## Remaining feature gaps

- Upgrade geometry is a teaching representation, not a detailed subsystem
  simulation.
- The race changes multiple properties at once, so it is a comparison exercise
  rather than a controlled one-variable experiment.
- Finish times are logged but not exported to a durable score file.
- Mission scoring, failures, communication range, and energy use do not yet
  affect competition results.
- No selection UI reads the catalogue yet.

## Recommended next step

Create a small scenario configuration containing two preset IDs and two start
positions. At startup:

1. call `workshop_team_valid`;
2. compose or spawn the two referenced rover assets;
3. run a simplified crater-exploration objective;
4. export JSON or CSV with the selections, total points, completion state,
   arrival times, failure state, communication coverage, and remaining energy.

That provides a complete non-UI competition loop and a stable data contract for
the later UI.
