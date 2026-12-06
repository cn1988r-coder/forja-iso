#!/usr/bin/env bash
# Venom OS live-system setup. Runs once inside the live ISO at build time
# (archiso runs airootfs/root/customize_airootfs.sh after pacstrapping the
# live system). This file is the ONLY copy: unlike the old Arch profile,
# scripts/build-iso.sh does NOT rewrite it from a heredoc at build time,
# so what is here is what runs — no drift between two copies.
set -euo pipefail

systemctl enable NetworkManager.service
systemctl enable bluetooth.service
systemctl enable lightdm.service
systemctl enable pacman-init.service
systemctl set-default graphical.target

# Garante usuario live sem senha para rodar o Calamares
if ! id -u liveuser >/dev/null 2>&1; then
  useradd -m -G wheel,network,audio,video,storage -s /bin/bash liveuser
  passwd -d liveuser
fi
# LightDM autologin (live only): /etc/pam.d/lightdm-autologin requires the
# user to be in the `autologin` group, and the group does not exist by
# default — without it autologin fails with "Authentication token
# manipulation error" and the live system stops at the greeter instead of
# reaching the desktop (proven in the QEMU test of build #116).
getent group autologin >/dev/null || groupadd -r autologin
usermod -aG autologin liveuser

echo "%wheel ALL=(ALL:ALL) NOPASSWD: ALL" > /etc/sudoers.d/99-wheel-nopasswd
chmod 0440 /etc/sudoers.d/99-wheel-nopasswd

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
# Live clock in São Paulo time (UTC would be 3h off).
ln -sf /usr/share/zoneinfo/America/Sao_Paulo /etc/localtime

# Papirus folders in blue, as in the Venom stable profile
# (venom-live-setup: papirus-folders -C blue --theme Papirus-Dark).
if command -v papirus-folders >/dev/null 2>&1; then
  papirus-folders -C blue --theme Papirus-Dark || true
fi

# XFCE / GTK defaults for the live user (Materia-dark, Papirus-Dark, Noto Sans).
# No old-desktop tune script: XFCE reads GTK settings and xfconf.
# The bottom-bar panel (xfce4-panel.xml + docklike-2.rc), desktop icons
# (xfce4-desktop.xml) and Thunar actions (uca.xml) ship as static files
# under /etc/skel/.config in the profile; copy them to the live user so
# the live session shows the Venom bottom bar, not the XFCE stock panels.
install -d /home/liveuser/.config/gtk-3.0 /home/liveuser/.config/gtk-4.0 /home/liveuser/.config/shelly /home/liveuser/.config/xfce4/xfconf/xfce-perchannel-xml /home/liveuser/.config/xfce4/panel /home/liveuser/.config/Thunar
install -d /etc/skel/.config/gtk-3.0 /etc/skel/.config/gtk-4.0 /etc/skel/.config/shelly /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml /etc/skel/.config/xfce4/panel /etc/skel/.config/Thunar
cp -a /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml /home/liveuser/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml
cp -a /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml /home/liveuser/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml
cp -a /etc/skel/.config/xfce4/panel/docklike-2.rc /home/liveuser/.config/xfce4/panel/docklike-2.rc
cp -a /etc/skel/.config/Thunar/uca.xml /home/liveuser/.config/Thunar/uca.xml

cat > /etc/skel/.config/gtk-3.0/settings.ini <<'GTKINI'
[Settings]
gtk-theme-name=Materia-dark
gtk-icon-theme-name=Papirus-Dark
gtk-cursor-theme-name=Bibata-Modern-Classic
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans 10
gtk-application-prefer-dark-theme=1
GTKINI
cp /etc/skel/.config/gtk-3.0/settings.ini /home/liveuser/.config/gtk-3.0/settings.ini

# Same dark theme for modern GTK4 apps (e.g. Shelly, the Venom store), so
# they do not fall back to the stock light GTK4 look.
cat > /etc/skel/.config/gtk-4.0/settings.ini <<'GTKINI'
[Settings]
gtk-theme-name=Materia-dark
gtk-icon-theme-name=Papirus-Dark
gtk-cursor-theme-name=Bibata-Modern-Classic
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans 10
gtk-application-prefer-dark-theme=1
GTKINI
cp /etc/skel/.config/gtk-4.0/settings.ini /home/liveuser/.config/gtk-4.0/settings.ini
# Venom blue accent for GTK4 apps (Shelly in "system" theme mode reads
# accent_bg_color from here) and the Shelly settings that select that
# mode. Both files ship as static files under /etc/skel/.config in the
# profile, so they are already in the live /etc/skel; copy them to the
# live user too.
cp /etc/skel/.config/gtk-4.0/gtk.css /home/liveuser/.config/gtk-4.0/gtk.css
cp -a /etc/skel/.config/shelly /home/liveuser/.config/shelly

cat > /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml <<'XSETTINGS'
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
XSETTINGS
cp /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml /home/liveuser/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml

# Window manager: Materia-dark theme with compositing on (shadows), the
# modern XFCE look — not the flat, uncomposited stock look.
cat > /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml <<'XFWM4'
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
XFWM4
cp /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml /home/liveuser/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml

chown -R liveuser:liveuser /home/liveuser

# Venom OS identity: the live system must identify as Venom OS, not Arch
# Linux (os-release comes from the Arch `filesystem` package).
if [[ -x /usr/local/bin/venom-os-release ]]; then
  /usr/local/bin/venom-os-release
fi

# Hide Shelly's own menu entry (the store is "Loja Venom", not "Shelly").
# This must NOT ship as a static file in airootfs/usr/share/applications:
# mkarchiso copies airootfs into the live root BEFORE pacstrap installs
# packages, so pacman refuses to install shelly ("com.shellyorg.shelly.desktop
# exists in filesystem" — build run #107 failed on exactly this). Apply the
# hiding here instead, after the package is installed: customize_airootfs.sh
# runs inside the live root once pacstrap is done. venom-pacstrap then copies
# this hidden file from the live root into the installed system.
shelly_desktop=/usr/share/applications/com.shellyorg.shelly.desktop
if [[ -f $shelly_desktop ]]; then
  if grep -q '^NoDisplay=' "$shelly_desktop"; then
    sed -i 's/^NoDisplay=.*/NoDisplay=true/' "$shelly_desktop"
  else
    printf '%s\n' 'NoDisplay=true' >> "$shelly_desktop"
  fi
fi
