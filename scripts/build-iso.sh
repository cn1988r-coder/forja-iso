#!/usr/bin/env bash
set -euo pipefail
mkdir -p out work
PROFILE="work/profile"
rm -rf "$PROFILE"
cp -a /usr/share/archiso/configs/releng "$PROFILE"
# Overlay Central Arch profile customizations on the official releng profile.
cp -a arch/. "$PROFILE/"

# Ship one canonical Calamares configuration and its module settings.
install -D -m 0644 calamares/settings.conf "$PROFILE/airootfs/etc/calamares/settings.conf"
install -d "$PROFILE/airootfs/etc/calamares/modules"
cp -a calamares/modules/. "$PROFILE/airootfs/etc/calamares/modules/"

# Configure a temporary local AUR repository for separately-built packages.
if compgen -G '/repo/*.pkg.tar.zst' >/dev/null; then
  repo-add /repo/customrepo.db.tar.gz /repo/*.pkg.tar.zst
  sed -i '/\[core\]/i [customrepo]\nSigLevel = Optional TrustAll\nServer = file:///repo\n' "$PROFILE/pacman.conf"
  cat >> "$PROFILE/packages.x86_64" <<'EOF'
libpamac-aur
pamac-aur
ferdium
EOF
fi
mkarchiso -v -w work/build -o out "$PROFILE"
