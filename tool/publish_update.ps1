param(
    [Parameter(Mandatory = $false)]
    [string]$VersionName = "1.0.1",

    [Parameter(Mandatory = $false)]
    [int]$VersionCode = 2,

    [Parameter(Mandatory = $false)]
    [string]$Notes = "Update available",

    [Parameter(Mandatory = $false)]
    [string]$Repo = "habtshd/aac-updates"
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$Tag = "v$VersionName"
$ApkFileName = "aac-$VersionName.apk"
$BuildApkPath = "build\app\outputs\flutter-apk\app-release.apk"
$TargetApkPath = "build\app\outputs\flutter-apk\$ApkFileName"

Write-Host "1/4 Building signed release APK ($VersionName+$VersionCode)..." -ForegroundColor Cyan
flutter build apk --release --android-skip-build-dependency-validation --target-platform android-arm,android-arm64 --split-debug-info=build/app/outputs/symbols --build-name=$VersionName --build-number=$VersionCode

if ($LASTEXITCODE -ne 0) { throw "flutter build failed" }
if (-not (Test-Path $BuildApkPath)) {
    throw "Release APK was not found at $BuildApkPath"
}

Copy-Item -Force $BuildApkPath $TargetApkPath

Write-Host "2/4 Computing SHA-256 checksum..." -ForegroundColor Cyan
$Sha256 = (Get-FileHash -Path $TargetApkPath -Algorithm SHA256).Hash.ToLower()
Write-Host "    SHA-256: $Sha256" -ForegroundColor Green

Write-Host "3/4 Uploading $ApkFileName to GitHub Releases ($Repo -> $Tag)..." -ForegroundColor Cyan
# A new tag makes gh write "release not found" to stderr, which Windows
# PowerShell turns into a fatal error while ErrorActionPreference is Stop.
$ErrorActionPreference = "Continue"
gh release view $Tag --repo $Repo 2>&1 | Out-Null
$ReleaseExists = $LASTEXITCODE -eq 0
$ErrorActionPreference = "Stop"
if ($ReleaseExists) {
    gh release upload $Tag $TargetApkPath --clobber --repo $Repo
    if ($LASTEXITCODE -eq 0) {
        gh release edit $Tag --draft=false --latest --repo $Repo
    }
}
else {
    gh release create $Tag $TargetApkPath --title "Ethiopian AAC $Tag" --notes $Notes --repo $Repo
}

if ($LASTEXITCODE -ne 0) { throw "Uploading the APK to GitHub failed" }

$ApkUrl = "https://github.com/$Repo/releases/download/$Tag/$ApkFileName"

Write-Host "4/4 Updating version.json on $Repo..." -ForegroundColor Cyan
$VersionObj = [ordered]@{
    latestVersionCode = $VersionCode
    versionName       = $VersionName
    apkUrl            = $ApkUrl
    sha256            = $Sha256
    notes             = $Notes
    mandatory         = $false
}
$JsonContent = $VersionObj | ConvertTo-Json -Depth 4
[System.IO.File]::WriteAllText("$PWD\version.json", $JsonContent, [System.Text.UTF8Encoding]::new($false))

$Bytes = [System.IO.File]::ReadAllBytes("$PWD\version.json")
$B64 = [Convert]::ToBase64String($Bytes)

# The connection can drop here, after the APK is already uploaded. Try again,
# reading the file first each time: it may have been saved by the last try.
$ErrorActionPreference = "Continue"
$Published = $false
for ($Try = 1; $Try -le 6 -and -not $Published; $Try++) {
    if ($Try -gt 1) {
        Write-Host "    No answer from GitHub, trying again ($Try/6)..." -ForegroundColor Yellow
        Start-Sleep -Seconds 3
    }
    $Current = gh api "repos/$Repo/contents/version.json" 2>&1 | Out-String
    $ReadOk = $LASTEXITCODE -eq 0
    if (-not $ReadOk -and $Current -notmatch "HTTP 404") { continue }

    $PutArgs = @(
        "api", "--method", "PUT", "repos/$Repo/contents/version.json",
        "-f", "message=chore: release $VersionName ($VersionCode)",
        "-f", "content=$B64",
        "-f", "branch=main"
    )
    if ($ReadOk) {
        $File = $Current | ConvertFrom-Json
        if (($File.content -replace "\s", "") -eq $B64) {
            $Published = $true
            break
        }
        $PutArgs += @("-f", "sha=$($File.sha)")
    }
    gh @PutArgs 2>&1 | Out-Null
    $Published = $LASTEXITCODE -eq 0
}
$ErrorActionPreference = "Stop"

if (-not $Published) { throw "Updating version.json failed. Run this command again." }

Write-Host "=== Update $VersionName ($VersionCode) is now LIVE for all users! ===" -ForegroundColor Green
Write-Host "Manifest URL : https://raw.githubusercontent.com/$Repo/main/version.json"
Write-Host "APK URL      : $ApkUrl"
