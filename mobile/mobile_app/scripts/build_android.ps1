# ==============================================================================
# ResQ AI - Automated Android Build & Validation Pipeline
# ==============================================================================
[CmdletBinding()]
param (
    [switch]$SkipTests,
    [switch]$SkipAnalyze,
    [ValidateSet("release", "debug")]
    [string]$BuildMode = "release",
    [ValidateSet("production", "lan")]
    [string]$TargetEnvironment,
    [switch]$AutoInstall,
    [string]$DeviceId,
    [string]$ExpressApiUrl,
    [string]$SihApiUrl,
    [string]$AllowLanHttp
)

$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $false

# Paths
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$mobileAppDir = Split-Path -Parent $scriptDir
$artifactsDir = Join-Path $mobileAppDir "build_artifacts"

if (-not (Test-Path $artifactsDir)) {
    New-Item -ItemType Directory -Path $artifactsDir -Force | Out-Null
}

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "RESQ AI - ANDROID AUTOMATED BUILD & VALIDATION PIPELINE" -ForegroundColor Cyan
Write-Host "Mode: $BuildMode | Target: $mobileAppDir" -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan

# ------------------------------------------------------------------------------
# STEP 1: Locate Flutter & Build Toolchain
# ------------------------------------------------------------------------------
Write-Host "`n[STEP 1/6] Locating Flutter SDK & Android Build Toolchain..." -ForegroundColor Yellow

$flutterCmd = "flutter"
if (Get-Command "flutter" -ErrorAction SilentlyContinue) {
    $flutterPath = (Get-Command "flutter").Source
} elseif (Test-Path "E:\flutter\bin\flutter.bat") {
    $flutterCmd = "E:\flutter\bin\flutter.bat"
    $flutterPath = $flutterCmd
} elseif ($env:FLUTTER_ROOT -and (Test-Path "$env:FLUTTER_ROOT\bin\flutter.bat")) {
    $flutterCmd = "$env:FLUTTER_ROOT\bin\flutter.bat"
    $flutterPath = $flutterCmd
} else {
    Write-Host "❌ FATAL: Flutter SDK could not be located in PATH, E:\flutter, or FLUTTER_ROOT." -ForegroundColor Red
    exit 1
}

$flutterVersionOutput = & $flutterCmd --version 2>&1 | Select-Object -First 1
Write-Host "  ✅ Flutter SDK: $flutterPath ($flutterVersionOutput)" -ForegroundColor Green

# Locate Android SDK build-tools
$sdkBuildTools = "$env:LOCALAPPDATA\Android\Sdk\build-tools"
$apksigner = Get-ChildItem -Path $sdkBuildTools -Filter "apksigner.bat" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
$aapt = Get-ChildItem -Path $sdkBuildTools -Filter "aapt.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName

if ($apksigner) {
    Write-Host "  ✅ apksigner: $apksigner" -ForegroundColor Green
} else {
    Write-Host "  ⚠️ apksigner.bat not found in $sdkBuildTools (verification will be limited)" -ForegroundColor Yellow
}

if ($aapt) {
    Write-Host "  ✅ aapt: $aapt" -ForegroundColor Green
}

# ------------------------------------------------------------------------------
# STEP 2: Flutter Dependency Resolution
# ------------------------------------------------------------------------------
Write-Host "`n[STEP 2/6] Verifying Flutter Packages (pub get)..." -ForegroundColor Yellow
Push-Location $mobileAppDir
try {
    $pubGetOutput = & $flutterCmd pub get 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Host "❌ FATAL: 'flutter pub get' failed with code $LASTEXITCODE" -ForegroundColor Red
        Write-Host $pubGetOutput
        exit $LASTEXITCODE
    }
    Write-Host "  ✅ Dependencies verified and up to date." -ForegroundColor Green
} finally {
    Pop-Location
}

# ------------------------------------------------------------------------------
# STEP 3: Static Analysis (flutter analyze)
# ------------------------------------------------------------------------------
$validationResults = @{
    analyze = "SKIPPED"
    tests = "SKIPPED"
}

