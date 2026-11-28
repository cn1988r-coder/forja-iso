#!/usr/bin/env bash
set -Eeuo pipefail
python3 - <<'PY'
from pathlib import Path
import json

root = Path(".")
live_packages = [x.strip() for x in (root / "arch/packages.x86_64").read_text().splitlines() if x.strip() and not x.lstrip().startswith("#")]
target_packages = [x.strip() for x in (root / "arch/airootfs/usr/share/central-arch/installed-packages.x86_64").read_text().splitlines() if x.strip() and not x.lstrip().startswith("#")]
assert len(live_packages) == len(set(live_packages)), "Duplicate live ISO packages"
assert len(target_packages) == len(set(target_packages)), "Duplicate installed-system packages"
assert "archinstall" in live_packages, "Official Archinstall is missing from the live ISO"
assert {"base", "linux-lts", "linux-lts-headers", "linux-firmware", "grub", "btrfs-progs"} <= set(target_packages)
assert {"xfce4-panel", "xfwm4", "xfdesktop", "xfce4-notifyd", "xfce4-clipman-plugin", "lightdm", "firefox", "pamac-aur", "ferdium"} <= set(target_packages)
assert not ({"calamares", "calamares-git", "papirus-folders"} & set(live_packages + target_packages)), "Legacy Calamares/Papirus build dependency remains"
for mode in ("online", "offline"):
    config = json.loads((root / f"arch/airootfs/usr/share/central-arch/archinstall-{mode}.json").read_text())
    assert config["script"] == "guided"
    assert config["offline"] is (mode == "offline")
    assert config["kernels"] == ["linux-lts"]
    assert config["bootloader"] == "grub-install"
    assert set(target_packages) - {"base", "linux-lts", "linux-firmware", "mkinitcpio"} <= set(config["packages"]), f"{mode} config omits target packages"
    assert {"NetworkManager", "bluetooth", "lightdm"} <= set(config["services"])
    assert len(config["custom_commands"]) >= 2
offline = json.loads((root / "arch/airootfs/usr/share/central-arch/archinstall-offline.json").read_text())
assert offline["no_pkg_lookups"] is True, "Offline mode must disable online package lookups"
launcher = (root / "arch/airootfs/usr/local/bin/start-install").read_text()
assert "mount --bind" in launcher and "archinstall --config" in launcher and "archinstall --offline --config" in launcher
assert "file:///run/archinstall-repo/$repo/os/$arch" in launcher
pacman = (root / "arch/airootfs/etc/pacman.conf").read_text()
assert "[central-arch-aur]" in pacman and "file:///run/archinstall-repo/aur" in pacman
build_aur = (root / "scripts/build-aur-packages.sh").read_text()
assert "pacman -Syw" in build_aur and "offline-repo" in build_aur and "central-arch-aur.db" in build_aur
build_iso = (root / "scripts/build-iso.sh").read_text()
assert "mkarchiso" in build_iso and "OFFLINE_REPO" in build_iso
assert "calamares" not in build_iso.lower()
customize = (root / "arch/airootfs/root/customize_airootfs.sh").read_text()
assert "start-install" in customize and "enable lightdm" not in customize
print("Archinstall online/offline configuration checks passed.")
PY
bash -n arch/airootfs/usr/local/bin/start-install
bash -n arch/airootfs/root/customize_airootfs.sh
bash -n scripts/build-aur-packages.sh
bash -n scripts/build-iso.sh
