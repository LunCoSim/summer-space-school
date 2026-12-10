#!/usr/bin/env bash
# Download + bake one (or all) lunar territories declared in this twin's
# Assets.toml, without pulling the whole ~3 GB candidate set.
#
#   scripts/fetch_territory.sh --list            # what's available
#   scripts/fetch_territory.sh tranqpit1         # one site (download + process)
#   scripts/fetch_territory.sh apollo15-maps     # the Apollo 15 layer maps
#   scripts/fetch_territory.sh --all             # everything (~3 GB)
#
#   LUNCOSIM_WS=/path/to/luncosim-source scripts/fetch_territory.sh apollo15
#
# The heavy lifting is the developer-only `lunco-assets` CLI from a LunCoSim
# source checkout (pure-Rust ingest: GeoTIFF and PDS3 .IMG, no GDAL). This is
# an asset-authoring tool, not a runtime prerequisite for users with an
# installed LunCoSim copy.
#
# QUALITY=coarse for a quick-start bake (¼ resolution — seconds); re-run
# without it for full quality. Bake keys guarantee only the affected outputs
# rebake (see docs/design/19_INGEST_TILING_AND_CACHE.md).
set -euo pipefail

TWIN="$(cd "$(dirname "$0")/.." && pwd)"
WS="${LUNCOSIM_WS:-}"

# site name → Assets.toml keys (space-separated; a site can span several
# entries, e.g. apollo15-maps is ortho+normal+shade+slope+clrgrad).
keys_for() {
  case "$1" in
    apollo15)       echo "apollo15_dtm" ;;
    apollo15-maps)  echo "apollo15_ortho apollo15_normal apollo15_shade apollo15_slope apollo15_clrgrad" ;;
    tranqpit1)      echo "tranqpit1_dtm" ;;
    mariuspit01)    echo "mariuspit01_dtm" ;;
    ingeniipit)     echo "ingeniipit_dtm" ;;
    apollo17)       echo "apollo17_dtm" ;;
    lunokhod2)      echo "lunokhod2_dtm" ;;
    change4)        echo "change4_dtm" ;;
    hyginus)        echo "hyginus_dtm" ;;
    inacaldera)     echo "inacaldera_dtm" ;;
    reiner1)        echo "reiner1_dtm" ;;
    vschroteri2)    echo "vschroteri2_dtm" ;;
    # Polar products: download-only (no process section in the manifest —
    # the equirectangular crop affine cannot place polar-stereographic
    # pixels; see doc 17's pipeline gates).
    malapert01)     echo "malapert01_dtm" ;;
    nobile03)       echo "nobile03_dtm" ;;
    shackrdge02)    echo "shackrdge02_dtm" ;;
    vikramsite1)    echo "vikramsite1_dtm" ;;
    pgda-site01)    echo "pgda_site01_dem" ;;
    pgda-site04)    echo "pgda_site04_dem" ;;
    pgda-site23)    echo "pgda_site23_dem" ;;
    *)              return 1 ;;
  esac
}

SITES="apollo15 apollo15-maps tranqpit1 mariuspit01 ingeniipit apollo17 lunokhod2 change4 hyginus inacaldera reiner1 vschroteri2 malapert01 nobile03 shackrdge02 vikramsite1 pgda-site01 pgda-site04 pgda-site23"

usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; }

case "${1:-}" in
  ""|-h|--help) usage; exit 0 ;;
  --list)       printf '%s\n' $SITES; exit 0 ;;
  --all)        TARGETS="$SITES" ;;
  *)            TARGETS="$*" ;;
esac

if [[ -z "$WS" || ! -f "$WS/Cargo.toml" ]]; then
  echo "error: this authoring command requires LUNCOSIM_WS=/path/to/luncosim-source" >&2
  echo "The installed LunCoSim application does not include the lunco-assets CLI." >&2
  exit 1
fi

for site in $TARGETS; do
  if ! KEYS="$(keys_for "$site")"; then
    echo "error: unknown site '$site' (try --list)" >&2
    exit 1
  fi
  for key in $KEYS; do
    echo "── $site :: $key ──────────────────────────────────────────"
    (cd "$WS" && cargo run -q -p lunco-assets -- download --twin "$TWIN" -a "$key")
    (cd "$WS" && cargo run -q -p lunco-assets -- process  --twin "$TWIN" -a "$key" --quality "${QUALITY:-good}")
  done
done

echo "done. Baked sites are materialised under this Twin's .cache/terrain/<site>/ (heightmap.tif +"
echo "layer PNGs); reference one from USD as demSource = @terrain/<site>@."
