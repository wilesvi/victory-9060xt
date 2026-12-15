[CmdletBinding()]
# VIctory Bogdy: makes the RELEASE zip - the whole package, never the bare exe.
#
# Why this exists: v1.3.0 shipped with only victory-amd.exe attached, because the
# packager was wired by hand (this orchestrator was deleted in 0884664 and nothing
# replaced it). A bare exe does not play (no D3D12\D3D12Core.dll, fsr\, xess\ or
# SDL3.dll beside it, no shader-replace\ sets, no scripts\) and the launcher
# refuses it ("this release has no verifiable ZIP").
#
# This script, end to end:
#   1. builds the artifact with BUILD_AMD.ps1 (or reuses -Artifact),
#   2. packages it with PACKAGE_AMD.ps1 (pinned runtime DLLs, player + rig
#      scripts, both shader sets, licences, SHA256SUMS.txt),
#   3. reopens the ZIP and REFUSES unless every required entry is inside it
#      (an exe-only zip can never pass), and
#   4. with -Upload, attaches the ZIP, SHA256SUMS.txt and (when bundled) the
#      launcher exe to the v<Version> GitHub release via gh (never the game exe alone).
# The launcher (Control Deck) is a separate binary from the game: PACKAGE_AMD.ps1
# only ships victory-amd.exe, so this script bundles victory-9060xt-launcher.exe
# beside it when -LauncherExe is given or the default build output exists.
# It builds nothing else and ships no build scripts (PACKAGE_AMD.ps1's banned
# list already excludes this file).
#
# Runtime DLLs: pass -RuntimeDlls/-Sdl3Dll, set VICTORY_RUNTIME_DLLS, or let the
# auto-detect find the newest Downloads\victory-9060xt-* folder that holds
# D3D12\D3D12Core.dll, the fsr\ DLLs, xess\libxess.dll and SDL3.dll (the pinned
# SHA-256s are still enforced by PACKAGE_AMD.ps1).
#
# Examples:
#   scripts\PACKAGE_RELEASE_AMD.ps1 -Version 1.3.1
#   scripts\PACKAGE_RELEASE_AMD.ps1 -Version 1.3.0 -Artifact build\artifacts\<...>-znver4-<stamp> -Upload
param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+(-[0-9A-Za-z.]+)?$')][string]$Version,
    [ValidateSet('generic', 'x86-64-v3', 'znver2', 'znver4')][string]$CpuTarget = 'znver4',
    [string]$Artifact,
    [string]$RuntimeDlls = $env:VICTORY_RUNTIME_DLLS,
    [string]$Sdl3Dll,
    [string]$MenuDirectory,
    [string]$LauncherExe,
    [string]$OutDirectory,
    [switch]$Force,
    [switch]$Upload
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$root = Split-Path -Parent $PSScriptRoot

