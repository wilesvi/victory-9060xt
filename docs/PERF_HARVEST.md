# Performance harvest — every actiVIty build vs VIctory Bogdy (2026-12-15)

Method: for each tracked build's public repo, the file tree was hashed against
upstream `ByBogdy/victory-bogdy` (`main`, 406 files);
changed/added scripts, settings, Cargo profiles and shader files were then
diffed line-by-line for performance switches. Harvest raw data:
`harvest.json` (36 builds: 27 with a repo, 24 trees fetched
incl. upstream, 9 without a public repo, 3 fetch failures).

## Headline: the fast builds are a different engine lineage

**Zero of the fetched repos are clean Bogdy-layout forks** (none ships
`scripts/PLAY_AMD.ps1` except upstream itself). The top of the actiVIty table
(clancy-larp, Dagorhir, vodka, SHADDER, mothercore, bandaid, funk-larp,
Valkyrie) lives on the newer `larpcity/larp` lineage with renamed switches
(`CLANCY_*`, `LARP_*`, `MOTHERCORE_*`); its measured gains are mostly upstream
engine commits (clancy/mothercore merged 160 upstream commits since v1.1.0)
and features this Bogdy tree does not have (skip-untouched-lists, pipeline
scan order, FSR-at-display-size). The Bogdy-adjacent VIctory builds
(xmem, lowmem, ReVIctory, foxhound) sit on yet another `victory-*` crate tree
with `VICTORY_*` switches. Porting those engines wholesale would mean
abandoning the Bogdy base, not tuning it. What *does* transfer is the small
set of switches our engine already reads — below.

## Already had it (harvest confirms we were level or ahead)

- **libdeflate inflate** (bandaid/Dagorhir/SHADDER/xmem headline): our
  `bogdy-deflate` crate, `BOGDY_INFLATE=libdeflate` is already the default.
- **Keep drawn pipelines / quad prewarm / no-depth preload**: on via
  `ENV_AMD.ps1` at >=16 GB RAM (clancy measured this upstream fix too).
- **Audio async decode/DSP**: default on (`BOGDY_AUDIO_ASYNC`).
- **Title-priority cap on <=12T** (MiniXS #501) and **FTZ denormal flush for
  title threads**: both engine defaults; `BOGDY_DENORMALS=flush` is a no-op.
- **Build flags**: most builds are opt-level 2, thin LTO or `x86-64-v3`;
  ours is opt-level 3 + fat LTO + 1 codegen unit + `znver4`. Only Dagorhir
  and Leila add `panic = "abort"` — rejected here: our engine relies on
  `catch_unwind`, and their trees are a different lineage.

## Shipped from the harvest (2026-12-15)

Runtime-only pins (verified in `bogdy-gpu`'s manifest runtime list, so no
re-PREPARE is needed), in both `scripts/PLAY_9060XT.ps1` and the launcher's
`engine_env`:

- `BOGDY_ARENA_KEEP=256` — bandaid's launch profile ships it on; given-back
  pages stay committed instead of being returned and re-asked for.
- `BOGDY_RECORD_PRIORITY=1` — adapted from clancy-bogdy (already in our
  engine as an opt-in); funk's RECORD_SIDE work measured fewer >50 ms
  spikes from preserving title priority during recording.
- `BOGDY_THIN_LARGEST_FIRST=1` — SHADDER's longest-first recording; upstream
  ships `COMPARE_FSR_RUNS.ps1` to A/B exactly this switch.

Plus one engine patch: `BOGDY_ASYNC_COMPUTE=1` was hard-blocked on AMD
(the vendor gate ignored the env). It is now an explicit opt-in on AMD
(default stays off; NVIDIA default-on unchanged) — vodka-rdna and Valkyrie
run async compute on Radeon. Try it as an A/B (runtime-only, no re-PREPARE):
`$env:BOGDY_ASYNC_COMPUTE='1'` then play the heavy route.

## Evidence against flipping (measured by the other builds)

- **wave64**: clancy's release pair measured 28.27 vs 28.01 fps (wave32 vs
  wave64) — "not show wave64 is faster here by itself". Keep the wave32 pin;
  `-Experiment wave64` remains the lowest-priority A/B.
