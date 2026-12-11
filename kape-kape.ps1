# mde-kape  |  Profile: KAPE
# KapeTriage compound target — optimised for rapid response
# https://github.com/L3ndzsec
#
# Self-contained — no external script dependencies.
# Upload kape.zip and this file to the MDE Live Response library, then:
#   run kape-kape.ps1

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# --- hardcoded profile -------------------------------------------------------
$Profile     = 'KAPE'
$CimId       = 'CIM-XXXXXX'
$SkipCleanup = $false
$TargetString = 'KapeTriage'
$ProfileDesc  = 'KapeTriage compound target — optimised for rapid response'

# --- banner ------------------------------------------------------------------
Write-Host ""
Write-Host "  +------------------------------------------------------+" -ForegroundColor Cyan
Write-Host "  |   mde-kape - Forensic Artifact Collector             |" -ForegroundColor Cyan
Write-Host "  |   https://github.com/L3ndzsec                        |" -ForegroundColor DarkGray
Write-Host "  +------------------------------------------------------+" -ForegroundColor Cyan
Write-Host ""

# --- paths -------------------------------------------------------------------
$MdeDrop   = 'C:\ProgramData\Microsoft\Windows Defender Advanced Threat Protection\Downloads'
$KapeZip   = Join-Path $MdeDrop 'kape.zip'
$KapeDir   = Join-Path $MdeDrop 'kape_extracted'
$Timestamp = (Get-Date -Format 'yyyyMMdd_HHmmss')
$OutLabel  = "${CimId}_$($env:COMPUTERNAME)_$Timestamp"
$OutDir    = "C:\Windows\Temp\kape_$OutLabel"
$OutZip    = "C:\Windows\Temp\kape_$OutLabel.zip"

# --- helpers -----------------------------------------------------------------
function Write-Step([string]$Msg) { Write-Host "`[$(Get-Date -Format 'HH:mm:ss')`] $Msg" -ForegroundColor Cyan }
function Write-Done([string]$Msg) { Write-Host "`[$(Get-Date -Format 'HH:mm:ss')`] OK: $Msg" -ForegroundColor Green }
function Write-Fail([string]$Msg) { Write-Host "`[$(Get-Date -Format 'HH:mm:ss')`] FAIL: $Msg" -ForegroundColor Red }

# --- pre-flight --------------------------------------------------------------
Write-Host '============================================================' -ForegroundColor Yellow
Write-Host "  KAPE Triage  |  Profile: $Profile" -ForegroundColor Yellow
Write-Host "  $ProfileDesc" -ForegroundColor Yellow
Write-Host '============================================================' -ForegroundColor Yellow
Write-Host ''

if (-not (Test-Path $KapeZip)) {
    Write-Fail "kape.zip not found at $KapeZip"
    Write-Host "  Upload it first:  putfile kape.zip"
    exit 1
}

# Kill any lingering KAPE process from a previous run before cleanup
Get-Process -Name kape -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2

