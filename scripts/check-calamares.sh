#!/usr/bin/env bash
set -Eeuo pipefail
python3 - <<'PY'
from pathlib import Path
import re
import yaml

root = Path(".")
settings_path = root / "calamares/settings.conf"
settings = yaml.safe_load(settings_path.read_text(encoding="utf-8"))
assert settings.get("modules-search") == ["local"], "Calamares must use the installed local modules"

instances = settings.get("instances", [])
instance_configs = {item["config"] for item in instances}
assert {"pacstrap.conf", "mkinitcpio.conf"} <= instance_configs, "Missing shellprocess instance configs"

sequence = settings.get("sequence", [])
assert len(sequence) == 3, "Expected show, exec, show phases"
shown = sequence[0].get("show", [])
executed = sequence[1].get("exec", [])
finished = sequence[2].get("show", [])
assert {"welcome", "locale", "keyboard", "partition", "users", "summary"} <= set(shown)
required = {
    "partition", "mount", "shellprocess@pacstrap", "machineid", "locale",
    "keyboard", "localecfg", "fstab", "users", "networkcfg",
    "displaymanager", "hwclock", "services-systemd",
    "shellprocess@mkinitcpio", "bootloader", "umount"
}
assert required <= set(executed), f"Missing installer steps: {sorted(required - set(executed))}"
assert finished == ["finished"], "Missing final page"
assert not ({"unpack", "packages", "services", "initramfs"} & set(executed)), "Found invalid/unused legacy module names"

modules_dir = root / "calamares/modules"
for path in modules_dir.glob("*.conf"):
    yaml.safe_load(path.read_text(encoding="utf-8"))

partition = yaml.safe_load((modules_dir / "partition.conf").read_text())
assert partition.get("defaultFileSystemType") == "btrfs", "Btrfs must be the default filesystem"
assert partition.get("availableFileSystemTypes") == ["btrfs"], "Only Btrfs is supported by the configured root subvolume boot options"
mount = yaml.safe_load((modules_dir / "mount.conf").read_text())
subvolumes = {entry["subvolume"] for entry in mount.get("btrfsSubvolumes", [])}
assert {"/@", "/@home", "/@cache", "/@log"} <= subvolumes, "Required Btrfs subvolumes are missing"

pacstrap = yaml.safe_load((modules_dir / "pacstrap.conf").read_text())
assert pacstrap.get("dontChroot") is True, "pacstrap must run from the live environment"
mkinitcpio = yaml.safe_load((modules_dir / "mkinitcpio.conf").read_text())
assert mkinitcpio.get("dontChroot") is False, "mkinitcpio must run inside the installed target"

manifest = root / "arch/airootfs/usr/share/central-arch/installed-packages.x86_64"
packages = [line.strip() for line in manifest.read_text().splitlines() if line.strip() and not line.lstrip().startswith("#")]
assert {"base", "linux-lts", "linux-firmware", "mkinitcpio", "btrfs-progs", "grub", "efibootmgr", "xorg-server", "mesa", "mate-applets"} <= set(packages)
assert "calamares" not in packages and "calamares-git" not in packages, "Calamares is a live-ISO-only package"
assert {"libpamac-aur", "pamac-aur", "ferdium"}.isdisjoint(packages), "Pamac and Ferdium must be appended from the generated ISO repository"
assert {"papirus-folders", "bibata-cursor-theme"} <= set(packages), "Installed system is missing Papirus folders or Bibata cursor"
assert "xfce4" not in packages and "xfce4-goodies" not in packages, "Installed manifest must use explicit packages, not interactive groups"
assert len(packages) == len(set(packages)), "Installed package manifest contains duplicates"

live_pacman = (root / "arch/airootfs/etc/pacman.conf").read_text()
assert "[central-arch-aur]" in live_pacman, "Live pacman config is missing the AUR repository section"
assert "Server = file:///usr/share/central-arch/repo" in live_pacman, "Live AUR repository path is incorrect"
assert "[customrepo]" not in live_pacman, "Stale/mismatched AUR repository name remains"

