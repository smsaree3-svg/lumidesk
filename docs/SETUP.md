# LumiDesk setup

LumiDesk = RustDesk's open-source remote desktop, renamed and branded for Lumisha,
talking only to Lumisha's own server on Oracle Cloud's Always Free tier (₹0 a month).

```
 iPhone (RustDesk app, pointed at our server) ──┐
                                                ├──> LumiDesk server (Oracle, Mumbai): hbbs + hbbr
 Windows PC (LumiDesk app) ─────────────────────┘
```

## 1. Oracle account (yours, once)

1. Open https://www.oracle.com/cloud/free/ and tap **Start for free**.
2. Fill the form as marked in `oracle-signup-1.png`: Billing country **India**, your name, your email,
   then **Verify my email** and open the link in Oracle's email.
3. On the next page: a password, **Customer type** (Corporate for Lumisha India Private Limited, or Individual),
   a **Cloud account name** such as `lumisha`, and **Home Region: India West (Mumbai)**.
   The home region can't be changed later, and Always Free servers only run there.
4. Address and mobile number, then the card check. Oracle places a small temporary hold to
   verify the card; Always Free resources don't charge. The terms and the card are yours to accept.

## 2. Create the server (about 10 minutes, easiest on a computer)

1. Oracle Console > menu (≡) > **Compute** > **Instances** > **Create instance**.
2. **Name:** `lumidesk-server`.
3. **Image and shape** > Edit:
   * Image: **Canonical Ubuntu 24.04**.
   * Shape: **Ampere > VM.Standard.A1.Flex**, 1 OCPU, 6 GB (says "Always Free-eligible").
     If Mumbai says "Out of capacity", pick **Specialty and previous generation > VM.Standard.E2.1.Micro** instead.
4. **Networking:** leave "Create new virtual cloud network" and "Create new public subnet",
   and keep **Assign a public IPv4 address** on.
5. **Add SSH keys:** "Generate a key pair for me" > **Save private key** (keep the file somewhere safe).
6. **Show advanced options** > **Management** > **Paste cloud-init script**: paste the whole of
   `server/install.sh` from this repository.
7. **Create**. Wait until the instance shows **Running** and note its **Public IP address**.

### Open the LumiDesk ports in Oracle's network firewall

Instance page > **Primary VNIC** > the **subnet** link > **Security** (or Security Lists) >
**Default Security List** > **Add Ingress Rules**, twice:

| Source CIDR | IP protocol | Destination port range |
|---|---|---|
| `0.0.0.0/0` | TCP | `21115-21117` |
| `0.0.0.0/0` | UDP | `21116` |

Leave everything else as it is. Nothing else needs to be open (SSH 22 is already there).

### Get the server key

About 5 minutes after the server starts: instance page > **Console history** (under Resources,
or More actions) > **Capture console history** > open it and find the line

```
===== LUMIDESK READY  server 140.x.x.x  key AbCd...= =====
```

Send the server address and the key to Claude. The key is a *public* key (every LumiDesk app
carries it), so it's fine to share. Claude then sets them as the repository variables
`LUMIDESK_HOST` and `LUMIDESK_KEY` and runs the Windows build.

## 3. Windows PC

1. GitHub > this repository > **Releases** > newest > download `LumiDesk-<version>-x64.msi`.
2. Run it. It isn't code-signed yet, so Windows SmartScreen asks once: **More info > Run anyway**.
3. In LumiDesk: **Settings > Security > Password > "Use permanent password"** and set a strong one
   (this is what you type on the iPhone). Keep "Allow remote access" on.
4. Windows power settings: **Sleep: Never** when plugged in, or the PC can't be reached.
5. Note the **ID** on LumiDesk's home screen.

The server address and key are built in, so nothing else to set. (If you use a build made before the
server existed: **Settings > Network > ID/Relay server**, enter the address in ID server and Relay server,
and the key in Key.)

## 4. iPhone

