$apkPath = "D:\rapid-response-system\mobile\mobile_app\build_artifacts\resq_ai_release.apk"
$sdk = "C:\Users\thila\AppData\Local\Android\Sdk"
$aapt = (Get-ChildItem -Path "$sdk\build-tools" -Filter "aapt.exe" -Recurse | Select-Object -First 1).FullName
$apksigner = (Get-ChildItem -Path "$sdk\build-tools" -Filter "apksigner.bat" -Recurse | Select-Object -First 1).FullName
$adb = "$sdk\platform-tools\adb.exe"

Write-Host "=== APK ITEM INFO ==="
Get-Item $apkPath | Format-List FullName, Length, LastWriteTime

Write-Host "`n=== SHA256 ==="
(Get-FileHash -Path $apkPath -Algorithm SHA256).Hash

Write-Host "`n=== AAPT BADGING ==="
if ($aapt) {
    & $aapt dump badging $apkPath | Select-String -Pattern "package:|sdkVersion:|targetSdkVersion:|application-label:|uses-permission:|uses-feature:"
} else {
    Write-Host "aapt not found"
}

Write-Host "`n=== AAPT PERMISSIONS ==="
if ($aapt) {
    & $aapt dump permissions $apkPath
}

Write-Host "`n=== APKSIGNER VERIFY ==="
if ($apksigner) {
    & $apksigner verify --verbose --print-certs $apkPath
} else {
    Write-Host "apksigner not found"
}

Write-Host "`n=== ADB DEVICES ==="
if (Test-Path $adb) {
    & $adb devices -l
} else {
    Write-Host "adb not found at $adb"
}

$emulator = "$sdk\emulator\emulator.exe"
Write-Host "`n=== EMULATORS AVAILABLE ==="
if (Test-Path $emulator) {
    & $emulator -list-avds
}

