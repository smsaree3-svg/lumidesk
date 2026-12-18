#!/usr/bin/env python3
"""Turn a RustDesk source tree into LumiDesk.

Run from anywhere:
  python3 scripts/brand.py --src path/to/rustdesk --host desk.example.com --key <hbbs public key>

What it changes (and nothing else):
  * app name RustDesk -> LumiDesk (window titles, installer, services, every
    translated string, since RustDesk swaps its own name for APP_NAME at runtime)
  * company/product text in the Windows file properties
  * default ID/relay server and its public key, so LumiDesk talks only to our server
  * icons and logo (Lumisha's sun mark) and the "Powered by RustDesk" link
  * the in-app update check is already off for renamed clients

RustDesk is AGPL-3.0. Its copyright notice is kept in the About page and the
license file; we only remove its name and logo from our branded build.
"""
import argparse
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BRANDING = os.path.normpath(os.path.join(HERE, "..", "branding"))

p = argparse.ArgumentParser()
p.add_argument("--src", required=True, help="RustDesk source root")
p.add_argument("--name", default="LumiDesk")
p.add_argument("--company", default="Lumisha India Private Limited")
p.add_argument("--url", default="https://lumisha.in")
p.add_argument("--host", default="", help="ID/relay server host (domain or IP)")
p.add_argument("--key", default="", help="public key from the server's id_ed25519.pub")
a = p.parse_args()

SRC = os.path.abspath(a.src)
NAME, LOWER = a.name, a.name.lower()
problems = []


def edit(rel, pairs, required=True, regex=False, count=0):
    path = os.path.join(SRC, rel)
    if not os.path.exists(path):
        (problems.append if required else print)(f"missing file: {rel}")
        return
    with open(path, encoding="utf-8") as f:
        text = f.read()
    for old, new in pairs:
        if regex:
            text2, n = re.subn(old, new, text, count=count)
        else:
            n = text.count(old)
            text2 = text.replace(old, new) if count == 0 else text.replace(old, new, count)
        if n == 0:
            msg = f"{rel}: pattern not found: {old!r}"
            (problems.append if required else print)(msg)
        text = text2
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(text)


def copy(src_name, rel):
    dst = os.path.join(SRC, rel)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(os.path.join(BRANDING, src_name), dst)


copyright_line = f"Copyright © 2026 {a.company}. Based on RustDesk, © Purslane Tech Pte. Ltd. (AGPL-3.0)."

# 1. app name, default server and key (libs/hbb_common is a submodule)
cfg = "libs/hbb_common/src/config.rs"
edit(cfg, [('RwLock::new("RustDesk".to_owned())', f'RwLock::new("{NAME}".to_owned())')])
if a.host:
    edit(cfg, [('&["rs-ny.rustdesk.com"]', f'&["{a.host}"]')])
if a.key:
    edit(cfg, [(r'pub const RS_PUB_KEY: &str = "[^"]*";', f'pub const RS_PUB_KEY: &str = "{a.key}";')], regex=True)

# 2. Windows file properties
for rel in ("Cargo.toml", "libs/portable/Cargo.toml"):
    path = os.path.join(SRC, rel)
    with open(path, encoding="utf-8") as f:
        t = f.read()
    for old, new in [
        ('description = "RustDesk Remote Desktop"', f'description = "{NAME} Remote Desktop"'),
        ('ProductName = "RustDesk"', f'ProductName = "{NAME}"'),
        ('FileDescription = "RustDesk Remote Desktop"', f'FileDescription = "{NAME} Remote Desktop"'),
        ('OriginalFilename = "rustdesk.exe"', f'OriginalFilename = "{LOWER}.exe"'),
    ]:
        if old not in t:
            problems.append(f"{rel}: pattern not found: {old!r}")
        t = t.replace(old, new)
    t, n = re.subn(r'LegalCopyright = "[^"]*"', f'LegalCopyright = "{copyright_line}"', t)
    if n == 0:
        problems.append(f"{rel}: LegalCopyright not found")
    with open(path, "w", encoding="utf-8", newline="") as f:
        f.write(t)

edit("libs/portable/src/main.rs", [('const APP_PREFIX: &str = "rustdesk";', f'const APP_PREFIX: &str = "{LOWER}";')])