1. App Store (India): **RustDesk Remote Desktop** by Purslane Limited, free.
2. **Settings** tab > **ID/Relay Server**: ID server = server address, Relay server = server address,
   Key = the key. **OK**.
3. Home tab: type the PC's LumiDesk ID > connect > enter the permanent password.

A LumiDesk-branded iPhone app is possible later, but it needs its own App Store review and an
AGPL-compatible way to publish; the free RustDesk app does the same job against our server today.

## Notes

* **Cost:** ₹0 on Always Free. Oracle can reclaim Always Free servers that sit nearly idle for 7 days;
  if that ever happens, upgrading the account to Pay As You Go stops it and still costs ₹0 inside the free limits.
* **If the server's public IP changes** (it only does if the VM is stopped and started), update
  `LUMIDESK_HOST` and rebuild, or point a name like `desk.lumisha.in` at the server and use that instead.
* **Updates:** to move to a newer RustDesk, change `RUSTDESK_TAG` in `.github/workflows/build-windows.yml`
  and run the workflow. `scripts/brand.py` stops with a clear message if the source moved.
* **License:** RustDesk is AGPL-3.0, and so is LumiDesk. Anyone we give the app to can get the
  source: this repository plus the RustDesk tag it names.

## Option B: run the server on an office Windows PC (no Oracle)

1. Pick a PC that stays on. Open **PowerShell as administrator** and run:
   ```
   Set-ExecutionPolicy -Scope Process Bypass -Force
   irm https://raw.githubusercontent.com/smsaree3-svg/lumidesk/main/server/install-windows.ps1 | iex
   ```
2. The window ends with the **public IP**, the **key**, this PC's **local IP** and the router page. Send the public IP and key to Claude.
3. On the office router, forward **TCP 21115, 21116, 21117** and **UDP 21116** to that local IP. Give the PC a fixed (reserved) local IP in the router's DHCP settings so the forward keeps working.
4. If the router's WAN IP differs from the public IP the script printed, the line is behind the ISP's carrier NAT and port forwarding cannot work; ask the ISP for a public (static) IP.
5. If the office public IP changes, LumiDesk needs a rebuild with the new address (or a DNS name such as desk.lumisha.in pointing to it).

## Adding another phone (build 6 and later)

On the PC, open LumiDesk and click **Set up a phone** under the password. On the phone:

1. Install Tailscale, sign in with the Lumisha account and switch it on.
2. Install the RustDesk app, open its Settings and tap the scan icon at the top.
3. Scan the QR code on the PC screen and tap OK. Then type the PC's ID to connect.

## Greyed-out settings

On an installed LumiDesk, the Security settings stay locked until you click
**Unlock Security Settings** and approve the Windows admin prompt (it can open
behind the LumiDesk window; look for it flashing on the taskbar). Once unlocked,
you can set a permanent password, and an **Unlock with PIN** so later unlocks
only need the PIN.

## Build 7 changes
- The one-time password is now 8 characters by default (was 6). You can still pick 6, 8 or 10 in Settings > Security.
- The "Set up a phone" window has a "Copy code for a Mac or PC" button. On a Mac or another PC, paste the copied code in RustDesk (Settings > Network > ID/Relay server > paste icon) and click OK.

## Recommended security settings (on the office PC)
1. Settings > Security > Unlock security settings (Windows admin prompt).
2. Set a long permanent password, or use "Use one-time password" only.
3. Turn on "Enable 2FA" and scan the code with an authenticator app.
4. Set an unlock PIN so nobody can change these settings without it.

## Code signing (removes the Windows install warning)
The build signs LumiDesk with Lumisha LLC's Microsoft Artifact Signing account (the
same account, certificate profile and Azure app registration Trexpanda uses). It
needs one repository secret, `AZURE_CLIENT_SECRET`: a client secret of the Azure app
registration "trexpanda-github-signing". Without it the build is unsigned.

## Deploy to many office PCs (unattended access)

