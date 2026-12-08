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

# Venom scripts must be executable in the live ISO. Git stores every file
# as 0644 (the web UI cannot set the executable bit), and mkarchiso copies
# airootfs with those modes — so without this, Calamares cannot run
# venom-pacstrap / venom-apply-desktop (shellprocess execs them directly,
# no shell), venom-os-release is skipped by its [[ -x ]] guard, and the
# Sobre app cannot launch from its icon. Fix it at build time, here:
# chmod the Venom commands in the live system. The installed system is
# safe either way — venom-pacstrap copies them with install -m 0755.
chmod 0755 /usr/local/bin/venom /usr/local/bin/venom-* || true

# The installer launcher must be executable in the live system: XFCE shows
# the "untrusted application launcher" dialog for a non-executable .desktop
# file on the Desktop, so a double-click never opens Calamares (QEMU retest
# of build #119, Dec 6, 2026 — the dialog appeared, and once trusted the
# installer still never opened because of the branding key below). Git
# stores every file as 0644 (the web UI cannot set the executable bit),
# so set it here at build time: the skel file and the live user's copy
# (useradd -m copied skel when the live user was created above, before
# this chmod runs, so the live copy needs its own chmod). The installed
# system needs none of this: venom-pacstrap/venom-apply-desktop never
# copy Desktop/, so an installed desktop has no installer icon at all.
if [[ -f /etc/skel/Desktop/install-venom.desktop ]]; then
  chmod 0755 /etc/skel/Desktop/install-venom.desktop
fi
if [[ -f /home/liveuser/Desktop/install-venom.desktop ]]; then
  chmod 0755 /home/liveuser/Desktop/install-venom.desktop
fi

# The executable bit alone does NOT make xfdesktop 4.20 trust the
# launcher: it also requires the GVFS metadata attribute
# metadata::xfce-exe-checksum holding the sha256 of the .desktop file,
# and shows the "untrusted application launcher" dialog without it
# (build #120 still showed the dialog with the chmod in place — QEMU
# test, Dec 7, 2026). This is the recipe Ubuntu's casper uses for the
# Xubuntu installer icon (casper commit e910c277, fixing Launchpad bug
# 2054835): set ONLY the checksum (no metadata::trusted — that is the
# Nautilus mechanism, not xfdesktop's), as the live user, on a private
# session bus, before any user session exists. It must run AFTER the
# chmod block above because the checksum covers the final file bytes
# (Exec=pkexec calamares), and the value is read back and verified —
# a mismatch fails the build loudly instead of shipping an installer
# icon that opens a warning dialog. runuser keeps root's environment,
# so HOME is set explicitly: gio writes the metadata database under
# $HOME/.local/share/gvfs-metadata.
# Dec 7, 2026: builds #123 and #124 HUNG forever in this block — the
# session-bus / GVfs daemons spawned for the seeding can outlive their
# bus and hold the build's output pipes open, and a wedged metadata
# daemon can block gio indefinitely; the original block had no timeout
# anywhere, so the build sat silent for hours. Every external command
# below is therefore time-boxed (timeout --signal=KILL around both
# runuser and gio), fed /dev/null on stdin, and kept off the script's
# pipes (output discarded, or written to a regular file for the
# read-back — a daemon inheriting a file cannot block a reader, a
# daemon inheriting a pipe can), and any dbus/gvfs processes left
# behind for liveuser are killed after each step. The worst case is
# now a fast, loud build failure — never a hang. (Fix developed and
# verified in the local Arch chroot: happy path ~0.5s; a gio that
# sleeps forever is killed at 20s; a session bus that never answers
# is killed at 30s; a wrong read-back still fails the build.)
if [[ -f /home/liveuser/Desktop/install-venom.desktop ]]; then
  _venom_launcher_sum=$(sha256sum /home/liveuser/Desktop/install-venom.desktop | cut -d ' ' -f 1)
  _venom_kill_leftovers() {
    pkill -KILL -u liveuser -f 'gvfsd|dbus-daemon|dbus-run-session' >/dev/null 2>&1 || true
  }
  if ! timeout --signal=KILL 30 runuser -u liveuser -- env HOME=/home/liveuser \
      dbus-run-session -- timeout --signal=KILL 20 gio set \
      /home/liveuser/Desktop/install-venom.desktop \
      metadata::xfce-exe-checksum "$_venom_launcher_sum" </dev/null >/dev/null 2>&1; then
    _venom_kill_leftovers
    echo "ERROR: could not seed xfce-exe-checksum for the installer launcher" >&2
    exit 1
  fi
  _venom_kill_leftovers
  _venom_launcher_info=$(mktemp)
  if ! timeout --signal=KILL 30 runuser -u liveuser -- env HOME=/home/liveuser \
      dbus-run-session -- timeout --signal=KILL 20 gio info \
      /home/liveuser/Desktop/install-venom.desktop </dev/null >"$_venom_launcher_info" 2>/dev/null; then
    _venom_kill_leftovers
    rm -f "$_venom_launcher_info"
    echo "ERROR: could not read back xfce-exe-checksum for the installer launcher" >&2
    exit 1
  fi
  _venom_kill_leftovers
  _venom_launcher_readback=$(sed -n 's/.*metadata::xfce-exe-checksum: //p' "$_venom_launcher_info")
  rm -f "$_venom_launcher_info"
  if [[ $_venom_launcher_readback != "$_venom_launcher_sum" ]]; then
    echo "ERROR: xfce-exe-checksum read-back mismatch (got '${_venom_launcher_readback}', want '${_venom_launcher_sum}')" >&2
    exit 1
  fi
  # gvfsd-fuse mounts /home/liveuser/.gvfs while the gio calls above run;
  # with the daemon killed that mount is stale, and the chown -R of the
  # live user's home later in this script dies on it (build #125 failed
  # exactly there). Unmount it and drop the mountpoint; the live session
  # recreates it on demand.
  umount /home/liveuser/.gvfs >/dev/null 2>&1 || umount -l /home/liveuser/.gvfs >/dev/null 2>&1 || true
  rm -rf /home/liveuser/.gvfs >/dev/null 2>&1 || true
  unset _venom_launcher_sum _venom_launcher_readback _venom_launcher_info
  unset -f _venom_kill_leftovers