function Get-Sha256([string]$Path) { (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant() }
function Assert-File([string]$Path) { if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing: $Path" } }
function Test-RuntimeFolder([string]$Dir, [switch]$NeedSdl3) {
    if ([string]::IsNullOrWhiteSpace($Dir)) { return $false }
    $need = @('D3D12\D3D12Core.dll', 'fsr\amd_fidelityfx_loader_dx12.dll', 'fsr\amd_fidelityfx_upscaler_dx12.dll', 'fsr\amd_fidelityfx_framegeneration_dx12.dll')
    if ($NeedSdl3) { $need += 'xess\libxess.dll', 'SDL3.dll' }
    foreach ($rel in $need) { if (!(Test-Path -LiteralPath (Join-Path $Dir $rel) -PathType Leaf)) { return $false } }
    return $true
}

# Fail fast, before building anything: publishing needs gh.
if ($Upload -and !(Get-Command gh -ErrorAction SilentlyContinue)) {
    throw '-Upload needs the GitHub CLI (gh) on PATH; without it, publish the printed ZIP + SHA256SUMS.txt yourself.'
}

# --- Runtime DLL folder + SDL3.dll ------------------------------------------------
if ($RuntimeDlls -and !(Test-RuntimeFolder $RuntimeDlls)) {
    throw "-RuntimeDlls '$RuntimeDlls' does not hold D3D12\D3D12Core.dll and the fsr\ DLLs (pinned hashes are rechecked by PACKAGE_AMD.ps1)."
}
if (!$RuntimeDlls) {
    $downloads = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads'
    $candidate = Get-ChildItem -LiteralPath $downloads -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like 'victory-9060xt-*' -or $_.Name -like 'victory-bogdy-*' } |
        Sort-Object LastWriteTime -Descending |
        Where-Object { Test-RuntimeFolder $_.FullName -NeedSdl3 } |
        Select-Object -First 1
    if ($candidate) { $RuntimeDlls = $candidate.FullName }
}
if (!$RuntimeDlls) { throw 'No -RuntimeDlls (or VICTORY_RUNTIME_DLLS) folder with the pinned D3D12/fsr/xess DLLs; pass one explicitly.' }
if ([string]::IsNullOrWhiteSpace($Sdl3Dll)) {
    $inRuntime = Join-Path $RuntimeDlls 'SDL3.dll'
    if (Test-Path -LiteralPath $inRuntime -PathType Leaf) { $Sdl3Dll = $inRuntime }
    elseif ($env:VICTORY_SDL3_DLL) { $Sdl3Dll = $env:VICTORY_SDL3_DLL }
    else { throw 'No SDL3.dll: pass -Sdl3Dll, set VICTORY_SDL3_DLL, or use a -RuntimeDlls folder that contains SDL3.dll.' }
}
Assert-File $Sdl3Dll

# --- Launcher exe: explicit, else the default Tauri build output ----------------------
if ($LauncherExe) {
    $LauncherExe = (Resolve-Path -LiteralPath $LauncherExe).Path
} else {
    $defaultLauncher = Join-Path $root 'launcher\src-tauri\target\release\victory-9060xt-launcher.exe'
    if (Test-Path -LiteralPath $defaultLauncher -PathType Leaf) { $LauncherExe = $defaultLauncher }
    else { Write-Warning "Launcher exe not found at ${defaultLauncher}: packaging game-only (build it first with cargo build --release --manifest-path launcher\src-tauri\Cargo.toml, or pass -LauncherExe)." }
}
if ($LauncherExe) { Assert-File $LauncherExe }

# --- Artifact: reuse -Artifact or build it -----------------------------------------
if ($Artifact) {
    $Artifact = (Resolve-Path -LiteralPath $Artifact).Path
} else {
    $buildScript = Join-Path $PSScriptRoot 'BUILD_AMD.ps1'
    Assert-File $buildScript
    Write-Host "PACKAGE_RELEASE: building victory-amd.exe ($CpuTarget) via BUILD_AMD.ps1..."
    $buildOutput = & $buildScript -CpuTarget $CpuTarget 2>&1 | ForEach-Object { "$_" }
    $builtLine = @($buildOutput | Where-Object { $_ -match '^BUILT=' }) | Select-Object -Last 1
    if (!$builtLine) { throw 'BUILD_AMD.ps1 did not report BUILT=<artifact folder>; refusing to package.' }
    $Artifact = $builtLine.Substring('BUILT='.Length).Trim()
}
Assert-File (Join-Path $Artifact 'victory-amd.exe')
Assert-File (Join-Path $Artifact 'build-info.json')

if ([string]::IsNullOrWhiteSpace($OutDirectory)) { $OutDirectory = Join-Path $root "build\package\v$Version" }

# --- Package via the canonical packager ---------------------------------------------
$packScript = Join-Path $PSScriptRoot 'PACKAGE_AMD.ps1'
Assert-File $packScript
$pkgArgs = @{
    Artifact     = $Artifact
    Version      = $Version
    RuntimeDlls  = $RuntimeDlls
    Sdl3Dll      = $Sdl3Dll
    OutDirectory = $OutDirectory
    Force        = [bool]$Force
}
if ($MenuDirectory) { $pkgArgs['MenuDirectory'] = $MenuDirectory }
if ($LauncherExe) { $pkgArgs['LauncherExe'] = $LauncherExe }
$pkgOutput = & $packScript @pkgArgs 2>&1 | ForEach-Object { "$_" }
$pkgOutput | ForEach-Object { Write-Host $_ }
$zipLine = @($pkgOutput | Where-Object { $_ -match '^ZIP=' }) | Select-Object -Last 1
if (!$zipLine) { throw 'PACKAGE_AMD.ps1 did not report ZIP=<path>; refusing to continue.' }
$zip = $zipLine.Substring('ZIP='.Length).Trim()
Assert-File $zip
$sums = Join-Path $OutDirectory 'SHA256SUMS.txt'
Assert-File $sums

# --- Verify the ZIP really is the full package (the v1.3.0 bare-exe guard) ----------
Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [IO.Compression.ZipFile]::OpenRead($zip)
try { $names = @($archive.Entries | ForEach-Object { $_.FullName.Replace('/', '\') }) } finally { $archive.Dispose() }
$required = @(
    'victory-amd.exe', 'build-info.json', 'SDL3.dll', 'SDL3-LICENSE.txt',
    'D3D12\D3D12Core.dll',
    'fsr\amd_fidelityfx_loader_dx12.dll', 'fsr\amd_fidelityfx_upscaler_dx12.dll', 'fsr\amd_fidelityfx_framegeneration_dx12.dll',
    'xess\libxess.dll', 'xess\libxess_fg.dll', 'xess\libxell.dll',
    'scripts\PLAY_AMD.ps1', 'scripts\PREPARE_AMD.ps1', 'scripts\ENV_AMD.ps1', 'scripts\CHECK_DEPS_AMD.ps1',
    'scripts\PLAY_9060XT.ps1', 'scripts\AB_9060XT.ps1', 'scripts\AB_DETILE_SCRATCH.ps1', 'scripts\START_PACKAGE.cmd',
    'JUGAR.cmd', 'PLAY.cmd', 'PREPARAR.cmd', 'README.md', 'LICENSE', 'NOTICE.md', 'licenses\THIRD-PARTY.txt'
)
if ($LauncherExe) { $required += Split-Path -Leaf $LauncherExe }
$missing = @($required | Where-Object { $_ -notin $names })
if (!($names | Where-Object { $_ -like 'shader-replace\*' })) { $missing += 'shader-replace\<files>' }
if (!($names | Where-Object { $_ -like 'shader-replace-amd\*' })) { $missing += 'shader-replace-amd\<files>' }
if ($missing) { throw "PACKAGE REFUSED: the ZIP is missing $($missing -join ', ') - this is how a bare exe ships; not publishing." }
if ($names.Count -lt 50) { throw "PACKAGE REFUSED: the ZIP has only $($names.Count) entries (exe-only?); not publishing." }

$zipSha = Get-Sha256 $zip
Write-Output "ZIP_ENTRIES=$($names.Count)"
Write-Output "ZIP=$zip"
Write-Output "SHA256=$zipSha"
Write-Output 'CLEAN_ZIP_CHECK=ok'

# --- Publish: ZIP + checksums only, never the bare exe -------------------------------
$tag = "v$Version"
if ($Upload) {
    & gh release view $tag *> $null
    if ($LASTEXITCODE -ne 0) { throw "No GitHub release $tag is visible to gh from this repo; create it first (nothing was uploaded)." }
    $uploadAssets = @($zip, $sums)
    if ($LauncherExe) { $uploadAssets += $LauncherExe }
    & gh release upload $tag @uploadAssets --clobber
    if ($LASTEXITCODE) { throw "gh release upload failed ($LASTEXITCODE)" }
    Write-Output "UPLOADED=$tag (ZIP + SHA256SUMS.txt$(if ($LauncherExe) { ' + launcher exe' }))"
} else {
    $publishHint = "gh release upload $tag --clobber `"$zip`" `"$sums`""
    if ($LauncherExe) { $publishHint += " `"$LauncherExe`"" }
    Write-Host "PACKAGE_RELEASE: to publish the full package: $publishHint (create release $tag first if needed; never attach victory-amd.exe alone)"
}
