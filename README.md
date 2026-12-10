# Summer Space School — LunCoSim twin

A [LunCoSim](https://github.com/LunCoSim/lunco-sim) twin for a lunar rover
workshop. Students build a rover, plan a traverse in QGIS on real LROC NAC
terrain (Apollo 15, Hadley Rille), check the route against the rover's physics,
then drive it and get a score.

This whole repository is the twin: open its folder in LunCoSim.

## Install

1. **Install LunCoSim.** Download the installer for your platform from
   [LunCoSim releases](https://github.com/LunCoSim/lunco-sim/releases).
   ([Nightly builds](https://github.com/LunCoSim/lunco-sim-updates/releases)
   are also available.) On Windows, use the DX12 graphics backend.

2. **Download the twin:** **Code → Download ZIP** on GitHub and unpack it
   anywhere, or `git clone https://github.com/LunCoSim/summer-space-school.git`.

3. **Open it.** Start LunCoSim, choose **File → Open Folder/Twin…** and select
   the unpacked folder (the one containing `twin.toml`). The rover workshop
   scene loads by default.

   From the command line you can start a specific scene instead:

   ```bash
   luncosim --scene /path/to/summer-space-school/sim/scenes/traverse_apollo15.usda
   ```

4. **Download the assets (first launch only).** The lunar terrain and imagery
   are not part of the download. The first time you open the twin, LunCoSim
   asks for them: choose **Download and prepare** and keep the app open while
   it downloads and processes them (progress is under
   **Settings → Data & libraries**). Until it finishes, the traverse scenes
   have no terrain; the rover workshop scene works without it. This needs an
   internet connection once; see [Terrain data](#terrain-data) for offline and
   classroom setups.

5. **Start the lessons.** Open the 🎓 **Tutorials** menu, choose
   **🛰️ Summer Space School** and go through the lessons in order:
   The Site → Check the Route → Fly the Route → Radio Shadow → Scored Run.
   Students can keep the [operator quick reference](docs/operator-quick-reference.html)
   open beside the simulator.

   > Open this twin first in a session. Opening another twin before it
   > unregisters the Summer Space School lessons until LunCoSim restarts.

## Terrain data

The real lunar terrain is generated data, so it is **not committed** to the
repository. LunCoSim downloads and prepares it into `.cache/terrain/` inside
the twin folder the first time you open the twin (step 4 above). Without it,
the traverse scenes have no terrain. The rover workshop scene doesn't need it.

- **On first launch:** choose **Download and prepare** when LunCoSim asks.
  Progress, retries and rebuilds are under **Settings → Data & libraries**.
  See [docs/terrain.md](docs/terrain.md).
- **Offline:** if a release ZIP is published on
  [this repository's releases](https://github.com/LunCoSim/summer-space-school/releases),
  it already contains the terrain.
- **For a workshop:** prepare one folder with its `.cache/` and copy it to each
  machine. Don't have every laptop download it over venue Wi-Fi.
- **To generate it,** you need a LunCoSim source checkout, because the
  `lunco-assets` tool is not part of the installed app:

  ```bash
  cd summer-space-school
  LUNCOSIM_WS=/path/to/lunco-sim scripts/fetch_territory.sh apollo15
  LUNCOSIM_WS=/path/to/lunco-sim scripts/fetch_territory.sh apollo15-maps  # ortho, normal, slope maps
  scripts/fetch_territory.sh --list   # other candidate sites
  ```

  `--all` fetches every candidate site, about 3 GB. Add `QUALITY=coarse` for a
  quick quarter-resolution bake.

## What's inside

| Path | Contents |
| --- | --- |
| `twin.toml` | Twin manifest: scenes, SysML requirements, verification cases, settings |
| `sim/scenes/` | Rover workshop, traverse sites, missions (`missions/`) and test scenes (`tests/`) |
| `sim/rovers/` | School skid rover and Lunokhod 2; see `WORKSHOP.md` and `ROVER_MISSION.md` |
| `sim/models/` | Modelica subsystem models (power, thermal, radio, recorder, mast…) |
| `sim/tutorials/`, `sim/scenarios/` | Lessons and Rhai scenario/test scripts |
| `ui/`, `tools/` | Runtime HUD surfaces and Rhai tools |
| `Assets.toml` | Terrain sources and processing for every candidate site ([how it works](docs/terrain.md)) |
| `scripts/` | Terrain fetching, acceptance gates, release packaging |
| `docs/` | [Handover, site survey, terrain and reference docs](docs/README.md); design history in `docs/design/` |
| `workshops/point-budget/` | A separate rover point-budget workshop; [its README](workshops/point-budget/README.md) explains how to install it |

## Checks

The acceptance gates run the installed `luncosim` headless against the twin.
If `luncosim` is not on your `PATH`, copy `.env.example` to `.env` and set
`LUNCOSIM_BIN`:

```bash
cp .env.example .env          # only if luncosim is not on PATH
bash scripts/test_tutorials.sh
```

`scripts/test_*.sh` holds the other gates (rover workshop, missions, terrain
contact, Lunokhod 2 physics…).

## Making a release

1. Bump `version` in `twin.toml`.
2. Generate the terrain (above), then run `scripts/package_release.sh`.
3. Attach `dist/summer-space-school-<version>.zip` to a new GitHub release.

## Workshop networking

Run multiplayer sessions on a LAN only. Access control is not enforced yet, so
any connected client can send any command. The host must not be reachable
from outside the room.

## License

[Apache License 2.0](LICENSE). The lunar terrain comes from NASA's LRO
(LROC NAC DTMs), which is public domain.