if (-not $SkipAnalyze) {
    Write-Host "`n[STEP 3/6] Running Static Analysis (flutter analyze)..." -ForegroundColor Yellow
    Push-Location $mobileAppDir
    try {
        $prevNative = $PSNativeCommandUseErrorActionPreference
        $prevEAP = $ErrorActionPreference
        $PSNativeCommandUseErrorActionPreference = $false
        $ErrorActionPreference = "Continue"

        $analyzeOutput = & $flutterCmd analyze 2>&1
        $analyzeExitCode = $LASTEXITCODE

        $PSNativeCommandUseErrorActionPreference = $prevNative
        $ErrorActionPreference = $prevEAP

        if ($analyzeExitCode -ne 0) {
            Write-Host "❌ FATAL: flutter analyze detected issues (Exit code: $analyzeExitCode)" -ForegroundColor Red
            Write-Host ($analyzeOutput -join "`n")
            exit $analyzeExitCode
        }
        Write-Host "  ✅ Zero static analysis issues found." -ForegroundColor Green
        $validationResults["analyze"] = "PASSED"
    } finally {
        Pop-Location
    }
} else {
    Write-Host "`n[STEP 3/6] Skipping static analysis (-SkipAnalyze specified)." -ForegroundColor DarkGray
}

# ------------------------------------------------------------------------------
# STEP 4: Automated Tests
# ------------------------------------------------------------------------------
if (-not $SkipTests) {
    Write-Host "`n[STEP 4/6] Executing Acceptance & Reliability Tests..." -ForegroundColor Yellow
    Push-Location $mobileAppDir
    try {
        $testFiles = @(
            "test/sms_permission_and_play_protect_regression_test.dart",
            "test/phase8_complete_emergency_pipeline_test.dart",
            "test/three_layer_emergency_communication_test.dart",
            "test/offline_reliability_test.dart",
            "test/wifi_mobile_data_offline_sync_test.dart",
            "test/phase6_8_emergency_services_and_community_roles_test.dart",
            "test/voice_sos_test.dart",
            "test/phase6_7_operational_acceptance_test.dart",
            "test/phase6_6_automatic_dispatch_test.dart",
            "test/phase6_5_landing_page_and_readiness_test.dart",
            "test/phase6_0_routing_and_channel_readiness_test.dart",
            "test/phase6_4_reliability_and_recovery_test.dart"
        )
        
        $prevNative = $PSNativeCommandUseErrorActionPreference
        $prevEAP = $ErrorActionPreference
        $PSNativeCommandUseErrorActionPreference = $false
        $ErrorActionPreference = "Continue"

        $testOutput = & $flutterCmd test $testFiles 2>&1
        $testExitCode = $LASTEXITCODE

        $PSNativeCommandUseErrorActionPreference = $prevNative
        $ErrorActionPreference = $prevEAP

        if ($testExitCode -ne 0) {
            Write-Host "❌ FATAL: Flutter tests failed (Exit code: $testExitCode)" -ForegroundColor Red
            Write-Host ($testOutput -join "`n")
            exit $testExitCode
        }
        Write-Host "  ✅ All core acceptance & reliability tests passed." -ForegroundColor Green
        $validationResults["tests"] = "PASSED"
    } finally {
        Pop-Location
    }
} else {
    Write-Host "`n[STEP 4/6] Skipping tests (-SkipTests specified)." -ForegroundColor DarkGray
}

# ------------------------------------------------------------------------------
# STEP 4.5: Resolve and Validate Backend Configuration
# ------------------------------------------------------------------------------
Write-Host "`n[STEP 4.5/6] Resolving Backend Configuration for $BuildMode build..." -ForegroundColor Yellow

function Test-IsPrivateOrLoopbackHost([string]$url) {
    if (-not $url) { return $false }
    try {
        $uri = [System.Uri]$url
        $hostName = $uri.Host.ToLower().Trim("[", "]")
        if ($hostName -in @("localhost", "127.0.0.1", "10.0.2.2", "::1", "0.0.0.0") -or
            $hostName.EndsWith(".local") -or
            $hostName.EndsWith(".lan") -or
            $hostName.EndsWith(".internal")) {
            return $true
        }
        $ip = [System.Net.IPAddress]::None
        if ([System.Net.IPAddress]::TryParse($hostName, [ref]$ip)) {
            $bytes = $ip.GetAddressBytes()
            if ($ip.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork) {
                if ($bytes[0] -eq 127) { return $true }
                if ($bytes[0] -eq 10) { return $true }
                if ($bytes[0] -eq 172 -and $bytes[1] -ge 16 -and $bytes[1] -le 31) { return $true }
                if ($bytes[0] -eq 192 -and $bytes[1] -eq 168) { return $true }
                if ($bytes[0] -eq 169 -and $bytes[1] -eq 254) { return $true }
                if ($bytes[0] -eq 0) { return $true }
            }
        }
        return $false
    } catch {
        return $false
    }
}

