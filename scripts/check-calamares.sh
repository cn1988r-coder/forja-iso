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
assert {"pacstrap.conf", "mkinitcpio.conf", "venom-desktop.conf"} <= instance_configs, "Missing shellprocess instance configs"
instance_ids = {item["id"] for item in instances}
assert {"pacstrap", "mkinitcpio", "venom-desktop"} <= instance_ids, "Missing shellprocess instance ids"
assert settings.get("branding") == "venom", "Calamares branding must be venom"

sequence = settings.get("sequence", [])
assert len(sequence) == 3, "Expected show, exec, show phases"
shown = sequence[0].get("show", [])
executed = sequence[1].get("exec", [])
finished = sequence[2].get("show", [])
assert {"welcome", "locale", "keyboard", "partition", "users", "summary"} <= set(shown)
# Wizard order matches the Venom installer screenshot (Dec 5, 2026):
# Bem-vindo, Teclado, Idioma do sistema, Particionamento, Usuário, Resumo.
assert shown.index("keyboard") < shown.index("locale"), "Keyboard page must come before the locale page, as in the Venom installer"
required = {
    "partition", "mount", "shellprocess@pacstrap", "machineid", "locale",
    "keyboard", "localecfg", "fstab", "users", "shellprocess@venom-desktop", "networkcfg",
    "displaymanager", "hwclock", "services-systemd",
    "shellprocess@mkinitcpio", "bootloader", "umount"
}
assert required <= set(executed), f"Missing installer steps: {sorted(required - set(executed))}"
# Exec order matters for the Venom desktop: pacstrap seeds the target's
# /etc/skel BEFORE `users` creates the user, and venom-desktop applies the
# config to the user's home AFTER `users` creates it.
assert executed.index("shellprocess@pacstrap") < executed.index("users") < executed.index("shellprocess@venom-desktop"), "pacstrap must run before users, venom-desktop after users"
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

manifest = root / "arch/airootfs/usr/share/venom/installed-packages.x86_64"
packages = [line.strip() for line in manifest.read_text().splitlines() if line.strip() and not line.lstrip().startswith("#")]
assert {"base", "linux-lts", "linux-firmware", "intel-ucode", "amd-ucode", "mkinitcpio", "btrfs-progs", "grub", "efibootmgr", "xorg-server", "mesa", "xfce4-panel", "xfwm4", "xfdesktop", "xfce4-session", "thunar", "xfce4-terminal", "xfce4-docklike-plugin", "xfce4-whiskermenu-plugin", "xfce4-clipman-plugin", "xfce4-pulseaudio-plugin", "thunar-media-tags-plugin", "thunar-shares-plugin"} <= set(packages), "Installed manifest is missing base system or XFCE packages"
assert not any("plank" in p or "brave" in p or "ashyterm" in p for p in packages), "Installed manifest must not contain Plank, Brave or ashyterm"
assert {"firefox", "shelly"} <= set(packages), "Installed manifest must include Firefox (browser) and Shelly (store)"
assert "calamares" not in packages and "calamares-git" not in packages, "Calamares is a live-ISO-only package"
assert {"ferdium"}.isdisjoint(packages), "Ferdium must be appended from the generated ISO repository"
assert not any("pamac" in pkg for pkg in packages), "Pamac was removed: Shelly is the only store"
assert {"papirus-folders", "bibata-cursor-theme"} <= set(packages), "Installed system is missing Papirus folders or Bibata cursor"
assert "xfce4" not in packages and "xfce4-goodies" not in packages, "Installed manifest must use explicit packages, not interactive groups"
assert not any(p.startswith("mate-") for p in packages), "Installed manifest must not contain MATE packages"
assert not ({"mate", "caja", "marco", "pluma", "eom", "atril", "engrampa", "mozo"} & set(packages)), "Installed manifest must not contain MATE applications"
assert "dconf" not in packages, "dconf was only used for MATE defaults"
assert len(packages) == len(set(packages)), "Installed package manifest contains duplicates"

live_pacman = (root / "arch/airootfs/etc/pacman.conf").read_text()
assert "[venom-aur]" in live_pacman, "Live pacman config is missing the AUR repository section"
assert "Server = file:///usr/share/venom/repo" in live_pacman, "Live AUR repository path is incorrect"
assert "[customrepo]" not in live_pacman, "Stale/mismatched AUR repository name remains"
assert "[central-arch-aur]" not in live_pacman, "Stale Central Arch repository name remains"

