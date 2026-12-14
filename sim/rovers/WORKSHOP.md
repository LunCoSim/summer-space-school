# Rover Mission Lab

Open `SummerSpaceSchool`. Its default `rover_workshop.usda` presents the rover close up on the Apollo 15 DEM. The main task is a **three-angle photographic survey** of the marked boulder. An optional resource exercise compares two 20 MB downlink attempts. A group has a driver, a science operator and a mission controller. Rotate roles between attempts.

The workshop uses a **100 MB teaching recorder** and an optional, labeled communications screen near the start. The normal rover retains its 8 GB recorder, full battery, actual motor limits and physical time. MB/GB are decimal. The screen is a classroom prop, not Apollo hardware. There is no simulated Earth disappearance: the peer is the local base mast.

## Three-angle photo survey

1. Assign a driver, camera operator and mission controller. The labelled survey
   boulder is about 20 m ahead of the starting rover. Switch **Science cameras
   on/off** on, select a mast stereo eye in the first camera window, and keep
   its image mode **Color**. Pan/tilt until the boulder is near the image centre:
   use the panel buttons for 30° steps, or hold I/K (tilt) and J/L (pan) to aim
   continuously. The keys follow the keyboard settings for auxiliary controls 1–4.
2. Press **Take survey photo** for a wide context image from 18–30 m. A valid
   image must keep the target within 12° of the optical axis and have a clear
   native sight line. The image counts only after its PNG saves successfully.
3. Drive around the boulder and take a close detail from 6–12 m. Each new view
   must be at least 5 m from every previous pose and at least 35° around the
   boulder. Changing pan or pressing capture repeatedly from one place fails.
4. Take the third image from another side, 6–30 m away. Switch science off,
   leave radio on and drain the recorder below 0.1 MB, then **Finish survey**.
   Compare scale, parallax, shadows and the visible faces of the boulder.

Images are saved under the running application's `target/survey-<actor>-<n>.png`.
The exact source identity, request token and admitted pose associate each saved
artifact with its observation. `school.photo.accepted`, `school.photo.rejected`
and `school.photo.result` expose progress. PNG size is not the simulated data
volume: Modelica continues to own the configured stream, finite recorder and
radio throughput. Image effects do not create simulated CPU or electrical load.

## Three-minute systems opening

| Time | Facilitator action | What participants should notice |
|---|---|---|
| 0:00–0:35 | Identify the wheels, solar deck, mast, front/rear hazard cameras and base. Open **Systems cutaway**. | Power enters the EPS; the OBC commands equipment. Essential services and shed-able payload have separate branches. |
| 0:35–1:15 | Press **Next demo step** twice; **Science cameras on/off** and **Transmit / quiet** are now observing with RF quiet. Pan/tilt, invert, then home the mast. Select mast/front/rear views. | Camera movement has finite speed. Science costs watts and fills memory even without transmission. The inset is a live rendered camera view; the modeled Mbps describe traffic, not an image codec. |
| 1:15–2:15 | Next step enables RF. Enable the optional teaching screen, take control and drive north around it near z = −368 m. Drive behind it (z greater than −367 m, x near −380 m), then back around an end. | Base sight line changes geometrically. RF capacity and actual delivery fall to zero while occluded. Data remains in nonvolatile memory. Use the local x/z position inspector for facilitator rehearsal. |
| 2:15–3:00 | Restore sight of the base and leave RF on. Stop science; watch stored data drain. Advance the final demo step. | Actual downlink and delivered MB rise; capacity is a ceiling, not delivered science. Explain the resource choice before beginning the exercise. |

Use **Payload power** once to show the contingency: science and the dosimeter lose valid measurements; the OBC, recorder and hazard cameras remain powered. Restore it before the exercise. A camera inset is an optical visualization, not proof that acquisition is powered: the mission panel names observation and payload status separately.

## Optional resource exercise: two attempts

1. Finish the introduction and transmit until stored data is below 0.1 MB. Press **Begin attempt**. The timer and accepted/delivered/lost-data baselines start here; **Finish attempt** refuses an incomplete observation or less than 20 MB delivered.
2. Agree when to observe and transmit. The driver controls the route, the science operator the mast and acquisition, and the mission controller the buffer, radio and power. Use the semantic input hints in the app for driving controls.
3. Press **Finish attempt**. The card retains elapsed time, delivered MB, lost MB and battery change in percentage points. Stop acquisition and drain the buffer before repeating.
4. Rotate roles, change **one** choice, and begin attempt 2. Compare the two retained rows. Both runs share the same evolving physical battery, temperature and recorder counters; starting states are not secretly reset. A negative battery drop means net charging. Do not call this a controlled hardware benchmark.

Suggested choice: collect continuously through an outage versus stop science before the recorder fills. At 5.000256 Mbps, a 100 MB buffer takes about 160 seconds to fill without downlink. Hazard traffic continues while science is off. Use stored MB and power W in a short session; the physical battery percentage changes slowly.

