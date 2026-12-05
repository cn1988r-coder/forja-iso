#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
OUT_DIR="${SCRIPT_DIR}/out"
WORK_DIR="${SCRIPT_DIR}/work"
BUILD_DIR="${WORK_DIR}/build"
PROFILE="${WORK_DIR}/profile"
REPO_SRC="/repo"

# 1. Limpa workspaces antigos para evitar residuos de execucoes anteriores
rm -rf "$BUILD_DIR" "$PROFILE"
mkdir -p "$OUT_DIR" "$BUILD_DIR" "$PROFILE"

# 2. Parte do perfil oficial releng e aplica customizacoes do Venom OS
if [[ ! -d /usr/share/archiso/configs/releng ]]; then
  echo "Perfil releng do archiso nao encontrado em /usr/share/archiso/configs/releng" >&2
  exit 1
fi
cp -a /usr/share/archiso/configs/releng/. "$PROFILE/"

if [[ -d "${ROOT_DIR}/arch" ]]; then
  cp -a "${ROOT_DIR}/arch/." "$PROFILE/"
fi

# 3. Garante diretorios base no airootfs
mkdir -p \
  "$PROFILE/airootfs/usr/share/venom/repo" \
  "$PROFILE/airootfs/etc/calamares/modules" \
  "$PROFILE/airootfs/etc/calamares/branding" \
  "$PROFILE/airootfs/etc/xdg/autostart" \
  "$PROFILE/airootfs/root"

# 4. Configuracao limpa de pacman.conf para o sistema instalado
if [[ -f "${ROOT_DIR}/arch/pacman.conf" ]]; then
  install -D -m 0644 "${ROOT_DIR}/arch/pacman.conf" "$PROFILE/airootfs/usr/share/venom/pacman.conf"
else
  install -D -m 0644 "$PROFILE/pacman.conf" "$PROFILE/airootfs/usr/share/venom/pacman.conf"
fi

# 5. Configuracao do Calamares
if [[ -f "${ROOT_DIR}/calamares/settings.conf" ]]; then
  install -D -m 0644 "${ROOT_DIR}/calamares/settings.conf" "$PROFILE/airootfs/etc/calamares/settings.conf"
fi
if [[ -d "${ROOT_DIR}/calamares/modules" ]]; then
  cp -a "${ROOT_DIR}/calamares/modules/." "$PROFILE/airootfs/etc/calamares/modules/"
fi
if [[ -d "${ROOT_DIR}/calamares/branding" ]]; then
  cp -a "${ROOT_DIR}/calamares/branding/." "$PROFILE/airootfs/etc/calamares/branding/"
  # The .b64 files are only the transport for the logos in the repo; the ISO
  # carries the decoded PNGs, never the encoded copies.
  rm -f "$PROFILE/airootfs/etc/calamares/branding/venom/"*.b64
fi