build_script = (root / "scripts/build-iso.sh").read_text()
assert 'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"' in build_script and 'ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"' in build_script, "ISO builder must load the repository-root Arch profile and Calamares configuration"
assert 'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"' in build_script, "ISO outputs and work directory must remain under scripts/"
assert "central-arch" not in build_script and "Central Arch" not in build_script, "Stale Central Arch name remains in the build script"
assert "mate-" not in build_script and "org.mate" not in build_script and "mate-tune" not in build_script, "MATE code remains in the build script"
generated_packages = re.search(r'cat >> "\$PROFILE/packages\.x86_64" <<\'EOF\'\n(.*?)\nEOF', build_script, re.S)
assert generated_packages is not None, "ISO builder must declare its additional live packages"
generated_package_names = {line.strip() for line in generated_packages.group(1).splitlines() if line.strip() and not line.lstrip().startswith("#")}
assert not ({"xorg-apps", "mate", "mate-extra", "brisk-menu", "xfce4", "xfce4-goodies"} & generated_package_names), "CI package installation must use explicit available package names, not interactive groups or unavailable packages"
assert not any(p.startswith("mate-") for p in generated_package_names), "Generated live packages must not contain MATE packages"
assert {"xfce4-panel", "xfwm4", "xfdesktop", "xfce4-session", "thunar", "xfce4-terminal", "firefox", "shelly", "xfce4-docklike-plugin", "xfce4-whiskermenu-plugin", "xfce4-clipman-plugin", "xfce4-pulseaudio-plugin", "thunar-media-tags-plugin", "thunar-shares-plugin"} <= generated_package_names, "Generated live packages are missing XFCE, Firefox or Shelly"
assert not any("plank" in p or "brave" in p or "ashyterm" in p for p in generated_package_names), "Generated live packages must not contain Plank, Brave or ashyterm"
assert 'repo-add -n "${REPO_SRC}/venom-aur.db.tar.gz" "${aur_packages[@]}"' in build_script, "Build must generate a database matching the live repository name"
assert "file:///repo" in build_script and "[venom-aur]" in build_script, "mkarchiso repository name/path mismatch"
assert "/usr/share/venom/repo" in build_script, "AUR packages must be embedded for the live installer"
assert "installed-packages.x86_64" in build_script and "ferdium" in build_script, "AUR applications must be installed into the target system"
assert "pamac" not in build_script.lower(), "Pamac must not be built or installed (Shelly is the only store)"

pacstrap_script = (root / "arch/airootfs/usr/local/bin/venom-pacstrap").read_text()
assert 'pacstrap -K -C /etc/pacman.conf "$target_root"' in pacstrap_script, "pacstrap must use the live ISO repository configuration"
assert 'install -D -m 0644 "$clean_pacman_conf" "$target_root/etc/pacman.conf"' in pacstrap_script, "Installed system must receive the clean official-repository configuration"
assert "central-arch" not in pacstrap_script, "Stale Central Arch name remains in venom-pacstrap"
# Full-distro install, not a bare Arch install: pacstrap installs the whole
# 68-package manifest (base + XFCE + Thunar + Firefox + Shelly + LightDM +
# GRUB + Btrfs + Timeshift + cronie), and the target is branded Venom OS in GRUB.
assert 'GRUB_DISTRIBUTOR="Venom OS"' in pacstrap_script, "Installed GRUB must be branded Venom OS"
assert 'packages_file="/usr/share/venom/installed-packages.x86_64"' in pacstrap_script, "pacstrap must install from the Venom OS manifest, not just base"
assert len(packages) == 68, "Installed-packages manifest must contain the full 68-package distro set (66 + intel/amd-ucode)"
assert {"timeshift", "cronie"} <= set(packages), "Installed system is missing Timeshift or cronie (snapshot scheduling)"
assert "fastfetch" in packages, "Installed system is missing fastfetch"
pacstrap_conf_text = (modules_dir / "pacstrap.conf").read_text()
assert "/usr/local/bin/venom-pacstrap" in pacstrap_conf_text, "Calamares pacstrap step must call venom-pacstrap"
clean_pacman = (root / "arch/pacman.conf").read_text()
assert "[venom-aur]" not in clean_pacman, "Clean target pacman.conf must not keep the live local AUR repo"
assert "[core]" in clean_pacman and "[extra]" in clean_pacman, "Clean target pacman.conf must use the official Arch repos"
# Always LTS kernel: the installed system and the live ISO run linux-lts
# (with headers); the regular linux package must never be installed, and
# pacman.conf must ignore it so it can never slip in on an update.
# LTS-to-LTS migration is automatic: pacman -Syu moves the linux-lts
# package itself to the new LTS branch.
assert "linux-lts" in packages and "linux-lts-headers" in packages, "Installed system must run the LTS kernel (linux-lts)"
assert "linux" not in set(packages), "Regular linux kernel must never be in the installed manifest (LTS only)"
assert "IgnorePkg = linux" in clean_pacman, "pacman.conf must ignore the regular linux package so the system always stays on LTS"
assert "IgnorePkg = linux" in live_pacman, "Live pacman.conf must ignore the regular linux package too (LTS only)"

