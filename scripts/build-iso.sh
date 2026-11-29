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

# 2. Parte do perfil oficial releng e aplica customizacoes do Central Arch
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
  "$PROFILE/airootfs/usr/share/central-arch/repo" \
  "$PROFILE/airootfs/etc/calamares/modules" \
  "$PROFILE/airootfs/etc/xdg/autostart" \
  "$PROFILE/airootfs/root"

# 4. Configuracao limpa de pacman.conf para o sistema instalado
if [[ -f "${ROOT_DIR}/arch/pacman.conf" ]]; then
  install -D -m 0644 "${ROOT_DIR}/arch/pacman.conf" "$PROFILE/airootfs/usr/share/central-arch/pacman.conf"
else
  install -D -m 0644 "$PROFILE/pacman.conf" "$PROFILE/airootfs/usr/share/central-arch/pacman.conf"
fi

# 5. Configuracao do Calamares
if [[ -f "${ROOT_DIR}/calamares/settings.conf" ]]; then
  install -D -m 0644 "${ROOT_DIR}/calamares/settings.conf" "$PROFILE/airootfs/etc/calamares/settings.conf"
fi
if [[ -d "${ROOT_DIR}/calamares/modules" ]]; then
  cp -a "${ROOT_DIR}/calamares/modules/." "$PROFILE/airootfs/etc/calamares/modules/"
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
  libpamac-aur
  pamac-aur
  ferdium
  papirus-folders
  bibata-cursor-theme
  calamares
)

for package_name in "${required_packages[@]}"; do
  if [[ -z "${built_packages[$package_name]:-}" ]]; then
    printf 'Pacote AUR obrigatorio ausente: %s\n' "$package_name" >&2
    printf 'Pacotes encontrados: %s\n' "${!built_packages[*]}" >&2
    exit 1
  fi
done

# 7. Gera banco do repositorio local e publica dentro do airootfs para o instalador
rm -f "${REPO_SRC}"/central-arch-aur.db* "${REPO_SRC}"/central-arch-aur.files*
repo-add -n "${REPO_SRC}/central-arch-aur.db.tar.gz" "${aur_packages[@]}"

# Copia os pacotes e o banco real (resolvendo symlinks com cp -L)
cp -f "${aur_packages[@]}" "$PROFILE/airootfs/usr/share/central-arch/repo/"
cp -Lf "${REPO_SRC}"/central-arch-aur.db* "$PROFILE/airootfs/usr/share/central-arch/repo/"

# 8. Adiciona repositorio local no pacman.conf do mkarchiso (evita duplicar se ja existir)
if ! grep -q '^\[central-arch-aur\]' "$PROFILE/pacman.conf"; then
  python3 - "$PROFILE/pacman.conf" <<'PY'
from pathlib import Path
import sys

p = Path(sys.argv[1])
text = p.read_text(encoding="utf-8")
repo_block = "[central-arch-aur]\nSigLevel = Optional TrustAll\nServer = file:///repo\n\n"
if "[core]" in text:
    text = text.replace("[core]", repo_block + "[core]", 1)
else:
    text = repo_block + text
p.write_text(text, encoding="utf-8")
PY
fi

# 9. Pacotes do MATE completo + utilitarios + temas + AUR + Calamares na ISO live
cat >> "$PROFILE/packages.x86_64" <<'EOF'

# MATE Desktop completo e leve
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
caja
marco
mate-backgrounds
mate-control-center
mate-desktop
mate-icon-theme
mate-menus
mate-notification-daemon
mate-panel
mate-polkit
mate-session-manager
mate-settings-daemon
mate-themes
mate-user-guide
caja-actions
caja-audio-video-properties
caja-image-converter
caja-sendto
caja-share
caja-wallpaper
caja-xattr-tags
engrampa
eom
atril
mate-applets
mate-calc
mate-media
mate-netbook
mate-power-manager
mate-screensaver
mate-sensors-applet
mate-system-monitor
mate-utils
mozo
pluma
pluma-plugins
mate-terminal
caja-open-terminal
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

# Pacotes AUR e instalador
libpamac-aur
pamac-aur
ferdium
papirus-folders
bibata-cursor-theme
calamares
EOF

# Remove linhas duplicadas preservando a ordem em packages.x86_64
awk '!seen[$0]++ || $0 ~ /^[[:space:]]*(#|$)/' "$PROFILE/packages.x86_64" > "${PROFILE}/packages.x86_64.tmp"
mv "${PROFILE}/packages.x86_64.tmp" "$PROFILE/packages.x86_64"

# 10. Lista de pacotes para o sistema instalado pelo Calamares/pos-instalacao
cat >> "$PROFILE/airootfs/usr/share/central-arch/installed-packages.x86_64" <<'EOF'
libpamac-aur
pamac-aur
ferdium
EOF
awk '!seen[$0]++ || $0 ~ /^[[:space:]]*(#|$)/' \
  "$PROFILE/airootfs/usr/share/central-arch/installed-packages.x86_64" \
  > "$PROFILE/airootfs/usr/share/central-arch/installed-packages.x86_64.tmp"
mv \
  "$PROFILE/airootfs/usr/share/central-arch/installed-packages.x86_64.tmp" \
  "$PROFILE/airootfs/usr/share/central-arch/installed-packages.x86_64"

# 11. Script de configuracao dentro do airootfs (mantem compositor do Marco ativo sem stutter)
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

# Configura MATE padrao do liveuser mantendo compositor ativo (evita stutter em video)
# e desativando efeitos/animacoes pesadas
mkdir -p /home/liveuser/.config/autostart
cat > /home/liveuser/.config/autostart/mate-tune.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=MATE Performance and Compositor Tune
Exec=/usr/local/bin/central-mate-tune.sh
OnlyShowIn=MATE;
X-GNOME-Autostart-enabled=true
DESKTOP

cat > /usr/local/bin/central-mate-tune.sh <<'TUNE'
#!/usr/bin/env bash
set -euo pipefail

if command -v gsettings >/dev/null 2>&1; then
  # Mantem compositor ativo (fundamental para evitar stutter em videos no YouTube/navegador)
  gsettings set org.mate.Marco.general compositing-manager true 2>/dev/null || true
  # Desativa animacoes e efeitos de janela/interface para resposta rapida
  gsettings set org.mate.Marco.general reduced-resources true 2>/dev/null || true
  gsettings set org.mate.interface enable-animations false 2>/dev/null || true
fi
TUNE
chmod 0755 /usr/local/bin/central-mate-tune.sh
chown -R liveuser:liveuser /home/liveuser
EOF
chmod 0755 "$PROFILE/airootfs/root/customize_airootfs.sh"

# 12. Gera a ISO com mkarchiso
mkarchiso -v -w "$BUILD_DIR" -o "$OUT_DIR" "$PROFILE"
