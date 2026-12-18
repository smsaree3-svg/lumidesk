# LumiDesk client for an office Windows PC (unattended access)
#
# Run once on each PC in PowerShell opened as Administrator. Use the SAME
# password on every PC so you only remember one:
#
#   Set-ExecutionPolicy -Scope Process Bypass -Force
#   $pw = Read-Host 'Set the LumiDesk access password'
#   & ([scriptblock]::Create((irm https://raw.githubusercontent.com/smsaree3-svg/lumidesk/main/server/install-client-windows.ps1))) -Password $pw
#
# What it does:
#   * downloads the newest signed LumiDesk installer from this repo's Releases
#   * installs LumiDesk and its background service (starts with Windows)
#   * sets the permanent access password you pass in
#   * stops the PC from sleeping while plugged in
#   * prints this PC's LumiDesk ID
#
# The build already sets full access, accept-on-password (no prompt) and a hidden
# tray icon, so once this has run you reach the PC from your phone or Mac with the
# PC's ID and this password, with nothing to click on the PC. Running it again is
# safe: it updates LumiDesk and re-applies the password.

param(
    [Parameter(Mandatory = $true)]
    [string]$Password
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'Please open PowerShell with "Run as administrator" and run this again.' -ForegroundColor Red
    return
}
if ([string]::IsNullOrWhiteSpace($Password) -or $Password.Length -lt 8) {
    Write-Host 'Pass a password of at least 8 characters with -Password.' -ForegroundColor Red
    return
}

Write-Host '1/5  Finding the newest LumiDesk installer...' -ForegroundColor Cyan
$api = 'https://api.github.com/repos/smsaree3-svg/lumidesk/releases/latest'
$headers = @{ 'User-Agent' = 'LumiDesk-setup'; 'Accept' = 'application/vnd.github+json' }
$rel = Invoke-RestMethod -UseBasicParsing -Uri $api -Headers $headers
$asset = $rel.assets | Where-Object { $_.name -like '*-x64.msi' } | Select-Object -First 1
if (-not $asset) { throw 'No LumiDesk .msi found in the latest release.' }
$msi = Join-Path $env:TEMP $asset.name
Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile $msi -Headers $headers

Write-Host "2/5  Installing $($asset.name)..." -ForegroundColor Cyan
$p = Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn /norestart" -Wait -PassThru
if ($p.ExitCode -ne 0 -and $p.ExitCode -ne 3010) { throw "Install failed (msiexec exit $($p.ExitCode))." }

$exe = Join-Path $env:ProgramFiles 'LumiDesk\LumiDesk.exe'
if (-not (Test-Path $exe)) {
    $found = Get-ChildItem -Path "$env:ProgramFiles","${env:ProgramFiles(x86)}" -Filter 'LumiDesk.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { $exe = $found.FullName } else { throw 'LumiDesk.exe not found after install.' }
}

Write-Host '3/5  Starting the LumiDesk service...' -ForegroundColor Cyan
Start-Process $exe -ArgumentList '--install-service' -Wait -ErrorAction SilentlyContinue
$svc = Get-Service -Name 'LumiDesk','RustDesk' -ErrorAction SilentlyContinue | Select-Object -First 1
if ($svc) {
    Set-Service -Name $svc.Name -StartupType Automatic
    if ($svc.Status -ne 'Running') { Start-Service -Name $svc.Name }
}
Start-Sleep -Seconds 3

Write-Host '4/5  Setting the access password...' -ForegroundColor Cyan
Start-Process $exe -ArgumentList "--password `"$Password`"" -Wait

Write-Host '5/5  Keeping this PC awake while plugged in...' -ForegroundColor Cyan
powercfg /change standby-timeout-ac 0 | Out-Null
powercfg /change hibernate-timeout-ac 0 | Out-Null

$id = ''
try { $id = (& $exe --get-id 2>$null | Select-Object -Last 1).Trim() } catch {}

$summary = @"
LumiDesk is installed and set for unattended access.

  This PC's LumiDesk ID:  $id
  Access password:        (the one you just set; same on every PC)

Connect from your phone or Mac with the ID and that password. Nothing shows on
this PC's tray, and there is no prompt to accept.
"@
Write-Host ''
Write-Host $summary -ForegroundColor Green
