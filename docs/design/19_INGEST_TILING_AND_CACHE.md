# Ingest tiling, quick-start quality, and a cache that cannot go stale

Assessment of "pre-bake / split images into tiles on download, coarse+good
quick-start options, baked cache without staleness" (2026-07-20). Verdict up
front: **runtime tiling already exists and needs nothing; ingest-side tiling
makes sense only for the >0.5 GB sources; quick-start and staleness are
solved now** (shipped — see §3) by content-addressed bake keys plus a
`--quality` preset. Baked artifacts stay **out of git** — the twin's
`.gitignore` policy (`space-school-twin/.cache/`) is load-bearing; distribution
of prebaked outputs is the twin-bundle path, not the repo. This Twin-owned
terrain payload is separate from the private engine cache managed by each
local LunCoSim copy.

## 1. Where the time actually goes

| Stage | Cost | Already cached? |
|---|---|---|
| Download | 46 MB–2.2 GB per product; LROC serves ~150 KB/s (measured: the 110 MB `_SLOPE` took ~12 min) | ✓ sha256-pinned skip in `download_asset` |
| Source decode | whole-mosaic strip decode into RAM: Apollo 15 = 146 MB file → ~1.1 GB f64; `APOLLO17_2M` = 908 MB → **~1.8 GB** | ✗ was re-paid on every `process` run → **fixed by bake keys (§3.1)** |
| Crop + resample | 512² bilinear — milliseconds | n/a |
| Runtime | reads only the ~1 MB baked crop; CDLOD **already streams its own mesh/material tiles** (`stream_viz.rs`) and re-windows crops as needed | ✓ by design |

Conclusions that follow directly:

- **Tiling the outputs is pointless** — they are ~1 MB; the runtime already
  has its own tiling plane.
- **Tiling the sources is real** but only pays on the monsters
  (`APOLLO17_2M`, `TYCHOPK` 1.4 G, `GRUITHUI_2M` 2.2 G, `VIKRAMSITE1` 465 M,
  PGDA mosaics 2.7–5.1 G): today every ROI change re-decodes the whole strip.
- **Skipping redundant decodes entirely** (bake keys) removes the cost for
  the common case — nothing changed — for every product, big or small.

## 2. What was shipped now (in `lunco-assets`)

### 2.1 Bake keys — the non-stale baked cache

`process` stamps every output with
`sha256(source bytes ‖ effective ProcessConfig ‖ PIPELINE_VERSION)`
(`.bakekey` beside file outputs, inside folder outputs — always under the
gitignored artifact dirs). A matching stamp skips the bake before the decode
— hashing 908 MB takes seconds; decoding it takes GBs of RAM and minutes.

Staleness is impossible *by construction*, never by clock: new source bytes,
an edited ROI/resolution, or a pipeline fix (bump `PIPELINE_VERSION` in
`process.rs`) each change the key and force exactly the affected rebakes.
Deliberately not size+mtime — mtimes differ across machines and bundle
unpacks, and a key must mean the same bake on every peer. This is the same
content-address contract the runtime's derived maps already follow
(`derived_layers.rs`), extended to the offline pipeline.

### 2.2 `--quality coarse|good` — the quick-start knob

`process --twin . --quality coarse` quarters every `target_resolution`
(floor 64): Apollo 15 bakes at 128², Apollo 17 at 256² — seconds after the
download, good enough to fly the scene. Re-run with `good` (default) for
full resolution. Because the bake key hashes the *effective* config, coarse
and good never alias and switching tiers rebakes exactly what changed.
`space-school-twin/scripts/fetch_territory.sh` forwards `QUALITY=coarse`.

The two presets are enough; a mid tier can be added in one match arm if the
school machines want it.

## 3. What makes sense NEXT (not shipped)

### 3.1 Tiled+pyramided source intermediate (the ">0.5 GB" fix)

On download (opt-in per entry: `pyramid = true`), convert the mosaic once
into a tiled TIFF with overview levels — 256² tiles, levels /2 /4 /8 …
(the classic COG layout; a hand-made QGIS pyramid of the Apollo 15 DTM used
to sit in this repo's root proving the same idea — deleted once the pipeline
owned the job). Then:

- a ROI crop decodes **O(window)** tiles, not O(mosaic) — Apollo 17 crop
  goes from ~1.8 GB working set to ~20 MB;
- `--quality coarse` reads a pyramid level instead of decimating full-res —
  quick-start stops needing the full decode even on first bake;
- the 908 MB original can be deleted after conversion (keep the sha256 in
  the manifest for provenance; the pyramid stamps the original's hash).

Effort: a `tiff` crate writer with tile support + a streaming strip→tile
repack (bounded memory), ~a day. Only worth wiring for the big products —
the manifest flag keeps small sites on the simple path.

### 3.2 Prebaked distribution (quick start without ANY download)

Not git — the ignore policy stands. The engine already has twin-bundle
infrastructure (`web_fetch.rs`: tar.zst bundle distributors). A
`terrain-bundle` = the baked `materials/` trees + their `.bakekey` stamps
(a few MB for all eleven equirect sites). Quick start = fetch bundle,
skip every download/bake; honesty is automatic — any bundle output whose
key doesn't match the local manifest simply rebakes. The stamps make
"trust a prebaked cache" and "verify it" the same operation.

### 3.3 Explicitly rejected

- **Time/mtime-based invalidation** — a cache that expires is a cache that
  lies twice (stale before expiry, needlessly cold after).
- **Output tiling / runtime format changes** — the CDLOD streamer is that
  layer already.
- **Committing artifacts to git** — policy, and 3 GB of history nobody
  wants ("must not be tracked in git" — confirmed).
