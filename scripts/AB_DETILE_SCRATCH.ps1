[CmdletBinding()]
# Standalone A/B harness for the GPU detile scratch arena (Batch 1):
# BOGDY_DETILE_SCRATCH_MB=8 (pre-raise baseline) vs =16 (current default, so a
# 4096x4096 BC7 mip detiles on the GPU instead of the CPU path - vodka #1310).
# One variable per run: this script changes nothing else. BOGDY_GPU_DETILE is
# pinned to 1 on both sides so the comparison is GPU-vs-GPU arena size, never
# GPU-vs-CPU. The switch is runtime-only (bogdy-gpu manifest list), so no
# re-PREPARE is needed between sides. Both sides' original env values are
# restored afterwards.
#
# Runs are interleaved ABBA per pair when -Pairs 2 (A=baseline, B=candidate:
# A B B A) so slow drift (thermals, shader-cache warmup) does not favour one
# side. Each run plays through PLAY_9060XT.ps1 by default (which pins this
# rig's switches) or a bare -Executable; play the same heavy route (~10 min,
# Series S preset) for every run and close the game to end the run. Results
# (per-run exit code, engine ERROR count, hitch dt_ms count / >50 ms spikes /
# median / p95 / max, wall time) land in summary.json + summary.csv under
# build\bench-ab\<timestamp>-<Name>\. Hitch stats come from the runtime log's
# "hitch: frame interval" lines; use the Control Deck Frame Lab for median
# FPS. Judge by the plan's ship bar (docs/NON_BOGDY_FEATURE_PLAN.md): >=3%
# median gain or >=20% fewer >50 ms spikes, clean log, across two runs.
#
# Examples:
#   scripts\AB_DETILE_SCRATCH.ps1 -DryRun
#   scripts\AB_DETILE_SCRATCH.ps1 -Name detile-16-vs-8 -Pairs 2
#   scripts\AB_DETILE_SCRATCH.ps1 -BaselineMb 8 -CandidateMb 16 -Executable C:\path\victory-amd.exe
param(
    [string]$Name = 'detile-scratch',
    [ValidateRange(1, 16)][int]$BaselineMb = 8,
    [ValidateRange(1, 16)][int]$CandidateMb = 16,
    [ValidateRange(1, 4)][int]$Pairs = 1,
    [ValidateSet('series-s', 'series-x')][string]$Console = 'series-s',
    [string]$Executable,
    [string]$PlayScript,
    [string]$LogDirectory,
    [string]$OutputDirectory,
    [switch]$DryRun
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($BaselineMb -eq $CandidateMb) { throw "AB_DETILE_SCRATCH: -BaselineMb ($BaselineMb) and -CandidateMb ($CandidateMb) must differ" }
if ($Name -notmatch '^[A-Za-z0-9._-]+$') { throw "AB_DETILE_SCRATCH: -Name '$Name' may only contain letters, digits, '.', '_' and '-'" }

function Get-NumberStats {
    param([object[]]$Values)
    $sorted = @($Values | ForEach-Object { [double]$_ } | Sort-Object)
    if (!$sorted.Count) {
        return [pscustomobject][ordered]@{
            Count = 0; SpikesOver50Ms = 0; MedianMs = $null; P95Ms = $null; MaxMs = $null
        }
    }
    $count = $sorted.Count
    $median = if ($count % 2) { $sorted[[int][Math]::Floor($count / 2)] }
              else { ($sorted[$count / 2 - 1] + $sorted[$count / 2]) / 2 }
    $p95Index = [Math]::Max(0, [Math]::Ceiling(0.95 * $count) - 1)
    return [pscustomobject][ordered]@{
        Count          = $count
        SpikesOver50Ms = @($sorted | Where-Object { $_ -gt 50 }).Count
        MedianMs       = [Math]::Round([double]$median, 2)
        P95Ms          = [Math]::Round([double]$sorted[$p95Index], 2)
        MaxMs          = [Math]::Round([double]$sorted[-1], 2)
    }
}

# --- Resolve the runner ---------------------------------------------------------
$repoRoot = Split-Path -Parent $PSScriptRoot
if (!$PlayScript) {
    $defaultPlay = Join-Path $PSScriptRoot 'PLAY_9060XT.ps1'
    if (Test-Path -LiteralPath $defaultPlay) { $PlayScript = $defaultPlay }
}
if ($PlayScript -and !(Test-Path -LiteralPath $PlayScript)) { throw "AB_DETILE_SCRATCH: -PlayScript '$PlayScript' not found" }
if ($Executable -and !(Test-Path -LiteralPath $Executable)) { throw "AB_DETILE_SCRATCH: -Executable '$Executable' not found" }
$runnerKind = if ($PlayScript) { 'script' } elseif ($Executable) { 'exe' } else { 'none' }
if ($runnerKind -eq 'none' -and !$DryRun) {
    throw 'AB_DETILE_SCRATCH: no runner found (expected PLAY_9060XT.ps1 beside this script); pass -Executable <exe> or -PlayScript <ps1>'
}
$runnerDescription = switch ($runnerKind) {
    'script' { "pwsh -File $PlayScript" }
    'exe'    { $Executable }
    default  { '(no runner found; pass -Executable or -PlayScript)' }
}

if (!$LogDirectory) {
    $LogDirectory = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'VIctoryBogdy\amd-preload-v1\logs'
}
if (!$OutputDirectory) {
    $OutputDirectory = Join-Path $repoRoot ("build\bench-ab\{0}-{1}" -f (Get-Date).ToString('yyyyMMdd-HHmmss'), $Name)
}

# --- Build the ABBA sequence ------------------------------------------------------
$variantById = @{
    'A' = [pscustomobject]@{ Id = 'A'; Role = 'baseline'; ScratchMb = $BaselineMb }
    'B' = [pscustomobject]@{ Id = 'B'; Role = 'candidate'; ScratchMb = $CandidateMb }
}
$sequence = [System.Collections.Generic.List[object]]::new()
for ($pair = 0; $pair -lt $Pairs; $pair++) {
    $order = if ($pair % 2 -eq 0) { @('A', 'B') } else { @('B', 'A') }
    foreach ($id in $order) { $sequence.Add($variantById[$id]) }
}

if ($DryRun) {
    Write-Host "AB_DETILE_SCRATCH [$Name] (dry run, nothing launched, no files written):"
    $step = 0
    foreach ($variant in $sequence) {
        $step++
        Write-Host ("  run {0}/{1}: variant {2} ({3}) BOGDY_DETILE_SCRATCH_MB={4} BOGDY_GPU_DETILE=1 runner={5}" -f
            $step, $sequence.Count, $variant.Id, $variant.Role, $variant.ScratchMb, $runnerDescription)
    }
    Write-Host "AB_DETILE_SCRATCH [$Name]: logs=$LogDirectory results=$OutputDirectory console=$Console"
    return
}

# --- Run the sequence -------------------------------------------------------------
New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
$envKeys = @('BOGDY_DETILE_SCRATCH_MB', 'BOGDY_GPU_DETILE')
$savedEnv = @{}
foreach ($key in $envKeys) { $savedEnv[$key] = [Environment]::GetEnvironmentVariable($key) }

$results = [System.Collections.Generic.List[object]]::new()
$hitchByVariant = @{
    'A' = [System.Collections.Generic.List[double]]::new()
    'B' = [System.Collections.Generic.List[double]]::new()
}
$failed = $false
try {
    $step = 0
    foreach ($variant in $sequence) {
        $step++
        Set-Item 'env:BOGDY_DETILE_SCRATCH_MB' "$($variant.ScratchMb)"
        Set-Item 'env:BOGDY_GPU_DETILE' '1'
        Write-Host "AB_DETILE_SCRATCH [$Name] run $step/$($sequence.Count): variant $($variant.Id) ($($variant.Role)) BOGDY_DETILE_SCRATCH_MB=$($variant.ScratchMb) - play the same heavy route (~10 min, $Console), then close the game."
        $started = Get-Date
        $runExit = 0
        try {
            if ($runnerKind -eq 'script') {
                $forward = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PlayScript)
                if ((Split-Path -Leaf $PlayScript) -eq 'PLAY_9060XT.ps1') { $forward += @('-Console', $Console) }
                if ($Executable) { $forward += @('-Executable', $Executable) }
                & pwsh.exe @forward
                $runExit = $LASTEXITCODE
            } else {
                & $Executable
                $runExit = $LASTEXITCODE
            }
        } catch {
            Write-Warning "AB_DETILE_SCRATCH [$Name] run $step`: $($_.Exception.Message)"
            $runExit = 1
        }
        $ended = Get-Date

        $logFile = $null
        if (Test-Path -LiteralPath $LogDirectory) {
            $logFile = Get-ChildItem -LiteralPath $LogDirectory -Filter '*-runtime.log' -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -ge $started.AddSeconds(-5) } |
                Sort-Object LastWriteTime -Descending | Select-Object -First 1
        }
        $hitchMs = @()
        $errorCount = 0
        if ($logFile) {
            $errorCount = (Select-String -LiteralPath $logFile.FullName -Pattern ' ERROR ' -ErrorAction SilentlyContinue | Measure-Object).Count
            foreach ($hit in (Select-String -LiteralPath $logFile.FullName -Pattern 'hitch: frame interval' -ErrorAction SilentlyContinue)) {
                if ($hit.Line -match 'dt_ms=([0-9]+(?:\.[0-9]+)?)') { $hitchMs += [double]$Matches[1] }
            }
            foreach ($ms in $hitchMs) { $hitchByVariant[$variant.Id].Add($ms) }
        } else {
            Write-Warning "AB_DETILE_SCRATCH [$Name] run $step`: no *-runtime.log newer than the run start in $LogDirectory"
        }
        $stats = Get-NumberStats -Values $hitchMs
        $record = [pscustomobject][ordered]@{
            Run                = $step
            Variant            = $variant.Id
            Role               = $variant.Role
            ScratchMb          = $variant.ScratchMb
            StartedAt          = $started.ToString('o')
            DurationSec        = [Math]::Round(($ended - $started).TotalSeconds, 1)
            ExitCode           = $runExit
            LogFile            = if ($logFile) { $logFile.Name } else { $null }
            ErrorCount         = $errorCount
            HitchCount         = $stats.Count
            HitchSpikesOver50Ms = $stats.SpikesOver50Ms
            HitchMedianMs      = $stats.MedianMs
            HitchP95Ms         = $stats.P95Ms
            HitchMaxMs         = $stats.MaxMs
        }
        $results.Add($record)
        if ($runExit -ne 0 -or !$logFile) { $failed = $true }
        # Persist after every run so a closed-early session still leaves data.
        $results | Export-Csv -LiteralPath (Join-Path $OutputDirectory 'summary.csv') -NoTypeInformation -Encoding utf8
        Write-Host "AB_DETILE_SCRATCH [$Name] run $step`: exit=$runExit errors=$errorCount hitches=$($stats.Count) spikes>50ms=$($stats.SpikesOver50Ms) hitch-median-ms=$($stats.MedianMs) log=$($record.LogFile)"
    }
} finally {
    foreach ($key in $envKeys) {
        if ($null -eq $savedEnv[$key]) { Remove-Item "env:$key" -ErrorAction SilentlyContinue }
        else { Set-Item "env:$key" $savedEnv[$key] }
    }
}