fi

# Clipman panel plugin: the panel looks the plugin up by .desktop
# filename, and the package ships xfce4-clipman-plugin.desktop, not
# clipman.desktop — so plugin-9 ("clipman") never loads and the panel
# shows the "(null)" error. Copy the package file to the name the panel
# expects (build-time copy: always matches the installed package, no
# static file to drift). venom-pacstrap copies it into the installed
# system from here.
if [[ -f /usr/share/xfce4/panel/plugins/xfce4-clipman-plugin.desktop ]]; then
  cp /usr/share/xfce4/panel/plugins/xfce4-clipman-plugin.desktop /usr/share/xfce4/panel/plugins/clipman.desktop
fi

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

# Venom icon-theme overlay (blue tray icons): generate it at build time
# from the installed theme files instead of shipping 281 static SVGs
# (282 files through the GitHub web UI is not viable, and the overlay is
# DERIVED anyway). The tray icons are the BigCommunity theme's icons
# (Papirus-Dark's 22x22 symbolic sets, copied verbatim into
# bigicons-papient-dark at package build time) recolored to Venom blue
# #2588ff, so the bar is Venom's own look, not a copy of Big Linux
# (Carlos chose the BLUE version, Dec 6, 2026). Everything else falls
# through to bigicons-papient-dark (then Papirus-Dark).
# Sources are present here because customize runs after pacstrap installs
# the live packages (papirus-icon-theme, bigicons-papient,
# xfce4-clipman-plugin). Idempotent: re-running copies the originals
# again and recolors them, so the result is the same every time.
# A single missing source file only warns; a missing source dir fails
# the build loudly (the theme would be silently broken otherwise).
_venom_status_src=/usr/share/icons/Papirus-Dark/22x22/symbolic/status
_venom_apps_src=/usr/share/icons/hicolor/16x16/apps
_venom_devices_src=/usr/share/icons/Papirus-Dark/16x16/devices
_venom_devsym_src=/usr/share/icons/Papirus-Dark/22x22/symbolic/devices
for _venom_dir in "$_venom_status_src" "$_venom_apps_src" "$_venom_devices_src" "$_venom_devsym_src"; do
  if [[ ! -d $_venom_dir ]]; then
    echo "ERROR: Venom overlay source dir is missing: $_venom_dir" >&2
    exit 1
  fi
