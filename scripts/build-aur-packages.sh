#!/usr/bin/env bash
set -euo pipefail
# Build AUR packages in a separate build stage, never adding Manjaro repositories.
# Pamac and Ferdium are AUR packages; build with an unprivileged helper account.
mkdir -p /tmp/aurbuild /repo
useradd -m aurbuilder || true
chown -R aurbuilder:aurbuilder /tmp/aurbuild /repo
for pkg in pamac-aur ferdium; do
  su - aurbuilder -c "cd /tmp/aurbuild && git clone --depth 1 https://aur.archlinux.org/${pkg}.git ${pkg} && cd ${pkg} && makepkg --syncdeps --noconfirm"
  find /tmp/aurbuild/${pkg} -maxdepth 1 -name '*.pkg.tar.zst' -exec cp {} /repo/ \;
done
