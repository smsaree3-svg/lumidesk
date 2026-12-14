# LumiDesk

Lumisha's remote desktop: reach and control your Windows PC from your iPhone.

LumiDesk is [RustDesk](https://github.com/rustdesk/rustdesk) (AGPL-3.0), renamed and branded
for Lumisha and locked to Lumisha's own server.

| Folder | What's in it |
|---|---|
| `server/install.sh` | Installs the LumiDesk server (RustDesk's hbbs + hbbr) on an Oracle Cloud Always Free VM, with only the needed ports open |
| `.github/workflows/build-windows.yml` | Builds `LumiDesk.exe` and `LumiDesk.msi` for Windows on GitHub Actions and publishes them under Releases |
| `scripts/brand.py` | The changes that turn RustDesk's source into LumiDesk (name, icons, server, key) |
| `scripts/make_icons.py`, `branding/` | Lumisha's sun mark as app icons |
| `docs/SETUP.md` | Step by step: Oracle account, server, Windows PC, iPhone |

## Build

Actions > **Build LumiDesk for Windows** > **Run workflow**. The server address and key come from the
repository variables `LUMIDESK_HOST` and `LUMIDESK_KEY`, or from the boxes on the Run workflow form.
A build takes about an hour the first time.

## License

AGPL-3.0, the same as RustDesk (see `LICENSE`). Copyright of RustDesk belongs to Purslane Tech Pte. Ltd.;
the LumiDesk changes are © Lumisha India Private Limited. RustDesk's name and logo are its owners'
trademarks and are not used in LumiDesk's interface.
