# Non-Bogdy feature plan — best-of-the-rest harvest (2026-12-15)

Source rule: **nothing from Victory Bogdy / upstream Bogdy** (rank 4 in the
screenshot, and the base our tree already is). Candidates come only from the
other top actiVIty builds: vodka (skuza-oss), mothercore (motherforge),
Dagorhir (dagorhir-larpiest), larpcity (gamingwithhomie), plus clancy-larp,
funk-larp, SHADDER, LarpRTX, Valkyrie/ReVIctory from the 36-build harvest
(`docs/PERF_HARVEST.md`).

Screenshot reading first: the % is not speed. mothercore (79%, 17.5/12.6 FPS)
is score-rich but slow — steal at most its memory ideas, not its perf path.
vodka (79%, 44.7/33.4) is the FPS leader **but defaults to a 540p internal
render upscaled** (console is 720p) — that lever is real, labelled, and
opt-in only in this plan. Dagorhir (75%, 38.1/25.2) is *Estimated*, not
Verified. Our baseline to beat: Dec 15 heavy-scene median 32.8 ms.

## Status 2026-12-15 — first implementation batch (all default-off)

- **Demand-driven translator priority shipped as an opt-in**:
  `BOGDY_THIN_PRIORITY=demand` (aliases `inherit`/`dynamic`) in
  `crates/bogdy-gpu/src/list/thin.rs`. Translators sit at NORMAL and rise to
  ABOVE_NORMAL only while a recording is required by a submission or a title
  thread waits on it (re-checked per chunk in `Recording::run`, worker
  threads only). Default remains the historical always-boost; `0`/`normal`/
  `off` still mean untouched. Unit-tested parser.
