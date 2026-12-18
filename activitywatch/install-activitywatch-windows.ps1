# ActivityWatch logger for an office PC (reports to the central dashboard)
#
# Run ONCE on each PC, signed in as the person who uses that PC (no admin
# needed), in PowerShell:
#
#   Set-ExecutionPolicy -Scope Process Bypass -Force
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/smsaree3-svg/lumidesk/main/activitywatch/install-activitywatch-windows.ps1))) -CentralHost 100.86.144.104
#
# Use the Central host that setup-server-windows.ps1 printed. What it does:
#   * installs ActivityWatch
#   * points its watchers at the central dashboard, so this PC's apps and
#     active/idle time show there under this PC's name
#   * starts logging at login
#
# Website logging needs a browser add-on as well; see the SETUP notes. Apps and
# active/idle time work with this script alone.

param(
    [string]$CentralHost = '100.86.144.104',
    [int]$CentralPort = 5600
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Version = 'v0.14.1'
$Url     = "https://github.com/ActivityWatch/activitywatch/releases/download/$Version/activitywatch-$Version-windows-x86_64-setup.exe"

Write-Host '1/4  Downloading ActivityWatch...' -ForegroundColor Cyan
$setup = Join-Path $env:TEMP "activitywatch-$Version-setup.exe"
Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $setup

Write-Host '2/4  Installing (silent)...' -ForegroundColor Cyan
Start-Process $setup -ArgumentList '/S' -Wait
Start-Sleep -Seconds 3

# Locate the install so we can start it and find aw-qt.
$cands = @(
    (Join-Path $env:LOCALAPPDATA 'Programs\activitywatch'),
    (Join-Path ${env:ProgramFiles} 'ActivityWatch'),
    (Join-Path ${env:ProgramFiles(x86)} 'ActivityWatch')
) | Where-Object { $_ -and (Test-Path $_) }
$awqt = $null
foreach ($c in $cands) {
    $f = Get-ChildItem -Path $c -Filter 'aw-qt.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($f) { $awqt = $f.FullName; break }
}
if (-not $awqt) {
    $f = Get-ChildItem -Path $env:LOCALAPPDATA -Filter 'aw-qt.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($f) { $awqt = $f.FullName }
}
if (-not $awqt) { throw 'aw-qt.exe not found after install.' }

Write-Host "3/4  Pointing this PC at $CentralHost`:$CentralPort ..." -ForegroundColor Cyan
$cfgDir = Join-Path $env:LOCALAPPDATA 'activitywatch\activitywatch\aw-client'
New-Item -ItemType Directory -Force -Path $cfgDir | Out-Null
@"
[server]
hostname = "$CentralHost"
port = $CentralPort
"@ | Set-Content -Encoding ASCII (Join-Path $cfgDir 'aw-client.toml')

# Start at login for this user, and start now.
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
New-ItemProperty -Path $run -Name 'ActivityWatch' -Value "`"$awqt`"" -PropertyType String -Force | Out-Null
Get-Process aw-qt,aw-server,aw-watcher-window,aw-watcher-afk -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
Start-Process $awqt

Write-Host '4/4  Done.' -ForegroundColor Cyan
$summary = @"
ActivityWatch is logging on this PC ($env:COMPUTERNAME) and reporting to the
dashboard at http://$CentralHost`:$CentralPort under this PC's name.

Apps and active/idle time are tracked now. To also log websites, install the
ActivityWatch Web add-on in the browser and set its server to http://$CentralHost`:$CentralPort
(see the SETUP notes).
"@
Write-Host ''
Write-Host $summary -ForegroundColor Green
