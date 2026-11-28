#!/usr/bin/env bash
set -euo pipefail

systemctl enable NetworkManager
systemctl enable bluetooth
systemctl enable lightdm

# System dconf defaults apply to both the live session and newly created users.
install -d /etc/dconf/profile /etc/dconf/db/local.d
cat > /etc/dconf/profile/user <<'EOF'
user-db:user
system-db:local
EOF

cat > /etc/dconf/db/local.d/00-central-arch <<'EOF'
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

[org/mate/panel/general]
default-layout='central-modern'

[org/mate/panel/objects/clock/prefs]
format='custom'
custom-format='%H:%M  %d/%m/%Y'
show-date=true

[org/mate/caja/preferences]
show-hidden-files=false
always-use-location-entry=false
EOF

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

dconf update
