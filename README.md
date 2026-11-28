# Central Arch

Arch Linux x86_64 ISO built with the official Archiso profile. The project uses Arch repositories and does not depend on Manjaro repositories or packages.

## Desktop

A deliberately configured MATE desktop, not the stock two-panel layout:
- One 40 px panel along the bottom edge
- Applications menu and window list grouped on the left
- Clock and system tray anchored on the right
- Materia Dark GTK and Marco theme
- Papirus Dark icons and Bibata Modern Ice cursor
- Noto Sans typography
- Caja file manager, LightDM login and NetworkManager

The panel layout is installed as a MATE layout and selected through the system dconf defaults. It is not launched through a second autostart entry.

## Build and verification

The **Build ISO** workflow builds AUR packages, assembles the live image and publishes the ISO with a SHA-256 checksum.

Static validation checks the package manifests, panel layout, installer configuration and local package repository. A successful static check or ISO build does **not** prove that the desktop has been visually tested or that Calamares can complete an installation. The installer remains unreleased until a full QEMU installation test succeeds.
