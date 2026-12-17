<#
.SYNOPSIS
  Downloads and installs the icarus-mod-cli (imc) Windows x64 binary from GitHub releases.

.DESCRIPTION
  Default: installs the newest published release (pre-releases included).
  Asks where to install: the per-user app folder, the current folder, or a custom path.

  One-liner (PowerShell 5.1+ / 7+):
    irm https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.ps1 | iex

  With options:
    & ([scriptblock]::Create((irm https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.ps1))) -Version 0.2.199 -InstallDir C:\Tools\imc

.PARAMETER Version
  Install a specific release version, e.g. 0.2.199 (a leading "v" is optional).

.PARAMETER InstallDir
  Install folder. Skips the location prompt.

.PARAMETER Stable
  Install the newest stable release instead of the newest release (which may be a pre-release).

.PARAMETER Help
  Show this help and exit.
#>
param(
  [string]$Version = '',
  [string]$InstallDir = '',
  [switch]$Stable,
  [switch]$Help
)

$ErrorActionPreference = 'Stop'

$Repo = 'BananaAcid/icarus-mod-cli'
$ReleasesUrl = "https://github.com/$Repo/releases"
$ApiBase = "https://api.github.com/repos/$Repo"
$UserAgent = 'imc-installer'

function Write-Usage {
  Write-Host @"
Installs icarus-mod-cli (imc) for Windows x64 from GitHub releases.

Usage:
  irm https://raw.githubusercontent.com/BananaAcid/icarus-mod-cli/main/install.ps1 | iex

Options (via scriptblock):
  -Version <ver>    Install a specific release (e.g. 0.2.199)
  -InstallDir <dir> Install folder (skips the location prompt)
  -Stable           Newest stable release instead of newest (incl. pre-release)
  -Help             Show this help

Install folder prompt choices:
  1) App folder: %LOCALAPPDATA%\Programs\icarus-mod-cli (added to user PATH)
  2) Current folder
  3) Custom path

Releases: $ReleasesUrl
"@
}