# --- Venom app repository: separate terminal commands, not pacman -Syu ---
# System updates are Arch-only: the main pacman.conf must NOT include
# [venom]. The Venom repo lives in its own config, used only by the
# venom-update / venom-install terminal commands. The live ISO must NOT
# point at it either (it uses the local [venom-aur] repo).
assert "[venom]" not in clean_pacman, "Main pacman.conf must stay Arch-only: the Venom repo is a separate command, not part of pacman -Syu"
assert "[venom]" not in live_pacman, "Live pacman.conf must not point at the remote Venom repo (it uses the local [venom-aur] repo)"
venom_conf = (root / "arch/airootfs/etc/pacman-venom.conf").read_text()
assert "[venom]" in venom_conf, "Separate Venom pacman config is missing the [venom] section"
assert "Server = https://raw.githubusercontent.com/cn1988r-coder/forja-updates-/main/x86_64" in venom_conf, "Venom repo must point at forja-updates-"
assert "SigLevel = Optional TrustAll" in venom_conf, "Venom repo packages are unsigned (Optional TrustAll)"
assert venom_conf.index("[core]") < venom_conf.index("[extra]") < venom_conf.index("[venom]"), "Official Arch repos must come before [venom] in the Venom config too, so Arch wins ties"
for cmd in ("venom-update", "venom-install", "venom-check", "venom"):
    cmd_path = root / f"arch/airootfs/usr/local/bin/{cmd}"
    assert cmd_path.exists(), f"Venom repo command {cmd} is missing"
    cmd_text = cmd_path.read_text()
    assert 'CONFIG="/etc/pacman-venom.conf"' in cmd_text, f"{cmd} must use the separate Venom pacman config"
    assert '"$CONFIG"' in cmd_text, f"{cmd} must pass its own config to pacman"
    profiledef_text = (root / "arch/profiledef.sh").read_text()
    assert f'["/usr/local/bin/{cmd}"]="0:0:755"' in profiledef_text, f"profiledef must mark {cmd} executable"
    cmd_calls = [line for line in cmd_text.splitlines() if "pacman " in line and not line.strip().startswith("#")]
    assert not any("-Syu" in line for line in cmd_calls), f"{cmd} must never run a full system upgrade"
venom_text = (root / "arch/airootfs/usr/local/bin/venom").read_text()
assert "Quer instalar? [s/n]" in venom_text, "The easy `venom` command must ask before installing"
check_text = (root / "arch/airootfs/usr/local/bin/venom-check").read_text()
assert "--noconfirm" not in check_text, "venom-check must never install anything"
assert "venom-update" in check_text, "venom-check must point to venom-update for installing"
update_text = (root / "arch/airootfs/usr/local/bin/venom-update").read_text()
assert '"venom"' in update_text, "venom-update must filter updates to the venom repo only"
pacman_calls = [line for line in update_text.splitlines() if "pacman " in line and not line.strip().startswith("#")]
assert not any("-Syu" in line for line in pacman_calls), "venom-update must never run a full system upgrade"
install_text = (root / "arch/airootfs/usr/local/bin/venom-install").read_text()
assert "não está no repositório Venom" in install_text, "venom-install must refuse packages that are not in the Venom repo"
assert "pacman-venom.conf" in pacstrap_script, "venom-pacstrap must copy the Venom repo config into the installed system"
assert "venom-update" in pacstrap_script and "venom-install" in pacstrap_script and "venom-check" in pacstrap_script and "venom" in pacstrap_script, "venom-pacstrap must copy the Venom repo commands into the installed system"

# --- Venom OS identity (os-release) ---
# The installed system must identify as Venom OS, not Arch Linux:
# os-release comes from the Arch `filesystem` package. venom-pacstrap
# writes it into the target, and a pacman hook keeps it after
# `filesystem` updates. The live ISO identifies as Venom too.
os_release_script = root / "arch/airootfs/usr/local/bin/venom-os-release"
assert os_release_script.exists(), "venom-os-release script is missing"
os_release_text = os_release_script.read_text()
assert 'NAME="Venom OS"' in os_release_text, "os-release must name Venom OS"
assert 'PRETTY_NAME="Venom OS"' in os_release_text, "os-release PRETTY_NAME must be Venom OS"
assert "ID=venom" in os_release_text, "os-release ID must be venom"
assert "ID_LIKE=arch" in os_release_text, "os-release must declare ID_LIKE=arch (Arch-based)"
assert '/usr/local/bin/venom-os-release "$target_root"' in pacstrap_script, "venom-pacstrap must write the Venom os-release into the installed system"
assert "venom-os-release.hook" in pacstrap_script, "venom-pacstrap must copy the os-release hook into the installed system"
hook_path = root / "arch/airootfs/usr/share/libalpm/hooks/venom-os-release.hook"
assert hook_path.exists(), "os-release pacman hook is missing"
hook_text = hook_path.read_text()
assert "Target = filesystem" in hook_text, "os-release hook must trigger on the filesystem package"
assert "When = PostTransaction" in hook_text, "os-release hook must run after the transaction"
assert "Exec = /usr/local/bin/venom-os-release" in hook_text, "os-release hook must run venom-os-release"
assert '["/usr/local/bin/venom-os-release"]="0:0:755"' in (root / "arch/profiledef.sh").read_text(), "profiledef must mark venom-os-release executable"
customize_text = (root / "arch/airootfs/root/customize_airootfs.sh").read_text()
build_text = (root / "scripts/build-iso.sh").read_text()
for text, where in ((customize_text, "customize_airootfs.sh"), (build_text, "build-iso.sh")):
    assert "/usr/local/bin/venom-os-release" in text, f"Live system must identify as Venom OS in {where}"

