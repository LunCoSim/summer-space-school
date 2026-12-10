#!/usr/bin/env bash
# Build a ready-to-run ZIP of this twin for a GitHub release.
#
#   scripts/package_release.sh            # dist/summer-space-school-<version>.zip
#   scripts/package_release.sh --no-terrain
#
# The ZIP holds the committed files of HEAD (git archive, so .gitattributes
# export-ignore applies) plus the processed terrain under .cache/terrain/,
# which is generated and never committed. Unpacked, it is a folder with
# twin.toml at its top: open that folder in LunCoSim.
#
# Generate the terrain first (scripts/fetch_territory.sh). Probe and scratch
# bakes (names containing "probe") are left out.
set -euo pipefail

TWIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${TWIN_ROOT}"

with_terrain=1
case "${1-}" in
    "") ;;
    --no-terrain) with_terrain=0 ;;
    *) echo "usage: $0 [--no-terrain]" >&2; exit 2 ;;
esac

command -v zip >/dev/null || { echo "zip is required" >&2; exit 2; }

version="$(sed -n 's/^version *= *"\(.*\)"/\1/p' twin.toml | head -1)"
[[ -n "${version}" ]] || { echo "No version in twin.toml" >&2; exit 2; }
name="summer-space-school"
out="${TWIN_ROOT}/dist/${name}-${version}.zip"

if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
    echo "Note: uncommitted changes are NOT included (the ZIP is built from HEAD)." >&2
fi

stage="$(mktemp -d)"
trap 'rm -rf "${stage}"' EXIT
mkdir -p "${stage}/${name}"
git archive --format=tar HEAD | tar -x -C "${stage}/${name}"

if (( with_terrain )); then
    if [[ ! -d .cache/terrain ]]; then
        echo "No .cache/terrain/ — run scripts/fetch_territory.sh first, or pass --no-terrain." >&2
        exit 2
    fi
    mkdir -p "${stage}/${name}/.cache/terrain"
    for site in .cache/terrain/*/; do
        site="$(basename "${site}")"
        [[ "${site}" == *probe* ]] && continue
        cp -R ".cache/terrain/${site}" "${stage}/${name}/.cache/terrain/"
    done
fi

mkdir -p dist
rm -f "${out}"
(cd "${stage}" && zip -qr -X "${out}" "${name}")
echo "Wrote ${out} ($(du -h "${out}" | cut -f1))"
