<#
.SYNOPSIS
    Installs Flutter 3.50.2 (Dart 3.14.2 - matches mobile/pubspec.yaml's
    sdk: '>=3.14.2 <4.0.0'), extracts to C:\dev\flutter, and configures the
    Android toolchain that is already on this machine.

    Run:  powershell -ExecutionPolicy Bypass -File scripts\setup-flutter.ps1
#>
param(
    [string]$ZipPath = "$env:TEMP\flutter-info\flutter.zip",
    [string]$InstallDir = "C:\dev\flutter"
)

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