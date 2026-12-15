[CmdletBinding()]
# One-variable A/B runs for the 9060 XT profile (docs/NON_BOGDY_FEATURE_PLAN.md).
# Sets the given BOGDY_*/VICTORY_* overrides, optionally re-prepares under them
# (-Prepare, for identity switches such as BOGDY_SUBMIT_AHEAD=1), plays through
# PLAY_9060XT.ps1 (which pins everything else for this rig), then prints a
# one-line summary of the newest runtime log. Play the same heavy route for
# ~10 minutes at the Series S preset, then close the game; compare medians,
# P99 and >50 ms spikes against the baseline run. One variable per run.
#
# Examples:
#   scripts\AB_9060XT.ps1 -Name async-compute -Env @{ BOGDY_ASYNC_COMPUTE = '1' }
#   scripts\AB_9060XT.ps1 -Name dstorage-below -Env @{ BOGDY_DSTORAGE_PRIORITY = 'below' }
#   scripts\AB_9060XT.ps1 -Name submit-ahead -Env @{ BOGDY_SUBMIT_AHEAD = '1' } -Prepare
#   scripts\AB_9060XT.ps1 -Name thin-demand -Env @{ BOGDY_THIN_PRIORITY = 'demand' }
#   scripts\AB_9060XT.ps1 -Name detile-16 -Env @{ BOGDY_DETILE_SCRATCH_MB = '16' }
param(
    [Parameter(Mandatory)][string]$Name,
    [hashtable]$Env = @{},
    [switch]$Prepare,
    [ValidateSet('series-s','series-x')][string]$Console = 'series-s',
    [string]$Executable,
    [string]$LogDirectory
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$pinned = @('BOGDY_DSTORAGE_WORKERS','BOGDY_DSTORAGE_PREFETCH_MB','BOGDY_KEPT_MIPS_MB','BOGDY_VRAM_TARGET_PCT',
    'BOGDY_FRAME_RATE','VICTORY_ANTILAG2_MAX_FPS','BOGDY_VSYNC','BOGDY_RT_PRESET','BOGDY_ARENA_KEEP',
    'BOGDY_RECORD_PRIORITY','BOGDY_THIN_LARGEST_FIRST','BOGDY_COHERENT_VIEWS')
foreach ($key in $Env.Keys) {
    if ($key -notmatch '^(BOGDY|VICTORY)_') { throw "AB_9060XT: '$key' is not a BOGDY_*/VICTORY_* switch" }
    if ($key -in $pinned) { throw "AB_9060XT: '$key' is pinned by PLAY_9060XT.ps1 and would be overwritten; pick a non-pinned switch" }
}

$wrapper = Join-Path $PSScriptRoot 'PLAY_9060XT.ps1'
if (!(Test-Path -LiteralPath $wrapper)) { throw "AB_9060XT: $wrapper not found" }
if (!$LogDirectory) {
    $LogDirectory = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'VIctoryBogdy\amd-preload-v1\logs'
}

$saved = @{}
foreach ($key in $Env.Keys) {
    $saved[$key] = [Environment]::GetEnvironmentVariable($key)
    Set-Item "env:$key" "$($Env[$key])"
}
try {
    Write-Host "AB_9060XT [$Name]: $($Console) $(if ($Env.Count) { ($Env.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ' } else { '(no overrides - baseline)' })"
    $forward = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $wrapper, '-Console', $Console)
    if ($Executable) { $forward += @('-Executable', $Executable) }
    if ($Prepare) {
        Write-Host "AB_9060XT [$Name]: preparing under the same env first (-PrepareOnly)..."
        & pwsh.exe @forward -PrepareOnly
        if ($LASTEXITCODE -ne 0) { throw "AB_9060XT [$Name]: preparation exited $LASTEXITCODE" }
    }
    Write-Host "AB_9060XT [$Name]: playing the heavy route (~10 min, Series S), then close the game."
    & pwsh.exe @forward
    $playExit = $LASTEXITCODE
} finally {
    foreach ($key in $Env.Keys) {
        if ($null -eq $saved[$key]) { Remove-Item "env:$key" -ErrorAction SilentlyContinue }
        else { Set-Item "env:$key" $saved[$key] }
    }
}

# --- One-line summary of the newest runtime log -------------------------------
$log = Get-ChildItem -LiteralPath $LogDirectory -Filter '*-runtime.log' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$log) { Write-Host "AB_9060XT [$Name]: no runtime log in $LogDirectory"; exit $playExit }
$errors = (Select-String -LiteralPath $log.FullName -Pattern ' ERROR ' -ErrorAction SilentlyContinue | Measure-Object).Count
$hitches = (Select-String -LiteralPath $log.FullName -Pattern 'hitch: frame interval' -ErrorAction SilentlyContinue | Measure-Object).Count
Write-Host "AB_9060XT [$Name]: log=$($log.Name) errors=$errors hitch-lines=$hitches (play exit=$playExit)"
Write-Host "AB_9060XT [$Name]: compare this run's medians/P99/spikes with the baseline in the Control Deck's Frame Lab."
exit $playExit