if (Test-Path $KapeDir) { & cmd.exe /c "rmdir /s /q `"$KapeDir`"" }
if (Test-Path $OutDir)  { Remove-Item $OutDir  -Recurse -Force }
if (Test-Path $OutZip)  { Remove-Item $OutZip  -Force }

# --- extract -----------------------------------------------------------------
Write-Step "Extracting kape.zip -> $KapeDir"
New-Item -ItemType Directory -Path $KapeDir -Force | Out-Null

# tar.exe (built into Windows 10/11) handles filenames with $, ! cleanly
# Expand-Archive in PS 5.1 fails on these special characters
$tarOut = & tar.exe -xf $KapeZip -C $KapeDir 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Step "tar extraction failed (exit $LASTEXITCODE), falling back to Expand-Archive"
    Expand-Archive -Path $KapeZip -DestinationPath $KapeDir -Force
}

$NestedExe = Get-ChildItem $KapeDir -Recurse -Filter 'kape.exe' | Select-Object -First 1
if (-not $NestedExe) { Write-Fail 'kape.exe not found inside kape.zip'; exit 1 }
$KapeExe = $NestedExe.FullName
Write-Done "kape.exe found: $KapeExe"

# --- run KAPE ----------------------------------------------------------------
$KapeLog = Join-Path $OutDir '_kape_run.log'

$KapeArgs = @(
    '--tsource', 'C:',
    '--tdest',   $OutDir,
    '--target',  $TargetString,
    '--tlog',    $KapeLog,
    '--gui',     'false',
    '--tdd',     'false'
)

Write-Step "Running KAPE (targets: $TargetString)"
Write-Host "  Output dir : $OutDir"
Write-Host "  Log file   : $KapeLog"
Write-Host ''

$Proc      = Start-Process -FilePath $KapeExe -ArgumentList $KapeArgs -NoNewWindow -PassThru
$StartTime = Get-Date
$LastLogLine = 'Starting collection...'

while (-not $Proc.HasExited) {
    Start-Sleep -Seconds 2
    $ElapsedStr = '{0:mm\:ss}' -f ((Get-Date) - $StartTime)

    if (Test-Path $KapeLog) {
        $LogTail = Get-Content $KapeLog -Tail 1 -ErrorAction SilentlyContinue
        if ($LogTail) {
            $LastLogLine = $LogTail -replace '^\d{4}-\d{2}-\d{2}\s\d{2}:\d{2}:\d{2}\.\d+\s\|\s\w+\s\|\s', ''
            if ($LastLogLine.Length -gt 80) { $LastLogLine = $LastLogLine.Substring(0, 77) + '...' }
        }
    }

    $Collected = @(Get-ChildItem $OutDir -Recurse -File -ErrorAction SilentlyContinue)
    $FileCount = $Collected.Count
    $SizeMB    = 0
    if ($Collected.Count -gt 0) {
        $SizeMB = [math]::Round(($Collected | Measure-Object -Property Length -Sum).Sum / 1MB, 1)
    }

    Write-Progress -Activity "KAPE Collection  |  Profile: $Profile  |  Elapsed: $ElapsedStr" `
                   -Status   "Files: $FileCount  |  Size: $SizeMB MB  |  $LastLogLine" `
                   -PercentComplete -1
}

Write-Progress -Activity 'KAPE Collection' -Completed
[void]$Proc.WaitForExit()
$ExitCode = if ($null -ne $Proc.ExitCode) { $Proc.ExitCode } else { 0 }
if ($ExitCode -ne 0) { Write-Fail "KAPE exited with code $ExitCode"; exit $ExitCode }

$TotalElapsed = '{0:mm\:ss}' -f ((Get-Date) - $StartTime)
$FinalFiles   = @(Get-ChildItem $OutDir -Recurse -File -ErrorAction SilentlyContinue).Count
$FinalItems   = @(Get-ChildItem $OutDir -Recurse -File -ErrorAction SilentlyContinue)
$FinalSizeMB  = 0
if ($FinalItems.Count -gt 0) {
    $FinalSizeMB = [math]::Round(($FinalItems | Measure-Object -Property Length -Sum).Sum / 1MB, 1)
}

Write-Done "Collection complete — $FinalFiles files / $FinalSizeMB MB in $TotalElapsed"

# --- zip ---------------------------------------------------------------------
Write-Step "Compressing output -> $OutZip"
Compress-Archive -Path "$OutDir\*" -DestinationPath $OutZip -CompressionLevel Optimal
$ZipSizeMB = [math]::Round((Get-Item $OutZip).Length / 1MB, 1)
Write-Done "Zip created: $ZipSizeMB MB"

# --- cleanup -----------------------------------------------------------------
if (-not $SkipCleanup) {
    Write-Step 'Cleaning up'
    & cmd.exe /c "rmdir /s /q `"$KapeDir`"" 2>$null
    Remove-Item $OutDir  -Recurse -Force -ErrorAction SilentlyContinue
    Write-Done 'Cleanup done'
}

# --- summary -----------------------------------------------------------------
Write-Host ''
Write-Host '============================================================' -ForegroundColor Green
Write-Host '  COLLECTION COMPLETE' -ForegroundColor Green
Write-Host '============================================================' -ForegroundColor Green
Write-Host ''
Write-Host "  Host     : $env:COMPUTERNAME"
Write-Host "  Profile  : $Profile"
Write-Host "  Zip size : $ZipSizeMB MB"
Write-Host "  Output   : $OutZip"
Write-Host ''
Write-Host '  Retrieve with:' -ForegroundColor Yellow
Write-Host "    getfile `"$OutZip`"" -ForegroundColor Yellow
Write-Host ''
