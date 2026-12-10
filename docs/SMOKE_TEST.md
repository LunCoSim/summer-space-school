# Lesson smoke test

Run the Twin-owned behavioral smoke gate from this Twin root:

```bash
./scripts/test_tutorials.sh
```

It starts the production headless LunCoSim binary on this Twin's Apollo 15 scene, launches every
authored lesson through the generic `RunScenarioAsset` command, and waits for its
authored `on_start` notification. It fails on any Rhai/tutorial runtime error,
sends typed `Exit` during cleanup, and runs the normal parser preflight first.

Lesson controls use the shared `GuidedNext`, `GuidedBack`, and `GuidedSkip`
semantic commands. The scene and lesson are ordinary USD/Rhai assets. The
optional `sim/tutorials/catalog.json` supplies the menu's grouping and explicit
scene for each lesson; it is presentation metadata, not a runtime schema.

The gate discovers `luncosim` on `PATH`. For an installed app that is not on
`PATH`, copy `.env.example` to `.env` and set `LUNCOSIM_BIN` to the installed
binary or AppImage. Set `LUNCOSIM_TEST_API_PORT` there (or in the environment)
to avoid an occupied local API port. The installed LunCoSim copy owns its
bundled assets and platform cache; the Twin gate does not redirect either.
