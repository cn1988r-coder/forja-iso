#!/usr/bin/env bash
set -euo pipefail
mkdir -p /tmp/aurbuild /repo
if ! id aurbuilder >/dev/null 2>&1; then useradd -m aurbuilder; fi
printf 'aurbuilder ALL=(ALL) NOPASSWD: ALL\n' >/etc/sudoers.d/aurbuilder
chmod 440 /etc/sudoers.d/aurbuilder
chown -R aurbuilder:aurbuilder /tmp/aurbuild /repo

build_aur() {
  local pkg="$1"
  su - aurbuilder -c "cd /tmp/aurbuild && git clone --depth 1 https://aur.archlinux.org/${pkg}.git ${pkg} && cd ${pkg} && makepkg --syncdeps --noconfirm"
  find "/tmp/aurbuild/${pkg}" -maxdepth 1 -name '*.pkg.tar.zst' -exec cp {} /repo/ \;
}

# Build and install the library first so makepkg can resolve Pamac's versioned dependency.
build_aur libpamac-aur
pacman -U --noconfirm /repo/libpamac-aur-*.pkg.tar.zst
build_aur pamac-aur
build_aur ferdium

# The upstream Papirus release tags are signed by SmartFinn's key.
# GitHub identifies this signing key as AB6D54C1C16D2507; import it into
# the unprivileged builder keyring before makepkg verifies the signed tag.
su - aurbuilder -c 'gpg --keyserver hkps://keyserver.ubuntu.com --recv-keys AB6D54C1C16D2507'

# Required desktop assets and the Arch-native Calamares installer for the live ISO.
build_aur papirus-folders

# Bibata requires clickgen >= 2.0.0 from the AUR; build and install that
# dependency before invoking makepkg for the cursor package.
build_aur python-clickgen
clickgen_packages=(/repo/python-clickgen-*.pkg.tar.zst)
if (( ${#clickgen_packages[@]} == 0 )); then
  echo "python-clickgen package artifact was not produced." >&2
  exit 1
fi
pacman -U --noconfirm "${clickgen_packages[@]}"

build_aur bibata-cursor-theme
build_aur calamares