# --- Lock: the installer can only install Venom, never bare Arch ---
# The only package-installing step is shellprocess@pacstrap (venom-pacstrap);
# Calamares' own package installer (`packages`) and the squashfs unpacker
# (`unpack`) are not in the sequence and their module configs do not exist.
assert not (modules_dir / "packages.conf").exists(), "Calamares packages module config must not exist (it would install bare Arch)"
assert not (modules_dir / "unpack.conf").exists(), "Calamares unpack module config must not exist"
assert "pacstrap" not in set(executed), "A bare pacstrap module must never be in the exec sequence (only shellprocess@pacstrap)"
assert "packages" not in set(executed) and "unpack" not in set(executed), "packages/unpack modules must never be in the exec sequence"
# venom-pacstrap refuses to run if the manifest is not the full Venom set.
assert "Refusing to install: manifest is missing" in pacstrap_script, "venom-pacstrap must refuse a manifest that is not the full Venom set"
for required in ("base", "linux-lts", "xfce4-panel", "firefox", "shelly", "lightdm", "grub", "timeshift"):
    assert required in pacstrap_script, f"venom-pacstrap lock must require {required} in the manifest"
# venom-pacstrap refuses to run if the Venom desktop config is missing from
# the live ISO, so the installed system can never come out stock-looking.
assert "Refusing to install: live /etc/skel/" in pacstrap_script, "venom-pacstrap must refuse to install without the Venom desktop config"
# venom-apply-desktop refuses to continue if the target skel is incomplete.
apply_text = (root / "arch/airootfs/usr/local/bin/venom-apply-desktop").read_text()
assert "Refusing to continue: target /etc/skel/" in apply_text, "venom-apply-desktop must refuse an incomplete target skel"

aur_builder = (root / "scripts/build-aur-packages.sh").read_text()
for package in ("ferdium", "papirus-folders", "python-clickgen", "bibata-cursor-theme", "calamares", "shelly", "grub-btrfs-git", "ckbcomp"):
    assert f"build_aur {package}" in aur_builder, f"AUR build is missing {package}"

iso_packages = [line.strip() for line in (root / "arch/packages.x86_64").read_text().splitlines() if line.strip() and not line.lstrip().startswith("#")]
assert not ({"papirus-folders", "bibata-cursor-theme", "calamares", "shelly", "grub-btrfs-git", "ckbcomp"} & set(iso_packages)), "AUR packages are appended dynamically by build-iso.sh; do not duplicate them in packages.x86_64"
assert "calamares" not in iso_packages, "Calamares is appended dynamically by build-iso.sh"
assert "xfce4" not in iso_packages and "xfce4-goodies" not in iso_packages, "Package groups cause interactive selection in CI"
assert not any(p.startswith("mate-") for p in iso_packages), "Live ISO package list must not contain MATE packages"
assert not ({"mate", "caja", "marco", "pluma", "eom", "atril", "engrampa", "mozo", "dconf"} & set(iso_packages)), "Live ISO package list must not contain MATE applications"
assert {"linux-firmware", "xorg-server", "mesa", "xfce4-panel", "xfwm4", "xfdesktop", "xfce4-session", "thunar", "xfce4-terminal", "firefox", "arch-install-scripts", "xfce4-docklike-plugin", "xfce4-whiskermenu-plugin", "xfce4-clipman-plugin", "xfce4-pulseaudio-plugin", "thunar-media-tags-plugin", "thunar-shares-plugin"} <= set(iso_packages), "Live ISO is missing firmware, the graphical stack, XFCE or Firefox"
assert "linux-lts" in iso_packages and "linux-lts-headers" in iso_packages, "Live ISO must run the LTS kernel (linux-lts)"
assert "linux" not in set(iso_packages), "Regular linux kernel must never be in the live ISO package list (LTS only)"
assert "linux" not in generated_package_names, "Regular linux kernel must never be appended to the live ISO packages (LTS only)"
assert not any("plank" in p or "brave" in p or "ashyterm" in p for p in iso_packages), "Live ISO package list must not contain Plank, Brave or ashyterm"
assert {"mkinitcpio-nfs-utils", "nbd", "curl", "gnupg", "openssl", "pv"} <= set(iso_packages), "Archiso PXE hooks are missing their official runtime dependencies"
assert len(iso_packages) == len(set(iso_packages)), "ISO package list contains duplicates"

# No MATE panel layout: XFCE uses its stock panel. The old layout file must be gone.
assert not (root / "arch/airootfs/usr/share/mate-panel/layouts/central-modern.layout").exists(), "MATE panel layout was not removed"
assert not (root / "arch/airootfs/usr/share/mate-panel").exists(), "MATE panel directory was not removed"
assert not (root / "arch/airootfs/etc/xdg/autostart/mate-panel-central.desktop").exists(), "Do not start a second panel through autostart"

