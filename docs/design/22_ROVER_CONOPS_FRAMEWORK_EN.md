# 22 — Lunar rover ConOps challenge framework

**This document is the design half: why the tasks are built this way, what the simulator can actually carry, and what has to be built.** The tasks themselves — briefs, report requirements, review criteria — are in `21_SIM_TASKS_2026-07-31_EN.md`.

Every technical claim below was checked against the repository code and assets on 26.07.2026. Anything unverified is marked as such.

---

## 1. What changes, and why

The original task set rests on one thing: **do not tip over.** Three rovers differ in how easily they roll, and the hard-tier vehicle is built around a high centre of gravity.

That is narrow as engineering. Real rovers are designed to be stable — a tip-over is not an operating regime, it is a once-per-mission catastrophe. Deliberately building a tippy machine teaches participants to fear something the profession barely contains, while showing them nothing of what the profession actually is. It also collapses the whole difficulty into steadiness of hand: a test of motor control, not of operator thinking.

The real work of an operator is **allocating resources under conflicting constraints.** There is energy for a long drive or for a long comms pass, not both. Motors heat up, and the cooling pause eats the time you did not have before the relay window. The measurement is taken, but it sits in the buffer and counts for nothing until it is downlinked. That is what belongs at the centre of a task.

**Three principles:**

1. **Tip-over stops being the content.** It stays as a penalty for gross error, but no task is built around it. Slope becomes a capability limit ("this class cannot get up there") rather than a trap ("this is where you roll").
2. **The goal is not to arrive, it is to deliver.** A measurement counts only once its data is downlinked. That one rule ties energy, comms, heat and time into a single problem.
3. **Classes differ by budget, not by instability.** The light scout is fast but short-legged with a weak antenna. The heavy vehicle crawls but works for hours and talks to Earth directly. The same task on different machines is a different problem, not a different level of care required.

---

## 2. What the simulator can actually do

Verified in code. This is the boundary the tasks must not cross.

| Capability | State | Where |
|---|---|---|
| Real Apollo 15 terrain, surveyed | ✅ | `SURVEY.md` — slope by sector, 4 m baseline |
| Slope overlay | ✅ | used in the seminar |
| Battery with charge integrator | ✅ `Battery.mo`; `power = "battery"` variant already authored on the rover asset | `assets/models/LunCo/Electrical/Battery.mo`, `six_wheel_rover.usda:332` |
| Motor heating from driving | ✅ `RoverMotorThermal.mo`; `thermal = "basic"` variant | `assets/models/RoverMotorThermal.mo` |
| Link: range, elevation mask, **terrain occlusion**, AOS/LOS events | ✅ computed against live terrain | `crates/lunco-celestial/src/link.rs` |
| Multi-hop routing through a relay | ✅ rhai over the link graph | `assets/scripting/prelude/links.rhai` |
| RF: link budget, data rate, buffer, overflow loss | ✅ `LunCo.Comms.CommsLink` with finite data service | `assets/models/LunCo/Comms/CommsLink.mo` |
| Orbital relay | ✅ asset exists, Kepler orbit | `assets/vessels/satellites/relay_sat.usda` |
| Waypoint autopilot | ✅ | used in the seminar |
| rhai scenario: objectives, scoring, link-event subscription, on-screen text | ✅ | `assets/scripting/prelude/` |

**What is missing — and therefore cannot carry a task:**

- **The Sun provides no energy.** The solar panel model's irradiance input has no cosim producer: the panel outputs whatever the scene authored, not what the sky sees. Recharging is impossible; charge only ever falls.
- **The Moon does not rotate.** No day/night, static shadows. No "beat the sunset" tasks.
- **Shadow costs nothing.** No solar heating, no shade cooling — the thermal model depends only on drive command.
- **There is no budget panel.** Charge, temperature and link state are displayed nowhere today. This is the main UI work (§9).
- **Only one map is surveyed.** Slope numbers exist for Apollo 15. Chang'e-4 and Schröter's Valley have no measurements and known lighting problems. **Tasks with numeric thresholds go on Apollo 15 only.**
- **Open renderer blocker, 26.07**: across five consecutive runs, not one produced a loaded scene and a working renderer at the same time. Until that is closed, discussing task content is premature — it is item zero on the critical path.

---

## 3. Correction: the radio shadow at Apollo 15 is not what we said

