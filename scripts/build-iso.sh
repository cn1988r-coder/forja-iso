#!/usr/bin/env bash
set -euo pipefail
mkdir -p out work
PROFILE="work/profile"
rm -rf "$PROFILE"
cp -a /usr/share/archiso/configs/releng "$PROFILE"
# Overlay Central Arch profile customizations on the official releng profile.
cp -a arch/. "$PROFILE/"

# Keep a clean official-repository configuration for the installed system.
install -D -m 0644 arch/pacman.conf "$PROFILE/airootfs/usr/share/central-arch/pacman.conf"

# Ship one canonical Calamares configuration and its module settings.
install -D -m 0644 calamares/settings.conf "$PROFILE/airootfs/etc/calamares/settings.conf"
install -d "$PROFILE/airootfs/etc/calamares/modules"
cp -a calamares/modules/. "$PROFILE/airootfs/etc/calamares/modules/"

# Build AUR packages separately and publish them in one identically named
# repository for both mkarchiso (file:///repo) and the live installer.
shopt -s nullglob
aur_packages=(/repo/libpamac-aur-*.pkg.tar.zst /repo/pamac-aur-*.pkg.tar.zst /repo/ferdium-*.pkg.tar.zst /repo/papirus-folders-*.pkg.tar.zst /repo/bibata-cursor-theme-*.pkg.tar.zst /repo/calamares-git-*.pkg.tar.zst)
if (( ${#aur_packages[@]} != 6 )); then
  printf 'Expected six AUR packages (Pamac, Ferdium, Papirus folders, Bibata and Calamares); found %s.\n' "${#aur_packages[@]}" >&2
  printf 'AUR artifacts: %s\n' "${aur_packages[*]:-none}" >&2
  exit 1
fi

repo-add /repo/central-arch-aur.db.tar.gz "${aur_packages[@]}"
install -d "$PROFILE/airootfs/usr/share/central-arch/repo"
install -m 0644 "${aur_packages[@]}" /repo/central-arch-aur.db* "$PROFILE/airootfs/usr/share/central-arch/repo/"

# mkarchiso resolves the same repository from the build workspace.
sed -i '/\[core\]/i [central-arch-aur]\nSigLevel = Optional TrustAll\nServer = file:///repo\n' "$PROFILE/pacman.conf"

# Include the desktop assets and Calamares in the live ISO. Only applications go into the installed system.
cat >> "$PROFILE/packages.x86_64" <<'EOF'
libpamac-aur
pamac-aur
ferdium
papirus-folders
bibata-cursor-theme
calamares-git
EOF
cat >> "$PROFILE/airootfs/usr/share/central-arch/installed-packages.x86_64" <<'EOF'
libpamac-aur
pamac-aur
ferdium
EOF

mkarchiso -v -w work/build -o out "$PROFILE"