customize = (root / "arch/airootfs/root/customize_airootfs.sh").read_text()
assert "Materia-dark" in customize and "Papirus-Dark" in customize and "Noto Sans" in customize, "XFCE/GTK defaults are missing from customize_airootfs.sh"
assert "xsettings.xml" in customize, "XFCE xfconf defaults are missing from customize_airootfs.sh"
# Live session in Portuguese (Brazil): installer UI in pt-BR, Calamares
# guesses the br keyboard layout, console keymap br-abnt2. build-iso.sh
# rewrites customize_airootfs.sh from a heredoc at build time, so the same
# lines must be in the build script too.
for text, where in ((customize, "customize_airootfs.sh"), (build_script, "build-iso.sh")):
    assert "pt_BR.UTF-8" in text and "LANG=pt_BR.UTF-8" in text, f"Live pt-BR locale is missing from {where}"
    assert "KEYMAP=br-abnt2" in text, f"Live console keymap br-abnt2 is missing from {where}"
    # Brazilian-only: every other UTF-8 locale line is commented out before
    # pt_BR is enabled, so no other language is installed on the live ISO.
    assert "s/^[^#].*UTF-8/#&/" in text, f"Live ISO must disable all non-Brazilian locales in {where}"
    assert "en_US" not in text, f"No other locale (en_US) may be enabled in {where}"

# --- Brazilian keyboard (Calamares) ---
# Live X keyboard is Brazilian ABNT2 (layout br, variant abnt2, model abnt2),
# copied from Venom's own stable branch; the Calamares keyboard module
# guesses "br" from the pt_BR live locale (guessLayout).
keyboard_conf = yaml.safe_load((root / "calamares/modules/keyboard.conf").read_text())
assert keyboard_conf.get("guessLayout") is True, "Calamares keyboard module must guess the layout from the locale"
assert keyboard_conf.get("xOrgConfFileName") == "/etc/X11/xorg.conf.d/00-keyboard.conf", "Calamares keyboard module must write the standard X11 keyboard file"
xkb_conf = (root / "arch/airootfs/etc/X11/xorg.conf.d/00-keyboard.conf").read_text()
assert '"XkbLayout" "br"' in xkb_conf and '"XkbVariant" "abnt2"' in xkb_conf and '"XkbModel" "abnt2"' in xkb_conf, "Live X keyboard must be Brazilian ABNT2 (br/abnt2/abnt2)"
assert "org/mate" not in customize and "Marco" not in customize and "dconf" not in customize and "mate-panel" not in customize, "MATE configuration remains in customize_airootfs.sh"

assert 'aur_packages=("${REPO_SRC}"/*.pkg.tar.zst)' in build_script, "Repository assembly must include split/debug package artifacts"
assert 'pacman -Qp "$package_file" | awk \'{print $1}\'' in build_script, "AUR artifacts must be validated by package metadata"
required_block = re.search(r"required_packages=\(\s*(.*?)\s*\)", build_script, re.S)
assert required_block is not None, "Build script must declare the required AUR package list"
required_names = set(re.findall(r"[A-Za-z0-9@._+-]+", required_block.group(1)))
assert required_names == {"ferdium", "papirus-folders", "bibata-cursor-theme", "calamares", "shelly", "grub-btrfs-git", "ckbcomp"}, "Build script required AUR package list is incomplete or unexpected"
assert "ckbcomp" in build_script, "ckbcomp (Calamares keyboard preview) must be appended to the live ISO packages"
assert "!= 6" not in build_script, "Do not assume every AUR build emits exactly one package"

# --- Weak-laptop tuning (Dell, 12 GB RAM, 128 GB SSD) ---
# CPU microcode for Intel (his Dell) and AMD (other machines), so GRUB loads
# it at boot via grub-mkconfig; weekly TRIM for the small SSD; a swap file
# preselected in the installer as an out-of-memory safety net.
assert {"intel-ucode", "amd-ucode"} <= set(iso_packages), "Live ISO is missing CPU microcode (intel/amd-ucode)"
partition_cfg = yaml.safe_load((modules_dir / "partition.conf").read_text())
assert partition_cfg.get("initialSwapChoice") == "file", "Installer must preselect a swap file for the weak laptop"
services_cfg = yaml.safe_load((modules_dir / "services-systemd.conf").read_text())
service_names = {unit.get("name") for unit in services_cfg.get("units", [])}
assert "fstrim.timer" in service_names, "Weekly SSD TRIM (fstrim.timer) must be enabled"

# --- Timeshift snapshots (Btrfs) + grub-btrfs rollback ---
# The installed system must be able to snapshot itself and boot into a
# snapshot from GRUB if an update breaks it. Recovery files live in the
# live ISO and are copied into the target by venom-apply-desktop; the
# services are enabled by the Calamares services-systemd step, which runs
# after venom-desktop in the exec sequence.
recovery_script = root / "arch/airootfs/usr/local/lib/venom/configure-recovery"
assert recovery_script.exists(), "Timeshift first-boot setup script is missing"
recovery_text = recovery_script.read_text()
assert '"schedule_weekly": "true"' in recovery_text, "Timeshift weekly snapshots are not enabled"
assert '"schedule_daily": "true"' in recovery_text, "Timeshift daily snapshots are not enabled"
assert '"count_weekly": "2"' in recovery_text, "Timeshift weekly rotation (keep 2, small SSD) is not configured"
assert '"count_daily": "3"' in recovery_text, "Timeshift daily rotation (keep 3, small SSD) is not configured"
assert '"count_boot": "3"' in recovery_text, "Timeshift boot rotation (keep 3, small SSD) is not configured"
assert "timeshift --create" in recovery_text, "First snapshot is not created at first boot"
assert (root / "arch/airootfs/etc/systemd/system/venom-recovery-setup.service").exists(), "First-boot recovery service is missing"
assert (root / "arch/airootfs/etc/systemd/system/grub-btrfsd.service.d/override.conf").exists(), "grub-btrfsd override is missing"
services_text = (root / "calamares/modules/services-systemd.conf").read_text()
for service in ("cronie.service", "grub-btrfsd.service", "venom-recovery-setup.service"):
    assert service in services_text, f"Calamares does not enable {service} on the installed system"
