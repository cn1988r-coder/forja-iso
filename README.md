# Central Arch

Arch Linux x86_64 ISO profile using official Archiso. No Manjaro repositories or packages.

## Desktop
Traditional MATE desktop with a modern dark appearance:
- Materia Dark GTK and Marco theme
- Papirus Dark icons
- Bibata Modern Ice cursor
- Noto Sans typography
- Caja file manager and traditional MATE panel
- Top panel defaults to 40 px; NetworkManager, Bluetooth and LightDM enabled

## Build
GitHub Actions: **Build ISO** (`.github/workflows/build-iso.yml`). The ISO build runs on GitHub-hosted Ubuntu runners using an Arch Linux container and official Archiso packages. AUR packages are built separately.

The Calamares installation path must pass integration tests before the ISO is considered installable/release-ready.
