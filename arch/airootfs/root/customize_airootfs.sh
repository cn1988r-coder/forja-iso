#!/usr/bin/env bash
set -euo pipefail

systemctl enable NetworkManager
systemctl enable bluetooth
systemctl enable lightdm

# Live session ONLY in Portuguese (Brazil): Venom OS is Brazilian-only, so
# no other language is installed. Every other UTF-8 locale line in
# locale.gen is commented out first, then only pt_BR.UTF-8 is enabled.
# Verified on real Arch: after this, `locale -a` shows only C/POSIX plus
# pt_BR.utf8, so the Calamares language list offers only Português (Brasil).
# The installer UI opens in pt-BR, and Calamares guesses the Brazilian
# keyboard layout (br, ABNT2) from the pt_BR locale. Console keymap is
# Brazilian ABNT2 (br-abnt2.map.gz ships in the kbd package).
sed -i -e 's/^[^#].*UTF-8/#&/' -e 's/^#pt_BR.UTF-8 UTF-8/pt_BR.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
echo 'LANG=pt_BR.UTF-8' > /etc/locale.conf
echo 'KEYMAP=br-abnt2' > /etc/vconsole.conf

# Papirus folders in blue, as in the Venom stable profile
# (venom-live-setup: papirus-folders -C blue --theme Papirus-Dark).
if command -v papirus-folders >/dev/null 2>&1; then
  papirus-folders -C blue --theme Papirus-Dark || true
fi

# XFCE / GTK defaults for the live session and newly created users.
# XFCE reads GTK settings and xfconf, not the old desktop's settings store.
# The bottom-bar panel, desktop icons and Thunar actions ship as static
# files under /etc/skel/.config/xfce4 and /etc/skel/.config/Thunar.
install -d /etc/skel/.config/gtk-3.0 /etc/skel/.config/gtk-4.0 /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml /etc/skel/.config/xfce4/panel /etc/skel/.config/Thunar

cat > /etc/skel/.config/gtk-3.0/settings.ini <<'EOF'
[Settings]
gtk-theme-name=Materia-dark
gtk-icon-theme-name=Papirus-Dark
gtk-cursor-theme-name=Bibata-Modern-Classic
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans 10
gtk-application-prefer-dark-theme=1
EOF

# Same dark theme for modern GTK4 apps (e.g. Shelly), so they do not fall
# back to the stock light GTK4 look.
cat > /etc/skel/.config/gtk-4.0/settings.ini <<'EOF'
[Settings]
gtk-theme-name=Materia-dark
gtk-icon-theme-name=Papirus-Dark
gtk-cursor-theme-name=Bibata-Modern-Classic
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans 10
gtk-application-prefer-dark-theme=1
EOF

cat > /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Materia-dark"/>
    <property name="IconThemeName" type="string" value="Papirus-Dark"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="ThemeName" type="string" value="Materia-dark"/>
    <property name="IconThemeName" type="string" value="Papirus-Dark"/>
    <property name="FontName" type="string" value="Noto Sans 10"/>
    <property name="CursorThemeName" type="string" value="Bibata-Modern-Classic"/>
    <property name="CursorThemeSize" type="int" value="24"/>
  </property>
  <property name="Xft" type="empty">
    <property name="Antialias" type="int" value="1"/>
    <property name="Hinting" type="int" value="1"/>
    <property name="HintStyle" type="string" value="hintslight"/>
    <property name="RGBA" type="string" value="rgb"/>
  </property>
</channel>
EOF

cat > /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Materia-dark"/>
    <property name="title_font" type="string" value="Noto Sans Bold 10"/>
    <!-- Modern look: compositing on, with shadows and smooth window handling,
         instead of the flat, uncomposited stock XFCE look. -->
    <property name="use_compositing" type="bool" value="true"/>
    <property name="compositing_opacity" type="int" value="100"/>
    <property name="show_dock_shadow" type="bool" value="true"/>
    <property name="show_frame_shadow" type="bool" value="true"/>
    <property name="show_popup_shadow" type="bool" value="true"/>
    <property name="zoom_desktop" type="bool" value="false"/>
  </property>
</channel>
EOF

# If a live user already exists, give them the same XFCE panel, desktop
# and Thunar configuration that new users get from /etc/skel.
if [[ -d /home/liveuser ]]; then
  install -d /home/liveuser/.config
  cp -a /etc/skel/.config/xfce4 /home/liveuser/.config/xfce4
  cp -a /etc/skel/.config/Thunar /home/liveuser/.config/Thunar
  cp -a /etc/skel/.config/gtk-3.0 /home/liveuser/.config/gtk-3.0
  cp -a /etc/skel/.config/gtk-4.0 /home/liveuser/.config/gtk-4.0
  chown -R liveuser:liveuser /home/liveuser/.config/xfce4 /home/liveuser/.config/Thunar /home/liveuser/.config/gtk-3.0 /home/liveuser/.config/gtk-4.0
fi

# Venom OS identity: the live system must identify as Venom OS, not Arch
# Linux (os-release comes from the Arch `filesystem` package).
if [[ -x /usr/local/bin/venom-os-release ]]; then
  /usr/local/bin/venom-os-release
fi