# 6. Valida pacotes AUR compilados em /repo
shopt -s nullglob
aur_packages=("${REPO_SRC}"/*.pkg.tar.zst)
if (( ${#aur_packages[@]} == 0 )); then
  echo "Nenhum pacote AUR (.pkg.tar.zst) encontrado em ${REPO_SRC}." >&2
  exit 1
fi

declare -A built_packages=()
for package_file in "${aur_packages[@]}"; do
  package_name="$(pacman -Qp "$package_file" | awk '{print $1}')"
  if [[ -n "$package_name" ]]; then
    built_packages["$package_name"]=1
  fi
done

required_packages=(
  ferdium
  papirus-folders
  bibata-cursor-theme
  calamares
  shelly
  grub-btrfs-git
  ckbcomp
)

for package_name in "${required_packages[@]}"; do
  if [[ -z "${built_packages[$package_name]:-}" ]]; then
    printf 'Pacote AUR obrigatorio ausente: %s\n' "$package_name" >&2
    printf 'Pacotes encontrados: %s\n' "${!built_packages[*]}" >&2
    exit 1
  fi
done

# 7. Gera banco do repositorio local e publica dentro do airootfs para o instalador
rm -f "${REPO_SRC}"/venom-aur.db* "${REPO_SRC}"/venom-aur.files*
repo-add -n "${REPO_SRC}/venom-aur.db.tar.gz" "${aur_packages[@]}"

# Copia os pacotes e o banco real (resolvendo symlinks com cp -L)
cp -f "${aur_packages[@]}" "$PROFILE/airootfs/usr/share/venom/repo/"
cp -Lf "${REPO_SRC}"/venom-aur.db* "$PROFILE/airootfs/usr/share/venom/repo/"

# 8. Adiciona repositorio local no pacman.conf do mkarchiso (evita duplicar se ja existir)
if ! grep -q '^\[venom-aur\]' "$PROFILE/pacman.conf"; then
  python3 - "$PROFILE/pacman.conf" <<'PY'
from pathlib import Path
import sys

p = Path(sys.argv[1])
text = p.read_text(encoding="utf-8")
repo_block = "[venom-aur]\nSigLevel = Optional TrustAll\nServer = file:///repo\n\n"
if "[core]" in text:
    text = text.replace("[core]", repo_block + "[core]", 1)
else:
    text = repo_block + text
p.write_text(text, encoding="utf-8")
PY
fi

# 9. Pacotes do XFCE + utilitarios + temas + AUR + Calamares na ISO live
# Explicit XFCE packages only: never the "xfce4" or "xfce4-goodies" groups,
# which cause interactive selection in CI.
cat >> "$PROFILE/packages.x86_64" <<'EOF'

# XFCE Desktop
xorg-server
xorg-xinit
xorg-bdftopcf
xorg-iceauth
xorg-mkfontscale
xorg-sessreg
xorg-setxkbmap
xorg-smproxy
xorg-x11perf
xorg-xauth
xorg-xbacklight
xorg-xcmsdb
xorg-xcursorgen
xorg-xdpyinfo
xorg-xdriinfo
xorg-xev
xorg-xgamma
xorg-xhost
xorg-xinput
xorg-xkbcomp
xorg-xkbevd
xorg-xkbprint
xorg-xkbutils
xorg-xkill
xorg-xlsatoms
xorg-xlsclients
xorg-xmodmap
xorg-xpr
xorg-xrandr
xorg-xrdb
xorg-xrefresh
xorg-xset
xorg-xsetroot
xorg-xvinfo
xorg-xwd
xorg-xwininfo
xorg-xwud
lightdm
lightdm-gtk-greeter
accountsservice
xfce4-panel
xfwm4
xfdesktop
xfce4-session
xfce4-settings
xfce4-appfinder
thunar
thunar-volman
thunar-archive-plugin
thunar-media-tags-plugin
thunar-shares-plugin
tumbler
xfce4-terminal
xfce4-notifyd
xfce4-power-manager
xfce4-screensaver
mousepad
ristretto
xfce4-screenshooter
xfce4-taskmanager
xfce4-whiskermenu-plugin
xfce4-docklike-plugin
xfce4-clipman-plugin
xfce4-pulseaudio-plugin
xarchiver
galculator
pavucontrol
evince
gvfs
gvfs-afc
gvfs-gphoto2
gvfs-mtp
gvfs-smb
networkmanager
network-manager-applet
blueman
pipewire
pipewire-pulse
pipewire-alsa
wireplumber
xdg-user-dirs
btop
firefox

# Pacotes AUR e instalador
ferdium
papirus-folders
bibata-cursor-theme
calamares
shelly
grub-btrfs-git
# Live-only: ckbcomp draws the keyboard preview on the Calamares keyboard
# page. It is NOT in the installed manifest — the installed system does
# not need it.
ckbcomp
EOF

# Remove linhas duplicadas preservando a ordem em packages.x86_64
awk '!seen[$0]++ || $0 ~ /^[[:space:]]*(#|$)/' "$PROFILE/packages.x86_64" > "${PROFILE}/packages.x86_64.tmp"
mv "${PROFILE}/packages.x86_64.tmp" "$PROFILE/packages.x86_64"

# 10. Lista de pacotes para o sistema instalado pelo Calamares/pos-instalacao
# Shelly and Firefox are already in the source installed-packages manifest;
# only Ferdium and grub-btrfs-git are appended here. Shelly, in the
# manifest, is the only store.
cat >> "$PROFILE/airootfs/usr/share/venom/installed-packages.x86_64" <<'EOF'
ferdium
grub-btrfs-git
EOF
awk '!seen[$0]++ || $0 ~ /^[[:space:]]*(#|$)/' \
  "$PROFILE/airootfs/usr/share/venom/installed-packages.x86_64" \
  > "$PROFILE/airootfs/usr/share/venom/installed-packages.x86_64.tmp"
mv \
  "$PROFILE/airootfs/usr/share/venom/installed-packages.x86_64.tmp" \
  "$PROFILE/airootfs/usr/share/venom/installed-packages.x86_64"

# 11. Script de configuracao dentro do airootfs (XFCE defaults for the live user)
# Note: this overwrites arch/airootfs/root/customize_airootfs.sh at build time,
# as in the original project. Both copies now agree on the XFCE theme.
cat > "$PROFILE/airootfs/root/customize_airootfs.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

systemctl enable NetworkManager.service
systemctl enable lightdm.service
systemctl set-default graphical.target

# Garante usuario live sem senha para rodar o Calamares
if ! id -u liveuser >/dev/null 2>&1; then
  useradd -m -G wheel,network,audio,video,storage -s /bin/bash liveuser
  passwd -d liveuser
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

# XFCE / GTK defaults for the live user (Materia-dark, Papirus-Dark, Noto Sans).
# No old-desktop tune script: XFCE reads GTK settings and xfconf.
# The bottom-bar panel (xfce4-panel.xml + docklike-2.rc), desktop icons
# (xfce4-desktop.xml) and Thunar actions (uca.xml) ship as static files
# under /etc/skel/.config in the profile; copy them to the live user so
# the live session shows the Venom bottom bar, not the XFCE stock panels.
install -d /home/liveuser/.config/gtk-3.0 /home/liveuser/.config/xfce4/xfconf/xfce-perchannel-xml /home/liveuser/.config/xfce4/panel /home/liveuser/.config/Thunar
install -d /etc/skel/.config/gtk-3.0 /etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml /etc/skel/.config/xfce4/panel /etc/skel/.config/Thunar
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

chown -R liveuser:liveuser /home/liveuser

# Venom OS identity: the live system must identify as Venom OS, not Arch
# Linux (os-release comes from the Arch `filesystem` package).
if [[ -x /usr/local/bin/venom-os-release ]]; then
  /usr/local/bin/venom-os-release
fi
EOF
chmod 0755 "$PROFILE/airootfs/root/customize_airootfs.sh"

# 12. Gera a ISO com mkarchiso
mkarchiso -v -w "$BUILD_DIR" -o "$OUT_DIR" "$PROFILE"
