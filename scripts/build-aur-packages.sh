#!/usr/bin/env bash
set -euo pipefail
mkdir -p /tmp/aurbuild /repo
if ! id aurbuilder >/dev/null 2>&1; then useradd -m aurbuilder; fi
printf 'aurbuilder ALL=(ALL) NOPASSWD: ALL\n' >/etc/sudoers.d/aurbuilder
chmod 440 /etc/sudoers.d/aurbuilder
chown -R aurbuilder:aurbuilder /tmp/aurbuild /repo
# Build library first because Pamac depends on it.
for pkg in libpamac-aur pamac-aur ferdium; do
  su - aurbuilder -c "cd /tmp/aurbuild && git clone --depth 1 https://aur.archlinux.org/${pkg}.git ${pkg} && cd ${pkg} && makepkg --syncdeps --noconfirm"
  find "/tmp/aurbuild/${pkg}" -maxdepth 1 -name '*.pkg.tar.zst' -exec cp {} /repo/ \;
done
repo-add /repo/customrepo.db.tar.gz /repo/*.pkg.tar.zst