For a fleet of PCs that an admin reaches without anyone clicking **Accept**, use the
client deploy script instead of the manual Settings steps. On each PC, open
**PowerShell as administrator** and run (use the **same** password on every PC):

```
Set-ExecutionPolicy -Scope Process Bypass -Force
$pw = Read-Host 'Set the LumiDesk access password'
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/smsaree3-svg/lumidesk/main/server/install-client-windows.ps1))) -Password $pw
```

It installs LumiDesk and its service, sets that permanent password, keeps the PC
awake on AC, and prints the PC's **LumiDesk ID**. Keep a list of each PC's name and
ID. Connect from the phone or a Mac with the ID and the shared password.

Builds from build 8 on set these defaults, so there is nothing to click on the PC:
`access-mode=full` (full control), `approve-mode=password` (accepts on the password,
no prompt), `verification-method=use-permanent-password`, and `hide-tray=Y` (no tray
icon). All stay changeable in **Settings > Security**. The on-screen connection
window that RustDesk shows while a session is live is not hidden by these settings
(hiding it is a RustDesk Pro-only option); removing it needs a source change and a
rebuild.

For the 3 work-from-home PCs, install Tailscale and sign in with the Lumisha account
first (same as a home phone), then run the script.

## Activity logging (ActivityWatch, self-hosted)

This is separate from LumiDesk. It records, per PC, which apps and websites the PC
is used for and the active vs. idle hours, and shows it all on one dashboard. It is
free and self-hosted (ActivityWatch), and the data stays on your own server, reachable
only over Tailscale, the same as LumiDesk. Scripts are in `activitywatch/`.

Set this up openly: tell the team the office PCs log app and website use, the way
most workplaces do.

```
 Each PC: aw-watcher-window + aw-watcher-afk ──> central aw-server (office server PC, Tailscale) ──> dashboard
          + browser add-on (websites)                 http://<server-tailscale-ip>:5600
```

### 1. The central server (once, on the LumiDesk server PC)

On the PC that runs the LumiDesk server, open **PowerShell as administrator** and run:

```
Set-ExecutionPolicy -Scope Process Bypass -Force
irm https://raw.githubusercontent.com/smsaree3-svg/lumidesk/main/activitywatch/setup-server-windows.ps1 | iex
```

It installs ActivityWatch, runs its server at startup bound to the Tailscale network,
opens the firewall, and prints the **Central host** (a `100.x.x.x` Tailscale address)
and the **dashboard URL** (`http://<that address>:5600`). Note the Central host.

### 2. Each office / home PC (once each, no admin needed)

Signed in as the person who uses that PC, open **PowerShell** and run, with the
Central host from step 1 (falls back to `100.86.144.104` if left off):

```
Set-ExecutionPolicy -Scope Process Bypass -Force
& ([scriptblock]::Create((irm https://raw.githubusercontent.com/smsaree3-svg/lumidesk/main/activitywatch/install-activitywatch-windows.ps1))) -CentralHost 100.86.144.104
```

It installs ActivityWatch, points this PC at the central server, and starts logging
at login. Apps and active/idle time show on the dashboard under this PC's name.

### 3. Websites (one add-on per PC)

App and active/idle logging work with step 2 alone. To also log websites, install the
**ActivityWatch Web** add-on in each PC's browser (Chrome/Edge/Brave Web Store, or
Firefox Add-ons), open its options, and set the server to `http://<Central host>:5600`.
This is the one manual step; it's the only way ActivityWatch reads the browser.

### Seeing the data

Open `http://<server-tailscale-ip>:5600` from any PC on the Tailscale network (or reach
the server PC over LumiDesk and open it there). The **Timeline** and **Activity** views
let you pick each PC and see its apps, websites and active/idle hours.

Notes: the dashboard has no login, so it's kept private by living only on Tailscale, the
same as LumiDesk. Website tracking is the rough part of ActivityWatch (manual add-on, no
central install). Try one PC end to end before rolling out to all 27.