- **Detile scratch arena size is a switch**: `BOGDY_DETILE_SCRATCH_MB`
  (default 16 MiB, clamped 1–16) in `detile_gpu.rs`; the default admits a full
  4096×4096 BC7 mip on the GPU path instead of the CPU fallback (`=8` keeps the
  old baseline for A/B). Runtime-only
  (registered in bogdy-gpu's manifest list + `engine-switches.txt`).
- **Rig Check gains pagefile + HAGS lines** (launcher `preplay.rs` +
  `pcinfo.rs`): pagefile total (commit limit − RAM) warns under 8 GiB,
  HAGS off warns; both unknown-safe, never blocking.
- **A/B harness**: `scripts/AB_9060XT.ps1 -Name <label> -Env @{...}`
  (`-Prepare` for identity switches such as submit-ahead) wraps
  `PLAY_9060XT.ps1` and summarises the newest runtime log afterwards.

## Status 2026-12-15 — second implementation batch

Live re-rank (actiVIty estimator, this PC): clancy-larp 38.7 > Dagorhir 36.8 >
Victory Bogdy baseline 35.0 (our unlisted build's proxy) > vodka 34.1 estimated
(44.7 Series S at its 540p default — a visual trade, not counted here).

- **DStorage store sharded + batched + over-cap CRC32 skip, always on**
  (vodka #2181/#2260): 16-shard index (`Key::shard` mixes path hash and
  aligned offset; a growing shard stalls only its own readers), the writer
  drains ≤32 entries / ≤16 MiB and flushes one `index.bin` write after the
  data records, publishing one shard lock at a time; over-cap entries are
  rejected before the payload CRC32 and smaller later records in the batch
  still land. Semantics-preserving — same on-disk format and identity, so
  existing stores load unchanged. Four ported tests (batch caps, intra-batch
  dedup + reload, shard isolation/stale eviction, CRC-skip exact fit).
- **Adaptive mip limits, opt-in** (vodka #1296): `BOGDY_ADAPTIVE_MIP_LIMITS=1`
  — `frame/mip_limits.rs` publishes a ×1–×4 allowance multiplier after two
  slow frames; the `tex_mip_request_eligible_q` detour in
  `apps/bogdy/src/hooks.rs` (now typed signature + stack-copy job counts,
  slot 0) applies it. Returns to native under VRAM pressure
  (`cardmem::pressure_level`) or RAM pressure (new `heaps::low_ram` 1-second
  sample with hysteresis in commit/physical headroom). Runtime-only.
- **Barrier narrowing, opt-in** (Dagorhir `LARP_BARRIER_NARROW_OPT`):
  `BOGDY_BARRIER_NARROW_OPT=1` narrows a `LAYOUT_SHADER_RESOURCE` texture
  given `ACCESS_COMMON`/`SYNC_ALL` to `(GENERIC_READ,
  SHADER_RESOURCE|COPY_SOURCE, ALL_SHADING|COPY)` in `barriers.rs::side` —
  exact for the only accesses that layout permits, and split-hoistable.
  Runtime-only; default off here (Dagorhir ships it on) until it clears A/B.
- Streaming pressure level 4 audited against vodka: already in our tree
  (upstream #5691, `MOST_PRESSURE = 4`, same refused-floor shape) — not a port.
- Still deferred: CardConstPool (large, needs Bind-VRAM measurement first),
  async mip copy (Agility-SDK native batched copies — device-path risk, not
  verifiable here), pre-faulted arenas, broader early-depth recovery.

Phase 0 audit results (2026-12-15):

- Detile pool cap was the 8 MiB above — fixed by the switch. No re-pin
  livelock shape found: a full/busy pool returns `None` (CPU detile), and
  the offset-0 reuse only happens when the pool is the arena's sole owner.
- DStorage store (`bogdy-hle/.../dstorage/store.rs`): the index is a single
  `RwLock<IndexMap>` (sharding = real port, deferred); writes are per-record
  (small payloads merged into one data write + one index write), with **no
  cross-record batching** — porting vodka's 16 MiB batch needs
  read-your-writes staging, deferred until the batch below measures out.
  Over-cap entries still pay one CRC32 before the cap check returns
  `OverCap`; skipping it belongs with the same store port.
- Submission: one submit path (`queue.rs::submit_cut`) — no duplicate
  "send" path evident; Phase 3 item 12 stays closed unless profiling says
  otherwise.
- `gamingwithhomie/larp` re-fetch: still 404 (redirects to `larpcity/larp`,
  gone/private). Its toggles remain un-inventoried; vodka's changelog is
  the only public summary.

## Already in our tree (audited 2026-12-15 — do not re-port)

- fast-bcpack decoder (`crates/bogdy-formats/src/bcpack.rs`, upstream #470)
- Compile-dedup lookahead (`pipeline/make.rs`: "avoid compiling the same
  brand-new shader on two workers")
- Semantics-based early-depth (`bogdy-shader emit/lower.rs::early_depth`)
- Keep-drawn pipelines / quad prewarm / no-depth preload (ENV_AMD, ≥16 GB RAM)
- Title-priority cap on ≤12T, libdeflate inflate default, audio async decode
- Shipped from the earlier harvest: arena-keep 256, record-priority,
  thin-largest-first, AMD async-compute opt-in, coherent-views=0,
  DStorage side-by-side seek gate, display-size env, system-heap allocator

## Gates (unchanged rules)

No default flips without a measured gain and no hangs/device-lost. One
variable per run. Runtime-only switches (bogdy-gpu manifest list) need no
re-PREPARE; identity switches do — PREPARE under the same env. Visual trades
are labelled opt-in presets, never silent defaults. Shipping invariants stay:
znver4, FG off, VRAM target ≤88%, RT host hardware at lowest preset.

Ship bar per item: ≥3% median gain **or** ≥20% fewer >50 ms spikes, clean
log, across two runs of the same heavy route at the Series S preset.

## Phase 0 — Baseline + inventory gaps (no code)

1. Lock the current v1.2.0 baseline: Series S preset, heavy route ~10 min,
   record median/P99/>50 ms spikes/VRAM+commit peaks from F9 + log.
2. Re-fetch gamingwithhomie/larp properly (harvest fetch failed): its toggles
   (save recovery, indirect-record validation, BC7 dictionary work credited
   in vodka's changelog) are un-inventoried.
3. Audit-then-decide list (present/absent in our tree): detile scratch-pool
   cap, DStorage index sharding + over-cap CRC32 skip, streaming pressure
   level 4, duplicate "send" paths in submission.

## Phase 1 — Runtime env A/Bs (no rebuild, in order)

From vodka/Dagorhir/clancy-larp practice; all are switches our engine reads:

1. `BOGDY_ASYNC_COMPUTE=1` — vodka-rdna/Valkyrie run async compute on Radeon;
   our opt-in patch exists. Watch correctness + device-lost.
2. `BOGDY_DSTORAGE_PRIORITY=below`, then `=normal` (current `above`) —
   vodka ships below-normal; watch pop-in and fast-driving hitches.
3. `BOGDY_INFLATE_CACHE_MB=1024` — bigger decompress cache (32 GB RAM);
   watch commit. (Dagorhir's LZ4 RAM cache is the code-port version, Phase 3.)
4. `BOGDY_THIN_THREADS=8` — low priority: our own comment records 6
   translators measured +5.4% over 10 on this CPU class; test 8 once.
5. `BOGDY_DISPLAY_SIZE=host` — clancy port; UI plane at host size. Perf is
   expected tiny; check HUD/FSR behaviour.
6. `BOGDY_KEPT_MIPS_MB=3072` — only if baseline VRAM headroom shows it safe
   (funk's 16 GB guidance is 2048, which we ship).
7. `BOGDY_SUBRENDER_WORKERS=8` — last and likely reject: vodka deliberately
   preserves 6 on 6C/12T; clancy saw lit-window blink >6 on RX 9000 cards.

## Phase 2 — Identity A/Bs (PREPARE under the same env)

1. `BOGDY_SUBMIT_AHEAD=1` (LarpRTX/upstream #5706, already in our tree as
   opt-in): offloads title submissions to a layer thread. Biggest remaining
   CPU-side candidate. PREPARE via `PLAY_9060XT.ps1 -PrepareOnly` with the
   env set, then play; watch the submit-ahead telemetry lines.
2. Any Phase 1 winner that turns out to be identity-listed gets its
   PREPARE-under-env run here.

## Phase 3 — Code ports (Bogdy-layout patches, env-gated, default off)

Ordered by expected value ÷ risk. Each lands behind a `BOGDY_*` switch with
tests, default off until it clears the ship bar.

1. **Demand-driven translator priority** (vodka #2091, `thin_wait_ms` tail):
   `BOGDY_THIN_PRIORITY` here is only boost on/off (`list/thin.rs`); add a
   `demand` mode — translators inherit the waiting title thread's priority
   instead of sitting at ABOVE_NORMAL. Target: >50 ms spike count on 7600X.
2. **Fast BCPack path checks** (vodka used pinned fast-bcpack 0.2.0; we
   already carry the upstream decoder): only audit that batched store
   writes (16 MiB cap) exist here; port the batching if missing.
3. **Detile scratch pool to 16 MiB + arena re-pin fix** (vodka #1310):
   cover 4096×4096 BC7 mips, VRAM-aware burst caps, no re-pin livelock.
4. **CardConstPool** (vodka): share constant buffers across command lists,
   ≤32 MiB spares, ≤48 cached lists/queue. No equivalent here. Their claim
   ≈600 MiB less Bind VRAM; measure ours before/after.
5. **DStorage fast-driving starvation fix + 16-shard index + over-cap CRC32
   skip** (vodka): if Phase 0 audit shows single-shard/serial indexing.
6. **Adaptive mip limits** (vodka `LARP_ADAPTIVE_MIP_LIMITS`): up to 4× texture
   requests after slow frames, bounded by RAM/VRAM pressure, default off.
   Watch pop-in oscillation.
7. **Streaming pressure level 4** (vodka): under VRAM pressure let nearby
   textures drop detail + release idle spare heaps after ~1 s. Opt-in;
   pop-in risk on a 16 GB card is the watch item.
8. **Barrier narrowing** (Dagorhir `LARP_BARRIER_NARROW`): we have barrier
   merge/subsumption (`BOGDY_BARRIER_MERGE`), not per-resource-type sync
   narrowing (buffer-copy RT sync etc.). Port behind a switch; RT correctness
   tests mandatory.
9. **Async mip copy** (Dagorhir `LARP_ASYNC_MIP_COPY`): overlap mip uploads
   off the graphics queue. Opt-in.
10. **Pre-faulted bump arenas** (Dagorhir R-423): 128 B-aligned pre-faulted
    per-list arenas — goes beyond arena-keep (pages committed ≠ prefaulted).
11. **Early-depth recovery, broader form** (vodka `LARP_EARLY_DEPTH_RECOVER`):
    we set EARLY_DEPTH only where the title's semantics ask; recovering it
    for provably-safe eligible pixel shaders is the risky last item —
    needs shader-diff tests + visual pass.
12. **Submission batching audit** (vodka/cnf sprints claim 152→78 lists per
    frame on their tree): port only if Phase 0 finds a duplicate-send path
    in our submit code. No measurable duplicate → no port.

Dev-only steal from Dagorhir: their fast bench profile (thin LTO, 8 CGUs,
~20–40 s single-file rebuilds) as a local probe profile — never shipped;
our shipping profile (opt-3, fat LTO, 1 CGU, znver4) stays.

## Phase 4 — PGO build (once Phases 1–3 settle)

vodka v0.3.0 (Fat LTO + PGO) and Valkyrie/ReVIctory `build_pgo.ps1`: build
instrumented → PREPARE + heavy route under instrumentation → profile-use
rebuild, still znver4/opt-3/fat LTO. Expected: low-single-digit % CPU.
Re-measure against the Phase 0 baseline; keep only on a clear win.

## Phase 5 — Labelled preset products (visual trades, opt-in)

1. **540p Performance preset** (vodka/larpcity default): Series S output
   with render scale 0.75 (960×540 internal, FSR up). Likely achievable via
   existing render-scale/BOGDY_RESOLUTION settings — no engine code expected.
   Ship as an explicit launcher preset with the same warning actiVIty shows
   ("renders 540p and upscales; console renders 720p"), never the default.
   This is the single biggest FPS lever in the screenshot — measured on our
   rig before offering it.
2. **LOD trades as presets**: `tex_lod_scale_global=1.0`, `lod_scale=0.5`
   (clancy: +5% CPU-side on one diag scene, everything else noise). F10-only
   today; expose as named presets if Phase 1-style runs confirm.
3. **FSR at display size** (clancy `CLANCY_FSR_FG_PROXY`-adjacent work):
   verify FSR runs at display size with `BOGDY_DISPLAY_SIZE=host` in the
   540p preset; fix only if the upscale path runs at internal size.

## Phase 6 — Launcher/Rig-Check steals (non-perf, score-relevant)

- vodka's PC Setup page: pagefile sizing, hardware GPU scheduling (HAGS),
  correct-GPU check. Add pagefile + HAGS items to our Rig Check (single-GPU
  rig makes the hybrid-GPU check moot here).
- mimalloc A/B (vodka defaults it on; ours is opt-in after clancy measured
  system-heap parity): one run each way, commit + spikes decide.

## Explicitly not doing

- Wholesale larp-lineage swap (mothercore/clancy/vodka engines) — different
  tree, renamed everything; ports above take the features, not the lineage.
- wave64 default (clancy's own pair: 28.27 vs 28.01 fps — noise).
- Subrender 8 default, `panic = "abort"` (we rely on catch_unwind),
  x86-64-v3 downgrade, thin-LTO/8-CGU shipping profile (Dagorhir's is a
  build-speed profile, not a perf one).
- mothercore's D3D12MA persistent-heap/alias-pool/ReBAR rewrite — lineage
  surgery for unproven gain on this rig; revisit only if Phase 3 items stall.
- FG on, VRAM target >88%, RT host off — standing ship rules, no evidence
  in the screenshot overturns them.
