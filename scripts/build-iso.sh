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
aur_packages=(/repo/*.pkg.tar.zst)
if (( ${#aur_packages[@]} == 0 )); then
  echo "No AUR package artifacts were produced." >&2
  exit 1
fi

# Validate package identities from metadata, not filenames or a brittle fixed
# artifact count (makepkg may also emit split debug packages).
declare -A built_packages=()
for package_file in "${aur_packages[@]}"; do
  package_name=$(pacman -Qp --print-format '%n' "$package_file")
  built_packages["$package_name"]=1
done
required_packages=(libpamac-aur pamac-aur ferdium papirus-folders bibata-cursor-theme calamares)
for package_name in "${required_packages[@]}"; do
  if [[ -z "${built_packages[$package_name]:-}" ]]; then
    printf 'Required AUR package is missing: %s\\n' "$package_name" >&2
    printf 'Built packages: %s\\n' "${!built_packages[*]}" >&2
    exit 1
  fi
done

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
calamares
EOF
cat >> "$PROFILE/airootfs/usr/share/central-arch/installed-packages.x86_64" <<'EOF'
libpamac-aur
pamac-aur
ferdium
EOF

mkarchiso -v -w work/build -o out "$PROFILE"