# Parse .env if variables not explicitly passed as arguments
$dotEnvPath = Join-Path $mobileAppDir ".env"
$envVars = @{}
if (Test-Path $dotEnvPath) {
    Get-Content $dotEnvPath | ForEach-Object {
        $line = $_.Trim()
        if ($line -and -not $line.StartsWith("#") -and $line.Contains("=")) {
            $parts = $line.Split("=", 2)
            $key = $parts[0].Trim()
            $val = $parts[1].Trim().Trim('"').Trim("'")
            $envVars[$key] = $val
        }
    }
}

$resolvedExpressUrl = $ExpressApiUrl
if (-not $resolvedExpressUrl -and $envVars.ContainsKey("EXPRESS_API_URL")) {
    $resolvedExpressUrl = $envVars["EXPRESS_API_URL"]
}

$resolvedSihUrl = $SihApiUrl
if (-not $resolvedSihUrl -and $envVars.ContainsKey("SIH_API_URL")) {
    $resolvedSihUrl = $envVars["SIH_API_URL"]
}

$resolvedAllowLan = $AllowLanHttp
if (-not $resolvedAllowLan -and $envVars.ContainsKey("ALLOW_LAN_HTTP")) {
    $resolvedAllowLan = $envVars["ALLOW_LAN_HTTP"]
}

# Determine effective target environment
$effectiveTargetEnv = $TargetEnvironment
if (-not $effectiveTargetEnv) {
    if ($BuildMode -eq "release") {
        $effectiveTargetEnv = "production"
    } else {
        $effectiveTargetEnv = "lan"
    }
}
$effectiveTargetEnv = $effectiveTargetEnv.ToLower()

if ($effectiveTargetEnv -eq "production") {
    $artifactBaseName = "resq_ai_release"
    
    if (-not $resolvedExpressUrl -or $resolvedExpressUrl.Trim() -eq "") {
        Write-Host "❌ FATAL: Production release build requires explicit EXPRESS_API_URL. Build aborted." -ForegroundColor Red
        exit 1
    }

    $isExpressHttps = $resolvedExpressUrl.ToLower().StartsWith("https://")
    $isExpressPrivate = Test-IsPrivateOrLoopbackHost $resolvedExpressUrl

    if (-not $isExpressHttps -or $isExpressPrivate) {
        Write-Host "`n❌ FATAL: Production release build requires a genuine public HTTPS EXPRESS_API_URL (e.g. https://api.yourdomain.com/api)." -ForegroundColor Red
        Write-Host "  Private LAN / loopback hostnames, RFC1918 IPs, or insecure HTTP schemes are STRICTLY FORBIDDEN for production releases." -ForegroundColor Red
        Write-Host "  Detected Express URL: $resolvedExpressUrl" -ForegroundColor Yellow
        Write-Host "`n  ResQ AI production releases require operational users to communicate across independent mobile networks (Jio, Airtel, Wi-Fi)." -ForegroundColor Yellow
        Write-Host "  To build an APK specifically for local Wi-Fi / private LAN testing instead, execute:" -ForegroundColor Cyan
        Write-Host "    .\scripts\build_android.ps1 -TargetEnvironment lan -AllowLanHttp true" -ForegroundColor Cyan
        Write-Host "  This will generate 'resq_ai_lan_testing.apk' without misrepresenting it as a production release.`n" -ForegroundColor Cyan
        exit 1
    }

    # Optional legacy SIH_API_URL: validate only if explicitly supplied, otherwise unify on EXPRESS_API_URL
    if ($resolvedSihUrl -and $resolvedSihUrl.Trim() -ne "") {
        $isSihHttps = $resolvedSihUrl.ToLower().StartsWith("https://")
        $isSihPrivate = Test-IsPrivateOrLoopbackHost $resolvedSihUrl
        if (-not $isSihHttps -or $isSihPrivate) {
            Write-Host "`n❌ FATAL: Explicitly supplied SIH_API_URL must be a genuine public HTTPS URL." -ForegroundColor Red
            Write-Host "  Detected SIH URL: $resolvedSihUrl" -ForegroundColor Yellow
            exit 1
        }
    } else {
        $resolvedSihUrl = $resolvedExpressUrl
        Write-Host "  ℹ️ SIH_API_URL omitted — using unified ResQ AI Express backend ($resolvedExpressUrl)." -ForegroundColor Cyan
    }

    $resolvedAllowLan = "false"
} else {
    $artifactBaseName = "resq_ai_lan_testing"
    $resolvedAllowLan = "true"
    
    Write-Host "`n⚠️  WARNING: LOCAL LAN TESTING BUILD CONFIGURED" -ForegroundColor Yellow
    Write-Host "  Target Environment: LAN / Wi-Fi subnet" -ForegroundColor Yellow
    Write-Host "  Artifact Target   : ${artifactBaseName}.apk" -ForegroundColor Yellow
    Write-Host "  Express API       : $resolvedExpressUrl" -ForegroundColor Yellow
    Write-Host "  SIH API           : $resolvedSihUrl" -ForegroundColor Yellow
    Write-Host "  Allow LAN HTTP    : $resolvedAllowLan" -ForegroundColor Yellow
    Write-Host "  NOTE: This build connects to local LAN IP addresses. Operational devices MUST share the same local Wi-Fi subnet.`n" -ForegroundColor DarkYellow
}

