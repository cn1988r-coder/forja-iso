#!/usr/bin/env bash
set -Eeuo pipefail
mkdir -p /tmp/aurbuild /repo /repo/offline-cache
if ! id aurbuilder >/dev/null 2>&1; then useradd -m aurbuilder; fi
printf 'aurbuilder ALL=(ALL) NOPASSWD: ALL\n' >/etc/sudoers.d/aurbuilder
chmod 440 /etc/sudoers.d/aurbuilder
chown -R aurbuilder:aurbuilder /tmp/aurbuild

build_aur() {
  local pkg="$1"
  su - aurbuilder -c "cd /tmp/aurbuild && git clone --depth 1 https://aur.archlinux.org/${pkg}.git ${pkg}"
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

# Publish the AUR packages in a local repository.
install -d /repo/offline-repo/aur
cp /repo/libpamac-aur-*.pkg.tar.zst /repo/pamac-aur-*.pkg.tar.zst /repo/ferdium-*.pkg.tar.zst /repo/bibata-cursor-theme-*.pkg.tar.zst /repo/offline-repo/aur/
repo-add /repo/offline-repo/aur/central-arch-aur.db.tar.gz /repo/offline-repo/aur/*.pkg.tar.zst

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

# Expand package groups (notably base) before downloading the complete closure.
mapfile -t requested_packages < <(grep -Ev '^[[:space:]]*(#|$)' /repo/arch/airootfs/usr/share/central-arch/installed-packages.x86_64)
resolved_packages=()
for package in "${requested_packages[@]}"; do
  if pacman --config /repo/build-pacman.conf -Si "$package" >/dev/null 2>&1; then
    resolved_packages+=("$package")
  else
    mapfile -t group_members < <(pacman --config /repo/build-pacman.conf -Sgq "$package" 2>/dev/null || true)
    if (( ${#group_members[@]} == 0 )); then
      echo "Package or group not found in official/AUR repositories: $package" >&2
      exit 1
    fi
    resolved_packages+=("${group_members[@]}")
  fi
done
mapfile -t resolved_packages < <(printf '%s\n' "${resolved_packages[@]}" | sort -u)
pacman -Syw --noconfirm --cachedir /repo/offline-cache --config /repo/build-pacman.conf "${resolved_packages[@]}"

# Stage the exact official sync databases and every downloaded package archive.
for repository in core extra; do
  install -d "/repo/offline-repo/${repository}/os/x86_64"
  cp "/var/lib/pacman/sync/${repository}.db" "/repo/offline-repo/${repository}/os/x86_64/"
  [[ ! -f "/var/lib/pacman/sync/${repository}.db.sig" ]] || cp "/var/lib/pacman/sync/${repository}.db.sig" "/repo/offline-repo/${repository}/os/x86_64/"
done

shopt -s nullglob
for package_file in /repo/offline-cache/*.pkg.tar.*; do
  [[ "$package_file" == *.sig ]] && continue
  package_name="$(pacman -Qp "$package_file" | awk '{print $1}')"
  package_repo="$(pacman --config /repo/build-pacman.conf -Si "$package_name" | awk -F ' : ' '/^Repository/{print $2; exit}')"
  case "$package_repo" in
    core|extra) destination="/repo/offline-repo/${package_repo}/os/x86_64" ;;
    central-arch-aur) destination="/repo/offline-repo/aur" ;;
    *) echo "Unknown repository '$package_repo' for $package_name" >&2; exit 1 ;;
  esac
  cp "$package_file" "$destination/"
  [[ ! -f "${package_file}.sig" ]] || cp "${package_file}.sig" "$destination/"
done

# Fail the build if any requested package archive is absent from the staged repo.
for package in "${resolved_packages[@]}"; do
  pacman --config /repo/build-pacman.conf -Si "$package" >/dev/null
  if ! find /repo/offline-repo -type f -name "${package}-*.pkg.tar.*" -print -quit | grep -q .; then
    echo "Offline ISO is missing the package archive for: $package" >&2
    exit 1
  fi
done
for repository in core extra; do
  test -s "/repo/offline-repo/${repository}/os/x86_64/${repository}.db"
done
test -s /repo/offline-repo/aur/central-arch-aur.db
echo "AUR builds and offline package mirror staging completed."
