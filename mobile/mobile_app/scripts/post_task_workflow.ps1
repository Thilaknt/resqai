# ==============================================================================
# ResQ AI - Post-Implementation Task Automation Workflow
# ==============================================================================
# Executes static analysis, automated acceptance tests, builds fresh release APK,
# verifies the artifact, and automatically installs to physical phone if connected.
# ==============================================================================
[CmdletBinding()]
param (
    [switch]$SkipTests,
    [switch]$SkipAnalyze,
    [switch]$Launch
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$buildScript = Join-Path $scriptDir "build_android.ps1"

Write-Host "================================================================================" -ForegroundColor Magenta
Write-Host "RESQ AI - AUTOMATED POST-TASK VERIFICATION & BUILD WORKFLOW" -ForegroundColor Magenta
Write-Host "================================================================================" -ForegroundColor Magenta

$buildArgs = @("-AutoInstall")
if ($SkipTests) { $buildArgs += "-SkipTests" }
if ($SkipAnalyze) { $buildArgs += "-SkipAnalyze" }

& powershell -ExecutionPolicy Bypass -File $buildScript @buildArgs
$buildExitCode = $LASTEXITCODE

if ($buildExitCode -ne 0) {
    Write-Host "`n❌ Post-task workflow aborted due to validation or build error (Exit code $buildExitCode)." -ForegroundColor Red
    exit $buildExitCode
}

Write-Host "`n🎯 Post-task workflow completed successfully." -ForegroundColor Green
exit 0
