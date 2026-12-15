[CmdletBinding()]
# VIctory Bogdy on this machine: AMD RX 9060 XT 16 GB, Ryzen 5 7600X (6c/12t), 32 GB RAM.
# Thin wrapper over PLAY_AMD.ps1 (or PREPARE_AMD.ps1 with -PrepareOnly): it pins the engine
# environment for this rig, then starts the release folder's scripts\PLAY_AMD.ps1 in a child
# pwsh and forwards its exit code. The release folder is this script's parent folder when it
# holds victory-amd.exe (the copy in the release's scripts\), else the newest
# Downloads\victory-9060xt-* folder that does (older victory-bogdy-* folders too).
# Pass -Executable to point at another build.
#
# Pinned switches, and why:
#   BOGDY_DSTORAGE_WORKERS=12        one decompress worker per logical processor (7600X: 12T)
#   BOGDY_DSTORAGE_PREFETCH_MB=6144  read-ahead of game files into the file cache (32 GB RAM)
#   BOGDY_KEPT_MIPS_MB=2048          kept mip levels (16 GB card: 1024 dropped thousands, #168)
#   BOGDY_VRAM_TARGET_PCT=88         card-memory target of the VRAM saving (ENV_AMD's AMD default)
#   BOGDY_FRAME_GENERATION=off       no FSR frame generation by default: its first heavy frame
#                                    (15,990 draws) cost 626 ms of dlssfg time in the 2026-12-15
#                                    log. The env var wins over settings.ini from the first frame
#                                    (the F10 row only fixes it after the fact). A caller-set value
#                                    (e.g. 2x for an A/B, or the Control Deck's FG switch) wins.
#   BOGDY_FRAME_RATE=240             lifts the title's 60 FPS cap (settings.ini frame_rate=60 asks
#                                    for a 16.667 ms interval; 240 is what 'unlimited' asks for).
#                                    The env parser takes a number, not the text 'unlimited'.
#   VICTORY_ANTILAG2_MAX_FPS=off     lifts the Anti-Lag 2 driver cap (settings.ini had
#                                    antilag2_max_fps=60: "max_fps=60" in the log). With frame
#                                    generation off, Anti-Lag 2 is no longer paused, so its cap bites.
#   BOGDY_VSYNC=0                    present at once (tearing allowed); =1 would cap at the display
#                                    refresh and hide the real uncapped frame rate.
#   BOGDY_RT=hardware                host ray tracing stays on: a full host-off hung an RX 9060 XT
#   BOGDY_RT_PRESET=off              (ENV_AMD's V2.3 guard), so the structures are still built; but the
#                                    preset is the title's lowest by default - every ray-traced shadow field and
#                                    BVH quality at their lowest instead of the title's full preset.
#                                    Heavy city scenes are GPU-bound (prep ~3 ms of a 39.7 ms frame at
#                                    8,220 draws, 2026-12-15) and RT work is part of that saturation.
#                                    'lite' (sun shadows medium, rest low) is the step back up if the
#                                    lowest looks too flat.
#   BOGDY_ARENA_KEEP=256             given-back allocation pages stay committed instead of being
#                                    returned and re-asked for (bandaid ships it on; 32 GB RAM).
#   BOGDY_RECORD_PRIORITY=1          the title's thread priority is preserved while it records
#                                    command lists (adapted from clancy-bogdy; funk's RECORD_SIDE
#                                    measured fewer >50 ms spikes), so a serial phase is not left
#                                    at a recording thread's low priority.
#   BOGDY_THIN_LARGEST_FIRST=1       the translator threads take the largest untranslated lists
#                                    first (SHADDER's longest-first recording; upstream's own
#                                    COMPARE_FSR_RUNS.ps1 A/B harness covers this switch).
#   BOGDY_COHERENT_VIEWS=0           from clancy-larp (docs/CLANCY_PORT.md): globally coherent
#                                    UAVs fix NPC mouth tearing on RDNA (#1119) but AMD's shader
#                                    compiler then takes minutes on each affected compute pipeline
#                                    (~1,500 of 94,000 in 10 minutes on an RX 7800 XT; the whole
#                                    set in ~5 minutes without). Clancy ships it off; so do we.
#                                    Visual trade, labelled: mouths can tear in cutscenes on the
#                                    affected programs. Revert by deleting this pin (one
#                                    re-PREPARE either way: unlike the three pins above it is
#                                    part of the translation identity).
# The last three are runtime-only (bogdy-gpu's manifest test list): they reuse prepared
# pipeline entries, so PLAY and PREPARE need not match on them (docs/PERF_HARVEST.md).
# All BOGDY_* pins are switches the engine reads, so ENV_AMD.ps1 keeps them (issue #170).
#
# A/B levers ported from clancy-larp but deliberately NOT pinned (docs/CLANCY_PORT.md):
#   $env:BOGDY_DISPLAY_SIZE='host'   report the host display's mode instead of fixed 3840x2160,
#                                    so the title makes its interface plane at screen size (the
#                                    back buffer already follows the window). Runtime-only.
#   $env:BOGDY_ASYNC_COMPUTE='1'     AMD async compute opt-in (harvest; still default off).
# Levers from the non-Bogdy harvest (docs/NON_BOGDY_FEATURE_PLAN.md), also NOT pinned;
# run them one at a time through scripts\AB_9060XT.ps1:
#   $env:BOGDY_THIN_PRIORITY='demand'  demand-driven translator priority (vodka #2091):
#                                    above-normal only while a submission waits on the
#                                    recording, normal otherwise (default is always-boost).
#   $env:BOGDY_DETILE_SCRATCH_MB='16'  GPU detile scratch arena (default 16 MiB, clamped
#                                    1-16, so a 4096x4096 BC7 mip detiles on the GPU -
#                                    vodka #1310; set '8' for the pre-raise baseline).
#   $env:BOGDY_ADAPTIVE_MIP_LIMITS='1' after two slow frames, up to 4x texture requests
#                                    per frame until the rate recovers (vodka #1296);
#                                    back to native under RAM/VRAM pressure. Default off.
#   $env:BOGDY_BARRIER_NARROW_OPT='1'  Dagorhir's texture SYNC_ALL narrowing: a shader-
#                                    resource texture given COMMON/ALL barriers as
#                                    SHADER_RESOURCE|COPY_SOURCE with ALL_SHADING|COPY.
#                                    Default off here (Dagorhir ships it on); A/B it.
# All four are runtime-only (bogdy-gpu manifest list): no re-PREPARE needed.
# Always on, no lever: the decoded-result store is sharded (16 shards) and writes in
# batches of up to 32 entries/16 MiB with one index write, and over-cap entries are
# rejected before their CRC32 scan (vodka #2181/#2260). Same on-disk format.
#
# Pipeline cache: FRAME_GENERATION, FRAME_RATE, DSTORAGE_WORKERS and VRAM_TARGET_PCT are part of
# the warm manifest's identity, so prepare under this same wrapper (-PrepareOnly) or the first
# start throws away what PREPARE made. KEPT_MIPS_MB, DSTORAGE_PREFETCH_MB and VSYNC are
# runtime-only and never change the identity.
#
# Note: PLAY.cmd/JUGAR.cmd and PREPARAR.cmd call PLAY_AMD.ps1/PREPARE_AMD.ps1 directly and so do
# not get these pins; start through this script (copy kept in the release's scripts\ folder).
param([string]$GameDirectory, [string]$Executable, [string]$LogDirectory,
    [string]$DataDirectory, [string]$CacheDirectory,
    [ValidateSet('series-x','series-s')][string]$Console,
    [switch]$SkipPreparation,
    [ValidateSet('baseline','portable')][string]$PerformanceProfile,
    [switch]$FsrUpscale, [switch]$FsrFrameGeneration, [switch]$FrameGenerationStartOff, [switch]$FsrFallback,
    [ValidateRange(50,97)][Nullable[int]]$TextureRoomPercent,
    [ValidateRange(0,8192)][Nullable[int]]$TextureTargetReserveMB,
    [ValidateSet('default','1080p-to-1440p','native-1440p','1080p-fsr')][string]$Picture,
    [switch]$NoConsole, [switch]$Intro,
    [switch]$KeepUploadArenas,
    [switch]$PrecreateMipTextures,
    [switch]$DeduplicateMipUploads,
    [switch]$BatchMipBarriers,
    [switch]$IndexMipUploads,
    [switch]$YieldReadyThreads,
    [switch]$FlushDenormals,
    [switch]$TextureLevelsLog,
    [switch]$MemoryLog,
    [ValidateSet('default','detail','detail-and-streaming','max-distance','model-distance','model-distance-max','far-levels','far-levels-max','far-textures-only','model-distance-only')][string]$TextureProfile,
    [ValidateSet('none','wave64','threads-default','feed-unlocked','pager-backoff','detile-bands','arena-keep','cpu-pack','reverb-bypass','mip-bias-auto','tree-lod','skyline-lod','no-speed-drop')][string]$Experiment,
    # Prepare the pipelines under this wrapper's switches instead of playing.
    [switch]$PrepareOnly
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

# --- This rig's pinned engine environment (see the header) -----------------------------------
$pins = [ordered]@{
    BOGDY_DSTORAGE_WORKERS       = '12'
    BOGDY_DSTORAGE_PREFETCH_MB   = '6144'
    BOGDY_KEPT_MIPS_MB           = '2048'
    BOGDY_VRAM_TARGET_PCT        = '88'
    BOGDY_FRAME_GENERATION       = 'off'
    BOGDY_FRAME_RATE             = '240'
    VICTORY_ANTILAG2_MAX_FPS     = 'off'
    BOGDY_VSYNC                  = '0'
    BOGDY_RT                     = 'hardware'
    BOGDY_RT_PRESET              = 'off'
    BOGDY_ARENA_KEEP             = '256'
    BOGDY_RECORD_PRIORITY        = '1'
    BOGDY_THIN_LARGEST_FIRST     = '1'
    BOGDY_COHERENT_VIEWS         = '0'
}
foreach ($name in $pins.Keys) {
    $before = [Environment]::GetEnvironmentVariable($name)
    # FG/RT toggles: a value the caller already set (the Control Deck's env, or a
    # hand-set switch for an A/B) wins over the default pins below.
    if ($name -in @('BOGDY_FRAME_GENERATION', 'BOGDY_RT', 'BOGDY_RT_PRESET') -and $before) {
        Write-Host "9060XT: $name kept at $before (caller set; default pin $($pins[$name]) skipped)"
        continue
    }
    Set-Item "env:$name" $pins[$name]
    if ($before -and $before -ne $pins[$name]) { Write-Host "9060XT: $name pinned to $($pins[$name]) (was $before)" }
}
Write-Host "9060XT profile: RX 9060 XT / 7600X / 32 GB - workers=12 prefetch=6144MB kept-mips=2048MB vram-target=88% frame-generation=off frame-rate=240 antilag2-max-fps=off vsync=0 rt=hardware+preset-off(lowest) arena-keep=256 record-priority=1 thin-largest-first=1 coherent-views=off"

# --- Find the release folder (victory-amd.exe + scripts\PLAY_AMD.ps1 beside it) ----------------
function Test-ReleaseFolder([string]$Folder) {
    $Folder -and (Test-Path -LiteralPath (Join-Path $Folder 'victory-amd.exe') -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $Folder 'scripts\PLAY_AMD.ps1') -PathType Leaf)
}
$release = $null
$candidates = @()
if ($Executable) { $candidates += (Split-Path -Parent (Get-Item -LiteralPath $Executable -ErrorAction Stop).FullName) }
$candidates += (Split-Path -Parent $PSScriptRoot)
$downloads = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads'
if (Test-Path -LiteralPath $downloads) {
    $candidates += Get-ChildItem -LiteralPath $downloads -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like 'victory-9060xt-*' -or $_.Name -like 'victory-bogdy-*' } |
        Sort-Object LastWriteTime -Descending | ForEach-Object FullName
}
foreach ($candidate in $candidates) { if (Test-ReleaseFolder $candidate) { $release = $candidate; break } }
if (-not $release) {
    throw 'No release folder found (victory-amd.exe with scripts\PLAY_AMD.ps1). Build/package one first, or pass -Executable <path>\victory-amd.exe.'
}