apply_desktop = (root / "arch/airootfs/usr/local/bin/venom-apply-desktop").read_text()
assert "configure-recovery" in apply_desktop and "venom-recovery-setup.service" in apply_desktop, "venom-apply-desktop does not copy the recovery files into the installed system"
assert {"timeshift", "cronie"} <= set(iso_packages), "Live ISO is missing Timeshift or cronie"
assert "fastfetch" in iso_packages, "Live ISO is missing fastfetch"
assert "grub-btrfs-git" in build_script, "grub-btrfs-git must be installed into the target system"

# --- Fastfetch (Venom system info) ---
# Config + V logo copied from the Venom stable branch; fastfetch is an
# official Arch package. The config must reach the installed user's home,
# so venom-pacstrap and venom-apply-desktop copy .config/fastfetch too.
ff_config = root / "arch/airootfs/etc/skel/.config/fastfetch/config.jsonc"
ff_logo = root / "arch/airootfs/etc/skel/.config/fastfetch/logo.txt"
assert ff_config.exists() and ff_logo.exists(), "Fastfetch config or logo is missing from /etc/skel"
assert "#2588ff" in ff_config.read_text(), "Fastfetch theme colour (Venom blue #2588ff) is missing"
assert "fastfetch" in apply_desktop, "venom-apply-desktop does not copy .config/fastfetch into the installed system"
assert ".config/fastfetch" in pacstrap_script, "venom-pacstrap does not seed .config/fastfetch into the target /etc/skel"

# --- Venom XFCE bottom bar, desktop icons and Thunar actions (skel) ---
# Authored fresh for Venom; no BigCommunity files were copied.
panel_path = root / "arch/airootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml"
assert panel_path.exists(), "Venom XFCE panel config is missing"
panel = panel_path.read_text(encoding="utf-8")
assert 'value="p=8' in panel, "Panel must be at the bottom (p=8)"
assert '<property name="size" type="uint" value="40"/>' in panel, "Panel must be 40px"
assert '<property name="length" type="uint" value="100"/>' in panel, "Panel must be full width"
for plugin in ("whiskermenu", "docklike", "launcher", "separator", "notification-plugin", "systray", "pulseaudio", "power-manager-plugin", "clipman", "clock", "showdesktop"):
    assert f'value="{plugin}"' in panel, f"Panel is missing plugin {plugin}"
assert 'value="%R"' in panel, "Clock must use 24h format (%R)"
assert "com.shellyorg.shelly.desktop" in panel, "Whisker favorites must include Shelly (com.shellyorg.shelly.desktop), not Pamac"
assert "ferdium.desktop" in panel, "Whisker favorites must include Ferdium (WhatsApp and other chats)"
# Organized Whisker menu (not the jumbled defaults): fixed size, one clean
# line per favorite, no "Recently Used" page, search top / categories left /
# commands bottom, categories sorted, no hover-switching.
for prop, val in (("menu-width", "480"), ("menu-height", "560"), ("menu-opacity", "100"),
                  ("recent-items-max", "0"), ("view-mode", "1"), ("default-category", "0"),
                  ("launcher-icon-size", "3"), ("category-icon-size", "1")):
    assert f'<property name="{prop}" type="int" value="{val}"/>' in panel, f"Whisker menu must set {prop}={val}"
for prop in ("launcher-show-name", "category-show-name", "sort-categories",
             "show-command-settings", "show-command-lockscreen", "show-command-logout",
             "show-command-shutdown", "show-button-icon"):
    assert f'<property name="{prop}" type="bool" value="true"/>' in panel, f"Whisker menu must set {prop}=true"
for prop in ("launcher-show-description", "hover-switch-category", "favorites-in-recent",
             "position-search-alternate", "position-commands-alternate",
             "position-categories-alternate", "position-categories-horizontal",
             "position-profile-alternate", "stay-on-focus-out",
             "show-command-switchuser", "show-command-restart"):
    assert f'<property name="{prop}" type="bool" value="false"/>' in panel, f"Whisker menu must set {prop}=false"