# --- Summarise --------------------------------------------------------------------
$variantSummary = [ordered]@{}
foreach ($id in @('A', 'B')) {
    $pooled = Get-NumberStats -Values @($hitchByVariant[$id].ToArray())
    $variantSummary[$id] = [pscustomobject][ordered]@{
        Role                = $variantById[$id].Role
        ScratchMb           = $variantById[$id].ScratchMb
        Runs                = @($results | Where-Object { $_.Variant -eq $id }).Count
        Errors              = ($results | Where-Object { $_.Variant -eq $id } | Measure-Object -Property ErrorCount -Sum).Sum
        HitchCount          = $pooled.Count
        HitchSpikesOver50Ms = $pooled.SpikesOver50Ms
        HitchMedianMs       = $pooled.MedianMs
        HitchP95Ms          = $pooled.P95Ms
        HitchMaxMs          = $pooled.MaxMs
    }
}
$medianDeltaPct = $null
if ($variantSummary['A'].HitchMedianMs -and $variantSummary['B'].HitchMedianMs) {
    $medianDeltaPct = [Math]::Round(100 * ($variantSummary['B'].HitchMedianMs - $variantSummary['A'].HitchMedianMs) / $variantSummary['A'].HitchMedianMs, 1)
}
$report = [pscustomobject][ordered]@{
    Name      = $Name
    Console   = $Console
    Runner    = $runnerDescription
    LogDirectory = $LogDirectory
    Variants  = $variantSummary
    Comparison = [pscustomobject][ordered]@{
        HitchMedianDeltaPct = $medianDeltaPct  # candidate vs baseline; negative = fewer/smaller hitches
        HitchSpikeDelta     = $variantSummary['B'].HitchSpikesOver50Ms - $variantSummary['A'].HitchSpikesOver50Ms
        ErrorDelta          = $variantSummary['B'].Errors - $variantSummary['A'].Errors
    }
    Runs      = @($results)
}
$report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $OutputDirectory 'summary.json') -Encoding utf8

Write-Host "AB_DETILE_SCRATCH [$Name]: baseline=$($BaselineMb)MiB candidate=$($CandidateMb)MiB pairs=$Pairs"
Write-Host "AB_DETILE_SCRATCH [$Name]: A hitches=$($variantSummary['A'].HitchCount) spikes>50ms=$($variantSummary['A'].HitchSpikesOver50Ms) median-ms=$($variantSummary['A'].HitchMedianMs) errors=$($variantSummary['A'].Errors)"
Write-Host "AB_DETILE_SCRATCH [$Name]: B hitches=$($variantSummary['B'].HitchCount) spikes>50ms=$($variantSummary['B'].HitchSpikesOver50Ms) median-ms=$($variantSummary['B'].HitchMedianMs) errors=$($variantSummary['B'].Errors)"
Write-Host "AB_DETILE_SCRATCH [$Name]: hitch-median-delta-pct=$medianDeltaPct spike-delta=$($report.Comparison.HitchSpikeDelta) error-delta=$($report.Comparison.ErrorDelta)"
Write-Host "AB_DETILE_SCRATCH [$Name]: results=$OutputDirectory (summary.json + summary.csv); compare median FPS in the Control Deck Frame Lab"
if ($failed) { exit 1 }