# --- Forward the bound parameters to PLAY_AMD.ps1 / PREPARE_AMD.ps1 -----------------------------
$targetName = if ($PrepareOnly) { 'PREPARE_AMD.ps1' } else { 'PLAY_AMD.ps1' }
$targetScript = Join-Path $release "scripts\$targetName"
if (!(Test-Path -LiteralPath $targetScript -PathType Leaf)) { throw "$targetName not found in $release\scripts" }
$forward = @{}
foreach ($key in $PSBoundParameters.Keys) {
    if ($key -eq 'PrepareOnly') { continue }
    $forward[$key] = $PSBoundParameters[$key]
}
if ($PrepareOnly) {
    $prepareParams = @('Executable', 'GameDirectory', 'CacheDirectory', 'LogDirectory', 'DataDirectory', 'Experiment', 'TextureRoomPercent', 'TextureProfile')
    $unsupported = @($forward.Keys | Where-Object { $_ -notin $prepareParams })
    if ($unsupported.Count) { throw "-PrepareOnly does not take: $($unsupported -join ', ') (PREPARE_AMD.ps1 has no such parameter)" }
    if ($forward.ContainsKey('TextureRoomPercent') -or $forward.ContainsKey('TextureProfile')) {
        Write-Host 'PrepareOnly: texture choices forwarded; they shape the manifest identity, so PLAY must use the same.'
    }
}
if (-not $forward.ContainsKey('Executable')) { $forward['Executable'] = Join-Path $release 'victory-amd.exe' }
if ($forward.ContainsKey('TextureRoomPercent') -and $forward['TextureRoomPercent'] -ne 80) {
    Write-Host 'Note: -TextureRoomPercent overrides BOGDY_VRAM_TARGET_PCT=88 inside ENV_AMD.ps1 (PLAY only).'
}

function ConvertTo-ArgumentToken($Value) {
    $text = "$Value"
    # Start-Process joins -ArgumentList with spaces: quote (double) only what needs it.
    if ($text -notmatch '[\s"]') { $text } else { '"' + ($text -replace '"', '\"') + '"' }
}
$childArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (ConvertTo-ArgumentToken $targetScript))
foreach ($key in $forward.Keys) {
    $value = $forward[$key]
    if ($value -is [switch]) { if ($value.IsPresent) { $childArgs += "-$key" } }
    elseif ($null -ne $value) { $childArgs += @("-$key", (ConvertTo-ArgumentToken $value)) }
}
Write-Host "9060XT: starting $targetName from $release"
$pwsh = (Get-Command pwsh.exe -ErrorAction Stop).Source
$process = Start-Process -FilePath $pwsh -ArgumentList $childArgs -WorkingDirectory $release -NoNewWindow -PassThru
$null = $process.Handle
$process.WaitForExit()
exit $process.ExitCode



