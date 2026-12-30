<#
.SYNOPSIS
  Build a slim release APK that bundles ONLY Amharic female audio (~18 MB).
  Temporarily moves non-trial audio packs out of assets/audio/ during the build
  and ALWAYS restores them in the finally block (nothing is deleted).
#>
param(
  [switch]$BuildAppBundle
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$audioRoot = Join-Path $root 'assets\audio'
$stashRoot = Join-Path $root 'build\audio_stash_slim'
$pubspec = Join-Path $root 'pubspec.yaml'
$pubspecBak = Join-Path $root 'build\pubspec.yaml.bak'

if (Test-Path $stashRoot) {
  throw "Stash directory already exists at $stashRoot. Please inspect/restore it first."
}

New-Item -ItemType Directory -Path $stashRoot -Force | Out-Null
Copy-Item $pubspec $pubspecBak -Force

try {
  # 1. Stash en/, om/, ti/, am_male/ directories
  foreach ($lang in @('en', 'om', 'ti', 'am_male')) {
    $src = Join-Path $audioRoot $lang
    if (Test-Path $src) {
      Write-Host "Stashing assets/audio/$lang ..."
      Move-Item $src (Join-Path $stashRoot $lang)
    }
  }

  # 2. Stash any am/*_male.mp3 files so only am female stays bundled
  $amDir = Join-Path $audioRoot 'am'
  $amInlineMaleStash = Join-Path $stashRoot 'am_inline_male'
  New-Item -ItemType Directory -Path $amInlineMaleStash -Force | Out-Null
  Get-ChildItem -Path $amDir -Filter '*_male.mp3' -ErrorAction SilentlyContinue | Move-Item -Destination $amInlineMaleStash

  # 3. Remove en/, om/, ti/, am_male/ asset lines from pubspec.yaml for this build only
  $content = Get-Content $pubspec -Raw
  $content = [regex]::Replace($content, '\r?\n\s*-\s*assets/audio/(?:en|om|ti|am_male)/\S*', '')
  Set-Content -Path $pubspec -Value $content -NoNewline

  # 4. Build release APK (or App Bundle)
  Push-Location $root
  if ($BuildAppBundle) {
    flutter build appbundle --release
  } else {
    flutter build apk --release
  }
  Pop-Location

  $outFile = if ($BuildAppBundle) {
    Join-Path $root 'build\app\outputs\bundle\release\app-release.aab'
  } else {
    Join-Path $root 'build\app\outputs\flutter-apk\app-release.apk'
  }
  if (Test-Path $outFile) {
    $mb = [math]::Round((Get-Item $outFile).Length / 1MB, 1)
    Write-Host "`nBuilt slim package: $outFile ($mb MB)" -ForegroundColor Green
  }
} finally {
  # ALWAYS restore original pubspec.yaml and all audio files
  if (Test-Path $pubspecBak) {
    Copy-Item $pubspecBak $pubspec -Force
    Remove-Item $pubspecBak -Force
  }
  foreach ($lang in @('en', 'om', 'ti', 'am_male')) {
    $stashed = Join-Path $stashRoot $lang
    $dst = Join-Path $audioRoot $lang
    if ((Test-Path $stashed) -and -not (Test-Path $dst)) {
      Move-Item $stashed $dst
    }
  }
  $amInlineMaleStash = Join-Path $stashRoot 'am_inline_male'
  if (Test-Path $amInlineMaleStash) {
    Get-ChildItem -Path $amInlineMaleStash -Filter '*_male.mp3' -ErrorAction SilentlyContinue | Move-Item -Destination (Join-Path $audioRoot 'am')
  }
  if (Test-Path $stashRoot) {
    Remove-Item $stashRoot -Recurse -Force -ErrorAction SilentlyContinue
  }
  Write-Host "Restored pubspec.yaml and all audio files."
}
