#!/usr/bin/env bash
set -e
systemctl enable NetworkManager
systemctl enable bluetooth
systemctl enable lightdm
# Set live session defaults; per-user defaults are copied into skel.
mkdir -p /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml
mkdir -p /etc/skel/.config/gtk-3.0
cat > /etc/skel/.config/gtk-3.0/settings.ini <<'EOF'
[Settings]
gtk-theme-name=Materia-dark
gtk-icon-theme-name=Papirus-Dark
gtk-cursor-theme-name=Bibata-Modern-Ice
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans 10
EOF
# Arch blue folder variant is applied when papirus-folders utility is available.
if command -v papirus-folders >/dev/null; then
  papirus-folders -C blue || true
fi