Write-Host "  ✅ Target Environment: $effectiveTargetEnv" -ForegroundColor Green
Write-Host "  ✅ EXPRESS_API_URL:    $resolvedExpressUrl" -ForegroundColor Green
Write-Host "  ✅ SIH_API_URL:        $resolvedSihUrl" -ForegroundColor Green
Write-Host "  ✅ ALLOW_LAN_HTTP:     $resolvedAllowLan" -ForegroundColor Green
Write-Host "  ✅ Artifact Base Name: $artifactBaseName" -ForegroundColor Green

$dartDefines = @()
if ($resolvedExpressUrl) {
    $dartDefines += "--dart-define=EXPRESS_API_URL=$resolvedExpressUrl"
}
if ($resolvedSihUrl) {
    $dartDefines += "--dart-define=SIH_API_URL=$resolvedSihUrl"
}
if ($resolvedAllowLan) {
    $dartDefines += "--dart-define=ALLOW_LAN_HTTP=$resolvedAllowLan"
}

# ------------------------------------------------------------------------------
# STEP 5: Fresh APK Build
# ------------------------------------------------------------------------------
Write-Host "`n[STEP 5/6] Building Fresh Android APK ($BuildMode)..." -ForegroundColor Yellow

# Clean previous output APK to guarantee freshness
$rawApkPath = Join-Path $mobileAppDir "build\app\outputs\flutter-apk\app-$BuildMode.apk"
if (Test-Path $rawApkPath) {
    Remove-Item -Path $rawApkPath -Force -ErrorAction SilentlyContinue
}

