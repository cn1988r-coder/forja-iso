# Central Arch

Arch Linux x86_64 ISO profile using official Archiso. No Manjaro repositories or packages.

## Build
GitHub Actions: **Build ISO** (`build-iso.yml`). The ISO build runs on GitHub-hosted Ubuntu runners using an Arch Linux container and official Archiso packages. AUR packages (Pamac and Ferdium) are built separately.

This repository currently contains the initial build framework. The Calamares installation path must pass integration tests before the ISO is considered installable/release-ready.