done
install -d /usr/share/icons/venom/22x22/symbolic/status /usr/share/icons/venom/22x22/symbolic/devices /usr/share/icons/venom/16x16/apps /usr/share/icons/venom/16x16/devices
shopt -s nullglob
_venom_copied=0
# Papirus symbolic files use a 5-color stylesheet (#dfdfdf light gray,
# #4285f4 blue, #ff9800 orange, #4caf50 green, #f44336 red); replace all
# five with Venom blue — plus #444444, which is the ColorScheme-Text
# (main) color in 6 of the notification/volume/battery icons
# (notification-disabled-new, audio-volume-headphones/muted-headphones/
# muted-blocking-headphones/overamplified, battery-ac-adapter) and in 12
# network/bluetooth icons: without it those render gray while the rest
# render blue. The only dark details left alone are #000000 (and the
# dark grays #3a3b39/#666666 in a few icons).
# The network* and bluetooth* families are the systray icons: nm-applet
# (network-wired-activated, network-wireless-signal-*, network-vpn-*, ...)
# and blueman (bluetooth-active/disabled, ...). They were missing from
# the overlay in build #119, so the systray fell through to the gray
# parent theme — the wired icon in the #119 tray is
# network-wired-activated-symbolic (no network-wired-symbolic.svg exists
# in Papirus-Dark). The whole families are copied, like battery* (61
# files), so every state the applets can request is covered.
for _venom_src in "$_venom_status_src"/notification*.svg \
                 "$_venom_status_src"/audio-volume*.svg \
                 "$_venom_status_src"/battery*.svg \
                 "$_venom_status_src"/network*.svg \
                 "$_venom_status_src"/bluetooth*.svg; do
  sed -e 's/#dfdfdf/#2588ff/g' -e 's/#4285f4/#2588ff/g' \
      -e 's/#ff9800/#2588ff/g' -e 's/#4caf50/#2588ff/g' \
      -e 's/#f44336/#2588ff/g' -e 's/#444444/#2588ff/g' "$_venom_src" \
    > "/usr/share/icons/venom/22x22/symbolic/status/$(basename "$_venom_src")"
  _venom_copied=$((_venom_copied + 1))
done
# The tray's wired-network icon is requested as network-wired-symbolic
# in the DEVICES context, not Status (proven by Gtk.IconTheme lookups in
# the #120 live session, Dec 7, 2026: it resolved to the parent theme
# because the overlay had no 22x22/symbolic/devices dir at all). Copy
# the devices-context network*/bluetooth* families the same way, so the
# venom theme is the source of every tray glyph name the applets use.
for _venom_src in "$_venom_devsym_src"/network*.svg \
                 "$_venom_devsym_src"/bluetooth*.svg; do
  sed -e 's/#dfdfdf/#2588ff/g' -e 's/#4285f4/#2588ff/g' \
      -e 's/#ff9800/#2588ff/g' -e 's/#4caf50/#2588ff/g' \
      -e 's/#f44336/#2588ff/g' -e 's/#444444/#2588ff/g' "$_venom_src" \
    > "/usr/share/icons/venom/22x22/symbolic/devices/$(basename "$_venom_src")"
  _venom_copied=$((_venom_copied + 1))
done
# clipman-symbolic is an Inkscape-authored hicolor icon: only its light
# fill (#bebebe) becomes Venom blue; its dark lines stay dark.
if [[ -f $_venom_apps_src/clipman-symbolic.svg ]]; then
  sed -e 's/#bebebe/#2588ff/g' "$_venom_apps_src/clipman-symbolic.svg" \
    > /usr/share/icons/venom/16x16/apps/clipman-symbolic.svg
  _venom_copied=$((_venom_copied + 1))
else
  echo "Warning: Venom overlay is missing tray icon: 16x16/apps/clipman-symbolic.svg" >&2
fi
if [[ -f $_venom_devices_src/input-keyboard.svg ]]; then
  sed -e 's/#dfdfdf/#2588ff/g' -e 's/#4285f4/#2588ff/g' \
      -e 's/#ff9800/#2588ff/g' -e 's/#4caf50/#2588ff/g' \
      -e 's/#f44336/#2588ff/g' -e 's/#444444/#2588ff/g' "$_venom_devices_src/input-keyboard.svg" \
    > /usr/share/icons/venom/16x16/devices/input-keyboard.svg
  _venom_copied=$((_venom_copied + 1))
else
  echo "Warning: Venom overlay is missing tray icon: 16x16/devices/input-keyboard.svg" >&2
fi
shopt -u nullglob
if [[ $_venom_copied -eq 0 ]]; then
  echo "ERROR: Venom overlay generated 0 tray icons, aborting" >&2
  exit 1
elif [[ $_venom_copied -ne 287 ]]; then
  echo "Warning: Venom overlay generated $_venom_copied of 287 tray icons (expected 287)" >&2
fi
cat > /usr/share/icons/venom/index.theme <<'VENOM_THEME'
[Icon Theme]
Name=Venom
Comment=Venom OS icon theme
Inherits=bigicons-papient-dark
Directories=22x22/symbolic/status,22x22/symbolic/devices,16x16/apps,16x16/devices

