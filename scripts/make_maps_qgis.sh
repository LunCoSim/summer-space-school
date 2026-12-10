#!/usr/bin/env bash
# OPTIONAL QGIS/GDAL path for terrain maps — the default pipeline is the
# pure-Rust `lunco-assets` ingest (scripts/fetch_territory.sh); this script
# adds the maps that need a real GIS stack: hillshade at your own sun
# geometry, slope/aspect at chosen baselines, contours, and reprojection of
# the polar-stereographic products the Rust pipeline refuses.
#
#   scripts/make_maps_qgis.sh apollo15                # derived maps from the baked crop
#   scripts/make_maps_qgis.sh apollo15 --az 95.7 --el 8.1  # match the scene sun
#
# Needs `gdaldem`/`gdal_translate`/`gdal_contour` on PATH (a QGIS install
# ships them: `sudo apt install qgis` or the OSGeo4W/Flatpak builds; Flatpak
# users can run inside `flatpak run --command=bash org.qgis.qgis`).
#
# All outputs land next to the baked heightmap under this Twin's
# `.cache/terrain/<site>/materials/textures/` folder. USD addresses those
# generated files through the logical `terrain/<site>/` path.
set -euo pipefail

TWIN="$(cd "$(dirname "$0")/.." && pwd)"
CACHE_ROOT="${TWIN}/.cache"
SITE="${1:-apollo15}"; shift || true
AZ=315; EL=45
while [[ $# -gt 0 ]]; do
  case "$1" in
    --az) AZ="$2"; shift 2 ;;
    --el) EL="$2"; shift 2 ;;
    *) echo "unknown arg $1" >&2; exit 1 ;;
  esac
done

for tool in gdaldem gdal_translate gdal_contour; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "error: $tool not found — install QGIS/GDAL first." >&2
    echo "  Debian/Ubuntu/Pop!_OS:  sudo apt install gdal-bin   (or: sudo apt install qgis)" >&2
    echo "  Flatpak QGIS shell:     flatpak run --command=bash org.qgis.qgis" >&2
    echo "The default no-GDAL pipeline still works: scripts/fetch_territory.sh $SITE" >&2
    exit 1
  fi
done

DEM="$CACHE_ROOT/terrain/$SITE/materials/textures/heightmap.tif"
OUT="$CACHE_ROOT/terrain/$SITE/materials/textures"
if [[ ! -f "$DEM" ]]; then
  echo "error: $DEM not baked yet — run scripts/fetch_territory.sh $SITE first" >&2
  exit 1
fi

# The baked crop is a locally-metric square (geo tags carry the span), so
# gdaldem's default scale is correct — no -s fudge factor needed.
echo "→ hillshade (sun az $AZ°, el $EL°)"
gdaldem hillshade -az "$AZ" -alt "$EL" -compute_edges "$DEM" "$OUT/hillshade_qgis.png" -of PNG

echo "→ slope (degrees, colorized)"
gdaldem slope -compute_edges "$DEM" "$OUT/slope_deg.tif"
# Lunokhod-tier classification (see docs/TERRAIN_REPORT.md §3): green drivable,
# yellow caution, orange tier-limit, red no-go.
RAMP="$(mktemp)"
cat > "$RAMP" <<'EOF'
0    46 160 67
10   180 200 60
15   235 200 40
22   240 140 30
32   220 40 30
90   130 10 60
EOF
gdaldem color-relief "$OUT/slope_deg.tif" "$RAMP" "$OUT/slope_qgis.png" -of PNG
rm -f "$RAMP" "$OUT/slope_deg.tif"

echo "→ aspect"
gdaldem aspect -compute_edges "$DEM" "$OUT/aspect_qgis.tif"

echo "→ 2 m contours (GeoJSON, for the remote-sensing briefing map)"
gdal_contour -a elev -i 2.0 "$DEM" "$OUT/contours_2m.geojson"

echo "done → $OUT (hillshade_qgis.png, slope_qgis.png, aspect_qgis.tif, contours_2m.geojson)"
echo "Author any of them on the terrain's Material network: asset inputs:<role>_map"
echo "on the bound Shader (inside the site's terrain variant, if the scene has one)."
