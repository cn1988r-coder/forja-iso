#!/usr/bin/env bash
set -euo pipefail
systemctl enable NetworkManager
systemctl enable bluetooth
systemctl enable lightdm

# Make the text installer the default console experience.
cat > /etc/profile.d/central-arch-installer.sh <<'EOF'
if [[ -z "${DISPLAY:-}" && "$(tty 2>/dev/null || true)" == /dev/tty1 && -z "${CENTRAL_ARCH_INSTALLER_STARTED:-}" ]]; then
  export CENTRAL_ARCH_INSTALLER_STARTED=1
  /usr/local/bin/start-install
fi
EOF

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