# Venom differentiation (Carlos, Dec 6, 2026): the tray icons are the
# BigCommunity theme's icons recolored to Venom blue #2588ff, so the
# bar is Venom's own look, not a copy of Big Linux. Everything else
# falls through to bigicons-papient-dark (then Papirus-Dark).

[22x22/symbolic/status]
Context=Status
Size=22
Type=Fixed

[22x22/symbolic/devices]
Context=Devices
Size=22
Type=Fixed

[16x16/apps]
Context=Applications
Size=16
Type=Fixed

[16x16/devices]
Context=Devices
Size=16
Type=Fixed
VENOM_THEME
unset _venom_status_src _venom_apps_src _venom_devices_src _venom_devsym_src _venom_dir _venom_src _venom_copied

# Icon caches for the themes this script modifies AFTER pacstrap: the
# pacman hook generates icon-theme.cache during pacstrap, but the venom
# overlay is created above (no cache at all without this) and
# papirus-folders recolors Papirus-Dark earlier in this script (which
# makes its pacstrap-time cache stale). Without a valid cache, GTK
# re-scans the theme directories on icon lookups — the tray/menu icons
# at every login. Regenerate both caches, plus hicolor's (build-iso.sh
# writes the venom.png / venom-menu.png app icons into it before
# mkarchiso, also after any hook ran). Warn-only: a missing cache is a
# slowdown, never a failure — GTK falls back to scanning.
# Verified in the Arch bench (Dec 8, 2026): a replica of the overlay
# (287 SVGs, same index.theme) gets a valid cache and Gtk resolves the
# tray icon names from it; on Papirus-Dark, 100 cold lookups took
# 338 ms with the cache vs 393 ms without (warm page cache — the gap
# is larger on a cold boot).
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  for _venom_theme in venom Papirus-Dark hicolor; do
    gtk-update-icon-cache -f "/usr/share/icons/$_venom_theme" >/dev/null 2>&1 \
      || echo "Warning: could not refresh icon cache for $_venom_theme" >&2
  done
  unset _venom_theme
fi

# Tumbler (Thunar thumbnails): cap the two VIDEO thumbnailers at
# 100 MiB. Stock MaxFileSize=0 means "no limit": opening a folder with
# a multi-GB video makes tumbler decode it to find a frame, which can
# stall a weak dual-core for seconds (the classic "folder froze"
# complaint). Files above the cap simply show the generic video icon;
# image/document thumbnailers are untouched. Edit the package file in
# place (same post-pacstrap pattern as the NoDisplay edits below — a
# static copy in airootfs would collide with the tumbler package).
# venom-pacstrap copies the edited file into the installed system.
# Verified against tumbler 4.20.2's stock tumbler.rc (Dec 8, 2026):
# the two seds change exactly the Ffmpeg/Gst MaxFileSize lines.
if [[ -f /etc/xdg/tumbler/tumbler.rc ]]; then
  sed -i '/^\[FfmpegThumbnailer\]/,/^\[/ s/^MaxFileSize=.*/MaxFileSize=104857600/' /etc/xdg/tumbler/tumbler.rc
  sed -i '/^\[GstThumbnailer\]/,/^\[/ s/^MaxFileSize=.*/MaxFileSize=104857600/' /etc/xdg/tumbler/tumbler.rc
fi

# Venom wallpaper fallbacks: when a monitor has no backdrop configured,
# xfdesktop 4.20.2 renders /usr/share/backgrounds/xfce/xfce-x.svg — NOT
# xfce-blue.jpg as assumed when build #120 shipped (proven in the #120
# QEMU test, Dec 7, 2026: the snake JPEG sat correctly in xfce-blue.jpg
# and every fresh boot still showed the stock xfce-x.svg). So replace
# the files xfdesktop actually falls back to with the Venom snake:
# xfce-x.svg and xfce-teal.svg become SVGs that embed the snake JPEG
# full-bleed, and xfce-blue.jpg keeps the genuine JPEG (harmless, and
# older render paths use it). The xfce-blue.jpg content MUST be a real
# JPEG — raw PNG bytes at a .jpg path render black (proven in the QEMU
# retest of build #119). The .b64 is the transport (the GitHub web UI
# cannot carry binaries); the check script verifies it decodes to a
# genuine JPEG. If the .b64 is missing the stock wallpaper stays, and
# the session-start hook (venom-wallpaper, XDG autostart) still sets
# the real monitor's last-image.
if [[ -f /usr/share/backgrounds/venom/snake.jpg.b64 ]]; then
  install -d /usr/share/backgrounds/xfce
  base64 -d /usr/share/backgrounds/venom/snake.jpg.b64 > /usr/share/backgrounds/xfce/xfce-blue.jpg
  _venom_snake_b64=$(base64 -w0 /usr/share/backgrounds/xfce/xfce-blue.jpg)
  for _venom_stock_svg in xfce-x.svg xfce-teal.svg; do
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080" viewBox="0 0 1920 1080" preserveAspectRatio="xMidYMid slice"><image width="1920" height="1080" href="data:image/jpeg;base64,%s"/></svg>\n' \
      "$_venom_snake_b64" > "/usr/share/backgrounds/xfce/$_venom_stock_svg"
  done
  unset _venom_snake_b64 _venom_stock_svg
