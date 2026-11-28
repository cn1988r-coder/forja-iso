#!/usr/bin/env bash
set -euo pipefail

systemctl enable NetworkManager
systemctl enable bluetooth
systemctl enable lightdm

# MATE dark desktop defaults for every newly created user.
install -d /etc/dconf/profile /etc/dconf/db/local.d
cat > /etc/dconf/profile/user <<'EOF'
user-db:user
system-db:local
EOF

cat > /etc/dconf/db/local.d/00-mate-modern <<'EOF'
[org/mate/interface]
gtk-theme='Materia-dark'
icon-theme='Papirus-Dark'
cursor-theme='Bibata-Modern-Ice'
cursor-size=24
font-name='Noto Sans 10'
document-font-name='Noto Sans 10'
monospace-font-name='Noto Sans Mono 10'

[org/mate/Marco/general]
theme='Materia-dark'
button-layout='close,minimize,maximize:'
compositing-manager=false

[org/mate/panel/toplevels/top]
orientation='top'
size=40
expand=true
auto-hide=false
enable-arrows=true

[org/mate/caja/preferences]
show-hidden-files=false
always-use-location-entry=false

[org/mate/desktop/interface]
gtk-theme='Materia-dark'
icon-theme='Papirus-Dark'
cursor-theme='Bibata-Modern-Ice'
font-name='Noto Sans 10'
EOF

# Keep GTK settings consistent for applications that read gtk-3.0 directly.
install -d /etc/skel/.config/gtk-3.0
cat > /etc/skel/.config/gtk-3.0/settings.ini <<'EOF'
[Settings]
gtk-theme-name=Materia-dark
gtk-icon-theme-name=Papirus-Dark
gtk-cursor-theme-name=Bibata-Modern-Ice
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans 10
gtk-application-prefer-dark-theme=1
EOF

# Caja uses the traditional spatial/file-manager workflow with modern theme assets.
install -d /etc/skel/.config
cat > /etc/skel/.config/mate-modern-defaults <<'EOF'
Desktop: MATE
Window manager: Marco
File manager: Caja
GTK theme: Materia-dark
Icons: Papirus-Dark
Cursor: Bibata-Modern-Ice (24)
Font: Noto Sans 10
Panel: top, full width, 40 px
Clock date format: DD/MM/YYYY
EOF

dconf update
