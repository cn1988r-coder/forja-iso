#!/usr/bin/env bash
set -euo pipefail
mkdir -p /tmp/aurbuild /repo
if ! id aurbuilder >/dev/null 2>&1; then useradd -m aurbuilder; fi
printf 'aurbuilder ALL=(ALL) NOPASSWD: ALL\n' >/etc/sudoers.d/aurbuilder
chmod 440 /etc/sudoers.d/aurbuilder
chown -R aurbuilder:aurbuilder /tmp/aurbuild /repo

build_aur() {
  local pkg="$1"
  su - aurbuilder -c "cd /tmp/aurbuild && git clone --depth 1 https://aur.archlinux.org/${pkg}.git ${pkg} && cd ${pkg}"
  local build_dir="/tmp/aurbuild/${pkg}"
  mapfile -t pgp_keys < <(sed -n '/validpgpkeys/,/)/p' "$build_dir/PKGBUILD" | grep -Eo '[A-Fa-f0-9]{40}' | sort -u || true)
  if (( ${#pgp_keys[@]} )); then
    su - aurbuilder -c "gpg --keyserver hkps://keyserver.ubuntu.com --recv-keys ${pgp_keys[*]}"
  fi
  su - aurbuilder -c "cd '$build_dir' && makepkg --syncdeps --noconfirm"
  find "$build_dir" -maxdepth 1 -name '*.pkg.tar.zst' -exec cp {} /repo/ \;
}

build_aur libpamac-aur
pacman -U --noconfirm /repo/libpamac-aur-*.pkg.tar.zst
build_aur pamac-aur
build_aur ferdium
build_aur bibata-cursor-theme

# Create the local AUR repository used by both online and offline installs.
install -d /repo/offline-repo/aur
cp /repo/libpamac-aur-*.pkg.tar.zst /repo/pamac-aur-*.pkg.tar.zst /repo/ferdium-*.pkg.tar.zst /repo/bibata-cursor-theme-*.pkg.tar.zst /repo/offline-repo/aur/
repo-add /repo/offline-repo/aur/central-arch-aur.db.tar.gz /repo/offline-repo/aur/*.pkg.tar.zst

# Resolve and download the complete target package set, including dependencies.
cat >/repo/build-pacman.conf <<'EOF'
[options]
Architecture = auto
SigLevel = Required DatabaseOptional
LocalFileSigLevel = Optional
[core]
Include = /etc/pacman.d/mirrorlist
[extra]
Include = /etc/pacman.d/mirrorlist
[central-arch-aur]
SigLevel = Optional TrustAll
Server = file:///repo/offline-repo/aur
EOF
mapfile -t target_packages < <(grep -Ev '^[[:space:]]*(#|$)' /repo/arch/airootfs/usr/share/central-arch/installed-packages.x86_64)
pacman -Syw --noconfirm --cachedir /repo/offline-cache --config /repo/build-pacman.conf "${target_packages[@]}"

# Build a file:// mirror with the official core/extra sync databases and every
# package archive in the repository that owns it. No network is needed later.
for repository in core extra; do
  install -d "/repo/offline-repo/${repository}/os/x86_64"
  cp "/var/lib/pacman/sync/${repository}.db" "/repo/offline-repo/${repository}/os/x86_64/"
  [[ ! -f "/var/lib/pacman/sync/${repository}.db.sig" ]] || cp "/var/lib/pacman/sync/${repository}.db.sig" "/repo/offline-repo/${repository}/os/x86_64/"
done

shopt -s nullglob
for package_file in /repo/offline-cache/*.pkg.tar.*; do
  [[ "$package_file" == *.sig ]] && continue
  package_name="$(pacman -Qp "$package_file" | awk '{print $1}')"
  package_repo="$(pacman -Si "$package_name" | awk -F ' : ' '/^Repository/{print $2; exit}')"
  case "$package_repo" in
    core|extra) destination="/repo/offline-repo/${package_repo}/os/x86_64" ;;
    central-arch-aur) destination="/repo/offline-repo/aur" ;;
    *) echo "Unknown repository '$package_repo' for $package_name" >&2; exit 1 ;;
  esac
  cp "$package_file" "$destination/"
  [[ ! -f "${package_file}.sig" ]] || cp "${package_file}.sig" "$destination/"
done

# Ensure every requested package is represented by an archive in the offline mirror.
for package in "${target_packages[@]}"; do
  pacman -Si "$package" >/dev/null
done
echo "AUR packages built and complete offline package mirror staged."