- **Title options one level down**: clancy ran all 18 — none past noise.
  `tex_lod_scale_global` 1.5->1.0 and `lod_scale` 0.5 stay manual F10 trades
  (lod_scale 0.5 did measure +5% CPU-side on their diag scene).
- **Subrender workers 8**: vodka deliberately preserves 6 on 6C/12T.
- **Kept mips 3072**: funk's 16 GB tier guidance is 2048 (what we ship).
- **DStorage priority**: upstream scripts say `above`, our engine comment
  says `normal` (#185), vodka says below-normal. Genuine A/B, not a flip.

## Remaining A/B queue (in order, one variable per run)

1. `BOGDY_DSTORAGE_PRIORITY=below` (and `=normal`) vs current `above` —
   watch pop-in and driving hitches. Env only.
2. `BOGDY_ASYNC_COMPUTE=1` — needs the rebuilt exe from this commit. Env only.
3. `BOGDY_THIN_THREADS=8`, `BOGDY_SUBRENDER_WORKERS=8`, `BOGDY_KEPT_MIPS_MB=3072`,
   `BOGDY_INFLATE_CACHE_MB=1024` — env only, one at a time.
4. `BOGDY_SUBMIT_AHEAD=1` (larp-rtx ported upstream #5706) — prepare under
   the same env via `PLAY_9060XT.ps1 -PrepareOnly` first.
5. Settings trades in F10: `tex_lod_scale_global=1.0`, `lod_scale=0.5`.
6. PGO build (Valkyrie/ReVIctory `build_pgo.ps1`): instrumented run, then
   profile-use rebuild — schedule once 1-5 settle.

## All 36 actiVIty builds

| # | Build | Score | Vendors/OS | Repo | Files | vs Bogdy upstream | Note |
|---|-------|-------|-----------|------|-------|------------------|------|
| 1 | clancy-larp | 79 | NVIDIA+AMD / windows | ka1qux/clancy-larp | 733 | 7 changed / 725 added | source tree fetched; not a Bogdy-layout fork |
| 2 | mothercore | 79 | NVIDIA+AMD / windows | motherforge/mothercore | 541 | 7 changed / 533 added | source tree fetched; not a Bogdy-layout fork |
| 3 | vodka | 79 | NVIDIA+AMD / windows | skuza-oss/vodka | 1209 | 8 changed / 1200 added | source tree fetched; not a Bogdy-layout fork |
| 4 | VIctory Bogdy | 76 | NVIDIA+AMD / windows | ByBogdy/victory-bogdy | 406 | 0 changed / 0 added | upstream itself (the diff base) |
| 5 | funk-larp | 76 | NVIDIA / windows | funkyraptorzz/funk-larp | 632 | 11 changed / 620 added | source tree fetched; not a Bogdy-layout fork |
| 6 | OceanDrive | 75 | NVIDIA / windows | — | — | — | no public repo listed |
| 7 | Dagorhir | 75 | NVIDIA+AMD / windows | dagorhir-larpiest/dagorhir | 635 | 6 changed / 628 added | source tree fetched; not a Bogdy-layout fork |
| 8 | larpcity | 74 | NVIDIA+AMD / windows | larpcity/larp | — | — | repo fetch failed (see log) |
| 9 | MiniXS | 74 | NVIDIA+AMD / windows | Androtim/MiniXS | — | — | repo fetch failed (see log) |
| 10 | Luna | 73 | NVIDIA / windows | ScikuVRC/project-luna | 49 | 2 changed / 47 added | source tree fetched; not a Bogdy-layout fork |
| 11 | CNF | 72 | NVIDIA / windows | — | — | — | no public repo listed |
| 12 | LarpRTX | 72 | NVIDIA / windows | cixxwastaken/larp-rtx | 764 | 12 changed / 751 added | source tree fetched; not a Bogdy-layout fork |
| 13 | VIctory-xmem | 71 | AMD / linux | lobomfz/VIctory-xmem | 593 | 9 changed / 583 added | source tree fetched; not a Bogdy-layout fork |
| 14 | SHADDER | 71 | NVIDIA+AMD / windows | shadder6/SHADDER | 929 | 6 changed / 922 added | source tree fetched; not a Bogdy-layout fork |
| 15 | mythical - larp | 71 | NVIDIA / windows | — | — | — | no public repo listed |
| 16 | Darner | 70 | NVIDIA / windows | — | — | — | no public repo listed |
| 17 | DropItLikeItsHot | 70 | NVIDIA+AMD / windows | RicerBoy/DropItLikeItsHot | 729 | 11 changed / 717 added | source tree fetched; not a Bogdy-layout fork |
| 18 | GIMZZY (4.7 update) | 70 | NVIDIA / windows | — | — | — | no public repo listed |
| 19 | LarpCeption | 70 | NVIDIA / windows | larpalpatin/LarpCeption | 706 | 11 changed / 694 added | source tree fetched; not a Bogdy-layout fork |
| 20 | bandaid | 68 | NVIDIA / windows | dasidk/bandaid | 903 | 5 changed / 897 added | source tree fetched; not a Bogdy-layout fork |
| 21 | JAXE | 67 | NVIDIA+AMD / windows | — | — | — | no public repo listed |
| 22 | victory-lowmem | 65 | NVIDIA / windows | lmaoroflexe/victory-lowmem | 310 | 7 changed / 302 added | source tree fetched; not a Bogdy-layout fork |
| 23 | Valkyrie | 64 | NVIDIA / windows | MasterProgramX/valkyrie | 522 | 6 changed / 515 added | source tree fetched; not a Bogdy-layout fork |
| 24 | ReVIctory | 62 | AMD / windows | ReTerryDavis/ReVIctory | 507 | 7 changed / 499 added | source tree fetched; not a Bogdy-layout fork |
| 25 | VIctory-MA | 62 | NVIDIA / windows | MahanYTT/VIctory-MA | 649 | 9 changed / 639 added | source tree fetched; not a Bogdy-layout fork |
| 26 | VIcious Cycle | 62 | NVIDIA / windows | BvtterFvcker/VIcious-Cycle | 323 | 8 changed / 314 added | source tree fetched; not a Bogdy-layout fork |
| 27 | VIvidia | 61 | NVIDIA / windows | RedLightDOWN/VIvidia | 645 | 7 changed / 637 added | source tree fetched; not a Bogdy-layout fork |
| 28 | Whiplash | 61 | NVIDIA / windows | — | — | — | no public repo listed |
| 29 | ReVIve | 61 | AMD / windows | — | — | — | no public repo listed |
| 30 | mandy | 59 | NVIDIA / windows | — | — | — | no public repo listed |
| 31 | Miranda | 58 | NVIDIA / windows | OBERON-gg/miranda | 370 | 7 changed / 362 added | source tree fetched; not a Bogdy-layout fork |
| 32 | hyphen | 58 | NVIDIA / windows | fxceless/victory-fork | — | — | repo fetch failed (see log) |
| 33 | Project Echidna | 56 | NVIDIA / windows | fauxn9/Project-Echidna | 345 | 6 changed / 338 added | source tree fetched; not a Bogdy-layout fork |
| 34 | Leila | 55 | NVIDIA / windows | tshadofr/Leila | 103 | 3 changed / 99 added | source tree fetched; not a Bogdy-layout fork |
| 35 | foxhound | 52 | NVIDIA / windows | readmet3xt-lab/foxhound | 329 | 8 changed / 320 added | source tree fetched; not a Bogdy-layout fork |
| 36 | VIctory-RTX3050-4gb | 49 | NVIDIA / windows | ImTaneax/VIctory-RTX3050-4gb | 342 | 7 changed / 334 added | source tree fetched; not a Bogdy-layout fork |

Fetch failures: larpcity/larp and Androtim/MiniXS returned 404 (private or
renamed); fxceless/victory-fork returned 451 (GitHub legal block). Builds
with no repo listed had nothing to diff. Their release notes were still
covered by the keyword fields (score/vendors/console FPS) above.
