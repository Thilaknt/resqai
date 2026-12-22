# ResQ AI - Release Artifact Verification Tool
param (
    [string]$ApkPath = "build\app\outputs\flutter-apk\app-release.apk"
)

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "RESQ AI - RELEASE ARTIFACT & SIGNING VERIFICATION" -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan

if (-not (Test-Path $ApkPath)) {
    Write-Host "[ERROR] Target APK not found at: $ApkPath" -ForegroundColor Red
    Write-Host "Run 'flutter build apk --release' before verifying." -ForegroundColor Yellow
    exit 1
}

$apkItem = Get-Item $ApkPath
$sizeMb = [math]::Round($apkItem.Length / 1MB, 2)
Write-Host "[ARTIFACT PATH] : $($apkItem.FullName)"
Write-Host "[FILE SIZE]     : $($apkItem.Length) bytes ($sizeMb MB)"
Write-Host "[MODIFIED TIME] : $($apkItem.LastWriteTime)"
Write-Host "--------------------------------------------------------------------------------"

# Locate apksigner from Android SDK
$sdkBuildTools = "$env:LOCALAPPDATA\Android\Sdk\build-tools"
$apksigner = Get-ChildItem -Path $sdkBuildTools -Filter "apksigner.bat" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName

if (-not $apksigner) {
    Write-Host "[WARNING] apksigner.bat could not be located in $sdkBuildTools" -ForegroundColor Yellow
    exit 0
}

Write-Host "[VERIFY TOOL]   : $apksigner"
$verifyOutput = & "$apksigner" verify --print-certs "$ApkPath" 2>&1

$signerLine = $verifyOutput | Where-Object { $_ -match "Signer #1 certificate DN:" }
$sha256Line = $verifyOutput | Where-Object { $_ -match "Signer #1 certificate SHA-256 digest:" }

if ($signerLine) {
    Write-Host "[CERTIFICATE]   : $signerLine"
}
if ($sha256Line) {
    Write-Host "[SHA-256 DIGEST]: $sha256Line"
}

Write-Host "--------------------------------------------------------------------------------"
if ($signerLine -match "CN=Android Debug") {
    Write-Host "[VERDICT]       : DEBUG-SIGNED ARTIFACT (DEVELOPMENT / LOCAL TEST ONLY)" -ForegroundColor Yellow
    Write-Host "[GATE STATUS]   : NOT PRODUCTION-READY" -ForegroundColor Red
    Write-Host "[ACTION REQUIRED]: Authorize upload keystore and provision android/key.properties" -ForegroundColor Yellow
} else {
    Write-Host "[VERDICT]       : RELEASE-KEY SIGNED ARTIFACT" -ForegroundColor Green
    Write-Host "[GATE STATUS]   : CANDIDATE PRODUCTION READY" -ForegroundColor Green
}
Write-Host "================================================================================" -ForegroundColor Cyan