**This must be fixed before the 28 July seminar — the seminar script and the original task set both state something false.**

The Apollo 15 landing site is at 26°N. Earth sits **63.7° above the horizon** there — nearly overhead. Blocking it needs roughly 200 m of relief above the antenna. Our crater is **46 m deep.** Earth is perfectly visible from the crater floor. The Earth link does not drop there and cannot.

Promising participants that "Earth disappears behind the rim on the crater floor" puts a physics error at the centre of a task — one a sharp secondary-school student catches in a minute.

**But there is a real radio shadow there — just not that one.** A rover on the crater floor cannot see the **lander** on the plain: 46 m of rim sits between them.

Worked from the surveyed numbers in `SURVEY.md`. Crater floor at −1967.24 m, rover antenna 1.5 m above it. Lander on the plain (−1918 m) with a 3 m mast, 653 m from the target — the start of the remote-sensing route. The rim on that line lies 90 m from the target, median height −1921.04 m. The ray from antenna to mast passes the rim at −1958.76 m, i.e. **37.7 m below it.** Blocked with enormous margin; no survey tolerance recovers that.

For comparison: blocking Earth at 63.7° would need 202 m of relief over the same 100 m. We have 46.

This is not an assumption — it is exactly the geometry the link kernel computes against live terrain.

**Hence the comms model for every task:**

> The rover talks **to the lander, not to Earth.** The lander is the only downlink point. The crater floor is masked from it by terrain — honest geometry, not a game rule.

There is a bonus: this is also how real missions work. Yutu-2 on the far side has no direct Earth link at all, everything goes through the Queqiao relay. Small rovers almost never carry a direct-to-Earth antenna — they talk to the lander, and the lander talks to Earth. We are not simplifying; we are describing the norm.

**Edit to the seminar script** (block 4.3 "third death" and block 6 step 3): everywhere it says "Earth disappeared behind the rim", write "the lander disappeared behind the rim". Two words, and the statement becomes true. Same for the live demo: the indicator that drops to zero is the *lander* link.

---

## 4. The three budgets

Nobody holds more than three, least of all in forty minutes after a ninety-minute seminar. We take three and show them as three numbers on screen.

**Energy — charge, %.** Spent on driving (mostly), on transmitting, on standby. Never recovered. The target is always two-sided: reach the point *and* finish above a reserve — margin for survival heating, without which the vehicle does not live through the night. This is how real flight rules are phrased: not "get there", but "get there and keep the margin".

**Heat — motor temperature, K.** Rises while driving, falls while parked; time constant per class. Exceeding the limit is not damage but a prohibition: stop and cool. Heat trades against time and nothing else, which makes it the most legible of the three.

**Data — buffer fill, %.** A measurement fills the buffer; it empties only during a pass and only while the link holds. Overflow is data lost for good — work already done, discarded. Downlink rate falls with range to the lander, so *where* to stop for the pass is a decision.

**Time** is not a separate budget — it is the task limit. But it is the medium through which the other three collide: cooling costs time, downlinking costs time, the gentle detour costs time *and* energy.

---

## 5. Rover classes

Three classes instead of three difficulty rungs. **Different machines for different jobs.** References are prospective systems, not historical ones.

| | **Scout** | **Workhorse** | **Heavy** |
|---|---|---|---|
| Reference | CubeRover (Astrobotic), SORA-Q | MAPP (Lunar Outpost), Yutu-2 | Artemis LTV, Lunar Cruiser |
| Mass | 2–10 kg | ~200 kg | ~1500 kg |
| Speed | high | medium | low |
| Endurance | ~20 min | ~2 h | ~8 h |
| Motor heating | pause every 5–7 min driving | every 15–20 min | not a factor within a task |
| Comms | lander only, low rate | lander and relay | plus direct-to-Earth, high rate |
| Buffer | small, overflows fast | medium | large |
| Slope capability | clears the gentle ramp | clears it | clears it |

**Slope capability is identical across all three, deliberately.** The single gentle descent (SSW, 20.3° at a 4 m baseline) is drivable by every class; the steep sectors (N, 31.1°) by none. The class decides not "can I get there" but **"how long do I last and who can I talk to".** That is how instability is removed as content.

At the console:

