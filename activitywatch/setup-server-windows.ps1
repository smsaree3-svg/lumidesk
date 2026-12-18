# ActivityWatch central server for Lumisha (the dashboard all PCs report to)
#
# Run ONCE, on the always-on office PC that already runs the LumiDesk server,
# in PowerShell opened as Administrator:
#
#   Set-ExecutionPolicy -Scope Process Bypass -Force
#   irm https://raw.githubusercontent.com/smsaree3-svg/lumidesk/main/activitywatch/setup-server-windows.ps1 | iex
#
# What it does:
#   * installs ActivityWatch
#   * runs aw-server at startup, listening on all interfaces, port 5600
#   * opens the Windows Firewall for TCP 5600
#   * prints this PC's Tailscale IP to use as the central host on each PC
#
# The dashboard is then http://<this PC>:5600 from any device on the Lumisha
# Tailscale network (or open http://localhost:5600 on this PC itself).
# Only Tailscale devices can reach it; it is not exposed to the internet.

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'Please open PowerShell with "Run as administrator" and run this again.' -ForegroundColor Red
    return
}

$Version = 'v0.14.1'
$Url     = "https://github.com/ActivityWatch/activitywatch/releases/download/$Version/activitywatch-$Version-windows-x86_64-setup.exe"

Write-Host '1/5  Downloading ActivityWatch...' -ForegroundColor Cyan
$setup = Join-Path $env:TEMP "activitywatch-$Version-setup.exe"
Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $setup

Write-Host '2/5  Installing (silent)...' -ForegroundColor Cyan
Start-Process $setup -ArgumentList '/S' -Wait
Start-Sleep -Seconds 3

# Find aw-server.exe wherever the installer put it.
$cands = @(
    (Join-Path $env:LOCALAPPDATA 'Programs\activitywatch'),
    (Join-Path ${env:ProgramFiles} 'ActivityWatch'),
    (Join-Path ${env:ProgramFiles(x86)} 'ActivityWatch')
) | Where-Object { $_ -and (Test-Path $_) }
$awserver = $null
foreach ($c in $cands) {
    $f = Get-ChildItem -Path $c -Filter 'aw-server*.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($f) { $awserver = $f.FullName; break }
}
if (-not $awserver) {
    $f = Get-ChildItem -Path $env:LOCALAPPDATA,$env:ProgramFiles -Filter 'aw-server*.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($f) { $awserver = $f.FullName }
}
if (-not $awserver) { throw 'aw-server.exe not found after install.' }

Write-Host '3/5  Setting aw-server to start with Windows...' -ForegroundColor Cyan
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) -StartWhenAvailable
$action  = New-ScheduledTaskAction -Execute $awserver -Argument '--host 0.0.0.0 --port 5600'
$trigger = New-ScheduledTaskTrigger -AtStartup
$system  = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
Register-ScheduledTask -TaskName 'ActivityWatch server' -Action $action -Trigger $trigger -Principal $system `
    -Settings $settings -Description 'ActivityWatch central dashboard' -Force | Out-Null

Write-Host '4/5  Opening the firewall and starting it...' -ForegroundColor Cyan
Get-NetFirewallRule -DisplayName 'ActivityWatch 5600' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName 'ActivityWatch 5600' -Direction Inbound -Protocol TCP -LocalPort 5600 -Action Allow -Profile Any | Out-Null
powercfg /change standby-timeout-ac 0 | Out-Null
Start-ScheduledTask -TaskName 'ActivityWatch server'

Write-Host '5/5  Finding this PC''s Tailscale address...' -ForegroundColor Cyan
$ts = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
       Where-Object { $_.IPAddress -like '100.*' } | Select-Object -First 1).IPAddress
if (-not $ts) { $ts = '100.86.144.104  (check: this should match the LumiDesk server IP)' }

$summary = @"
ActivityWatch server is running.

  Central host (use this on every PC):  $ts
  Dashboard:  http://$ts`:5600   (or http://localhost:5600 on this PC)

On each staff PC, run the client installer with:  -CentralHost $ts
"@
Write-Host ''
Write-Host $summary -ForegroundColor Green
