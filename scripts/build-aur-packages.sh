#!/usr/bin/env bash
set -euo pipefail
mkdir -p /tmp/aurbuild /repo
if ! id aurbuilder >/dev/null 2>&1; then useradd -m aurbuilder; fi
printf 'aurbuilder ALL=(ALL) NOPASSWD: ALL\n' >/etc/sudoers.d/aurbuilder
chmod 440 /etc/sudoers.d/aurbuilder
chown -R aurbuilder:aurbuilder /tmp/aurbuild

# Resilient source downloads for makepkg. Codeberg, which hosts the
# Calamares source tarball, returned HTTP 504s and reset HTTP/2 streams
# mid-download, failing build #121 three times in a row (Dec 7, 2026) —
# the stock download agent gives up after a couple of tries. Override
# the download agents in the builder's makepkg.conf with curl in
# resume mode and many retries on all errors, so a flaky source host
# cannot kill the build; makepkg still verifies every file's sha256
# from the PKGBUILD after downloading it. The -L (follow redirects)
# is essential: several AUR sources are redirecting archive URLs
# (e.g. GitHub tag archives), and without it curl saves the empty
# redirect body and the sha256 check fails (build #122, clickgen).
cat > /home/aurbuilder/.makepkg.conf <<'MAKEPKG_EOF'
DLAGENTS=('file::/usr/bin/curl -qgC - -o %o %u'
          'ftp::/usr/bin/curl -qgfLC - --ftp-pasv --retry 20 --retry-delay 5 --retry-all-errors -o %o %u'
          'http::/usr/bin/curl -qgfLC - --retry 20 --retry-delay 5 --retry-all-errors -o %o %u'
          'https::/usr/bin/curl -qgfLC - --retry 20 --retry-delay 5 --retry-all-errors -o %o %u'
          'rsync::/usr/bin/rsync --no-motd -z %u %o'
          'scp::/usr/bin/scp -C %u %o')
MAKEPKG_EOF
chown aurbuilder:aurbuilder /home/aurbuilder/.makepkg.conf

build_aur() {
  local pkg="$1"
  su - aurbuilder -c "cd /tmp/aurbuild && git clone --depth 1 https://aur.archlinux.org/${pkg}.git ${pkg} && cd ${pkg} && makepkg --syncdeps --noconfirm"
  find "/tmp/aurbuild/${pkg}" -maxdepth 1 -name '*.pkg.tar.zst' -exec cp {} /repo/ \;
}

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

# grub-btrfs: GRUB menu entries for Timeshift snapshots, so a broken update
# can be rolled back by booting a snapshot from GRUB. The AUR package
# `grub-btrfs` no longer exists; the current AUR package is `grub-btrfs-git`.
build_aur grub-btrfs-git

# ckbcomp: Calamares needs it on the live system to draw the keyboard
# preview on the keyboard page. Arch has no package for it (it is not in
# kbd), so it is built here from the AUR (console-setup's ckbcomp).
build_aur ckbcomp

# Shelly (Shelly-ALPM) is the Venom OS store: a modern GTK4 package manager
# for Arch, talking directly to libalpm, with official repos, AUR, Flatpak
# and AppImage support. It is not in the official Arch repositories, so it
# is built here from the AUR package `shelly` (source: Seafoam-Labs/Shelly-ALPM).
build_aur shelly

# bigicons-papient: BigCommunity's icon theme. The dark variant
# (bigicons-papient-dark, gray-toned monochrome Papirus-based icons) is
# what their tray/bar look comes from, and Carlos approved installing it
# (Dec 6, 2026). It is NOT in the AUR (AUR RPC type=info returns
# resultcount 0), so build_aur cannot fetch it: build it from BigLinux's
# own PKGBUILD instead (GitLab biglinux/bigicons-papient, pkgbuild/PKGBUILD
# — verified 2026-12-06; depends on papirus-icon-theme, arch any, GPL3).
# The PKGBUILD's source is the GitHub repo biglinux/bigicons-papient,
# which ships the themes under usr/share/icons/; the version is
# date-based (pkgver=$(date +%y.%m.%d), pkgrel=$(date +%H%M)), so there
# is no fixed upstream version to pin.
su - aurbuilder -c "cd /tmp/aurbuild && git clone --depth 1 https://gitlab.bigib.org/biglinux/bigicons-papient.git bigicons-papient-pkgbuild && cd bigicons-papient-pkgbuild/pkgbuild && makepkg --syncdeps --noconfirm"
find "/tmp/aurbuild/bigicons-papient-pkgbuild/pkgbuild" -maxdepth 1 -name '*.pkg.tar.zst' -exec cp {} /repo/ \;

# venom-mensagens: Venom's own WhatsApp + Telegram app (Carlos,
# Dec 8, 2026). It is NOT in the AUR and is not built here: the
# approved package is published in the Venom repo (forja-updates-)
# and travels in this profile as base64 — the same transport as the
# branding logos and the wallpaper — because the profile is pushed
# through the GitHub web UI. Decode it into /repo so build-iso.sh
# embeds it in the ISO's local repository and venom-pacstrap installs
# it into the target system: a fresh install must already come with
# Venom Mensagens (Carlos, Dec 8, 2026). The sha256 is pinned to the
# approved 1.0-1 package, so a corrupted or swapped staging file
# fails the build here, loudly, instead of shipping a broken app.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
base64 -d "${SCRIPT_DIR}/venom-mensagens-1.0-1-any.pkg.tar.zst.b64" \
  > /repo/venom-mensagens-1.0-1-any.pkg.tar.zst
printf '%s  %s\n' "11fa5338a5d9b498ccb9fbe2bf992ccc10e7a1e6d97c5bb290302893e1215b3f" \
  "/repo/venom-mensagens-1.0-1-any.pkg.tar.zst" | sha256sum -c -
