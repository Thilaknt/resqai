# ==============================================================================
# ResQ AI - Android Physical Device Diagnostics & QA Telemetry Collector
# ==============================================================================
# Purpose:
#   1. Detects connected Android devices via ADB (USB and Wi-Fi ADB).
#   2. Distinguishes genuine physical hardware from emulators.
#   3. Queries device manufacturer, model, OS release, and SDK API level.
#   4. Inspects package installation status for com.example.mobile_app.
#   5. Queries runtime permission grant status (SEND_SMS, Location, Audio).
#   6. Collects filtered ResQ AI application and telephony logcat traces.
#   7. Accurately reports when zero physical devices are attached.
# ==============================================================================
[CmdletBinding()]
param (
    [string]$TargetDeviceId,
    [switch]$CaptureLogs,
    [int]$LogTailLines = 200,
    [string]$LogOutputPath,
    [switch]$Json
)

$ErrorActionPreference = "Stop"

# ------------------------------------------------------------------------------
# STEP 1: Locate ADB Executable
# ------------------------------------------------------------------------------
$adbCmd = $null
$candidatePaths = @(
    "adb",
    "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe",
    "C:\Users\thila\AppData\Local\Android\Sdk\platform-tools\adb.exe",
    "$env:ANDROID_HOME\platform-tools\adb.exe",
    "$env:ANDROID_SDK_ROOT\platform-tools\adb.exe"
)

foreach ($candidate in $candidatePaths) {
    if ($candidate -eq "adb") {
        if (Get-Command "adb" -ErrorAction SilentlyContinue) {
            $adbCmd = (Get-Command "adb").Source
            break
        }
    } elseif (Test-Path $candidate) {
        $adbCmd = $candidate
        break
    }
}

if (-not $adbCmd) {
    Write-Host "`nFATAL: Android Debug Bridge (adb.exe) could not be located." -ForegroundColor Red
    Write-Host "Please ensure Android SDK platform-tools are installed.`n" -ForegroundColor Yellow
    exit 1
}

# ------------------------------------------------------------------------------
# STEP 2: Query Connected Devices
# ------------------------------------------------------------------------------
& "$adbCmd" start-server 2>$null | Out-Null
$devicesRaw = & "$adbCmd" devices -l 2>&1

$deviceLines = @($devicesRaw | Where-Object {
    $_ -match '^[a-zA-Z0-9.:_-]+\s+(device|offline|unauthorized)'
})

if ($deviceLines.Count -eq 0) {
    if ($Json) {
        @{
            status = "NO_DEVICES_ATTACHED"
            deviceCount = 0
            devices = @()
            message = "No Android devices connected via USB or TCP ADB."
            timestamp = (Get-Date).ToString("o")
        } | ConvertTo-Json -Depth 4
        exit 0
    }

    Write-Host "================================================================================" -ForegroundColor Cyan
    Write-Host "RESQ AI - ANDROID DEVICE DIAGNOSTICS & TELEMETRY TOOL" -ForegroundColor Cyan
    Write-Host "ADB: $adbCmd" -ForegroundColor DarkGray
    Write-Host "================================================================================" -ForegroundColor Cyan
    Write-Host "`nSTATUS: NO ANDROID DEVICES ATTACHED" -ForegroundColor Yellow
    Write-Host "  No physical Android handset or emulator was detected by ADB."
    Write-Host "`nTo perform controlled physical device validation:" -ForegroundColor White
    Write-Host "  1. Connect your Android handset via USB data cable."
    Write-Host "  2. Enable 'Developer options' and 'USB debugging' on the handset."
    Write-Host "  3. Accept the computer RSA authorization prompt on the handset screen."
    Write-Host "  4. Re-run: powershell -ExecutionPolicy Bypass -File scripts\device_diagnostics.ps1`n"
    exit 0
}

# ------------------------------------------------------------------------------
# STEP 3: Inspect Each Detected Device
# ------------------------------------------------------------------------------
$diagnosticsResults = @()