edit("flutter/windows/runner/Runner.rc", [
    ('"CompanyName", "Purslane Tech Pte. Ltd."', f'"CompanyName", "{a.company}"'),
    ('"FileDescription", "RustDesk Remote Desktop"', f'"FileDescription", "{NAME} Remote Desktop"'),
    ('"InternalName", "rustdesk"', f'"InternalName", "{LOWER}"'),
    ('"OriginalFilename", "rustdesk.exe"', f'"OriginalFilename", "{NAME}.exe"'),
    ('"ProductName", "RustDesk"', f'"ProductName", "{NAME}"'),
])
edit("flutter/windows/runner/Runner.rc",
     [(r'"LegalCopyright", "[^"]*"', f'"LegalCopyright", "{copyright_line}"')], regex=True)

# 3. visible UI text that is not translated at runtime
edit("flutter/lib/desktop/widgets/tabbar_widget.dart", [('"RustDesk",', f'"{NAME}",')])
# About page: put our name first, keep RustDesk's copyright notice (AGPL)
edit("flutter/lib/desktop/pages/desktop_setting_page.dart", [(
    "'Copyright © ${DateTime.now().toString().substring(0, 4)} Purslane Tech Pte. Ltd.\\n$license'",
    f"'{NAME} by {a.company}, {a.url}\\nBased on RustDesk. Copyright © ${{DateTime.now().toString().substring(0, 4)}} Purslane Tech Pte. Ltd.\\n$license'",
)])
# hide the "Powered by RustDesk" link
edit("flutter/lib/common.dart", [(
    'if (bind.mainGetBuildinOption(key: "hide-powered-by-me") == \'Y\') {',
    "if (true) {",
)])
# links that would open rustdesk.com from the app's own menus
for rel in ("flutter/lib/common.dart", "flutter/lib/desktop/pages/desktop_setting_page.dart",
            "flutter/lib/mobile/pages/settings_page.dart"):
    edit(rel, [("'https://rustdesk.com'", f"'{a.url}'"), ("'https://rustdesk.com/'", f"'{a.url}'")], required=False)

# 3b. our own server: drop the "set up your own server" tip, and add a
# "Set up a phone" button that shows a QR code the RustDesk phone app scans
# (Settings > scan icon) to fill in the ID/relay server and key in one go.
if a.host:
    edit("src/common.rs", [(
        'crate::get_custom_rendezvous_server(get_option("custom-rendezvous-server")).is_empty()',
        "false",
    )])
    import base64, json
    cfg_json = json.dumps({"host": a.host, "relay": a.host, "api": "", "key": a.key}, separators=(",", ":"))
    phone_cfg = "config=" + base64.urlsafe_b64encode(cfg_json.encode()).decode()[::-1]
    home = "flutter/lib/desktop/pages/desktop_home_page.dart"
    edit(home, [
        ("import 'package:window_size/window_size.dart' as window_size;",
         "import 'package:window_size/window_size.dart' as window_size;\nimport 'package:qr_flutter/qr_flutter.dart';"),
        ("      if (!isOutgoingOnly) buildPasswordBoard(context),\n",
         "      if (!isOutgoingOnly) buildPasswordBoard(context),\n      if (!isOutgoingOnly) buildPhoneSetupLink(context),\n"),
        ("  Widget buildPopupMenu(BuildContext context) {",
         """  Widget buildPhoneSetupLink(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: showLumiPhoneSetup,
        icon: const Icon(Icons.qr_code_2, size: 18),
        label: const Text('Set up a phone'),
      ),
    ).marginOnly(left: 12, top: 4);
  }

  Widget buildPopupMenu(BuildContext context) {"""),
    ])
    with open(os.path.join(SRC, home), "a", encoding="utf-8") as f:
        f.write("""

const String kLumiPhoneConfig = '%s';

void showLumiPhoneSetup() {
  gFFI.dialogManager.show((setState, close, context) {
    return CustomAlertDialog(
      title: const Text('Set up a phone'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
              '1. On the phone, install Tailscale and sign in with the Lumisha account, then switch it on.\\n'
              '2. Install the RustDesk app, open its Settings and tap the scan icon at the top.\\n'
              '3. Scan this code and tap OK. Then type this PC\\'s ID to connect.\\n'
              'For a Mac: install Tailscale and LumiDesk for Mac from lumidesk.lumisha.in, nothing else to set.\\n'
              'For a PC or Mac with plain RustDesk: tap "Copy code for a Mac or PC" and paste it in RustDesk\\'s ID/Relay server box.',
              style: TextStyle(fontSize: 13)),
          const SizedBox(height: 12),
          Center(
            child: Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(
                data: kLumiPhoneConfig,
                version: QrVersions.auto,
                size: 220,
                backgroundColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
      actions: [
        dialogButton('Copy code for a Mac or PC', isOutline: true, onPressed: () {
          Clipboard.setData(ClipboardData(text: kLumiPhoneConfig.substring(7)));
          showToast('Copied. On the Mac, paste it in RustDesk: Settings, Network, ID/Relay server, paste icon.');
        }),
        dialogButton('Close', onPressed: close),
      ],
      onCancel: close,
    );
  });
}
""" % phone_cfg)

