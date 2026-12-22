Set-Location "D:\rapid-response-system"
$backendEnv = Get-Content "D:\rapid-response-system\backend\.env"
foreach ($line in $backendEnv) {
    if ($line -match '^([^#=]+)=(.*)$') {
        $key = $matches[1].Trim()
        $val = $matches[2].Trim().Trim('"').Trim("'")
        [System.Environment]::SetEnvironmentVariable($key, $val, 'Process')
    }
}
$env:PYTHONPATH = "D:\disaster\backend"
& "D:\disaster\backend\.venv\Scripts\python.exe" -m uvicorn app.main:app --app-dir "D:\disaster\backend" --host 0.0.0.0 --port 8000