build_script = (root / "scripts/build-iso.sh").read_text()
assert 'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"' in build_script and 'ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"' in build_script, "ISO builder must load the repository-root Arch profile and Calamares configuration"
assert 'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"' in build_script, "ISO outputs and work directory must remain under scripts/"
generated_packages = re.search(r'cat >> "\$PROFILE/packages\.x86_64" <<\'EOF\'\n(.*?)\nEOF', build_script, re.S)
assert generated_packages is not None, "ISO builder must declare its additional live packages"
generated_package_names = {line.strip() for line in generated_packages.group(1).splitlines() if line.strip() and not line.lstrip().startswith("#")}
assert not ({"xorg-apps", "mate", "mate-extra", "brisk-menu"} & generated_package_names), "CI package installation must use explicit available package names, not interactive groups or unavailable packages"
assert 'repo-add -n "${REPO_SRC}/central-arch-aur.db.tar.gz" "${aur_packages[@]}"' in build_script, "Build must generate a database matching the live repository name"
assert "file:///repo" in build_script and "[central-arch-aur]" in build_script, "mkarchiso repository name/path mismatch"
assert "/usr/share/central-arch/repo" in build_script, "AUR packages must be embedded for the live installer"
assert "installed-packages.x86_64" in build_script and "pamac-aur" in build_script and "ferdium" in build_script, "AUR applications must be installed into the target system"

pacstrap_script = (root / "arch/airootfs/usr/local/bin/central-arch-pacstrap").read_text()
assert 'pacstrap -K -C /etc/pacman.conf "$target_root"' in pacstrap_script, "pacstrap must use the live ISO repository configuration"
assert 'install -D -m 0644 "$clean_pacman_conf" "$target_root/etc/pacman.conf"' in pacstrap_script, "Installed system must receive the clean official-repository configuration"

aur_builder = (root / "scripts/build-aur-packages.sh").read_text()
for package in ("libpamac-aur", "pamac-aur", "ferdium", "papirus-folders", "python-clickgen", "bibata-cursor-theme", "calamares"):
    assert f"build_aur {package}" in aur_builder, f"AUR build is missing {package}"

iso_packages = [line.strip() for line in (root / "arch/packages.x86_64").read_text().splitlines() if line.strip() and not line.lstrip().startswith("#")]
assert not ({"papirus-folders", "bibata-cursor-theme", "calamares"} & set(iso_packages)), "AUR packages are appended dynamically by build-iso.sh; do not duplicate them in packages.x86_64"
assert "calamares" not in iso_packages, "Calamares is appended dynamically by build-iso.sh"
assert "xfce4" not in iso_packages and "xfce4-goodies" not in iso_packages, "Package groups cause interactive selection in CI"
assert {"linux-firmware", "xorg-server", "mesa", "mate-applets", "arch-install-scripts"} <= set(iso_packages), "Live ISO is missing firmware or the graphical stack"
assert {"mkinitcpio-nfs-utils", "nbd", "curl", "gnupg", "openssl", "pv"} <= set(iso_packages), "Archiso PXE hooks are missing their official runtime dependencies"
assert len(iso_packages) == len(set(iso_packages)), "ISO package list contains duplicates"

layout_path = root / "arch/airootfs/usr/share/mate-panel/layouts/central-modern.layout"
layout = layout_path.read_text(encoding="utf-8")
assert "[Toplevel bottom]" in layout and "orientation=bottom" in layout and "size=40" in layout
assert "MateMenuAppletFactory::MateMenuApplet" in layout
assert "WnckletFactory::WindowListApplet" in layout
assert "ClockAppletFactory::ClockApplet" in layout
assert "NotificationAreaAppletFactory::NotificationArea" in layout
assert "panel-right-stick=true" in layout, "Clock and system tray must be anchored to the right"
assert "[Toplevel top]" not in layout, "The desktop must use one bottom panel"
assert not (root / "arch/airootfs/etc/xdg/autostart/mate-panel-central.desktop").exists(), "Do not start a second panel through autostart"

assert 'aur_packages=("${REPO_SRC}"/*.pkg.tar.zst)' in build_script, "Repository assembly must include split/debug package artifacts"
assert 'pacman -Qp "$package_file" | awk \'{print $1}\'' in build_script, "AUR artifacts must be validated by package metadata"
required_block = re.search(r"required_packages=\(\s*(.*?)\s*\)", build_script, re.S)
assert required_block is not None, "Build script must declare the required AUR package list"
required_names = set(re.findall(r"[A-Za-z0-9@._+-]+", required_block.group(1)))
assert required_names == {"libpamac-aur", "pamac-aur", "ferdium", "papirus-folders", "bibata-cursor-theme", "calamares"}, "Build script required AUR package list is incomplete or unexpected"
assert "!= 6" not in build_script, "Do not assume every AUR build emits exactly one package"

print("Package, MATE layout, Calamares configuration and AUR repository checks passed.")
PY
bash -n arch/airootfs/usr/local/bin/central-arch-pacstrap
bash -n arch/airootfs/root/customize_airootfs.sh
bash -n scripts/build-aur-packages.sh
bash -n scripts/build-iso.sh