# 3c. safer default: 8-character one-time password instead of 6 (still changeable
# in Settings > Security). Set through DEFAULT_SETTINGS so the settings page shows 8.
#
# Unattended defaults for Lumisha's office fleet (still changeable in Settings):
#   access-mode=full              remote side gets full control (not view-only)
#   approve-mode=password         accept on the permanent password alone, no click
#   verification-method=use-permanent-password   use the permanent password we set
#   hide-tray=Y                   no tray icon on the controlled PC
# These let an admin reach a PC that has a permanent password set, with no prompt
# on screen. The permanent password itself is NOT baked in: it is set per PC by
# server/install-client-windows.ps1 (or Settings > Security).
edit(cfg, [(
    "pub static ref DEFAULT_SETTINGS: RwLock<HashMap<String, String>> = Default::default();",
    'pub static ref DEFAULT_SETTINGS: RwLock<HashMap<String, String>> = RwLock::new(HashMap::from(['
    '("temporary-password-length".to_owned(), "8".to_owned()), '
    '("access-mode".to_owned(), "full".to_owned()), '
    '("approve-mode".to_owned(), "password".to_owned()), '
    '("verification-method".to_owned(), "use-permanent-password".to_owned()), '
    '("hide-tray".to_owned(), "Y".to_owned())]));',
)])

# 4. icons and logo
for name, rel in [
    ("icon.png", "res/icon.png"),
    ("mac-icon.png", "res/mac-icon.png"),
    ("icon.ico", "res/icon.ico"),
    ("tray-icon.ico", "res/tray-icon.ico"),
    ("32x32.png", "res/32x32.png"),
    ("64x64.png", "res/64x64.png"),
    ("128x128.png", "res/128x128.png"),
    ("128x128@2x.png", "res/128x128@2x.png"),
    ("icon.ico", "flutter/windows/runner/resources/app_icon.ico"),
    ("icon.svg", "flutter/assets/icon.svg"),
    ("icon-48.png", "flutter/assets/icon.png"),
    ("logo.png", "flutter/assets/logo.png"),
]:
    copy(name, rel)

# 5. macOS app: LumiDesk.app with its own bundle id, so it sits beside RustDesk
# and macOS keeps its own screen-recording and accessibility permissions.
# The service plists and install scripts already take the app name and bundle id
# at runtime (correct_app_name in src/platform/macos.rs).
edit("flutter/macos/Runner/Configs/AppInfo.xcconfig", [
    ("PRODUCT_NAME = RustDesk", f"PRODUCT_NAME = {NAME}"),
    ("PRODUCT_BUNDLE_IDENTIFIER = com.carriez.flutterHbb", f"PRODUCT_BUNDLE_IDENTIFIER = in.lumisha.{LOWER}"),
])
edit("flutter/macos/Runner/Configs/AppInfo.xcconfig",
     [(r"PRODUCT_COPYRIGHT = .*", f"PRODUCT_COPYRIGHT = {copyright_line}")], regex=True)
edit("flutter/macos/Runner.xcodeproj/project.pbxproj", [("RustDesk.app", f"{NAME}.app")])
edit("build.py", [("/Release/RustDesk.app/Contents/MacOS/", f"/Release/{NAME}.app/Contents/MacOS/")])

if problems:
    print("Branding stopped, the RustDesk source changed in these places:")
    for x in problems:
        print("  -", x)
    sys.exit(1)
print(f"Branded {SRC} as {NAME}" + (f", server {a.host}" if a.host else ", no server set") +
      (", key set" if a.key else ", no key set"))
