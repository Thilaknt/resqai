# ==============================================================================
# ResQ AI - Automated Android APK Device Installation Tool
# ==============================================================================
[CmdletBinding()]
param (
    [string]$ApkPath,
    [string]$DeviceId,
    [switch]$CleanInstall,
    [switch]$Launch
)

$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $false

# Paths
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$mobileAppDir = Split-Path -Parent $scriptDir

# Resolve APK path
if (-not $ApkPath) {
    $candidate1 = Join-Path $mobileAppDir "build_artifacts\resq_ai_release.apk"
    $candidate2 = Join-Path $mobileAppDir "build\app\outputs\flutter-apk\app-release.apk"
    $candidate3 = Join-Path $mobileAppDir "build_artifacts\resq_ai_debug.apk"
    $candidate4 = Join-Path $mobileAppDir "build\app\outputs\flutter-apk\app-debug.apk"

    if (Test-Path $candidate1) {
        $ApkPath = $candidate1
    } elseif (Test-Path $candidate2) {
        $ApkPath = $candidate2
    } elseif (Test-Path $candidate3) {
        $ApkPath = $candidate3
    } elseif (Test-Path $candidate4) {
        $ApkPath = $candidate4
    } else {
        Write-Host "❌ FATAL: No APK found to install." -ForegroundColor Red
        Write-Host "Please run 'build_android.ps1' first to produce a fresh build." -ForegroundColor Yellow
        exit 1
    }
}

if (-not (Test-Path $ApkPath)) {
    Write-Host "❌ FATAL: Target APK path does not exist: $ApkPath" -ForegroundColor Red
    exit 1
}

$apkItem = Get-Item $ApkPath
$sizeMb = [math]::Round($apkItem.Length / 1MB, 2)

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "RESQ AI - ANDROID PHYSICAL DEVICE INSTALLER" -ForegroundColor Cyan
Write-Host "APK: $($apkItem.FullName) ($sizeMb MB)" -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan

# ------------------------------------------------------------------------------
# STEP 1: Locate ADB
# ------------------------------------------------------------------------------
$adbCmd = "adb"
if (Get-Command "adb" -ErrorAction SilentlyContinue) {
    $adbCmd = (Get-Command "adb").Source
} elseif (Test-Path "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe") {
    $adbCmd = "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"
} else {
    Write-Host "❌ FATAL: 'adb' executable could not be found in PATH or Android SDK platform-tools." -ForegroundColor Red
    exit 1
}

# ------------------------------------------------------------------------------
# STEP 2: Probe Connected Devices
# ------------------------------------------------------------------------------
# Ensure ADB server is running silently
& "$adbCmd" start-server 2>$null | Out-Null

$devicesRaw = & "$adbCmd" devices -l 2>&1
$deviceLines = $devicesRaw | Where-Object { $_ -match "\b(device|unauthorized|offline)\b" -and $_ -notmatch "List of devices attached" }

if (-not $deviceLines) {
    Write-Host "`n⚠️ NO ANDROID DEVICES DETECTED VIA ADB." -ForegroundColor Yellow
    Write-Host "--------------------------------------------------------------------------------"
    Write-Host "DIAGNOSIS & HOW TO CONNECT YOUR PHONE:" -ForegroundColor White
    Write-Host "1. Connect your Android phone to this PC using a functional USB data cable."
    Write-Host "2. Enable Developer Options on phone:"
    Write-Host "   - Open Settings > About phone > tap 'Build number' 7 times until unlocked."
    Write-Host "3. In Developer Options:"
    Write-Host "   - Turn ON 'USB Debugging'."
    Write-Host "   - If present (MIUI/HyperOS, ColorOS, OriginOS), turn ON 'Install via USB'."
    Write-Host "4. Unlock your phone screen. A prompt will appear: 'Allow USB debugging from this computer?'"
    Write-Host "   - Check 'Always allow from this computer' and tap 'Allow'."
    Write-Host "5. Re-run this installation command: scripts\install_android.ps1"
    Write-Host "--------------------------------------------------------------------------------"
    Write-Host "💡 MANUAL SIDELOAD ALTERNATIVE:" -ForegroundColor White
    Write-Host "   You can copy the APK directly to your phone:"
    Write-Host "   File: $($apkItem.FullName)" -ForegroundColor Cyan
    Write-Host "   Note: If Google Play Protect warns 'Unrecognized app', tap 'More details' > 'Install anyway'."
    Write-Host "================================================================================" -ForegroundColor Cyan
    exit 2
}

