# LumiDesk server for a Windows office PC
#
# Run once in PowerShell opened as Administrator:
#   Set-ExecutionPolicy -Scope Process Bypass -Force
#   irm https://raw.githubusercontent.com/smsaree3-svg/lumidesk/main/server/install-windows.ps1 | iex
#
# What it does:
#   * downloads rustdesk-server 1.1.16 (SHA-256 checked) to C:\LumiDesk-Server
#   * runs hbbs (ID server) and hbbr (relay) at startup as SYSTEM, restarting if they stop
#   * opens Windows Firewall for TCP 21115-21117 and UDP 21116
#   * stops the PC from sleeping while plugged in
#   * prints the public IP, this PC's local IP and the server key
# Running it again is safe: it updates the files and keeps the same key.

$ErrorActionPreference = 'Stop'

$Version = '1.1.16'
$Url     = "https://github.com/rustdesk/rustdesk-server/releases/download/$Version/rustdesk-server-windows-x86_64-unsigned.zip"
$Sha256  = 'B865A3A62FC8755B45480C508F1C4871C3338590408DDA8C58C7E9C373B7ADB0'
$Root    = 'C:\LumiDesk-Server'
$Data    = Join-Path $Root 'data'

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'Please open PowerShell with "Run as administrator" and run this again.' -ForegroundColor Red
    return
}

Write-Host '1/6  Downloading the LumiDesk server...' -ForegroundColor Cyan
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
New-Item -ItemType Directory -Force -Path $Root, $Data | Out-Null
$zip = Join-Path $env:TEMP "lumidesk-server-$Version.zip"
Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $zip
$hash = (Get-FileHash -Algorithm SHA256 $zip).Hash
if ($hash -ne $Sha256) { throw "Download check failed (SHA-256 $hash). Nothing was installed." }

foreach ($t in 'LumiDesk hbbs', 'LumiDesk hbbr') {
    if (Get-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue) { Stop-ScheduledTask -TaskName $t -ErrorAction SilentlyContinue }
}
Get-Process hbbs, hbbr -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$Root*" } | Stop-Process -Force
Start-Sleep -Seconds 1

$tmp = Join-Path $env:TEMP "lumidesk-server-$Version"
if (Test-Path $tmp) { Remove-Item -Recurse -Force $tmp }
Expand-Archive -Path $zip -DestinationPath $tmp
Copy-Item -Force (Join-Path $tmp 'x86_64\hbbs.exe'), (Join-Path $tmp 'x86_64\hbbr.exe') $Root
Remove-Item -Recurse -Force $tmp, $zip

Write-Host '2/6  Setting it to start with Windows...' -ForegroundColor Cyan
$settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero) -StartWhenAvailable
$trigger  = New-ScheduledTaskTrigger -AtStartup
$system   = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
foreach ($name in 'hbbs', 'hbbr') {
    $action = New-ScheduledTaskAction -Execute (Join-Path $Root "$name.exe") -Argument '-k _' -WorkingDirectory $Data
    Register-ScheduledTask -TaskName "LumiDesk $name" -Action $action -Trigger $trigger -Principal $system `
        -Settings $settings -Description "LumiDesk server ($name)" -Force | Out-Null
}

Write-Host '3/6  Opening Windows Firewall ports...' -ForegroundColor Cyan
Get-NetFirewallRule -DisplayName 'LumiDesk server*' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
New-NetFirewallRule -DisplayName 'LumiDesk server TCP' -Direction Inbound -Protocol TCP -LocalPort 21115-21117 -Action Allow -Profile Any | Out-Null
New-NetFirewallRule -DisplayName 'LumiDesk server UDP' -Direction Inbound -Protocol UDP -LocalPort 21116 -Action Allow -Profile Any | Out-Null

Write-Host '4/6  Keeping this PC awake while plugged in...' -ForegroundColor Cyan
powercfg /change standby-timeout-ac 0 | Out-Null
powercfg /change hibernate-timeout-ac 0 | Out-Null

Write-Host '5/6  Starting the server...' -ForegroundColor Cyan
Start-ScheduledTask -TaskName 'LumiDesk hbbs'
Start-ScheduledTask -TaskName 'LumiDesk hbbr'
$keyFile = Join-Path $Data 'id_ed25519.pub'
for ($i = 0; $i -lt 30 -and -not (Test-Path $keyFile); $i++) { Start-Sleep -Seconds 1 }
if (-not (Test-Path $keyFile)) { throw 'The server did not start. Send Claude a photo of this window.' }
$key = (Get-Content $keyFile -Raw).Trim()

Write-Host '6/6  Checking addresses...' -ForegroundColor Cyan
try { $public = (Invoke-RestMethod -UseBasicParsing -TimeoutSec 15 https://api.ipify.org).ToString().Trim() } catch { $public = 'unknown' }
$route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1
$local = if ($route) { (Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $route.InterfaceIndex | Select-Object -First 1).IPAddress } else { 'unknown' }
$gateway = if ($route) { $route.NextHop } else { 'unknown' }

$summary = @"
LumiDesk server is running.

  Public IP (send to Claude):  $public
  Key (send to Claude):        $key

  Router port forwarding, to this PC:
    This PC's local IP:        $local
    Router page:               http://$gateway
    Forward TCP 21115, 21116, 21117 and UDP 21116 to $local
"@
$summary | Set-Content -Encoding UTF8 (Join-Path $Root 'lumidesk-server.txt')
Write-Host ''
Write-Host $summary -ForegroundColor Green
Write-Host "This is also saved in $Root\lumidesk-server.txt" -ForegroundColor Green