docklike = (root / "arch/airootfs/etc/skel/.config/xfce4/panel/docklike-2.rc").read_text()
assert "ferdium" in docklike, "Docklike Taskbar must pin Ferdium"
assert 'value="shelly.desktop"' not in panel, "Whisker favorites must use the real Shelly desktop file com.shellyorg.shelly.desktop, not shelly.desktop"
assert "pamac" not in panel.lower(), "Whisker favorites must not include Pamac"
for forbidden in ("brave", "ashyterm", "plank", "comm-menu", "forja", "bigcommunity", "big-comm"):
    assert forbidden not in panel.lower(), f"Panel config must not contain {forbidden}"

docklike_path = root / "arch/airootfs/etc/skel/.config/xfce4/panel/docklike-2.rc"
assert docklike_path.exists(), "Docklike pinned-apps config is missing"
docklike = docklike_path.read_text(encoding="utf-8")
assert "pinned=thunar;firefox;xfce4-terminal" in docklike, "Docklike must pin thunar;firefox;xfce4-terminal"
assert "brave" not in docklike and "ashyterm" not in docklike, "Docklike must not pin Brave or ashyterm"

desktop_path = root / "arch/airootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml"
assert desktop_path.exists(), "Venom desktop-icons config is missing"
desktop = desktop_path.read_text(encoding="utf-8")
assert 'name="show-home" type="bool" value="true"' in desktop, "Desktop must show the Home icon"
assert 'name="show-trash" type="bool" value="true"' in desktop, "Desktop must show the Trash icon"
assert "venom" in desktop.lower(), "Desktop config must use Venom branding"
assert "forja" not in desktop.lower(), "Desktop config must not contain the old distro name"

uca_path = root / "arch/airootfs/etc/skel/.config/Thunar/uca.xml"
assert uca_path.exists(), "Thunar custom actions are missing"
uca = uca_path.read_text(encoding="utf-8")
assert "xfce4-terminal --working-directory=%f" in uca, "Thunar must offer Open Terminal Here with xfce4-terminal"
assert "sudo thunar %f" in uca, "Thunar must offer Open as root with sudo thunar"
assert "ashyterm" not in uca and "mystiq" not in uca, "Thunar actions must not need BigCommunity-only apps"

# The live-user setup must copy the skel panel/desktop/Thunar config.
assert "xfce4-panel.xml" in build_script and "docklike-2.rc" in build_script and "xfce4-desktop.xml" in build_script and "uca.xml" in build_script, "build-iso.sh must copy the skel panel/desktop/Thunar config to the live user"
assert "xfce4" in customize and "Thunar" in customize, "customize_airootfs.sh must copy the skel XFCE/Thunar config to an existing live user"

# --- Calamares, checked explicitly (not assumed from the old project) ---
displaymanager = yaml.safe_load((modules_dir / "displaymanager.conf").read_text())
assert displaymanager.get("displaymanagers") == ["lightdm"], "Calamares displaymanager must be lightdm"
bootloader = yaml.safe_load((modules_dir / "bootloader.conf").read_text())
assert bootloader.get("efiBootLoader") == "grub", "Calamares must install GRUB for UEFI"
assert bootloader.get("grubInstall") == "grub-install", "Calamares must use grub-install"
assert bootloader.get("installEFIFallback") is True, "Calamares must install the EFI fallback bootloader"
locale_cfg = yaml.safe_load((modules_dir / "locale.conf").read_text())
assert locale_cfg.get("region") == "America" and locale_cfg.get("zone") == "Sao_Paulo", "Calamares default timezone must be America/Sao_Paulo"
services = yaml.safe_load((modules_dir / "services-systemd.conf").read_text())
service_names = {unit["name"] for unit in services.get("units", [])}
assert {"NetworkManager.service", "bluetooth.service", "lightdm.service"} <= service_names, "Calamares must enable NetworkManager, bluetooth and lightdm"
assert all(unit.get("action") == "enable" for unit in services.get("units", [])), "Calamares services must be enabled"
assert "calamares" in aur_builder, "Calamares must be built from the AUR"
assert "calamares" not in packages, "Calamares is live-ISO-only and must not be in the installed-packages manifest"

# --- Installed system must get the Venom desktop, not stock XFCE ---
# Step 1: venom-pacstrap seeds the target's /etc/skel (before `users`).
assert 'for item in .config/xfce4 .config/Thunar .config/gtk-3.0' in pacstrap_script, "venom-pacstrap must list the XFCE, Thunar and GTK skel config to copy"
assert 'cp -a "/etc/skel/$item" "$target_root/etc/skel/$item"' in pacstrap_script, "venom-pacstrap must copy the live skel config into the target's /etc/skel"

# Step 2: venom-desktop runs after `users` and applies the config to the
# created user's home. Its config must run from the live env (dontChroot)
# with the target root, because the script lives on the live ISO only.
venom_desktop = yaml.safe_load((modules_dir / "venom-desktop.conf").read_text())
assert venom_desktop.get("dontChroot") is True, "venom-desktop must run from the live environment (dontChroot)"
venom_desktop_cmds = [step.get("command", "") for step in venom_desktop.get("script", [])]
assert any('/usr/local/bin/venom-apply-desktop' in cmd and '"${ROOT}"' in cmd for cmd in venom_desktop_cmds), "venom-desktop must call venom-apply-desktop with ${ROOT}"