function Expand-UserPath([string]$p) {
  if ($null -eq $p) { return '' }
  $p = $p.Trim()
  $p = $p.Trim('"').Trim("'").Trim()
  if ($p -eq '') { return '' }
  $homeDir = [Environment]::GetFolderPath('UserProfile')
  if ($p -eq '~') { $p = $homeDir }
  elseif ($p.StartsWith('~/') -or $p.StartsWith('~\')) { $p = Join-Path $homeDir $p.Substring(2) }
  $p = [Environment]::ExpandEnvironmentVariables($p)
  if (-not [IO.Path]::IsPathRooted($p)) { $p = Join-Path (Get-Location).Path $p }
  return [IO.Path]::GetFullPath($p)
}

function Get-GitHubJson([string]$Url, [switch]$AllowMissing) {
  try {
    $data = Invoke-RestMethod -Uri $Url -Headers @{ 'User-Agent' = $UserAgent; 'Accept' = 'application/vnd.github+json' } -UseBasicParsing
    return $data
  } catch {
    if ($AllowMissing) { return $null }
    throw "GitHub request failed: $Url`n$($_.Exception.Message)"
  }
}

function Test-DirOnPath([string]$Dir) {
  $norm = $Dir.TrimEnd('\').ToLowerInvariant()
  $entries = @()
  if ($env:Path) { $entries += ($env:Path -split ';') }
  foreach ($scope in @('User', 'Machine')) {
    $val = [Environment]::GetEnvironmentVariable('Path', $scope)
    if ($val) { $entries += ($val -split ';') }
  }
  foreach ($e in $entries) {
    if ($null -eq $e) { continue }
    $x = $e.Trim().Trim('"')
    if (-not $x) { continue }
    try {
      $full = [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($x))
      if ($full.TrimEnd('\').ToLowerInvariant() -eq $norm) { return $true }
    } catch { }
  }
  return $false
}

function Select-InstallDir {
  $cwd = (Get-Location).Path
  Write-Host ''
  Write-Host 'Where should imc be installed?'
  Write-Host "  1) App folder (recommended): $AppDir"
  Write-Host "  2) Current folder:           $cwd"
  Write-Host '  3) Custom path'
  while ($true) {
    $choice = ''
    try { $choice = Read-Host 'Choose 1-3 [1]' } catch { $choice = '' }
    if ($null -eq $choice) { $choice = '' }
    $choice = $choice.ToString().Trim()
    if ($choice -eq '' -or $choice -eq '1') { return $AppDir }
    if ($choice -eq '2') { return $cwd }
    if ($choice -eq '3') {
      $custom = ''
      try { $custom = Read-Host 'Enter install folder' } catch { $custom = '' }
      if ($null -ne $custom) { $custom = $custom.ToString().Trim() }
      if (-not $custom) {
        Write-Host 'No path entered, please try again.'
        continue
      }
      $expanded = Expand-UserPath $custom
      if ($expanded) { return $expanded }
      Write-Host 'No path entered, please try again.'
      continue
    }
    Write-Host 'Please enter 1, 2 or 3.'
  }
}

if ($Help) {
  Write-Usage
  return
}

# --- platform -----------------------------------------------------------------
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
$ProgressPreference = 'SilentlyContinue'

if (-not [Environment]::Is64BitOperatingSystem) {
  throw 'imc requires 64-bit Windows (only a Windows x64 build is published).'
}
$arch = $env:PROCESSOR_ARCHITECTURE
if ($env:PROCESSOR_ARCHITEW6432) { $arch = $env:PROCESSOR_ARCHITEW6432 }
if ("$arch".ToUpperInvariant() -ne 'AMD64') {
  throw "Unsupported Windows architecture '$arch': only a Windows x64 release is published."
}

$localApp = [Environment]::GetFolderPath('LocalApplicationData')
if (-not $localApp) { $localApp = $env:LOCALAPPDATA }
if (-not $localApp) { $localApp = Join-Path ([Environment]::GetFolderPath('UserProfile')) 'AppData\Local' }
$AppDir = Join-Path $localApp 'Programs\icarus-mod-cli'

# --- install location -----------------------------------------------------------
if ($InstallDir) {
  $TargetDir = Expand-UserPath $InstallDir
  if (-not $TargetDir) { throw 'InstallDir is empty.' }
} else {
  $TargetDir = Select-InstallDir
}
if (Test-Path -LiteralPath $TargetDir -PathType Leaf) {
  throw "Install path is a file, not a folder: $TargetDir"
}

# --- resolve release ------------------------------------------------------------
$release = $null
if ($Version) {
  $ver = $Version.Trim()
  $ver = $ver -replace '^[vV]', ''
  if (-not $ver) { throw 'Version is empty.' }
  foreach ($tag in @("v$ver", "$ver")) {
    $release = Get-GitHubJson -Url "$ApiBase/releases/tags/$([uri]::EscapeDataString($tag))" -AllowMissing
    if ($release) { break }
  }
  if (-not $release) { throw "Release '$Version' was not found. See $ReleasesUrl" }
} elseif ($Stable) {
  $release = Get-GitHubJson -Url "$ApiBase/releases/latest" -AllowMissing
  if (-not $release) {
    throw "No stable release has been published yet. Remove -Stable to install the newest release (pre-releases included): $ReleasesUrl"
  }
} else {
  $list = @(Get-GitHubJson -Url "$ApiBase/releases?per_page=5")
  $release = $list | Where-Object { -not $_.draft } | Select-Object -First 1
  if (-not $release) { throw "No published release found: $ReleasesUrl" }
}

$tagName = "$($release.tag_name)"
$assetNames = @('imc-windows-x64.zip', 'imc-windows-x64.exe')
$asset = $null
foreach ($n in $assetNames) {
  $asset = @($release.assets) | Where-Object { $_.name -eq $n } | Select-Object -First 1
  if ($asset) { break }
}
if (-not $asset) {
  $have = (@($release.assets) | ForEach-Object { $_.name }) -join ', '
  if (-not $have) { $have = '(none)' }
  throw "Release $tagName has no Windows x64 asset (expected $($assetNames -join ' or '); found: $have)."
}

$assetName = "$($asset.name)"
$assetUrl = "$($asset.browser_download_url)"
$assetDigest = ''
if ($asset.digest) { $assetDigest = "$($asset.digest)" }

New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null

Write-Host ''
Write-Host "Release:  $tagName"
Write-Host "Asset:    $assetName"
Write-Host "Install:  $TargetDir"

# --- download / verify / extract ------------------------------------------------
$tmp = Join-Path ([IO.Path]::GetTempPath()) ('imc-install-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
  $dl = Join-Path $tmp $assetName
  Write-Host 'Downloading...'
  Invoke-WebRequest -Uri $assetUrl -OutFile $dl -Headers @{ 'User-Agent' = $UserAgent } -UseBasicParsing

  if ($assetDigest -match '^sha256:([0-9a-fA-F]{64})$') {
    $want = $Matches[1].ToLowerInvariant()
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $dlStream = [IO.File]::OpenRead($dl)
    try {
      $hashBytes = $sha.ComputeHash($dlStream)
    } finally {
      $dlStream.Close()
      $sha.Dispose()
    }
    $got = ([BitConverter]::ToString($hashBytes) -replace '-', '').ToLowerInvariant()
    if ($got -ne $want) {
      throw "SHA-256 mismatch for $assetName (expected $want, got $got). Nothing was installed."
    }
    Write-Host 'Checksum OK (SHA-256).'
  } else {
    Write-Host 'No SHA-256 digest published for this asset; skipping checksum verification.'
  }

  $extractDir = Join-Path $tmp 'extract'
  New-Item -ItemType Directory -Path $extractDir | Out-Null
  $srcExe = $null
  if ($assetName.ToLowerInvariant().EndsWith('.zip')) {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($dl, $extractDir)
    $candidates = @(Get-ChildItem -LiteralPath $extractDir -Recurse -File -Filter 'imc.exe')
    if (-not $candidates) {
      $candidates = @(Get-ChildItem -LiteralPath $extractDir -Recurse -File | Where-Object { $_.Extension -ieq '.exe' })
    }
    if (-not $candidates) { throw "No .exe found inside $assetName." }
    $pick = $candidates | Sort-Object @{ Expression = { if ($_.Name -ieq 'imc.exe') { 0 } else { 1 } } }, Name | Select-Object -First 1
    $srcExe = $pick.FullName
  } else {
    $srcExe = $dl
  }

  $fs = [IO.File]::OpenRead($srcExe)
  try {
    $b1 = $fs.ReadByte()
    $b2 = $fs.ReadByte()
  } finally {
    $fs.Close()
  }
  if ($b1 -ne 0x4D -or $b2 -ne 0x5A) {
    throw 'Downloaded file is not a Windows executable (no MZ header). Nothing was installed.'
  }

  # --- install (safe against a running imc.exe: rename it aside first) ----------
  $targetExe = Join-Path $TargetDir 'imc.exe'
  $staged = Join-Path $TargetDir 'imc.exe.new'
  $old = Join-Path $TargetDir 'imc.exe.old'
  Copy-Item -LiteralPath $srcExe -Destination $staged -Force
  if (Test-Path -LiteralPath $old) {
    Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue
  }
  if (Test-Path -LiteralPath $targetExe) {
    try {
      Move-Item -LiteralPath $targetExe -Destination $old -Force -ErrorAction Stop
    } catch {
      Remove-Item -LiteralPath $targetExe -Force -ErrorAction Stop
    }
  }
  try {
    Move-Item -LiteralPath $staged -Destination $targetExe -Force -ErrorAction Stop
  } catch {
    if ((Test-Path -LiteralPath $old) -and -not (Test-Path -LiteralPath $targetExe)) {
      try { Move-Item -LiteralPath $old -Destination $targetExe -Force -ErrorAction Stop } catch { }
    }
    throw
  }
  if (Test-Path -LiteralPath $old) {
    Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue
  }

  foreach ($name in @('LICENSE', 'THIRD-PARTY-NOTICES.md')) {
    $from = Join-Path $extractDir $name
    if (Test-Path -LiteralPath $from -PathType Leaf) {
      try { Copy-Item -LiteralPath $from -Destination (Join-Path $TargetDir $name) -Force -ErrorAction Stop } catch { }
    }
  }
} finally {
  try { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } catch { }
}

# --- PATH / summary ---------------------------------------------------------------
$pathMsg = ''
$isAppDir = ($TargetDir.TrimEnd('\').ToLowerInvariant() -eq $AppDir.TrimEnd('\').ToLowerInvariant())
$onPath = Test-DirOnPath $TargetDir
if (-not $onPath) {
  if ($isAppDir) {
    try {
      $cur = [Environment]::GetEnvironmentVariable('Path', 'User')
      $parts = @()
      if ($cur) { $parts = @($cur -split ';' | Where-Object { $_ -and $_.Trim() }) }
      $newPath = (($parts + $TargetDir) -join ';')
      [Environment]::SetEnvironmentVariable('Path', $newPath, 'User')
      $pathMsg = 'Added the install folder to your user PATH - open a new terminal to use "imc".'
    } catch {
      $pathMsg = "Could not update your user PATH automatically ($($_.Exception.Message)). Add this folder to PATH: $TargetDir"
    }
  } else {
    $pathMsg = "Note: $TargetDir is not on your PATH. Run imc with its full path, or add the folder to PATH yourself."
  }
}

$verOut = ''
try {
  $verOut = (& $targetExe -v 2>&1 | Out-String).Trim()
} catch { }

Write-Host ''
Write-Host "Installed imc $verOut to $targetExe"
if ($pathMsg) { Write-Host $pathMsg }
Write-Host ''
Write-Host 'Next steps:'
Write-Host '  1. Open a new terminal (if the install folder was added to PATH) and run: imc setup all'
Write-Host '  2. Update later with: imc update latest --pre-release'
Write-Host "     or re-run this installer. Releases: $ReleasesUrl"
