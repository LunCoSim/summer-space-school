# Step 13 Report: Extended Ramp Test

## Goal

Extend the ten-rover comparison course and add a shared obstacle that tests
climbing, crest transition, and controlled descent.

## Course revision

| Property | Previous race | Ramp test |
|---|---:|---:|
| Start position | Z = 14 m | Z = 14 m |
| Finish position | Z = -6 m | Z = -28 m |
| Test distance | 20 m | 42 m |
| Race timeout | 14 s | 30 s |
| Lane spacing | 5 m | 5 m |
| Throttle | 0.60 | 0.60 |

The ground and lane markings were extended so the complete approach, obstacle,
run-out, and finish remain supported.

## Ramp geometry

The obstacle spans all ten lanes and contains three collidable sections:

1. a six-metre ascent at 12 degrees;
2. a three-metre level crest;
3. a six-metre descent at 12 degrees.

The ramp rises approximately 1.3 metres above the course. A three-part profile
was chosen instead of a single inclined slab so the test does not end in an
unrealistic drop.

Blue entry and exit markers identify the obstacle zone.

## Simulator files

```text
assets/scenarios/workshops/point_budget_ramp_test.rhai
assets/scenes/workshops/visible_configuration_ramp_test_v1.usda
assets/scenes/workshops/point_budget_ramp_test.usda
```

The original short drag race remains unchanged.

## Runtime behavior

- six-second stationary lineup;
- simultaneous start;
- throttle 0.60 and steering 0.0 for every rover;
- finish recorded at Z = -28 m;
- each finishing rover brakes independently;
- unfinished rovers are reported as DNF after 30 seconds.

## Camera

The fixed race camera was moved higher and farther back, and its look-at target
was shifted toward the middle of the longer course. The inherited rover cameras
remain disabled through the existing corrected scene layer.

## Validation command

Run from `sandbox-windows-x86_64`:

```powershell
.\sandbox.exe --validate assets/scenarios/workshops/point_budget_ramp_test.rhai
.\sandbox.exe --validate scenes/workshops/point_budget_ramp_test.usda
```

## Suggested local render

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

The 1,080-frame limit covers the six-second lineup and 30-second test window.
Generated media should remain local unless explicitly requested for publication.