- **Scout** — permanent hurry. Arrives fast, ends fast. Every cooling stop is time out of budget, every wasted manoeuvre is charge. Lander-only comms at low rate, so passes are long and little data fits: you work in short sorties with returns to coverage.
- **Heavy** — permanent waiting. Charge and heat cover everything, but it crawls. Making the comms window is the only real problem, solvable only by a route planned right the first time. In exchange it talks to Earth directly and dumps its buffer in seconds.
- **Workhorse** — both problems at half strength and no free solutions.

The same task fails for different reasons on the scout and on the heavy. That is the required differentiation.

---

## 6. The comms model

Three tiers, increasing in difficulty. None reduces to "can you see Earth".

**Tier A. Link to the lander.** The lander stands on the plain with a mast antenna. The link holds while no terrain sits between rover and mast. It drops on the crater floor and in gullies, and returns on the climb. Computed from real geometry. **This is the basis of every task.**

**Tier B. Rate falls with range.** The further from the lander, the slower the downlink. Transmitting from a kilometre out is legal but slow; coming closer is faster but costs the drive and the charge. The question becomes *where* to take the pass, not just *when*.

**Tier C. Relay window.** A satellite rises for a few minutes. Outside the window there is no downlink at all, however good the terrain. The window is published in advance, so the whole shift is planned backwards from it. This is exactly what a real operations team does: not "when it suits me" but "when the sky allows".

Tiers A and B go into 31 July. Tier C goes into the hard task, and only if the relay gets a clean run (fallback in §11).

---

## 7. Challenge type library

The reusable set. The six tasks for 31 July are assembled from the first seven; each type is one budget conflict.

| Type | Statement | What it forces |
|---|---|---|
| **Transit with reserve** | Reach a point and finish above N% charge | Short-and-steep vs long-and-gentle: the first burns current at full throttle, the second burns time and standby draw |
| **Downlink pass** | Measure inside the radio shadow, deliver the data | Where to stop for the pass: closer to the lander is faster, but it is extra distance |
| **Relay window** | Be linked and ready to transmit between T+X and T+Y | Planning backwards from a hard point; miss it and you wait for the next window or deliver nothing |
| **Thermal duty cycle** | Complete a traverse without exceeding motor temperature | Drive fast and stop, or drive slow and don't — equal on time, unequal on charge |
| **Programme selection** | Three measurement points, resource for two | What to abandon. The correct answer is to give something up, not to heroically fit it all in |
| **Blind leg** | An unlinked stretch is driven on autopilot | The plan must be right in advance: you cannot intervene |
| **Return with reserve** | Return to the lander above N% charge for night heating | The return budget is computed before departure, not after |
| **Mid-shift failure** | One motor bank overheats mid-traverse, power halved | Re-planning on the fly; tests whether there was a plan at all |
| **Rover as relay** | Two vehicles: one parks on the rim and relays for the other on the floor | Cooperative work and role assignment. The strongest type — and the most technically risky |

The last two are held for the next iteration.

---

## 8. Verification: the shift summary

**The single most valuable request to development.** Today a task is checked by eyeballing five screenshots, and with budgets that falls apart: charge, temperature and buffer change every second, so a snapshot "at a moment" proves nothing.

Have the scenario print one panel at the end of an attempt:

```
SHIFT SUMMARY — task 3.1
Elapsed                  1:12:40
Measurements taken       2 of 3   (points B, C)
Data delivered           2 of 2   ✓
Lost to overflow         0 %
Minimum charge           31 %
Charge at finish         58 %     (target ≥ 55)  ✓
Peak motor temperature   309 K    (limit 312)    ✓
Time without link        14:20
Cooling pauses           4
Tip-overs                0
```

One screenshot verifies the whole task. For us that is ten teams in an evening versus ten teams over the weekend. Technically it is pure rhai over mechanisms that already exist — reading ports, subscribing to link events, printing a line. Nothing new in the core.

---

## 9. The budget panel and Lunica's role

Participants **model nothing and edit nothing.** Lunica is used read-only: three plots — charge, motor temperature, buffer fill. That is precisely what a flight engineer on a real shift watches, and precisely what seminar block 4.2 preaches ("don't watch the rover, watch the data").

