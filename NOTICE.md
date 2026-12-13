# NOTICE

VIctory Bogdy is a modified version of the following GPL-3.0 programs:

- VODKA v0.7.0 (commit ad61e45; earlier base v0.6.3, commit b419376), by skuza and contributors -
  https://github.com/skuza-oss/vodka - GPL-3.0. v0.7.0 credits, among others, Altroo, kstaff123, rinsrevenge
  and huesss (see its CHANGELOG.md).
- vodka-rdna, by VGLALALA - https://github.com/VGLALALA/vodka-rdna - GPL-3.0 (Radeon RT/reflection fixes up to
  v1.2.3, included in VODKA v0.7.0).
- larp, by larpcity / gamingwithhomie and contributors (LarpCity) - https://github.com/larpcity/larp
  (source: git.larpcity.xyz) - GPL-3.0.
- larp-amd, by iceboerg00 - https://github.com/iceboerg00/larp-amd - GPL-3.0 (AMD shader-compiler guard fdfe2bd
  and AMD changes ported one by one).
- Further AMD and shadow work carried in the bases above: SousaTrashBin, frontier, ReVictory-RDNA3, shadow9owo,
  and recompdev/Tequila v0.2.0 (Xmarc: shadows and the pipeline retention fallback).

Comments in the source name the original projects only through this file: names of other projects in code
comments, logs and the interface were replaced with neutral wording.

Modified files: VIctory Bogdy changed these sources (identifiers renamed from larp/vodka to bogdy, AMD changes,
identity) starting 2026-12-12, rebased on VODKA v0.7.0 on 2026-12-13; the ported changes are listed below, file by file.

- Project ReVIve - GPL-3.0: frame generation pacing helpers (pacing from GPU completion, late-pacer skip of superseded
  generated pictures, shown-pictures meter), as adapted in vodka-rdna 1.2.1 (commits 9cbe23f, 4bc17a6, 7215234).
- iceboerg00/larp-amd - GPL-3.0: AMD FidelityFX frame generation swap chain path (`BOGDY_FSR_FG_PROXY`, crates/bogdy-gpu
  src/fsrfg_proxy.rs: swap chain wrap, generation and present callbacks, interface drawn over every shown picture,
  pause before presenting without inputs), from larp-amd 4.5 / PR #622 (2629ebfe, a4d98c24) via VIctory V2.1
  (cce936ad, b34e834a); default on RX 9000 from the idea and measurements of larpcity/larp PR #3624 (not its code).

V2.2 performance ports (GPL-3.0 / GPL-3.0-or-later, adapted and renamed):
- vodka-rdna PR #79 (Sting Zhang), from VictoryX-dev/Revive PR #106 and MrEikka/jaxe: direct fed heap auto-on with
  GPU upload heaps, task-graph join wake, short wait spin.
- larp PR #6455 (aptenstudio): in-play pipeline waits split into created from blob and compiled (re-implemented).
- larp-amd amd-4.7.3 (3b762b7): a pipeline hold in which nothing is made for minutes ends with a log line.
- vodka PRs #1398 and #1401 (JustLuckyRobotics): streaming budget re-checked under the pager lock, fewer atomics on
  full pager releases (cherry-picked).
- vodka-rdna PR #80 (Sting Zhang), from VictoryX-dev/Revive PR #107: adaptive DirectStorage staging and worker cap,
  longer spare upload arena retention (as opt-in switches).