else
  echo "Warning: Venom wallpaper fallback is missing: /usr/share/backgrounds/venom/snake.jpg.b64" >&2
fi

# XFCE / GTK defaults for the live user (Materia-dark, venom, Noto Sans).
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
gtk-icon-theme-name=venom
gtk-cursor-theme-name=Bibata-Modern-Classic
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans 10
gtk-application-prefer-dark-theme=1
gtk-enable-animations=false
GTKINI
cp /etc/skel/.config/gtk-3.0/settings.ini /home/liveuser/.config/gtk-3.0/settings.ini
# NO GTK3 user CSS ships in Venom (Carlos, Dec 8, 2026). A
# .xfce4-panel border-radius rule here DID round the floating bar's
# end corners, but the bench proved it also wraps every
# external-plugin icon (Whisker, Docklike, notification, pulseaudio,
# power, clipman) in a dark disk that is NOT in v1 — the radius is
# painted by the panel/plug rendering path, not by CSS, so no
# counter-rule removes it. Carlos's rule is icons perfectly
# straight, exactly as v1; the rounding was removed and the corners
# stay square. The CSS-override black theme ("barra pretona" /
# venom-tema) likewise stays rejected and removed. The check script
# asserts no gtk-3.0/gtk.css exists in skel.

# Same dark theme for modern GTK4 apps (e.g. Shelly, the Venom store), so
# they do not fall back to the stock light GTK4 look.
cat > /etc/skel/.config/gtk-4.0/settings.ini <<'GTKINI'
[Settings]
gtk-theme-name=Materia-dark
gtk-icon-theme-name=venom
gtk-cursor-theme-name=Bibata-Modern-Classic
gtk-cursor-theme-size=24
gtk-font-name=Noto Sans 10
gtk-application-prefer-dark-theme=1
gtk-enable-animations=false
GTKINI
cp /etc/skel/.config/gtk-4.0/settings.ini /home/liveuser/.config/gtk-4.0/settings.ini
# Venom blue accent for GTK4 apps (Shelly in "system" theme mode
# reads accent_bg_color from here), and the Shelly settings that
# select that mode. This is the exact v1 accent file — accent only,
# no surface palette (the venom-tema black palette was rejected and
# removed, Dec 8, 2026). Both files ship as static files under
# /etc/skel/.config in the profile, so they are already in the live
# /etc/skel; copy them to the live user too.
cp /etc/skel/.config/gtk-4.0/gtk.css /home/liveuser/.config/gtk-4.0/gtk.css
cp -a /etc/skel/.config/shelly /home/liveuser/.config/shelly

cat > /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xsettings.xml <<'XSETTINGS'
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="Materia-dark"/>
    <property name="IconThemeName" type="string" value="venom"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="ThemeName" type="string" value="Materia-dark"/>
    <property name="IconThemeName" type="string" value="venom"/>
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
    <!-- Performance (Carlos: XFCE super fast, max optimization, Dec 7 2026):
         the compositor does not wait for vsync (less CPU wakeups and input
         lag on weak hardware), and window move/resize draws only the frame
         outline instead of redrawing the whole window content live. -->
    <property name="vblank_mode" type="string" value="off"/>
    <property name="box_move" type="bool" value="true"/>
    <property name="box_resize" type="bool" value="true"/>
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

# Hide the generic XFCE "About" menu entry: the system monitor/information
# is "Sobre o Venom OS", not "Sobre o Xfce" (Carlos, Dec 6, 2026: the
# Venom monitor goes in place of the XFCE one). Same mechanism as the
# Shelly hide above — never a static file in airootfs (that broke the
# build in run #107); set NoDisplay=true on the package file at build
# time. venom-pacstrap does the same for the installed system.
about_desktop=/usr/share/applications/xfce4-about.desktop
if [[ -f $about_desktop ]]; then
  if grep -q '^NoDisplay=' "$about_desktop"; then
    sed -i 's/^NoDisplay=.*/NoDisplay=true/' "$about_desktop"
  else
    printf '%s\n' 'NoDisplay=true' >> "$about_desktop"
  fi
fi