apply_path = root / "arch/airootfs/usr/local/bin/venom-apply-desktop"
assert apply_path.exists(), "venom-apply-desktop script is missing from the live airootfs"
apply_script = apply_path.read_text(encoding="utf-8")
assert ".config/xfce4" in apply_script and ".config/Thunar" in apply_script and ".config/gtk-3.0" in apply_script, "venom-apply-desktop must copy the XFCE, Thunar and GTK skel config"
assert '"$target_root"/home/*' in apply_script, "venom-apply-desktop must iterate the target's user homes"
assert "uid < 1000" in apply_script, "venom-apply-desktop must only apply the desktop to regular users (UID >= 1000)"
assert "chown -R" in apply_script, "venom-apply-desktop must fix ownership of the copied config"
assert "/etc/skel" in apply_script, "venom-apply-desktop must seed the target's /etc/skel as a fallback"

# There is only one settings.conf now (calamares/settings.conf); the old
# duplicate at arch/airootfs/etc/calamares/settings.conf was removed Dec 5,
# 2026 — build-iso.sh installs the repo copy into the ISO, so the duplicate
# was dead weight that could drift.
assert not (root / "arch/airootfs/etc/calamares/settings.conf").exists(), "Duplicate airootfs Calamares settings.conf must stay removed"

# --- Calamares branding: Venom OS logo (from Carlos's installer screenshot) ---
branding_path = root / "calamares/branding/venom/branding.desc"
assert branding_path.exists(), "Venom Calamares branding is missing"
branding = yaml.safe_load(branding_path.read_text())
assert branding.get("componentName") == "venom", "Branding componentName must be venom"
assert branding.get("productName") == "Venom OS", "Branding productName must be Venom OS"
assert branding.get("productLogo") == "venom-logo.png", "Branding must use the Venom sidebar logo"
assert branding.get("productIcon") == "venom-icon.png", "Branding must use the Venom snake icon"
for logo_file in ("venom-logo.png", "venom-icon.png"):
    logo_path = root / "calamares/branding/venom" / logo_file
    assert logo_path.exists() and logo_path.stat().st_size > 0, f"Branding logo file {logo_file} is missing"
# The logos travel in the repo as base64 text (the GitHub push cannot carry
# binaries); the workflows decode them before the check runs. The encoded
# copy must match the real PNG byte for byte, so the ISO always gets the
# exact logo.
import base64 as _b64
for logo_file in ("venom-logo.png", "venom-icon.png"):
    b64_path = root / "calamares/branding/venom" / (logo_file + ".b64")
    assert b64_path.exists(), f"Encoded logo {b64_path} is missing"
    assert _b64.b64decode(b64_path.read_text()) == (root / "calamares/branding/venom" / logo_file).read_bytes(), f"Encoded logo {logo_file}.b64 does not match {logo_file}"
for workflow_file in (".github/workflows/build-iso.yml", ".github/workflows/static-checks.yml"):
    workflow_text = (root / workflow_file).read_text()
    assert "base64 -d calamares/branding/venom/venom-logo.png.b64" in workflow_text, f"{workflow_file} must decode the Venom logo before the check"
    assert "base64 -d calamares/branding/venom/venom-icon.png.b64" in workflow_text, f"{workflow_file} must decode the Venom icon before the check"
assert "productWallpaper" not in branding, "Branding must not reference a wallpaper file that does not exist"
assert "calamares/branding" in build_script, "build-iso.sh must copy the Calamares branding into the live ISO"

# The new script must be executable in the ISO image.
profiledef = (root / "arch/profiledef.sh").read_text()
assert '["/usr/local/bin/venom-apply-desktop"]="0:0:755"' in profiledef, "profiledef must mark venom-apply-desktop executable"

# --- 24-hour download link: both delivery paths must expire in 24h ---
# GitHub artifact (retention-days: 1) and the public bashupload link
# (X-Expiration-Seconds: 86400). The checksum must go into the artifact
# folder too, so the artifact really contains ISO + checksum.
build_workflow = (root / ".github/workflows/build-iso.yml").read_text()
assert "retention-days: 1" in build_workflow, "GitHub artifact must expire after 1 day"
assert "X-Expiration-Seconds: 86400" in build_workflow, "Public link must expire after 86400 seconds (24h)"
assert "name: venom-iso" in build_workflow, "Artifact must be named venom-iso"
assert "tee scripts/out/SHA256SUMS" in build_workflow, "Checksum must be written into scripts/out so it goes into the artifact"
assert "https://bashupload.app" in build_workflow, "Public link must upload to bashupload.app"
assert "--retry" in build_workflow and "--max-time" in build_workflow, "Public link upload must retry and have a max time so it cannot hang forever"

print("Package, XFCE, Firefox, Shelly, Calamares configuration and AUR repository checks passed.")
PY
bash -n arch/airootfs/usr/local/bin/venom-pacstrap
bash -n arch/airootfs/usr/local/bin/venom-apply-desktop
bash -n arch/airootfs/root/customize_airootfs.sh
bash -n scripts/build-aur-packages.sh
bash -n scripts/build-iso.sh
