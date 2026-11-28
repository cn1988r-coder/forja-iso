#!/usr/bin/env bash
set -euo pipefail
systemctl enable NetworkManager
systemctl enable bluetooth
systemctl enable lightdm

# Installer configuration is shipped in the live environment.
install -d /etc/calamares
install -m 0644 /etc/calamares/settings.conf /etc/calamares/settings.conf

# XFCE user defaults.
install -d /etc/skel/.config/gtk-3.0
cat > /etc/skel/.config/gtk-3.0/settings.ini <<'EOF'
[Settings]
gtk-theme-name=Materia-dark
gtk-icon-theme-name=Papirus-Dark
gtk-cursor-theme-name=Bibata-Modern-Ice
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans 10
EOF
