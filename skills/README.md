# Summer Space School — twin skills

Task-oriented runbooks for **this twin**, written for AI agents (and useful to
contributors). Same convention as the engine's `skills/` folder in
`luncosim-workspace/usd`: each `SKILL.md` carries a `description` with the
phrases that trigger it, and an agent harness loads it automatically.

These cover what is specific to the Summer Space School twin — its scenario
scene, its sites, its lessons. Anything about the **engine** (authoring
components, writing rhai in general, running the sim, the geo-asset pipeline)
lives in the engine's own `skills/`.

| Skill | Use it when you want to… |
|---|---|
| [**terrain-scenarios**](terrain-scenarios/SKILL.md) | Add a landing site, move a POI or route, retune a terrain overlay, or debug "the scene looks like the wrong site" — the `terrain` variantSet, per-site routes/placements, the layer-map network, and the lessons that read them |

## Where things live

| What | Where |
|---|---|
| The scenario scene (all sites) | `sim/scenes/traverse.usda` |
| Lessons (rhai) | `sim/tutorials/` |
| Terrain manifest | `Assets.toml` |
| Baked terrain (**git-ignored**) | `.cache/terrain/<site>/` |
| Design docs | `docs/design/14_SCENARIO_DESIGN.md` (§4a = the multi-site model), `docs/design/18_VIZ_NODEGRAPH_DESIGN.md`, `docs/design/19_INGEST_TILING_AND_CACHE.md` |
| Remote-sensing handoff | `docs/REMOTE_SENSING_HANDOFF.md` |
| Apollo 15 survey numbers | `docs/SURVEY.md`, `docs/TERRAIN_REPORT.md` |

## Engine skills you will reach for alongside these

In the LunCoSim source checkout's `skills/` directory:

| Skill | For |
|---|---|
| **geo-assets** | Download an LROC/PDS DTM, bake heightmap + colour/normal/slope maps, cache model |
| **author-scenario** | rhai behaviour in general — missions, waypoints, hooks |
| **author-tutorial** | The guided-lesson format the SS1–SS4 track uses |
| **build-usd-scene** | Assembling a scene from existing assets |
| **inspect-simulation** / **test-via-api** | Verifying a change in the running app |

## Conventions that bite here

- **Baked terrain is never committed** — `.cache/` is
  git-ignored by policy. The processed Apollo 15 payload is nevertheless
  distributed with this Twin; it is separate from the private engine cache
  managed by each local LunCoSim installation.
- **Elevations are absolute body-datum metres.** The DEM pipeline does not
  rebase to a local zero; a prim authored at `y ≈ 0` is kilometres in the sky.
- **A local USD opinion beats a variant opinion** (LIVRPS). Site-specific
  attributes belong inside the terrain variants, never on the base prim.
- **Twin rhai is compiled by no test in either repo.** Check it by hand after
  editing — see the skill's §3.