Push-Location $mobileAppDir
try {
    $buildArgs = @("build", "apk")
    if ($BuildMode -eq "release") {
        $buildArgs += "--release"
    } else {
        $buildArgs += "--debug"
    }
    $buildArgs += $dartDefines

    $buildStartTime = Get-Date

    $prevNative = $PSNativeCommandUseErrorActionPreference
    $prevEAP = $ErrorActionPreference
    $PSNativeCommandUseErrorActionPreference = $false
    $ErrorActionPreference = "Continue"

    # Stream build output or capture it cleanly
    $buildOutput = & $flutterCmd @buildArgs 2>&1
    $buildExitCode = $LASTEXITCODE

    $PSNativeCommandUseErrorActionPreference = $prevNative
    $ErrorActionPreference = $prevEAP

    if ($buildExitCode -ne 0) {
        Write-Host "❌ FATAL: APK build failed with exit code $buildExitCode" -ForegroundColor Red
        Write-Host ($buildOutput -join "`n")
        exit $buildExitCode
    }

    if (-not (Test-Path $rawApkPath)) {
        Write-Host "❌ FATAL: Build command exited 0 but target APK not found at $rawApkPath" -ForegroundColor Red
        exit 1
    }

    $rawApkItem = Get-Item $rawApkPath
    if ($rawApkItem.Length -le 1048576) { # less than 1MB
        Write-Host "❌ FATAL: Built APK size is suspicious or corrupt ($($rawApkItem.Length) bytes)" -ForegroundColor Red
        exit 1
    }

    $buildDurationSec = [math]::Round(((Get-Date) - $buildStartTime).TotalSeconds, 1)
    Write-Host "  ✅ Fresh APK compiled successfully in ${buildDurationSec}s." -ForegroundColor Green

    # Build Android App Bundle (AAB) for Google Play Store submission
    $rawAabPath = Join-Path $mobileAppDir "build\app\outputs\bundle\$BuildMode\app-$BuildMode.aab"
    if (Test-Path $rawAabPath) {
        Remove-Item -Path $rawAabPath -Force -ErrorAction SilentlyContinue
    }

    if ($BuildMode -eq "release") {
        Write-Host "`n  Building Android App Bundle (AAB) for Google Play submission..." -ForegroundColor Yellow
        $bundleStartTime = Get-Date
        $bundleArgs = @("build", "appbundle", "--release")
        $bundleArgs += $dartDefines

        $prevNative = $PSNativeCommandUseErrorActionPreference
        $prevEAP = $ErrorActionPreference
        $PSNativeCommandUseErrorActionPreference = $false
        $ErrorActionPreference = "Continue"

        $bundleOutput = & $flutterCmd @bundleArgs 2>&1
        $bundleExitCode = $LASTEXITCODE

        $PSNativeCommandUseErrorActionPreference = $prevNative
        $ErrorActionPreference = $prevEAP

        if ($bundleExitCode -ne 0) {
            Write-Host "❌ FATAL: AAB build failed with exit code $bundleExitCode" -ForegroundColor Red
            Write-Host ($bundleOutput -join "`n")
            exit $bundleExitCode
        }

        if (-not (Test-Path $rawAabPath)) {
            Write-Host "❌ FATAL: AAB command exited 0 but target AAB not found at $rawAabPath" -ForegroundColor Red
            exit 1
        }

        $bundleDurationSec = [math]::Round(((Get-Date) - $bundleStartTime).TotalSeconds, 1)
        Write-Host "  ✅ Fresh AAB compiled successfully in ${bundleDurationSec}s." -ForegroundColor Green
    }
} finally {
    Pop-Location
}

# ------------------------------------------------------------------------------
# STEP 6: Artifact Verification, Manifest & Predictable Copy
# ------------------------------------------------------------------------------
Write-Host "`n[STEP 6/6] Verifying Artifact & Generating Build Manifest..." -ForegroundColor Yellow

$destinationApkPath = Join-Path $artifactsDir "$artifactBaseName.apk"
Copy-Item -Path $rawApkPath -Destination $destinationApkPath -Force
$finalApk = Get-Item $destinationApkPath

$sizeMb = [math]::Round($finalApk.Length / 1MB, 2)
$hash = (Get-FileHash -Path $destinationApkPath -Algorithm SHA256).Hash

# Inspect certificate if apksigner is available
$certSubject = "Unknown"
$sha256CertDigest = "Unknown"
$signingVerdict = "UNSIGNED_OR_UNKNOWN"

if ($apksigner) {
    $verifyOutput = & "$apksigner" verify --print-certs "$destinationApkPath" 2>&1
    $signerLine = $verifyOutput | Where-Object { $_ -match "Signer #1 certificate DN:" }
    $digestLine = $verifyOutput | Where-Object { $_ -match "Signer #1 certificate SHA-256 digest:" }

    if ($signerLine) {
        $certSubject = ($signerLine -split "certificate DN:")[1].Trim()
    }
    if ($digestLine) {
        $sha256CertDigest = ($digestLine -split "certificate SHA-256 digest:")[1].Trim()
    }

    if ($certSubject -match "CN=Android Debug") {
        $signingVerdict = "DEBUG_KEY_SIGNED (Development / Local Test Only)"
    } else {
        $signingVerdict = "PRODUCTION_KEY_SIGNED"
    }
}

# Inspect package name, version using aapt if available
$appId = "com.example.mobile_app"
$versionCode = "1"
$versionName = "1.0.0"

if ($aapt) {
    $badging = & "$aapt" dump badging "$destinationApkPath" 2>&1
    $pkgLine = $badging | Where-Object { $_ -match "^package:\s+" } | Select-Object -First 1
    if ($pkgLine -match "name='([^']+)'") { $appId = $matches[1] }
    if ($pkgLine -match "versionCode='([^']+)'") { $versionCode = $matches[1] }
    if ($pkgLine -match "versionName='([^']+)'") { $versionName = $matches[1] }
}