foreach ($line in $deviceLines) {
    $parts = -split $line
    $serial = $parts[0]
    $state = $parts[1]

    # Filter target if specified
    if ($TargetDeviceId -and $serial -ne $TargetDeviceId) {
        continue
    }

    if ($state -eq "unauthorized") {
        $diagnosticsResults += [PSCustomObject]@{
            Serial = $serial
            State = "UNAUTHORIZED"
            Type = "UNKNOWN"
            Manufacturer = "UNKNOWN"
            Model = "UNKNOWN"
            AndroidVersion = "UNKNOWN"
            SdkLevel = 0
            IsPhysical = $false
            PackageInstalled = $false
            VersionName = "N/A"
            Permissions = @{}
            Note = "Handset prompt pending. Please accept the RSA key fingerprint on the phone screen."
        }
        continue
    }

    if ($state -eq "offline") {
        $diagnosticsResults += [PSCustomObject]@{
            Serial = $serial
            State = "OFFLINE"
            Type = "UNKNOWN"
            Manufacturer = "UNKNOWN"
            Model = "UNKNOWN"
            AndroidVersion = "UNKNOWN"
            SdkLevel = 0
            IsPhysical = $false
            PackageInstalled = $false
            VersionName = "N/A"
            Permissions = @{}
            Note = "Device is offline. Reconnect USB cable or toggle USB debugging."
        }
        continue
    }

    # Query device system properties
    $manufacturer = (& "$adbCmd" -s $serial shell getprop ro.product.manufacturer 2>&1).Trim()
    $model = (& "$adbCmd" -s $serial shell getprop ro.product.model 2>&1).Trim()
    $brand = (& "$adbCmd" -s $serial shell getprop ro.product.brand 2>&1).Trim()
    $hardware = (& "$adbCmd" -s $serial shell getprop ro.hardware 2>&1).Trim()
    $qemu = (& "$adbCmd" -s $serial shell getprop ro.kernel.qemu 2>&1).Trim()
    $androidVer = (& "$adbCmd" -s $serial shell getprop ro.build.version.release 2>&1).Trim()
    $sdkLevel = [int]((& "$adbCmd" -s $serial shell getprop ro.build.version.sdk 2>&1).Trim())

    # Distinguish physical hardware from emulators
    $isEmulator = ($qemu -eq "1") -or
                  ($serial -match "^emulator-") -or
                  ($hardware -match "(goldfish|ranchu|vbox86)") -or
                  ($model -match "(sdk_gphone|Android SDK)")

    $deviceType = if ($isEmulator) { "EMULATOR" } else { "PHYSICAL_DEVICE" }

    # Query package installation
    $pkgCheck = (& "$adbCmd" -s $serial shell "pm list packages com.example.mobile_app" 2>&1).Trim()
    $isInstalled = ($pkgCheck -match "package:com\.example\.mobile_app")

    $versionName = "NOT_INSTALLED"
    $versionCode = "NOT_INSTALLED"
    $permissions = @{}

    if ($isInstalled) {
        $dumpsysRaw = & "$adbCmd" -s $serial shell "dumpsys package com.example.mobile_app" 2>&1

        $vNameMatch = $dumpsysRaw | Select-String -Pattern "versionName=([^\s]+)" | Select-Object -First 1
        if ($vNameMatch -and $vNameMatch.Matches.Groups[1]) {
            $versionName = $vNameMatch.Matches.Groups[1].Value
        }

        $vCodeMatch = $dumpsysRaw | Select-String -Pattern "versionCode=(\d+)" | Select-Object -First 1
        if ($vCodeMatch -and $vCodeMatch.Matches.Groups[1]) {
            $versionCode = $vCodeMatch.Matches.Groups[1].Value
        }

        # Check permissions
        $permsToCheck = @(
            "android.permission.SEND_SMS",
            "android.permission.ACCESS_FINE_LOCATION",
            "android.permission.ACCESS_COARSE_LOCATION",
            "android.permission.RECORD_AUDIO",
            "android.permission.POST_NOTIFICATIONS"
        )

        foreach ($perm in $permsToCheck) {
            $escapedPerm = [regex]::Escape($perm)
            $permPattern = "$($escapedPerm):\s+granted=(true|false)"
            $match = $dumpsysRaw | Select-String -Pattern $permPattern | Select-Object -First 1
            if ($match -and $match.Matches.Groups[1]) {
                $permissions[$perm] = ($match.Matches.Groups[1].Value -eq "true")
            } else {
                $permissions[$perm] = "NOT_REQUESTED"
            }
        }
    }

    # Mask serial for external reporting
    $maskedSerial = if ($serial.Length -gt 4) {
        ("*" * ($serial.Length - 4)) + $serial.Substring($serial.Length - 4)
    } else {
        "****"
    }

    # Collect logcat if requested
    $capturedLogFile = $null
    if ($CaptureLogs) {
        $timestamp = (Get-Date).ToString("yyyyMMdd_HHmmss")
        if (-not $LogOutputPath) {
            $logsDir = Join-Path $PSScriptRoot "..\logs"
            if (-not (Test-Path $logsDir)) { New-Item -ItemType Directory -Path $logsDir -Force | Out-Null }
            $capturedLogFile = Join-Path $logsDir "logcat_${serial}_${timestamp}.log"
        } else {
            $capturedLogFile = $LogOutputPath
        }

        & "$adbCmd" -s $serial logcat -d -v time -t $LogTailLines *:E ResQ_Telephony:V ConnectivityDecisionEngine:V WorkmanagerSyncService:V Flutter:V 2>&1 | Out-File -FilePath $capturedLogFile -Encoding utf8
    }

    $diagnosticsResults += [PSCustomObject]@{
        Serial = $serial
        MaskedSerial = $maskedSerial
        State = $state
        Type = $deviceType
        IsPhysical = (-not $isEmulator)
        Manufacturer = $manufacturer
        Model = $model
        Brand = $brand
        Hardware = $hardware
        AndroidVersion = $androidVer
        SdkLevel = $sdkLevel
        PackageInstalled = $isInstalled
        PackageId = "com.example.mobile_app"
        VersionName = $versionName
        VersionCode = $versionCode
        Permissions = $permissions
        CapturedLogFile = $capturedLogFile
    }
}

