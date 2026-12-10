# Step 14 Report: Extended Ramp Render Validation

## Result

**PASS.**

The extended 42-metre ramp-test scene validated and completed a full local
offscreen recording.

## Validated files

```text
assets/scenarios/workshops/point_budget_ramp_test.rhai
assets/scenes/workshops/point_budget_ramp_test.usda
```

Both passed the packaged simulator validator with exit code 0.

## Local recording

```text
logs/point_budget_ramp_test_v2.mp4
```

This generated media remains local and is not intended for Git publication.

## Media verification

| Property | Result |
|---|---|
| Codec | H.264 |
| Resolution | 1280 × 720 |
| Frame rate | 30 fps |
| Frames | 1,080 |
| Duration | 36.0 seconds |
| File size | 5,311,724 bytes |
| Full decode | pass |
| Fatal simulator patterns | none |

## Motion and course progression

Frames were sampled at 2, 10, 18, 28, and 35 seconds.

The lineup at 2 seconds was used as the stationary baseline. Changed,
saturated rover pixels progressed through the perspective view as follows:

| Time | Moving-field vertical bounds | Interpretation |
|---:|---|---|
| 10 s | y = 459–689 | initial approach |
| 18 s | y = 244–689 | obstacle and mid-course progression |
| 28 s | y = 70–689 | far-course progression |
| 35 s | y = 126–689 | final stopped or timed-out field |

Successive-frame PSNR:

| Frames compared | Average PSNR |
|---|---:|
| 2 s vs 10 s | 15.24 dB |
| 10 s vs 18 s | 17.25 dB |
| 18 s vs 28 s | 19.93 dB |
| 28 s vs 35 s | 25.87 dB |

The changing bounds and low-to-moderate PSNR values confirm substantial rover
motion over the extended course. The higher final PSNR is consistent with
vehicles braking after finishing or remaining stationary at timeout.

## Runtime observations

No panic, missing asset, scene-composition error, or recorder failure appeared.
The log contains the same known non-fatal sandbox warnings seen in the earlier
comparison:

- optional DejaVu Sans font missing;
- camera entity without a render graph;
- no offscreen `ShadowLodOrigin`;
- two existing unknown cosimulation input-port warnings.

## Performance note

The 1,080-frame render with ten physics vehicles is compute-bound and takes
substantially longer than real time on this machine. It remained responsive and
advanced CPU time continuously until the recorder exited.

For rapid iteration, use a shorter or lower-resolution preview. Keep the full
36-second render for final physics and media validation.
