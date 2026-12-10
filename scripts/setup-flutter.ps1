<#
.SYNOPSIS
    Installs Flutter 3.50.2 (Dart 3.14.2 - matches mobile/pubspec.yaml's
    sdk: '>=3.14.2 <4.0.0'), extracts to C:\dev\flutter, and configures the
    Android toolchain that is already on this machine.

    Run:  powershell -ExecutionPolicy Bypass -File scripts\setup-flutter.ps1
#>
param(
    [string]$InstallDir = "C:\dev\flutter",
    [string]$FlutterVersion = "3.50.2",
    [string]$ZipDir = "$env:TEMP\flutter-info",
    [switch]$SkipDownload
)

$ErrorActionPreference = 'Stop'

function Step($message) { Write-Host "`n=== $message ===" -ForegroundColor Cyan }

# --- 0. Download ------------------------------------------------------------
if (-not $SkipDownload) {
    Step "Resolving Flutter $FlutterVersion from the official release index"
    $index = Join-Path $ZipDir "releases_windows.json"
    New-Item -ItemType Directory -Force -Path $ZipDir | Out-Null
    if (-not (Test-Path $index)) {
        Invoke-WebRequest -Uri "https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json" `
            -OutFile $index -UseBasicParsing
    }

    $feed = Get-Content $index -Raw | ConvertFrom-Json
    $release = $feed.releases |
        Where-Object { $_.version -eq $FlutterVersion -and $_.channel -eq 'stable' -and $_.dart_sdk_version } |
        Select-Object -First 1
    if (-not $release) {
        throw "Flutter $FlutterVersion not found in the stable release feed."
    }

    # The Dart SDK in this archive must satisfy mobile/pubspec.yaml's
    # 'sdk: >=3.14.2 <4.0.0', or pub get will fail.
    $dart = $release.dart_sdk_version
    if ([Version]$dart -lt [Version]"3.14.2") {
        throw "Flutter $FlutterVersion ships Dart $dart, but the app needs >= 3.14.2."
    }
    Write-Host "Flutter $FlutterVersion -> Dart $dart" -ForegroundColor Green

    # NOTE: the feed's 'hash' field is Flutter's git revision, not the
    # archive's checksum, so it cannot be used to verify the download.
    # The release index is authoritative for what URL ships what version.
    $zip = Join-Path $ZipDir "flutter.zip"
    Step "Downloading (this is ~1GB and takes a while)"
    & curl.exe -L --fail --retry 3 --retry-delay 5 -o $zip "$($feed.base_url)/$($release.archive)"
    if ($LASTEXITCODE -ne 0) { throw "curl failed with exit code $LASTEXITCODE" }
    $size = (Get-Item $zip).Length
    Write-Host "downloaded $([math]::Round($size/1MB,1)) MB" -ForegroundColor Green
    if ($size -lt 500MB) { throw "Archive looks truncated ($size bytes); expected ~1GB" }
}

$ZipPath = Join-Path $ZipDir "flutter.zip"

$ErrorActionPreference = 'Stop'

function Step($message) { Write-Host "`n=== $message ===" -ForegroundColor Cyan }

# --- 1. Flutter -------------------------------------------------------------
Step "Extracting Flutter"
if (-not (Test-Path $ZipPath)) { throw "Zip not found at $ZipPath" }
if (-not (Test-Path $InstallDir)) { New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null }

# -o overwrites, -y auto-confirms, -n prevents recursive self-extraction loops
& tar.exe -xf $ZipPath -C $InstallDir -o -y -n
$flutterBin = Join-Path $InstallDir "flutter\bin\flutter.bat"
if (-not (Test-Path $flutterBin)) { throw "flutter.bat not found after extraction at $flutterBin" }
Write-Host "Flutter at: $InstallDir\flutter" -ForegroundColor Green

# --- 2. JDK (Android Studio's JBR) ------------------------------------------
Step "Configuring JDK"
$jbr = "C:\Program Files\Android\Android Studio\jbr"
if (-not (Test-Path $jbr)) { throw "No JBR at $jbr; install Android Studio or set a JDK manually" }
$env:JAVA_HOME = $jbr
[Environment]::SetEnvironmentVariable('JAVA_HOME', $jbr, 'User')
Write-Host "JAVA_HOME = $jbr" -ForegroundColor Green

# --- 3. Android SDK ---------------------------------------------------------
Step "Configuring Android SDK"
$sdk = "$env:LOCALAPPDATA\Android\Sdk"
if (-not (Test-Path $sdk)) { throw "No Android SDK at $sdk" }
$env:ANDROID_HOME = $sdk
$env:ANDROID_SDK_ROOT = $sdk
[Environment]::SetEnvironmentVariable('ANDROID_HOME', $sdk, 'User')
[Environment]::SetEnvironmentVariable('ANDROID_SDK_ROOT', $sdk, 'User')
Write-Host "ANDROID_HOME = $sdk" -ForegroundColor Green

# --- 4. PATH (process scope for this run) -----------------------------------
Step "Configuring PATH"
$paths = @(
    (Join-Path $InstallDir "flutter\bin"),
    (Join-Path $sdk "platform-tools"),
    $jbr
)
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
foreach ($p in $paths) {
    if ($userPath -notlike "*$p*") { $userPath = "$userPath;$p" }
}
[Environment]::SetEnvironmentVariable('Path', $userPath, 'User')
foreach ($p in $paths) {
    if ($env:Path -notlike "*$p*") { $env:Path = "$env:Path;$p" }
}

# --- 5. Verify --------------------------------------------------------------
Step "Verifying"
& $flutterBin --version
Write-Host "`nRunning flutter doctor (first run also warms the pub/artifact cache)..." -ForegroundColor Yellow
& $flutterBin doctor -v