# ------------------------------------------------------------------------------
# STEP 4: Output Diagnostics Summary
# ------------------------------------------------------------------------------
if ($Json) {
    @{
        status = "SUCCESS"
        deviceCount = $diagnosticsResults.Count
        devices = $diagnosticsResults
        timestamp = (Get-Date).ToString("o")
    } | ConvertTo-Json -Depth 5
    exit 0
}

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "RESQ AI - ANDROID PHYSICAL DEVICE DIAGNOSTICS & TELEMETRY" -ForegroundColor Cyan
Write-Host "ADB: $adbCmd" -ForegroundColor DarkGray
Write-Host "================================================================================" -ForegroundColor Cyan

foreach ($dev in $diagnosticsResults) {
    $typeColor = if ($dev.IsPhysical) { "Green" } else { "Magenta" }
    Write-Host "`nDevice: $($dev.Manufacturer) $($dev.Model) [$($dev.Type)]" -ForegroundColor $typeColor
    Write-Host "  State            : $($dev.State)"
    Write-Host "  Hardware/Platform: $($dev.Brand) ($($dev.Hardware))"
    Write-Host "  Android OS       : Android $($dev.AndroidVersion) (API Level $($dev.SdkLevel))"
    Write-Host "  Serial (Masked)  : $($dev.MaskedSerial)"
    
    if ($dev.PackageInstalled) {
        Write-Host "  Package Status   : INSTALLED ($($dev.PackageId))" -ForegroundColor Green
        Write-Host "  Installed Version: v$($dev.VersionName) (Build Code: $($dev.VersionCode))"
        Write-Host "  Permission Grants:"
        foreach ($k in $dev.Permissions.Keys) {
            $shortName = $k.Replace("android.permission.", "")
            $pVal = $dev.Permissions[$k]
            $pColor = if ($pVal -eq $true) { "Green" } elseif ($pVal -eq $false) { "Red" } else { "DarkGray" }
            Write-Host "    - $($shortName): $pVal" -ForegroundColor $pColor
        }
    } else {
        Write-Host "  Package Status   : NOT INSTALLED ($($dev.PackageId))" -ForegroundColor Yellow
        Write-Host "  To install: powershell -ExecutionPolicy Bypass -File scripts\install_android.ps1" -ForegroundColor DarkGray
    }

    if ($dev.CapturedLogFile) {
        Write-Host "  Captured Logcat  : $($dev.CapturedLogFile)" -ForegroundColor Cyan
    }
}

Write-Host "`n================================================================================" -ForegroundColor Cyan
Write-Host "Diagnostics complete. Total devices inspected: $($diagnosticsResults.Count)" -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan
exit 0
