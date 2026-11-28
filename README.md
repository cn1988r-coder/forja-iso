# Arch Linux XFCE ISO

Customized Arch Linux x86_64 live ISO built with official Archiso.

## Installer
- Official Archinstall text interface.
- Online mode uses official Arch Linux mirrors.
- Offline mode uses the complete package mirror embedded in the ISO.
- XFCE, LightDM, Firefox, Pamac, Ferdium, Btrfs tools and the selected desktop packages are preselected.

## Build
The GitHub Actions workflow builds the AUR packages, resolves and stages the complete target package dependency set, then embeds the local package mirror into the ISO. The ISO is not release-ready until both online and offline installations have been tested end-to-end.
