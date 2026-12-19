<#
.SYNOPSIS
  Builds the FileRenamer release app and its Windows installer in one step.

.DESCRIPTION
  1. Reads the version (x.y.z) from pubspec.yaml.
  2. Finds ISCC.exe from Inno Setup 7.
  3. Deletes the old release folder, then runs `flutter build windows --release`.
  4. Checks the release folder has every file the app needs.
  5. Compiles installer\filerenamer.iss into
     build\installer\FileRenamer-Setup-<version>.exe.

  Works from any folder: .\installer\build.ps1, or a full path to it.
#>
$ErrorActionPreference = 'Stop'

$root       = Split-Path -Parent $PSScriptRoot
$iss        = Join-Path $PSScriptRoot 'filerenamer.iss'
$releaseDir = Join-Path $root 'build\windows\x64\runner\Release'

# --- Version: single source is pubspec.yaml (version: x.y.z+n) -------------
$pubspec = Join-Path $root 'pubspec.yaml'
$match = Select-String -LiteralPath $pubspec -Pattern '^version:\s*(\d+\.\d+\.\d+)(\+\d+)?\s*$' |
  Select-Object -First 1
if (-not $match) {
  throw "No 'version: x.y.z+n' line found in $pubspec."
}
$version = $match.Matches[0].Groups[1].Value
Write-Host "FileRenamer version $version"

# --- Inno Setup 7 compiler --------------------------------------------------
$searchRoots = @(
  $env:ProgramFiles,
  ${env:ProgramFiles(x86)},
  $(if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'Programs' })
) | Where-Object { $_ }
$iscc = $searchRoots |
  ForEach-Object { Join-Path $_ 'Inno Setup 7\ISCC.exe' } |
  Where-Object { Test-Path -LiteralPath $_ } |
  Select-Object -First 1
if (-not $iscc) {
  throw "ISCC.exe from Inno Setup 7 was not found in Program Files or $env:LOCALAPPDATA\Programs. Install Inno Setup 7 from https://jrsoftware.org/isdl.php"
}
Write-Host "Using $iscc"

# --- Clean release build ----------------------------------------------------
if (Test-Path -LiteralPath $releaseDir) {
  Write-Host "Deleting old release folder $releaseDir"
  Remove-Item -LiteralPath $releaseDir -Recurse -Force
}

Push-Location $root
try {
  flutter build windows --release
  if ($LASTEXITCODE -ne 0) {
    throw "flutter build windows --release failed (exit code $LASTEXITCODE)."
  }
}
finally {
  Pop-Location
}

# --- Check the release folder -----------------------------------------------
$required = @(
  'filerenamer.exe',
  'flutter_windows.dll',
  'data\icudtl.dat',
  'data\app.so',
  'data\flutter_assets',
  # VC++ runtime, copied in by windows\CMakeLists.txt so the app runs on PCs
  # without the Visual C++ Redistributable installed.
  'msvcp140.dll',
  'vcruntime140.dll',
  'vcruntime140_1.dll'
)
$missing = $required | Where-Object { -not (Test-Path -LiteralPath (Join-Path $releaseDir $_)) }
if ($missing) {
  throw "The release folder $releaseDir is missing: $($missing -join ', ')"
}

# --- Compile the installer --------------------------------------------------
& $iscc /Qp "/DAppVersion=$version" $iss
if ($LASTEXITCODE -ne 0) {
  throw "ISCC failed (exit code $LASTEXITCODE)."
}

$setupExe = Join-Path $root "build\installer\FileRenamer-Setup-$version.exe"
if (-not (Test-Path -LiteralPath $setupExe)) {
  throw "ISCC finished but $setupExe was not found."
}
Write-Host ""
Write-Host "Installer ready: $setupExe"