Cheap to build: the models already run inside the scene (the motor thermal model compiles on scene load — visible in the tester's logs), their outputs already reach the signal registry, and the plot widget already works for Modelica. The work is connecting the two and stripping everything else off the panel.

**Mandatory minimum if the plots do not make it:** one persistent line of text over the viewport —

```
Charge 62 %  ·  Motors 291 K / 312  ·  Buffer 40 %  ·  Link: NONE
```

The persistent-hint mechanism already exists and is used in the tutorials. This is a few lines of rhai and fully satisfies "the budget must be visible". Plots are a nice improvement; the text line is the condition for the tasks working at all.

**Non-negotiable rule:** never introduce a budget the participant cannot see. An invisible budget is a lottery, not a task.

---

## 10. Build list before 30.07

In increasing cost. Everything above the fold is load-bearing.

**Zero. The renderer blocker.** Five runs, none working end to end. Nothing else is meaningful until it closes.

**Required:**

1. **Switch task scenes to `power = "battery"` and `thermal = "basic"`.** Already authored on the rover asset — a one-line edit per scene.
2. **Parameterise the three classes.** Battery capacity to hit 20 min / 2 h / 8 h endurance. Thermal: time constant τ = `c_th/k_loss`; the limit is reached after roughly 1.9·τ of full-throttle driving; equilibrium = `t_env + heat_w/k_loss`. Target: a cooling pause every 5–7 min for the Scout, 15–20 for the Workhorse, outside task duration for the Heavy. Numbers come from test runs, not from paper.
3. **Place the lander with mast on the plain**, author it as a link node; rover as the second node. The pattern is copied wholesale from the existing comms scene.
4. **Confirm the lander link actually drops on the crater floor** and returns on the climb. Geometry says it must (§3), but this needs to be *seen*, not inferred.
5. **On-screen budget line** (§9 minimum).
6. **Shift summary** (§8).
7. **Drive every task ourselves**, start to finish. This is where real time limits and reserve thresholds come from. The charge reserve in particular must be tuned by test run: too generous and there is no task, too tight and nobody passes.
8. **Seminar script edit** — "Earth" → "the lander" in blocks 4.3 and 6.3 (§3). Five minutes of work; removes a physics error.

**Desirable:**

9. Three plots in Lunica instead of the text line.
10. Range-dependent downlink rate (comms tier B). `CommsLink.mo` is written and self-contained; it needs scene binding. **Fallback:** a pass counts if the rover holds the link for N seconds — pure rhai, works without the model.
11. Relay with a pass window (tier C) — for the future. **Fallback for 31 July:** the window is announced by a scenario timer and the brief calls it a scenario rule, honestly, rather than orbital mechanics.

**Cut order if time runs short:** plots first (the text line remains), then range-dependent rate (fixed pass duration remains), then the third measurement point in task 3.1 (two remain — the task gets easier but does not break). **Do not cut** the thermal budget or the lander link; everything else rests on them.

---

## 11. Risks

| Risk | Response |
|---|---|
| Renderer blocker still open on the 28th | The seminar cannot run without the simulator. Decision needed by the 27th, otherwise we need a fallback lesson format |
| Budget panel not ready | Text line (§9). Without it we do not ship these tasks — reverting to the original task set wholesale is more honest than an invisible budget |
| Thresholds mis-tuned, nobody passes | Volunteer calibration after the 28 July seminar (already on the organisers' plan). Volunteer runs 1.1 and 2.1; we adjust from the result |
| Three budgets overload a 40-minute slot | Level 1 carries one budget, level 2 carries two. If that is still too much, drop the thermal limit from level 2 — it is not the point there anyway |
| Slope numbers exist only for Apollo 15 | All six tasks on Apollo 15. Variety comes from vehicle class and start position, not from the map |
| Multiplayer will not take the load | Tasks are single-player and local. The "rover as relay" type is not used on 31 July |

---

## 12. What the participant takes away

The original task set taught: **it is easy to tip over on the Moon.** True, but narrow.

This version teaches: **on the Moon there is never enough of anything, and the operator's job is deciding what to sacrifice.** Energy does not come back. Data that was not downlinked does not exist. Motors heat, and the time spent cooling is gone. A good shift is not one where everything got done — it is one where the team decided in advance what they would *not* do, and the decision turned out right.

That is exactly what seminar block 4 is about: crew roles, "notice, stop, report", the engineer cutting the scientist's plan. The tasks will finally test what the seminar teaches.
