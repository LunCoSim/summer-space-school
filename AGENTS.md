# Notes for AI agents and contributors

This repository **is** a LunCoSim twin: `twin.toml` at the root is its manifest,
and the root folder is what users open in LunCoSim. Keep it that way — do not
move the twin back into a subfolder.

## Layout

| Path | What |
| --- | --- |
| `twin.toml` | Twin manifest: scenes, SysML, verification cases, shared settings |
| `Assets.toml` | Terrain sources and processing (read by `lunco-assets`); baked into `.cache/terrain/` (git-ignored), see `docs/terrain.md` |
| `sim/` | Scenes, rovers, Modelica models, Rhai scenarios and lessons |
| `ui/`, `tools/` | Runtime HUD surfaces and Rhai tools |
| `scripts/` | Terrain fetching, acceptance gates (`test_*.sh`), release packaging |
| `docs/` | Handover and reference docs; `docs/design/` is design history |
| `workshops/point-budget/` | Separate point-budget workshop: its `assets/` are copied into the simulator's `assets/` |
| `skills/` | Agent runbooks for this twin (start with `skills/README.md`) |

## Rules

- Paths inside the twin are relative to the repository root (`sim/…`, not
  `space-school-twin/sim/…`).
- This repository is public. Write everything in English, and never commit
  personal data (names, emails, phone numbers, local paths such as `/home/<user>`),
  private links (meeting recordings, internal chats) or client correspondence.
- Never commit generated terrain (`.cache/`), `.env`, media (`*.png`, `*.mp4`)
  or release ZIPs (`dist/`).
- Run the relevant `scripts/test_*.sh` gate after changing a scene, lesson or
  rover. They need an installed `luncosim` (see `.env.example`).
- Releases: bump `version` in `twin.toml`, run `scripts/package_release.sh`, and
  attach `dist/summer-space-school-<version>.zip` to a GitHub release.
