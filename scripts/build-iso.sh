#!/usr/bin/env bash
set -Eeuo pipefail
mkdir -p out work
PROFILE="work/profile"
rm -rf "$PROFILE" out/*
cp -a /usr/share/archiso/configs/releng "$PROFILE"
cp -a arch/. "$PROFILE/"

# Embed the complete, dependency-resolved package mirror in the ISO.
OFFLINE_REPO="/repo/offline-repo"
if [[ ! -s "$OFFLINE_REPO/core/os/x86_64/core.db" || ! -s "$OFFLINE_REPO/extra/os/x86_64/extra.db" || ! -s "$OFFLINE_REPO/aur/central-arch-aur.db" ]]; then
  echo "Offline package mirror is incomplete; refusing to build an install ISO." >&2
  exit 1
fi
install -d "$PROFILE/airootfs/usr/share/central-arch/repo"
cp -a "$OFFLINE_REPO/." "$PROFILE/airootfs/usr/share/central-arch/repo/"

# mkarchiso must resolve AUR packages from the build workspace, while the
# installed live ISO points to the identical repository under /usr/share.
cat >> "$PROFILE/pacman.conf" <<'EOF'
[central-arch-aur]
SigLevel = Optional TrustAll
Server = file:///repo/offline-repo/aur
EOF
cat >> "$PROFILE/packages.x86_64" <<'EOF'
libpamac-aur
pamac-aur
ferdium
bibata-cursor-theme
EOF

# Static preflight before the expensive archiso stage.
bash scripts/check-installer.sh
mkarchiso -v -w work/build -o out "$PROFILE"
ISO=$(find out -maxdepth 1 -type f -name '*.iso' -print -quit)
test -n "$ISO"
test -s "$ISO"
file "$ISO"
sha256sum "$ISO" | tee out/SHA256SUMS