For a new group reopen the workshop scene. The named HUD and feed are scene scoped; a full reset starts the physical state again. The original traverse and the other school lessons remain selectable scenes.

## Secondary investigation: exposure

Open **Systems cutaway**, press **Exposure step**, and watch the prescribed environment change from 10 to 100 µGy/h. Measured rate has finite response and detector dead-time losses. Accumulated measured dose integrates only while valid. With payload power off, a retained reading is marked **INVALID / RETAINED**; it is not a measurement of zero exposure. The environment is prescribed, not a site forecast or a shielding calculation.

## Useful presentation choices

Start with the external hardware view and one inset. Waypoint labels and small 0.35 m route markers remain visible; link beams stay hidden. Use the cutaway and causal diagram only when explaining systems. Ask participants to predict a change before pressing a control, then explain the observed power/data consequence. The goal is a successful mission decision, not a tour of inspectors.

`rover_workshop::begin()`, `finish()` and `next_demo_step()` invoke the same semantic actions as the UI. Results are published as typed `school.workshop.result` events. The authoritative equipment equations and fidelity limits are in [ROVER_MISSION.md](ROVER_MISSION.md).

## Stereo, multiple views and HUD settings

The standard rover HUD is visible when the workshop opens, with the rover
under local control and the upright outside camera selected. It supplies the
normal speed, attitude, position and link readouts. Workshop controls have a
separate surface on the electrical network, alongside the standard HUD.

**Stereo left + right** opens the two real mast cameras together, separated by
23 cm. Both follow the physical pan/tilt bodies. Mast pointing works while
science acquisition is idle; it requires the powered OBC and payload bus.
The telemetry card shows actual angles and requested targets. With payload
power off, the mast holds position and reports that a new target is queued.
Each camera window has a picker
for any live projected camera, including both stereo eyes, all four hazard
cameras and the external camera. **+ Camera window** adds an independent view;
move, resize or close each window individually (maximum eight). Closing a view
does not change another view or the main external camera. Acquisition validity
and the rendered optical views remain distinct.

The camera picker, resolution menu and **+ View** share one toolbar. Choose a
fixed preset from 480 × 270 through 3840 × 2160, **Match view window (live)**
to follow the displayed image area's physical pixels after resizing, or
**Use app window** to copy the current application window's resolution.
Resolution and camera selection are independent for every view. A rejected
allocation keeps the last valid image and shows its reason in the menu.

**HUD settings** switches the controls panel to its settings page, and shows the
panel again if it was folded or **Main controls** hid it. Choose which power,
data, comms, mast and mode readouts to show; **Done** returns to the controls.
Each group choice is retained as a `ui.school_hud_group_*` Twin setting. Which
page is open is screen state (`SetRuntimeUiValues`) and is not saved.
Right-click a mission/telemetry card to change width, text size and dragging for
the current scene. **Fold / unfold** in the Rover Mission Lab header hides or
shows the control buttons; the title and status stay visible. The choice is the
Twin setting `ui.school_controls` (also **Main controls** in HUD settings), so it
is kept across reloads. The header and the buttons are two surfaces anchored at
the top right, so they are not draggable. The Twin-owned `ui/` manifest, HTML
and CSS supply the editable layout and button catalog.

The opaque teaching screen is hidden in the opening view. Enable it in HUD settings or advance to demonstration step 3. Its label identifies it as a teaching prop, and the classroom control switches visibility, physical contact and native radio occlusion together. Retracting the screen restores the radio path even when the rover stays behind it. Both this control and **Systems cutaway** operate live and leave the USD document generation unchanged.

The main outside view starts on the dedicated upright `WorkshopView` camera. **Main view home** returns there; **Outside follow** switches to the existing surface-aware rover-follow controller. Navigation camera motion and mast inversion are separate controls.

## Power and image experiments

Science and hazard groups have independent explicit on/off switches. They draw
8 W and 6 W respectively when actively acquiring, with zero off-state demand
in this study. Opening, closing or selecting views never changes those switches.
Mast motor demand rises during a slew and returns to the 0.4 W controller load
when settled. EPS bus availability can shed payload acquisition and prevent
mast motion while essential hazard and OBC services continue.

The main Camera picker includes the onboard eyes, grouped by rover and
searchable by rover, camera name or path. Each image window has the same grouped
picker. Its **Image/Depth** menu changes Color or native rendered Depth, near/far
range, read/shot/row noise, dropout, intensity quantization, seed and animation.
Depth uses red nearby, amber in between and green far away, with sky black.
Depth is opaque axial distance, not simulated stereo matching. The range is a
display scale; use short ranges for driving and wider ranges for the landscape.
**Shader workflow** accepts a library shader asset; edit it and call
`ReloadShader` for live changes. All camera windows retain independent settings.

The standard HUD uses larger speed, attitude, height, heading and link readouts;
detailed telemetry stays in the browser and configurable workshop card. Power,
comms and operating mode are shown by default; data and mast details are optional
HUD groups. Shared rover geometry supplies the same enclosure to the operational
and test scenes. The invisible chassis primitive remains the physical collider.