# Check for unauthorized devices
$unauthDevice = $deviceLines | Where-Object { $_ -match "\bunauthorized\b" }
if ($unauthDevice) {
    Write-Host "`n❌ ERROR: Android device is connected but UNAUTHORIZED." -ForegroundColor Red
    Write-Host "--------------------------------------------------------------------------------"
    Write-Host "ACTION REQUIRED ON YOUR PHONE:" -ForegroundColor Yellow
    Write-Host "1. Unlock your phone screen right now."
    Write-Host "2. A dialog is waiting: 'Allow USB debugging?'"
    Write-Host "3. Check 'Always allow from this computer' and tap 'Allow'."
    Write-Host "4. Run 'scripts\install_android.ps1' again."
    Write-Host "--------------------------------------------------------------------------------"
    exit 3
}

# Parse authorized devices
$targetSerial = $DeviceId
if (-not $targetSerial) {
    # Default to first available authorized device
    $firstLine = $deviceLines | Where-Object { $_ -match "\bdevice\b" } | Select-Object -First 1
    if ($firstLine -match "^(\S+)\s+device\b") {
        $targetSerial = $matches[1]
    }
}

if (-not $targetSerial) {
    Write-Host "❌ FATAL: Could not resolve a ready device serial from ADB." -ForegroundColor Red
    Write-Host ($devicesRaw -join "`n")
    exit 1
}

$model = "Android Device"
$targetLine = $deviceLines | Where-Object { $_ -match "^$targetSerial\b" }
if ($targetLine -match "model:(\S+)") { $model = $matches[1] }
Write-Host "  ✅ Target Device: $targetSerial ($model)" -ForegroundColor Green

# ------------------------------------------------------------------------------
# STEP 3: Clean Reinstall (if explicitly requested)
# ------------------------------------------------------------------------------
$appId = "com.example.mobile_app"

if ($CleanInstall) {
    Write-Host "`n[CLEAN INSTALL] Uninstalling existing package ($appId) as requested..." -ForegroundColor Yellow
    $uninstallOut = & "$adbCmd" -s $targetSerial uninstall $appId 2>&1
    Write-Host "  Result: $uninstallOut" -ForegroundColor DarkGray
}

# ------------------------------------------------------------------------------
# STEP 4: Install APK via ADB
# ------------------------------------------------------------------------------
Write-Host "`n[STEP 2/3] Installing APK to device ($targetSerial)..." -ForegroundColor Yellow
Write-Host "  Command: adb -s $targetSerial install -r -d `"$($apkItem.FullName)`"" -ForegroundColor DarkGray

$installOutput = & "$adbCmd" -s $targetSerial install -r -d "$($apkItem.FullName)" 2>&1
$installExitCode = $LASTEXITCODE

Write-Host "  Output: $installOutput"

if ($installOutput -match "Success") {
    Write-Host "`n[STEP 3/3] Installation Succeeded! Verifying installed package on device..." -ForegroundColor Green
    
    $dumpOut = & "$adbCmd" -s $targetSerial shell dumpsys package $appId 2>&1
    $vNameLine = $dumpOut | Where-Object { $_ -match "versionName=" } | Select-Object -First 1
    $vCodeLine = $dumpOut | Where-Object { $_ -match "versionCode=" } | Select-Object -First 1
    
    Write-Host "  Installed Version: $vNameLine" -ForegroundColor Green
    Write-Host "  Installed Code   : $vCodeLine" -ForegroundColor Green

    if ($Launch) {
        Write-Host "`n[LAUNCH] Starting ResQ AI on device..." -ForegroundColor Cyan
        & "$adbCmd" -s $targetSerial shell monkey -p $appId -c android.intent.category.LAUNCHER 1 2>&1 | Out-Null
        Write-Host "  ✅ ResQ AI activity started on $targetSerial." -ForegroundColor Green
    } else {
        Write-Host "`n💡 To launch the app, run:" -ForegroundColor DarkGray
        Write-Host "   adb -s $targetSerial shell monkey -p $appId -c android.intent.category.LAUNCHER 1" -ForegroundColor Cyan
    }

    Write-Host "`n================================================================================" -ForegroundColor Green
    Write-Host "DEVICE INSTALLATION COMPLETE" -ForegroundColor Green
    Write-Host "================================================================================" -ForegroundColor Green
    exit 0
}

