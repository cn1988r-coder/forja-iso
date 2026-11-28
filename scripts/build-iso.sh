#!/usr/bin/env bash
set -euo pipefail
mkdir -p out work
PROFILE="work/profile"
rm -rf "$PROFILE"
cp -a /usr/share/archiso/configs/releng "$PROFILE"
# Overlay Central Arch profile customizations on the official releng profile.
cp -a arch/. "$PROFILE/"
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
