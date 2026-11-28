#!/usr/bin/env bash
set -euo pipefail
mkdir -p out work
# Stage custom profile, install built AUR packages into profile's local repository.
cp -a arch/. work/profile
if [[ -d /repo ]]; then
  find /repo -maxdepth 1 -name '*.pkg.tar.zst' -exec cp {} work/profile/ \;
fi
# Add local AUR package filenames to package list and pacman local package handling.
# Archiso's build runs as root inside the privileged Arch container.
mkarchiso -v -w work/build -o out work/profile