# Verify AAB if produced
$destinationAabPath = $null
$aabSizeMb = $null
$aabHash = $null
$aabSizeBytes = $null

if ($BuildMode -eq "release") {
    $rawAabCandidate = Join-Path $mobileAppDir "build\app\outputs\bundle\release\app-release.aab"
    if (Test-Path $rawAabCandidate) {
        $destinationAabPath = Join-Path $artifactsDir "$artifactBaseName.aab"
        Copy-Item -Path $rawAabCandidate -Destination $destinationAabPath -Force
        $finalAab = Get-Item $destinationAabPath
        $aabSizeBytes = $finalAab.Length
        $aabSizeMb = [math]::Round($finalAab.Length / 1MB, 2)
        $aabHash = (Get-FileHash -Path $destinationAabPath -Algorithm SHA256).Hash
    }
}

# Git Metadata
$gitCommit = "UNKNOWN"
$gitBranch = "UNKNOWN"
$gitDirty = $false
try {
    $gitCommit = (& git rev-parse HEAD 2>&1).Trim()
    $gitBranch = (& git rev-parse --abbrev-ref HEAD 2>&1).Trim()
    $dirtyCheck = (& git status --porcelain 2>&1)
    if ($dirtyCheck) { $gitDirty = $true }
} catch {}

# Generate Build Manifest JSON
$manifest = [ordered]@{
    product = "ResQ AI Mobile"
    buildMode = $BuildMode
    targetEnvironment = $effectiveTargetEnv
    artifactBaseName = $artifactBaseName
    buildTimestamp = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    applicationId = $appId
    versionName = $versionName
    versionCode = $versionCode
    apkPath = $finalApk.FullName
    apkSizeBytes = $finalApk.Length
    apkSizeMb = $sizeMb
    sha256 = $hash
    aabPath = if ($destinationAabPath) { $destinationAabPath } else { $null }
    aabSizeBytes = $aabSizeBytes
    aabSizeMb = $aabSizeMb
    aabSha256 = $aabHash
    signingCertificate = $certSubject
    sha256CertFingerprint = $sha256CertDigest
    signingVerdict = $signingVerdict
    gitCommit = $gitCommit
    gitBranch = $gitBranch
    gitWorkingTreeDirty = $gitDirty
    validationResults = $validationResults
}

$manifestPath = Join-Path $artifactsDir "build_manifest.json"
$manifest | ConvertTo-Json -Depth 5 | Set-Content -Path $manifestPath -Encoding UTF8

Write-Host "`n================================================================================" -ForegroundColor Green
Write-Host "BUILD & VALIDATION SUMMARY" -ForegroundColor Green
Write-Host "================================================================================" -ForegroundColor Green
Write-Host "  APK Location      : $($finalApk.FullName)" -ForegroundColor Cyan
Write-Host "  APK File Size     : $sizeMb MB ($($finalApk.Length) bytes)"
Write-Host "  Application ID    : $appId"
Write-Host "  Version           : $versionName (Code: $versionCode)"
Write-Host "  APK SHA-256       : $hash"
if ($destinationAabPath) {
    Write-Host "  AAB Location      : $destinationAabPath" -ForegroundColor Cyan
    Write-Host "  AAB File Size     : $aabSizeMb MB ($aabSizeBytes bytes)"
    Write-Host "  AAB SHA-256       : $aabHash"
}
Write-Host "  Signing Status    : $signingVerdict"
Write-Host "  Manifest Path     : $manifestPath"
Write-Host "  Validation        : Analyze=$($validationResults['analyze']), Tests=$($validationResults['tests'])"
Write-Host "================================================================================" -ForegroundColor Green

# ------------------------------------------------------------------------------
# STEP 7: Optional Auto-Installation (if requested)
# ------------------------------------------------------------------------------
if ($AutoInstall) {
    Write-Host "`n[AUTO-INSTALL] Triggering device installation..." -ForegroundColor Yellow
    $installScript = Join-Path $scriptDir "install_android.ps1"
    if (Test-Path $installScript) {
        $installArgs = @("-ApkPath", $destinationApkPath)
        if ($DeviceId) { $installArgs += @("-DeviceId", $DeviceId) }
        & powershell -ExecutionPolicy Bypass -File $installScript @installArgs
    } else {
        Write-Host "⚠️ install_android.ps1 not found at $installScript" -ForegroundColor Yellow
    }
}

exit 0
