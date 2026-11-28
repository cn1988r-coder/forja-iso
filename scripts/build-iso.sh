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

# Build AUR packages separately, then embed their repository in the live ISO.
if compgen -G '/repo/*.pkg.tar.zst' >/dev/null; then
  repo-add /repo/customrepo.db.tar.gz /repo/*.pkg.tar.zst
  install -d "$PROFILE/airootfs/usr/share/central-arch/repo"
  cp -a /repo/*.pkg.tar.zst /repo/customrepo.db* "$PROFILE/airootfs/usr/share/central-arch/repo/"
  sed -i '/\[core\]/i [customrepo]\nSigLevel = Optional TrustAll\nServer = file:///repo\n' "$PROFILE/pacman.conf"
  cat >> "$PROFILE/packages.x86_64" <<'EOF'
libpamac-aur
pamac-aur
ferdium
EOF
  cat >> "$PROFILE/airootfs/usr/share/central-arch/installed-packages.x86_64" <<'EOF'
libpamac-aur
pamac-aur
ferdium
EOF
else
  echo "AUR package repository is missing; refusing to build an incomplete Central Arch ISO." >&2
  exit 1
fi

mkarchiso -v -w work/build -o out "$PROFILE"
