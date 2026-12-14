# Terrain data for this Twin

On first launch, choose **Download and prepare** in the startup prompt. The
four Apollo 15 entries supply ground terrain, surface imagery, surface
normals and the slope overlay bound by the terrain material. Other candidate sites and reference maps are optional. Preparation
runs while the app stays open; required terrain holds physics until ready.
A reboot is unnecessary.

Use **Settings → Data & libraries** for progress, source links, failure details,
retry, Rebuild, and Reload scene after a deliberate rebuild. LunCoSim includes
its UI fonts. Earth and Moon imagery is an optional download.

**Users:** the terrain is not part of the twin download. The first time you
open the twin, LunCoSim asks to download it: choose **Download and prepare**
and keep the app open until it finishes. Use **Settings → Data & libraries**
for progress, retries and rebuilds. The rest of this page is for maintainers.

Every site the runtime DEM reader can load is materialised under this Twin's
generated `.cache/terrain/` folder. A scene references one by the logical USD
path `demSource = @terrain/<site>@`; the runtime resolves that identity through
the Twin's authored tree, Twin-local generated terrain, and the local LunCoSim
asset cache. A baked site looks like:

```
terrain/<site>/
  .bakekey                     # content-address stamp of the bake that made this site
  materials/textures/
    heightmap.tif              # square float64 GeoTIFF, metres, georef in its tags
    ortho.png                  # (optional) real orthophoto crop  → albedo layer
    normal.png                 # (optional) world-space normal map → normal layer
    slope.png                  # (optional) LROC colorized slope   → mineral layer
    shade.png / clrgrad.png    # (optional) hillshade / elevation-colour references
```

The baked data is generated and git-ignored in the Twin's own `.cache/`. Raw downloaded products do
not live here either: the LunCoSim asset pipeline keeps shared source downloads
in its platform cache and reuses them across Twins and installations. The
Apollo 15 processed outputs remain Twin-owned because they are part of this
Twin's portable terrain payload.

Everything is declared in this twin's `Assets.toml` and materialised by the
LunCoSim `lunco-assets` pipeline (pure Rust — GeoTIFF **and PDS3 `.IMG`**
sources, no GDAL). This is maintainer-only authoring tooling: the installed
LunCoSim application does not include the `lunco-assets` CLI. Run it from a
source checkout with `LUNCOSIM_WS=/path/to/luncosim-source`, and distribute the
resulting Twin-owned payload to end users:

```
LUNCOSIM_WS=/path/to/luncosim-source scripts/fetch_territory.sh --list
LUNCOSIM_WS=/path/to/luncosim-source scripts/fetch_territory.sh tranqpit1
LUNCOSIM_WS=/path/to/luncosim-source scripts/fetch_territory.sh apollo15-maps
LUNCOSIM_WS=/path/to/luncosim-source scripts/fetch_territory.sh --all  # ~3 GB
```

Layer maps are authored as a stock UsdShade Material network: the Terrain prim
binds a Material whose Shader carries
`asset inputs:<albedo|mineral|surface|normal>_map` (scene-root-relative) +
`float inputs:weight_<role>`. In a multi-site scene those inputs live inside
the site's `terrain` variant — see `sim/scenes/traverse.usda` for the live
example, and `skills/terrain-scenarios/SKILL.md` for the full contract.

Optional QGIS/GDAL extras (custom-sun hillshade, slope ramps at Lunokhod
tiers, contours): `scripts/make_maps_qgis.sh <site>` — needs `gdaldem` on
PATH; the default pipeline above never does.

Polar-stereographic products listed without processing steps remain source-only
entries. The engine supports spherical polar GeoTIFF processing when a recipe
declares its crop and output contract. Site picks, teaching value
and per-site gotchas: same doc. Ground truth for the shipped Apollo 15 crop:
`SURVEY.md` / `TERRAIN_REPORT.md` (in this folder).