- larp 336c190 (Xyzstk, #3392): repeated checksum/fetch dispatches coalesced for disjoint buffer writes.

## Ported code

Source comments that say "Ported code: see NOTICE.md" refer to this table. Origins are given as the source
comments recorded them when the code was taken. Where the source comment did not state a licence (DILIH,
OceanDrive, DarlingLucia, longroad, VIctory-RTX, VIctory-Belobug-AMD, foxhound), the origin is a fork of the
GPL-3.0 base programs and is listed as GPL-3.0 on that basis. This program is GPL-3.0 as a whole. "upstream" means the base programs listed at the
top of this file.

| Our file(s) | Origin | Author(s) | Licence | Version / commit |
|---|---|---|---|---|
| crates/bogdy-game/src/hooks.rs (`AimVignette`), apps/bogdy/src/hooks.rs (`aim_vignette`) | Darner `crates/darner-loader/src/vi_patch.rs` (git.gtahub.st/trustno1/Darner); effect from ZiZc3's VI-Patch for the PS5 build (github.com/ZiZc3/VI-Patch), by way of VIda | TrustNo1; ZiZc3 | GPL-3.0 | release v2026.12.04.01 |
| crates/bogdy-shader/src/emit/postfx.rs, crates/bogdy-gpu/src/shader_cache.rs (screen effects left out), crates/bogdy-shader/src/emit/mod.rs (`translate_plain` order) | Darner `crates/darner-shader/src/emit/postfx.rs`, `darner-gpu` `shader_cache`; Darner took it from VIda (`victory-shader` `emit`), the vignette from a VIctory-MTrv0-Ultra build (2026-11-29), the gradient after ZiZc3's VI-Patch "No Dark Edges" | TrustNo1; ZiZc3 | GPL-3.0 / GPL-3.0-or-later | release v2026.12.04.01 |
| crates/bogdy-game/src/prompts/font.rs | Darner (tyr0nsur/Darner) `crates/darner-game/src/prompts/font.rs` | tyr0nsur / TrustNo1 | GPL-3.0-or-later | v2026.12.04.01 |
| crates/bogdy-loader/src/callhook.rs | Darner `darner-loader` `callhook.rs` | TrustNo1 | GPL-3.0 | v2026.12.04.01 |
| crates/bogdy-hle/src/mouselook.rs, crates/bogdy-hle/src/native_actions.rs (map/menu mouse) | Darner `mousehook.rs` (mouse aiming, map and fwui hooks, defaults) | TrustNo1 | GPL-3.0 | v2026.12.04.01 |
| crates/bogdy-hle/src/modules/gameinput/menumouse.rs | Darner `gameinput.rs` | TrustNo1 | GPL-3.0 | v2026.12.04.01 |
| crates/bogdy-hle/src/modules/gameinput/mnk.rs | Darner `mnk.rs` | TrustNo1 | GPL-3.0 | v2026.12.04.01 |
| crates/bogdy-gpu/src/hdr.rs | Darner / bandaid `hdr.rs` | TrustNo1; bandaid | GPL-3.0-or-later | v2026.12.04.01 |
| crates/bogdy-gpu/src/dlssfg.rs (vector scale, DLSS-G status and stuck switch-off) | Darner | TrustNo1 | GPL-3.0 | v2026.12.04.01 |
| crates/bogdy-gpu/src/watch.rs (`BOGDY_GUARD_HOT`) | Darner fork (`DARNER_GUARD_HOT`) | TrustNo1 | GPL-3.0 | commit de5c6f678 |
| crates/bogdy-shader/src/ir.rs (water mosaic fix) | Darner (`water_shading:CS_TransmissionVolumetrics_Tiled`) | TrustNo1 | GPL-3.0 | v2026.12.04.01 |
| crates/bogdy-shader/src/emit/lower.rs (`BOGDY_BVH_FENCES`, builder atomic ordering) | VIctory-Belobug-AMD; Darner `builder_fences` | their authors; TrustNo1 | GPL-3.0 | 72e748ea; v2026.12.04.01 |
| crates/bogdy-shader/src/emit/lower.rs (NVIDIA host float forms, native med3 clamp) | longroad; VIctory-RTX; foxhound; Darner | their authors | GPL-3.0 | longroad 630bdb4, VIctory-RTX 7ef45ba4 |
| crates/bogdy-game/src/hooks.rs, apps/bogdy/src/hooks.rs (camera turn limit, `BOGDY_TURN_LIMIT`) | SAS CNF BOGDY LAUNCHER 1.4.2, via upstream #3362 | SASKOMANDO | GPL-3.0 | 3c3ed03 |
| apps/bogdy/src/weather.rs, crates/bogdy-game/src/hooks.rs (`Weather`) | sov87/bogdy-weather-fix (https://github.com/sov87/bogdy-weather-fix; its patch targets `bogdy-dilih` `rel/1.2.2`) and upstream PR #3715 | sov87; maxdoorman | GPL-3.0-or-later | 4a675df |
| apps/bogdy/src/hooks.rs (slot changes / free-node test, #344) | upstream #709, based on lobomfz/VIctory-xmem#466; upstream ports by Kal0s-design and rinsrevenge | deebsy; vMohammad24 | GPL-3.0-or-later | upstream #709 |
| crates/bogdy-hle/src/modules/gameinput/haptics.rs | lobomfz/VIctory-xmem#273 `crates/victory-loader/src/haptics.rs` | lobomfz and contributors | GPL-3.0 | f9b5585 |
| crates/bogdy-hle/src/modules/gameinput/ps5_trigger.rs, crates/bogdy-hle/src/modules/gameinput/playstation.rs (light bar effects) | lobomfz/VIctory-xmem#273 `pad_effects.rs`, `dualsense.rs` | lobomfz and contributors | GPL-3.0 | #273 |
| crates/bogdy-hle/src/modules/gameinput/playstation.rs (DualShock 4 reading, rumble reports, CRC, tests) | FrancescoGelosoEterea/VIscosity `gameinput/hid.rs` | marquezini | GPL-3.0 | d8db7a0 |
| crates/bogdy-hle/src/speeddrop.rs (idea and offsets; own implementation) | Jarvis-69 21x9-custom fork `crates/*-hle/src/speedtex.rs` | Jarvis-69 | GPL-3.0 | 27fc426d |
| apps/bogdy/src/main.rs (mimalloc tuning), crates/bogdy-gpu/src/pipeline.rs (`BOGDY_SHED_DXIL`) | DarlingLucia (on the MiniXS v2.1 base; v2.1.1 low-spec preset) | DarlingLucia | GPL-3.0 | 03ad2d8 |
| crates/bogdy-gpu/src/cullfirst.rs (`DILIH_CULL_FIRST`, `cullwatch`), crates/bogdy-gpu/src/texevents.rs (`DILIH_FILLED_LEVELS`, `DILIH_FILLED_WATCH`) | DILIH | DILIH authors | GPL-3.0 | - |
| crates/bogdy-gpu/src/barriers.rs (same-sync merge, subsumption pass, test), crates/bogdy-gpu/src/host.rs (early copy drain), crates/bogdy-shader/src/emit/bitcode/opt.rs (`fold_simple_diamonds`) | OceanDrive (`victory-gpu` `barriers.rs`) | OceanDrive authors | GPL-3.0 | 58d4718b8b; 73a5cfdb78 |
| crates/bogdy-gpu/src/xefg.rs | MrEikka/jaxe `crates/jaxe-gpu/src/xefg.rs` | MrEikka | GPL-3.0 | - |
| crates/bogdy-gpu/src/antilag.rs (`BOGDY_ANTILAG_WITH_FG`, from its CHANGELOG findings) | LovelyCrybaby/thanos fork | LovelyCrybaby | GPL-3.0 | v5.6.0-rc3 |
| crates/bogdy-gpu/src/framewarp.rs (median-window axis calibrator) | chasmlol/reflex2-framewarp-reshade | chasmlol | as published by that project | - |
| crates/bogdy-gpu/src/dlssfg.rs (`BOGDY_FG_EVEN_START`) | larp-amd PR #1103 | iceboerg00 and contributors | GPL-3.0 | PR #1103 |
| crates/bogdy-gpu/src/host.rs (`BOGDY_SWAPCHAIN_WINDOW`, idea only; via our V2.1 170e6e18) | larp-amd PR #218 | iceboerg00 | GPL-3.0 | PR #218 |
| crates/bogdy-gpu/src/pipeline/compiler_guard.rs, crates/bogdy-gpu/d3d12ma/seh_guard.c | larp-amd AMD compiler guard, via upstream bbd26617 (v1.2.3) | iceboerg00 | GPL-3.0 | fdfe2bd |
| crates/bogdy-gpu/src/host.rs (scheduling and hitch counters), crates/bogdy-shader/src/emit/by_hash/whole.rs (megafist-dragon rule, BOGDY #468) | recompdev fork | recompdev; megafist-dragon | GPL-3.0 | v0.1.0; 94e3ef88 |
| crates/bogdy-gpu/src/pipeline/manifest.rs | larp `pipeline/manifest.rs` (gamingwithhomie69) | gamingwithhomie and contributors | GPL-3.0-or-later | - |
| crates/bogdy-gpu/src/submitahead.rs, crates/bogdy-gpu/src/queue.rs (`Ahead`) | upstream PR #5706 | upstream contributors | GPL-3.0-or-later | PR #5706 |
| crates/bogdy-hle/src/modules/gameinput/taps.rs | upstream | upstream contributors | GPL-3.0-or-later | a5be5808 |
| apps/bogdy/src/mods.rs | upstream `apps/*/src/mods.rs` (the `mods\` loader only) | upstream contributors | GPL-3.0 | - |
| crates/bogdy-ultrawide/ | VI-Ultrawide (https://github.com/outcome/VI-Ultrawide), see crates/bogdy-ultrawide/CREDITS.txt | outcome | GPL-3.0 | v0.1.9, 2368fc4 |

Short references such as "upstream #1234" or "upstream 94e3ef8" left in comments point to pull requests and
commits of the base programs above.

Contributions: framepace (pull requests #152-#158 to ByBogdy/victory-bogdy: comparison sampler fix and its tests,
input script world/repeat steps), kept with their authorship in the Git history.

The whole program is distributed under the GNU General Public License v3.0 (see LICENSE).
Copyright and license notices inside the source files are kept as received.
Bundled third-party libraries keep their own licenses: third-party/libdeflate-1.27 (MIT), third-party/opus-1.5.2 (BSD),
crates/bogdy-gpu/d3d12ma (D3D12 Memory Allocator, MIT).
The release package also ships, unchanged, files of Microsoft (DirectX Agility SDK), AMD (FidelityFX SDK / FSR),
Intel (XeSS SDK), SDL 3 and, when included, Bogdy Menu (MIT); their licences are in the package's licenses\ folder
and listed in licenses\THIRD-PARTY.txt. The Visual C++ runtime is not included (licenses\VCRedist-NOTICE.txt).