# ------------------------------------------------------------------------------
# ERROR DIAGNOSTICS & RESOLUTION
# ------------------------------------------------------------------------------
Write-Host "`n❌ INSTALLATION FAILED. DIAGNOSIS:" -ForegroundColor Red
Write-Host "--------------------------------------------------------------------------------"

if ($installOutput -match "INSTALL_FAILED_UPDATE_INCOMPATIBLE") {
    Write-Host "CAUSE: SIGNATURE MISMATCH (INSTALL_FAILED_UPDATE_INCOMPATIBLE)" -ForegroundColor Red
    Write-Host "An existing build of ResQ AI is installed on your phone with a different signing certificate"
    Write-Host "or from an earlier environment. Android prevents overwriting apps signed with different keys."
    Write-Host ""
    Write-Host "HOW TO FIX:" -ForegroundColor Yellow
    Write-Host "Option A (Automatic): Re-run with -CleanInstall switch:"
    Write-Host "   powershell -ExecutionPolicy Bypass -File scripts\install_android.ps1 -CleanInstall" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Option B (Manual): Uninstall the app from your phone first:"
    Write-Host "   adb -s $targetSerial uninstall $appId" -ForegroundColor Cyan
    Write-Host "   then re-run install_android.ps1"
} elseif ($installOutput -match "INSTALL_FAILED_VERIFICATION_FAILURE") {
    Write-Host "CAUSE: GOOGLE PLAY PROTECT INTERCEPTION (INSTALL_FAILED_VERIFICATION_FAILURE)" -ForegroundColor Red
    Write-Host "Google Play Protect blocked the installation due to sensitive permissions (SEND_SMS) on a sideloaded build."
    Write-Host ""
    Write-Host "HOW TO RESOLVE:" -ForegroundColor Yellow
    Write-Host "1. Keep phone screen ON and UNLOCKED while installing."
    Write-Host "2. If a dialog appears on phone, tap 'More details' > 'Install anyway'."
    Write-Host "3. If Android completely blocks sideloading under Enhanced Fraud Protection:"
    Write-Host "   Open Play Store > Profile > Play Protect > Settings (gear icon) > Temporarily turn OFF 'Scan apps with Play Protect' during testing."
} elseif ($installOutput -match "INSTALL_FAILED_USER_RESTRICTED" -or $installOutput -match "INSTALL_CANCELED_BY_USER") {
    Write-Host "CAUSE: DEVICE SECURITY / PLAY PROTECT PROMPT (INSTALL_FAILED_USER_RESTRICTED)" -ForegroundColor Red
    Write-Host "The phone's security manager (or Google Play Protect) displayed an installation confirmation"
    Write-Host "dialog on the phone screen that was dismissed or timed out."
    Write-Host ""
    Write-Host "HOW TO FIX:" -ForegroundColor Yellow
    Write-Host "1. Keep phone unlocked during install."
    Write-Host "2. On MIUI / Xiaomi / HyperOS: Enable 'Install via USB' in Developer Options (requires Mi account)."
    Write-Host "3. On Google Play Protect prompt: Tap 'More details' > 'Install anyway'."
} elseif ($installOutput -match "INSTALL_FAILED_INSUFFICIENT_STORAGE") {
    Write-Host "CAUSE: INSUFFICIENT STORAGE (INSTALL_FAILED_INSUFFICIENT_STORAGE)" -ForegroundColor Red
    Write-Host "The phone internal storage is full. Please free at least 250 MB and retry."
} elseif ($installOutput -match "INSTALL_FAILED_VERSION_DOWNGRADE") {
    Write-Host "CAUSE: VERSION DOWNGRADE (INSTALL_FAILED_VERSION_DOWNGRADE)" -ForegroundColor Red
    Write-Host "The installed app has a higher versionCode than this APK."
    Write-Host "Run with -CleanInstall to replace it."
} else {
    Write-Host "UNKNOWN OR GENERAL INSTALLATION ERROR:" -ForegroundColor Red
    Write-Host $installOutput -ForegroundColor Yellow
}

Write-Host "================================================================================" -ForegroundColor Red
exit 1
