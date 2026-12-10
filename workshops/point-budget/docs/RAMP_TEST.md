# Extended Rover Ramp Test

This extension keeps the original short drag race intact and adds a separate
42-metre course for comparing all ten point-budget rover presets over a shared
ramp.

## Course

| Property | Value |
|---|---:|
| Start | Z = 14 m |
| Finish | Z = -28 m |
| Distance | 42 m |
| Lane spacing | 5 m |
| Throttle | 0.60 |
| Stationary lineup | 6 s |
| Test window | 30 s |

The obstacle spans all ten lanes:

- six-metre ascent at 12 degrees;
- three-metre level crest;
- six-metre descent at 12 degrees.

The ramp rises approximately 1.3 metres above the course. The three-part shape
tests climbing, crest transition, and descent without an unrealistic drop-off.

## Files

```text
assets/scenarios/workshops/point_budget_ramp_test.rhai
assets/scenes/workshops/visible_configuration_ramp_test_v1.usda
assets/scenes/workshops/point_budget_ramp_test.usda
docs/13_extended_ramp_test.md
docs/14_extended_ramp_render_validation.md
```

## Validate

After copying `workshops/point-budget/assets/` over the packaged simulator's `assets/`
directory, run:

```powershell
.\sandbox.exe --validate assets/scenarios/workshops/point_budget_ramp_test.rhai
.\sandbox.exe --validate scenes/workshops/point_budget_ramp_test.usda
```

Both canonical targets passed the packaged validator with exit code 0.

## Run locally

```powershell
$env:WGPU_BACKEND = "vulkan"
.\sandbox.exe `
  --scene scenes/workshops/point_budget_ramp_test.usda `
  --offscreen `
  --record-offline logs/point_budget_ramp_test.mp4 `
  --record-frames 1080 `
  --record-fps 30 `
  --record-size 1280x720
```

The full local verification produced an H.264, 1280 × 720, 30 fps, 36-second
recording with 1,080 frames and a successful full decode.

Generated MP4s, logs, posters, and inspection frames remain local and are not
included in this repository update.
