$ErrorActionPreference = 'Stop'

$projectRoot = $PSScriptRoot
$python = Join-Path $projectRoot 'venv\Scripts\python.exe'
$captureDir = Join-Path $projectRoot 'datasets\GTEC-UDC-citic-mtmc-dataset-7b2f3a6\capture1'
$hallSeg = Join-Path $captureDir 'HallSeg.mp4'
$hallWide = Join-Path $captureDir 'HallWide.mp4'
$logDir = Join-Path $projectRoot 'runtime_logs'

if (-not (Test-Path -LiteralPath $python)) {
    throw "Project Python environment not found: $python"
}
foreach ($video in @($hallSeg, $hallWide)) {
    if (-not (Test-Path -LiteralPath $video)) {
        throw "Dataset video not found: $video`nExtract CITIC-MTMC under the project's datasets folder first."
    }
}
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$env:VG_SESSION_ID = [guid]::NewGuid().ToString('N')

$apiReady = $false
try {
    Invoke-RestMethod -Uri 'http://127.0.0.1:5000/cameras' -TimeoutSec 2 | Out-Null
    $apiReady = $true
} catch {
    $serverOut = Join-Path $logDir 'server.out.log'
    $serverErr = Join-Path $logDir 'server.err.log'
    Start-Process -FilePath $python -ArgumentList @('server.py') `
        -WorkingDirectory $projectRoot -WindowStyle Hidden `
        -RedirectStandardOutput $serverOut -RedirectStandardError $serverErr | Out-Null

    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        Start-Sleep -Milliseconds 500
        try {
            Invoke-RestMethod -Uri 'http://127.0.0.1:5000/cameras' -TimeoutSec 2 | Out-Null
            $apiReady = $true
            break
        } catch { }
    }
}
if (-not $apiReady) {
    throw "VisionGuard server did not start. Check $logDir\server.err.log"
}

function Start-VideoCamera([string]$video, [string]$cameraId) {
    try {
        $status = Invoke-RestMethod -Uri "http://127.0.0.1:5000/camera/status/$cameraId" -TimeoutSec 2
        if ($status.online) {
            Write-Host "$cameraId is already sending frames; leaving its current process running."
            return $null
        }
    } catch { }

    return Start-Process -FilePath $python `
        -ArgumentList @('visionguard.py', $video, $cameraId) `
        -WorkingDirectory $projectRoot -PassThru
}

$camera1 = Start-VideoCamera $hallSeg 'cam1'
Start-Sleep -Seconds 2
$camera2 = Start-VideoCamera $hallWide 'cam2'

Write-Host 'Two-camera sample playback is ready.'
Write-Host 'Press Q in each video preview window to stop its camera process.'

if (Get-Command flutter -ErrorAction SilentlyContinue) {
    $appDir = Join-Path $projectRoot 'visionguard_app'
    $flutterCommand = "Set-Location -LiteralPath '$appDir'; flutter run -d chrome"
    Start-Process -FilePath 'powershell.exe' `
        -ArgumentList @('-NoExit', '-Command', $flutterCommand) `
        -WindowStyle Normal | Out-Null
    Write-Host 'Starting the dashboard in Chrome. Complete the demo login, then open Cameras.'
} else {
    Write-Host 'Flutter was not found on PATH. Start the dashboard separately with: flutter run -d chrome'
}
