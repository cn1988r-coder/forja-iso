#!/usr/bin/env bash
# Static checks for the Venom OS ISO profile (Endeavour-based layout).
# Run from the repository root: bash scripts/check-calamares.sh
# The profile root IS the repo root (flat layout): profiledef.sh,
# packages.x86_64, pacman.conf, airootfs/, syslinux/, efiboot/,
# calamares/, scripts/, .github/.
set -Eeuo pipefail
python3 - <<'PY'
from pathlib import Path
import re
import xml.etree.ElementTree as ET
import yaml

root = Path(".")

# --- NO ENDEAVOUR: nothing from EndeavourOS may appear anywhere ---
# Carlos, Dec 5, 2026: no welcome/start screen, no logos, no names, no
# GRUB theme — only Venom OS identity. This scan covers every text file
# in the profile (layout, manifests, Calamares config, boot config,
# scripts, workflows). Excluded, with reason:
#   * README.md — documentation, not the profile (its layout paragraph
#     no longer credits the base distribution).
#   * scripts/check-calamares.sh — this file itself (its grep patterns
#     name the forbidden strings).
#   * *.b64 / *.png — base64-encoded / binary images, not text; the
#     forbidden substring could appear in encoded data by chance.
#   * .git, scripts/work, scripts/out — version control / build output,
#     not the profile.
_forbidden = re.compile(r"endeavour|eos[-_]", re.IGNORECASE)
_excluded = {"README.md", "scripts/check-calamares.sh"}
for _path in sorted(root.rglob("*")):
    if not _path.is_file():
        continue
    if ".git" in _path.parts or "work" in _path.parts or "out" in _path.parts:
        continue
    _rel = _path.relative_to(root).as_posix()
    if _rel in _excluded or _path.suffix in {".b64", ".png"}:
        continue
    _text = _path.read_text(encoding="utf-8", errors="ignore")
    assert not _forbidden.search(_text), f"Endeavour reference found in {_rel}"
    assert "dracut" not in _text.lower(), f"dracut reference found in {_rel} (Venom uses mkinitcpio, not dracut)"
    assert "endeavour" not in _rel.lower() and "eos-" not in _rel.lower(), f"Endeavour filename in the profile: {_rel}"
    assert "dracut" not in _rel.lower(), f"dracut filename in the profile: {_rel}"
    assert "splash.png" not in _rel.lower(), f"Boot splash image in the profile: {_rel} (Venom has no branded boot image yet)"

# --- NO FERDIUM: Venom Mensagens replaces it, no duplicated apps ---
# Carlos, Dec 8, 2026: "tira o Ferdium, fica só o Venom Mensagens" —
# the old messaging app must not be built, staged, installed, pinned
# or referenced anywhere in the profile. Same scan shape as the
# Endeavour scan above, but README.md is NOT excluded here (it no
# longer mentions the app either). Excluded, with reason:
#   * scripts/check-calamares.sh — this file itself (its grep
#     patterns name the forbidden string).
#   * *.b64 / *.png — base64-encoded / binary images, not text; the
#     forbidden substring could appear in encoded data by chance.
#   * .git, scripts/work, scripts/out — version control / build
#     output, not the profile.
_no_ferdium = re.compile(r"ferdium", re.IGNORECASE)
for _path in sorted(root.rglob("*")):
    if not _path.is_file():
        continue
    if ".git" in _path.parts or "work" in _path.parts or "out" in _path.parts:
        continue
    _rel = _path.relative_to(root).as_posix()
    if _rel == "scripts/check-calamares.sh" or _path.suffix in {".b64", ".png"}:
        continue
    _text = _path.read_text(encoding="utf-8", errors="ignore")
    assert not _no_ferdium.search(_text), f"Ferdium reference found in {_rel} (Venom Mensagens replaced it)"
    assert "ferdium" not in _rel.lower(), f"Ferdium filename in the profile: {_rel}"

# --- NO venom-mensagens 1.0-1: the rejected skinned build stays out ---
# Carlos rejected 1.0-1 (it forced a Venom skin over the stock
# WhatsApp/Telegram pages) and removed it himself; 1.0-2 (stock
# services, no skin, links open inside the app) replaced it. The old
# version's filename and sha256 must not be referenced anywhere in
# the profile. The needles are assembled in pieces so this check does
# not itself contain them. Same scan shape as the Ferdium scan above.
# Excluded from the content scan, with reason:
#   * scripts/check-calamares.sh — this file itself.
#   * *.b64 / *.png contents — base64-encoded / binary data, not
#     text (filenames are still checked for every file).
#   * .git, scripts/work, scripts/out — version control / build
#     output, not the profile.
_old_mensagens_name = "venom-mensagens-" + "1.0" + "-1"
_old_mensagens_sha = "11fa5338a5d9b498ccb9fbe2bf992ccc10e7a1e6" + "d97c5bb290302893e1215b3f"
assert not (root / "scripts" / (_old_mensagens_name + "-any.pkg.tar.zst.b64")).exists(), "The rejected venom-mensagens 1.0-1 package transport must not be staged in the profile"
for _path in sorted(root.rglob("*")):
    if not _path.is_file():
        continue
    if ".git" in _path.parts or "work" in _path.parts or "out" in _path.parts:
        continue
    _rel = _path.relative_to(root).as_posix()
    assert _old_mensagens_name not in _rel, f"Rejected venom-mensagens 1.0-1 filename in the profile: {_rel}"
    if _rel == "scripts/check-calamares.sh" or _path.suffix in {".b64", ".png"}:
        continue
    _text = _path.read_text(encoding="utf-8", errors="ignore")
    assert _old_mensagens_name not in _text, f"Rejected venom-mensagens 1.0-1 reference found in {_rel} (1.0-2 replaced it)"
    assert _old_mensagens_sha not in _text, f"Rejected venom-mensagens 1.0-1 sha256 found in {_rel} (1.0-2 replaced it)"

# The EOS repo and keyring must not be configured anywhere.
for _conf in ("pacman.conf", "airootfs/etc/pacman.conf", "airootfs/etc/pacman-venom.conf", "airootfs/usr/share/venom/pacman.conf"):
    _text = (root / _conf).read_text()
    assert "[endeavouros]" not in _text, f"[endeavouros] repo must not be in {_conf}"
    assert "endeavouros-mirrorlist" not in _text, f"EOS mirrorlist must not be in {_conf}"
    assert "endeavouros-keyring" not in _text, f"EOS keyring must not be in {_conf}"

# --- Calamares: upstream Calamares, Venom's own config ---
# Never the EOS Calamares fork, its data/eos config, its eos_* modules,
# or its branding dir: calamares/ holds only Venom's modules and the
# venom branding. (Carlos, Dec 5, 2026.)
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
# Only Venom's modules: no eos_* module from the EOS Calamares fork.
_module_names = {p.stem for p in modules_dir.glob("*.conf")}
assert _module_names == {"bootloader", "displaymanager", "keyboard", "locale", "mkinitcpio", "mount", "pacstrap", "partition", "services-systemd", "users", "venom-desktop"}, f"Unexpected Calamares modules: {sorted(_module_names)}"
assert not any(name.startswith("eos") for name in _module_names), "EOS Calamares modules must not be in the profile"
_branding_dirs = {p.name for p in (root / "calamares/branding").iterdir() if p.is_dir()}
assert _branding_dirs == {"venom"}, f"Calamares branding must be venom only, found: {sorted(_branding_dirs)}"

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

# --- Profile identity (profiledef.sh) ---
profiledef_text = (root / "profiledef.sh").read_text()
assert 'iso_name="venom"' in profiledef_text, "profiledef iso_name must be venom"
assert 'iso_label="VENOM_' in profiledef_text, "profiledef iso_label must be VENOM_..."
assert 'iso_publisher="Venom OS"' in profiledef_text, "profiledef iso_publisher must be Venom OS"
assert 'iso_application="Venom OS Live ISO"' in profiledef_text, "profiledef iso_application must be Venom OS Live ISO"
assert "bootmodes=('bios.syslinux' 'uefi.systemd-boot')" in profiledef_text, "profiledef must boot BIOS (syslinux) and UEFI (systemd-boot)"
assert "'-comp' 'zstd'" in profiledef_text, "profiledef must compress the live image with zstd"
for _perm in ('["/etc/shadow"]="0:0:400"', '["/root"]="0:0:750"', '["/root/customize_airootfs.sh"]="0:0:755"'):
    assert _perm in profiledef_text, f"profiledef is missing file permission {_perm}"
assert '["/etc/gshadow"]' not in profiledef_text, "profiledef must not list /etc/gshadow (no such file in airootfs)"
assert '["/etc/sudoers.d"]' not in profiledef_text, "profiledef must not list /etc/sudoers.d (no such dir in airootfs)"

# --- Live boot: the initramfs must carry the archiso hooks, or the ISO drops to
# emergency mode ("You are in emergency mode") because nothing can mount the live
# system. mkarchiso copies airootfs BEFORE pacstrap installs the kernel, so this
# drop-in is what makes the kernel's mkinitcpio include the archiso hooks.
# (Run #110 booted into emergency mode exactly because this file was missing.)
_archiso_conf = root / "airootfs/etc/mkinitcpio.conf.d/archiso.conf"
assert _archiso_conf.exists(), "Live airootfs is missing etc/mkinitcpio.conf.d/archiso.conf (initramfs would have no archiso hook)"
_archiso_conf_text = _archiso_conf.read_text()
assert "archiso" in _archiso_conf_text and "archiso_loop_mnt" in _archiso_conf_text, "archiso.conf HOOKS must include archiso and archiso_loop_mnt"
# The live root account must be unlocked (stock archiso behaviour), otherwise the
# emergency shell cannot open a console ("Cannot open access to console, the root
# account is locked"). The installed system's shadow is written by Calamares, so
# this only affects the live session.
_shadow = root / "airootfs/etc/shadow"
assert _shadow.exists(), "Live airootfs is missing etc/shadow (live root would be locked)"
assert _shadow.read_text().splitlines()[0].startswith("root::"), "Live etc/shadow must have root unlocked (empty password field)"

# --- Boot: syslinux + systemd-boot entries must boot the LTS kernel ---
syslinux_dir = root / "syslinux"
for _cfg in ("syslinux.cfg", "archiso_head.cfg", "archiso_sys.cfg", "archiso_sys-linux.cfg", "archiso_tail.cfg", "archiso_pxe.cfg", "archiso_pxe-linux.cfg"):
    assert (syslinux_dir / _cfg).exists(), f"syslinux boot config {_cfg} is missing"
head = (syslinux_dir / "archiso_head.cfg").read_text()
assert "MENU TITLE Venom OS" in head, "Boot menu title must be Venom OS"
assert "MENU BACKGROUND" not in head, "Boot menu must not reference a background image (no branded boot image yet)"
sys_linux = (syslinux_dir / "archiso_sys-linux.cfg").read_text()
assert "vmlinuz-linux-lts" in sys_linux and "initramfs-linux-lts.img" in sys_linux, "syslinux entries must boot the LTS kernel"
assert not re.search(r"vmlinuz-linux(?!-lts)", sys_linux), "syslinux entries must never reference the regular linux kernel"
assert "initramfs-linux.img" not in sys_linux, "syslinux entries must never reference the regular initramfs"
assert "Venom OS" in sys_linux, "syslinux menu labels must say Venom OS"
pxe_linux = (syslinux_dir / "archiso_pxe-linux.cfg").read_text()
assert "vmlinuz-linux-lts" in pxe_linux and "initramfs-linux-lts.img" in pxe_linux, "PXE entries must boot the LTS kernel too"
assert not re.search(r"vmlinuz-linux(?!-lts)", pxe_linux), "PXE entries must never reference the regular linux kernel"
efiboot_entries = root / "efiboot/loader/entries"
assert (root / "efiboot/loader/loader.conf").read_text().splitlines()[0] == "default venom-x86_64-linux.conf", "systemd-boot must default to the Venom LTS entry"
for _entry in ("venom-x86_64-linux.conf", "venom-x86_64-linux-fallback.conf"):
    _entry_text = (efiboot_entries / _entry).read_text()
    assert "vmlinuz-linux-lts" in _entry_text and "initramfs-linux-lts.img" in _entry_text, f"UEFI entry {_entry} must boot the LTS kernel"
    assert not re.search(r"vmlinuz-linux(?!-lts)", _entry_text), f"UEFI entry {_entry} must never reference the regular linux kernel"
    assert "Venom OS" in _entry_text, f"UEFI entry {_entry} must be titled Venom OS"
assert "memtest86x64.efi" in (efiboot_entries / "venom-x86_64-memtest86+.conf").read_text(), "UEFI memtest entry is missing"

manifest = root / "airootfs/usr/share/venom/installed-packages.x86_64"
packages = [line.strip() for line in manifest.read_text().splitlines() if line.strip() and not line.lstrip().startswith("#")]
assert {"base", "linux-lts", "linux-firmware", "intel-ucode", "amd-ucode", "mkinitcpio", "btrfs-progs", "grub", "efibootmgr", "xorg-server", "mesa", "xfce4-panel", "xfwm4", "xfdesktop", "xfce4-session", "thunar", "xfce4-terminal", "xfce4-docklike-plugin", "xfce4-whiskermenu-plugin", "xfce4-clipman-plugin", "xfce4-pulseaudio-plugin", "thunar-media-tags-plugin", "thunar-shares-plugin"} <= set(packages), "Installed manifest is missing base system or XFCE packages"
assert not any("plank" in p or "brave" in p or "ashyterm" in p for p in packages), "Installed manifest must not contain Plank, Brave or ashyterm"
assert {"firefox", "shelly"} <= set(packages), "Installed manifest must include Firefox (browser) and Shelly (store)"
assert "calamares" not in packages and "calamares-git" not in packages, "Calamares is a live-ISO-only package"
assert {"venom-mensagens"}.isdisjoint(packages), "Venom Mensagens must be appended from the generated ISO repository"
assert not any("pamac" in pkg for pkg in packages), "Pamac was removed: Shelly is the only store"
assert "snapd" not in packages, "Snap was removed: the store uses Flatpak and Arch Linux only, no Snap"
assert {"papirus-folders", "bibata-cursor-theme"} <= set(packages), "Installed system is missing Papirus folders or Bibata cursor"
# BigCommunity icon theme (Carlos approved, Dec 6, 2026): bigicons-papient
# (dark variant bigicons-papient-dark) is the icon theme, built on top of
# papirus-icon-theme, which must stay installed as its base.
assert {"bigicons-papient", "papirus-icon-theme"} <= set(packages), "Installed system is missing the BigCommunity icon theme (bigicons-papient) or its Papirus base"
assert "xfce4" not in packages and "xfce4-goodies" not in packages, "Installed manifest must use explicit packages, not interactive groups"
assert not any(p.startswith("mate-") for p in packages), "Installed manifest must not contain MATE packages"
assert not ({"mate", "caja", "marco", "pluma", "eom", "atril", "engrampa", "mozo"} & set(packages)), "Installed manifest must not contain MATE applications"
assert "dconf" not in packages, "dconf was only used for MATE defaults"
assert len(packages) == len(set(packages)), "Installed package manifest contains duplicates"

# pacman configs: live (airootfs), profile (mkarchiso), clean installed.
live_pacman = (root / "airootfs/etc/pacman.conf").read_text()
assert "[venom-aur]" in live_pacman, "Live pacman config is missing the AUR repository section"
assert "Server = file:///usr/share/venom/repo" in live_pacman, "Live AUR repository path is incorrect"
assert "[customrepo]" not in live_pacman, "Stale/mismatched AUR repository name remains"
assert "[central-arch-aur]" not in live_pacman, "Stale Central Arch repository name remains"
profile_pacman = (root / "pacman.conf").read_text()
assert "[venom-aur]" not in profile_pacman, "Profile pacman.conf must not hardcode the local AUR repo (build-iso.sh appends it at build time)"
assert "IgnorePkg = linux" in profile_pacman, "Profile pacman.conf must ignore the regular linux package (LTS only)"
assert "[core]" in profile_pacman and "[extra]" in profile_pacman, "Profile pacman.conf must use the official Arch repos"
assert "[venom]" not in profile_pacman, "Profile pacman.conf must stay Arch-only"
clean_pacman = (root / "airootfs/usr/share/venom/pacman.conf").read_text()
assert "[venom-aur]" not in clean_pacman, "Clean target pacman.conf must not keep the live local AUR repo"
assert "[core]" in clean_pacman and "[extra]" in clean_pacman, "Clean target pacman.conf must use the official Arch repos"

build_script = (root / "scripts/build-iso.sh").read_text()
assert 'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"' in build_script and 'ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"' in build_script, "ISO builder must load the repository-root profile and Calamares configuration"
assert 'SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"' in build_script, "ISO outputs and work directory must remain under scripts/"
assert "central-arch" not in build_script and "Central Arch" not in build_script, "Stale Central Arch name remains in the build script"
assert "releng" not in build_script, "The old Arch profile's releng base is gone: the profile is the repo root, no base is copied underneath"
assert "mate-" not in build_script and "org.mate" not in build_script and "mate-tune" not in build_script, "MATE code remains in the build script"
# The profile's customize_airootfs.sh is the single source of truth: the
# builder must NOT rewrite it from a heredoc (the old Arch profile did,
# and the two copies drifted).
assert 'cat > "$PROFILE/airootfs/root/customize_airootfs.sh" <<' not in build_script, "build-iso.sh must not rewrite customize_airootfs.sh from a heredoc"
assert "customize_airootfs.sh\" <<'EOF'" not in build_script, "build-iso.sh must not rewrite customize_airootfs.sh from a heredoc"
generated_packages = re.search(r'cat >> "\$PROFILE/packages\.x86_64" <<\'EOF\'\n(.*?)\nEOF', build_script, re.S)
assert generated_packages is not None, "ISO builder must declare its additional live packages"
generated_package_names = {line.strip() for line in generated_packages.group(1).splitlines() if line.strip() and not line.lstrip().startswith("#")}
# packages.x86_64 is already the complete static live list, so the
# builder appends ONLY the AUR packages (built locally in /repo).
assert generated_package_names == {"papirus-folders", "bibata-cursor-theme", "bigicons-papient", "calamares", "shelly", "grub-btrfs-git", "ckbcomp"}, f"Generated live packages must be exactly the AUR set, found: {sorted(generated_package_names)}"
assert not any(p.startswith("mate-") for p in generated_package_names), "Generated live packages must not contain MATE packages"
assert not any("plank" in p or "brave" in p or "ashyterm" in p for p in generated_package_names), "Generated live packages must not contain Plank, Brave or ashyterm"
assert 'repo-add -n "${REPO_SRC}/venom-aur.db.tar.gz" "${aur_packages[@]}"' in build_script, "Build must generate a database matching the live repository name"
assert "file:///repo" in build_script and "[venom-aur]" in build_script, "mkarchiso repository name/path mismatch"
assert "/usr/share/venom/repo" in build_script, "AUR packages must be embedded for the live installer"
assert "installed-packages.x86_64" in build_script and "venom-mensagens" in build_script, "AUR applications must be installed into the target system"
installed_append = re.search(r'cat >> "\$PROFILE/airootfs/usr/share/venom/installed-packages\.x86_64" <<\'EOF\'\n(.*?)\nEOF', build_script, re.S)
assert installed_append is not None, "ISO builder must declare its additional installed-system packages"
installed_append_names = {line.strip() for line in installed_append.group(1).splitlines() if line.strip() and not line.lstrip().startswith("#")}
# The builder appends ONLY the repository packages the source manifest
# deliberately leaves out: grub-btrfs-git and Venom's own
# venom-mensagens (a fresh install must already come with it — Carlos,
# Dec 8, 2026). Its repo-only dependency (electron) resolves from
# [extra] at pacstrap time and is NOT a manifest entry.
assert installed_append_names == {"grub-btrfs-git", "venom-mensagens"}, f"Generated installed packages must be exactly grub-btrfs-git and venom-mensagens, found: {sorted(installed_append_names)}"
assert "pamac" not in build_script.lower(), "Pamac must not be built or installed (Shelly is the only store)"
assert "calamares/branding" in build_script, "build-iso.sh must copy the Calamares branding into the live ISO"
assert 'airootfs/etc/calamares/settings.conf' in build_script, "build-iso.sh must install the Calamares settings into the live ISO"
assert "mkarchiso -v" in build_script, "build-iso.sh must build the ISO with mkarchiso"

pacstrap_script = (root / "airootfs/usr/local/bin/venom-pacstrap").read_text()
assert 'pacstrap -K -C /etc/pacman.conf "$target_root"' in pacstrap_script, "pacstrap must use the live ISO repository configuration"
assert 'install -D -m 0644 "$clean_pacman_conf" "$target_root/etc/pacman.conf"' in pacstrap_script, "Installed system must receive the clean official-repository configuration"
assert "central-arch" not in pacstrap_script, "Stale Central Arch name remains in venom-pacstrap"
# Full-distro install, not a bare Arch install: pacstrap installs the whole
# 83-package manifest (base + XFCE + Thunar + Firefox + Shelly + Flatpak +
# LightDM + GRUB + Btrfs + Timeshift + cronie + WiFi + drivers + python/python-gobject for the Sobre Venom OS panel + xorg-xrandr for the Modo Noturno tool + bigicons-papient for the BigCommunity icon theme), and the target is branded Venom OS in GRUB.
# xfce4-taskmanager is deliberately NOT in the set: Carlos (Dec 7, 2026)
# ordered the stock XFCE system monitor removed — only Venom's own panel stays.
assert 'GRUB_DISTRIBUTOR="Venom OS"' in pacstrap_script, "Installed GRUB must be branded Venom OS"
assert "GRUB_BACKGROUND" not in pacstrap_script, "Installed GRUB must not reference a background image (no branded boot image yet)"
# Boot menu shows Venom OS only (Carlos, Dec 8, 2026: a fresh install's
# GRUB menu listed Manjaro and other Arch-based systems he does not
# have). os-prober must be disabled in the grub defaults the installer
# writes, and pacstrap must strip foreign vendor bootloaders from a
# reused target ESP (keeping EFI/BOOT and Venom's own entry — the
# removal list below is exact, so neither can ever match it).
assert "GRUB_DISABLE_OS_PROBER=true" in pacstrap_script, "Installed GRUB must disable os-prober so the boot menu lists Venom OS only"
assert 'esp_efi_dir="$target_root/boot/efi/EFI"' in pacstrap_script, "pacstrap must clean foreign EFI bootloaders from the target ESP during install"
assert "manjaro|ubuntu|debian|fedora|opensuse|endeavou?os|garuda|arch" in pacstrap_script, "ESP cleanup must remove only the known foreign vendor dirs (never EFI/BOOT or Venom OS)"
assert 'packages_file="/usr/share/venom/installed-packages.x86_64"' in pacstrap_script, "pacstrap must install from the Venom OS manifest, not just base"
assert len(packages) == 83, "Installed-packages manifest must contain the full 83-package distro set (82 + bigicons-papient for the BigCommunity icon theme)"
assert "xfce4-taskmanager" not in packages, "xfce4-taskmanager must stay out (Carlos: only the Venom system panel, no stock XFCE monitor)"
assert {"timeshift", "cronie"} <= set(packages), "Installed system is missing Timeshift or cronie (snapshot scheduling)"
assert "fastfetch" in packages, "Installed system is missing fastfetch"
assert "flatpak" in packages, "Installed system is missing flatpak (Loja Venom needs it for the Flatpak source)"
pacstrap_conf_text = (modules_dir / "pacstrap.conf").read_text()
assert "/usr/local/bin/venom-pacstrap" in pacstrap_conf_text, "Calamares pacstrap step must call venom-pacstrap"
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
venom_conf = (root / "airootfs/etc/pacman-venom.conf").read_text()
assert "[venom]" in venom_conf, "Separate Venom pacman config is missing the [venom] section"
assert "Server = https://raw.githubusercontent.com/cn1988r-coder/forja-updates-/main/x86_64" in venom_conf, "Venom repo must point at forja-updates-"
assert "SigLevel = Optional TrustAll" in venom_conf, "Venom repo packages are unsigned (Optional TrustAll)"
assert venom_conf.index("[core]") < venom_conf.index("[extra]") < venom_conf.index("[venom]"), "Official Arch repos must come before [venom] in the Venom config too, so Arch wins ties"
for cmd in ("venom-update", "venom-install", "venom-check", "venom"):
    cmd_path = root / f"airootfs/usr/local/bin/{cmd}"
    assert cmd_path.exists(), f"Venom repo command {cmd} is missing"
    cmd_text = cmd_path.read_text()
    assert 'CONFIG="/etc/pacman-venom.conf"' in cmd_text, f"{cmd} must use the separate Venom pacman config"
    assert '"$CONFIG"' in cmd_text, f"{cmd} must pass its own config to pacman"
    assert f'["/usr/local/bin/{cmd}"]="0:0:755"' in profiledef_text, f"profiledef must mark {cmd} executable"
    cmd_calls = [line for line in cmd_text.splitlines() if "pacman " in line and not line.strip().startswith("#")]
    assert not any("-Syu" in line for line in cmd_calls), f"{cmd} must never run a full system upgrade"
venom_text = (root / "airootfs/usr/local/bin/venom").read_text()
assert "Quer instalar? [s/n]" in venom_text, "The easy `venom` command must ask before installing"
check_text = (root / "airootfs/usr/local/bin/venom-check").read_text()
assert "--noconfirm" not in check_text, "venom-check must never install anything"
assert "venom-update" in check_text, "venom-check must point to venom-update for installing"
update_text = (root / "airootfs/usr/local/bin/venom-update").read_text()
# Regression guard (Dec 7, 2026 bug): the update commands must filter to
# the venom repo with `pacman -Sl venom` (positional output, the same in
# every language) and must NEVER parse `pacman -Si` labels — "Repository"/
# "Version" are translated (pt-BR: "Repositório"/"Versão"), so the old
# label parsing matched nothing and venom-update/venom-check/venom always
# reported "Nenhuma atualização do Venom." even when updates existed.
for _fixed_cmd in ("venom-update", "venom-check", "venom"):
    _fixed_text = (root / f"airootfs/usr/local/bin/{_fixed_cmd}").read_text()
    _fixed_calls = [line for line in _fixed_text.splitlines() if "pacman " in line and not line.strip().startswith("#")]
    assert any("-Sl venom" in line for line in _fixed_calls), f"{_fixed_cmd} must list the venom repo packages with -Sl venom (positional, locale-safe)"
    assert not any("-Si" in line for line in _fixed_calls), f"{_fixed_cmd} must not parse pacman -Si labels (Repository/Version are translated)"
pacman_calls = [line for line in update_text.splitlines() if "pacman " in line and not line.strip().startswith("#")]
assert not any("-Syu" in line for line in pacman_calls), "venom-update must never run a full system upgrade"
install_text = (root / "airootfs/usr/local/bin/venom-install").read_text()
assert "não está no repositório Venom" in install_text, "venom-install must refuse packages that are not in the Venom repo"
assert "pacman-venom.conf" in pacstrap_script, "venom-pacstrap must copy the Venom repo config into the installed system"
assert 'cp -a /usr/share/icons/venom "$target_root/usr/share/icons/venom"' in pacstrap_script, "venom-pacstrap must copy the Venom icon-theme overlay into the installed system"
assert "venom-update" in pacstrap_script and "venom-install" in pacstrap_script and "venom-check" in pacstrap_script and "venom" in pacstrap_script, "venom-pacstrap must copy the Venom repo commands into the installed system"

# --- Venom OS identity (os-release) ---
# The installed system must identify as Venom OS, not Arch Linux:
# os-release comes from the Arch `filesystem` package. venom-pacstrap
# writes it into the target, and a pacman hook keeps it after
# `filesystem` updates. The live ISO identifies as Venom too.
os_release_script = root / "airootfs/usr/local/bin/venom-os-release"
assert os_release_script.exists(), "venom-os-release script is missing"
os_release_text = os_release_script.read_text()
assert 'NAME="Venom OS"' in os_release_text, "os-release must name Venom OS"
assert 'PRETTY_NAME="Venom OS"' in os_release_text, "os-release PRETTY_NAME must be Venom OS"
assert "ID=venom" in os_release_text, "os-release ID must be venom"
assert "ID_LIKE=arch" in os_release_text, "os-release must declare ID_LIKE=arch (Arch-based)"
assert '/usr/local/bin/venom-os-release "$target_root"' in pacstrap_script, "venom-pacstrap must write the Venom os-release into the installed system"
assert "venom-os-release.hook" in pacstrap_script, "venom-pacstrap must copy the os-release hook into the installed system"
hook_path = root / "airootfs/usr/share/libalpm/hooks/venom-os-release.hook"
assert hook_path.exists(), "os-release pacman hook is missing"
hook_text = hook_path.read_text()
assert "Target = filesystem" in hook_text, "os-release hook must trigger on the filesystem package"
assert "When = PostTransaction" in hook_text, "os-release hook must run after the transaction"
assert "Exec = /usr/local/bin/venom-os-release" in hook_text, "os-release hook must run venom-os-release"
assert '["/usr/local/bin/venom-os-release"]="0:0:755"' in profiledef_text, "profiledef must mark venom-os-release executable"
customize_text = (root / "airootfs/root/customize_airootfs.sh").read_text()
assert "/usr/local/bin/venom-os-release" in customize_text, "Live system must identify as Venom OS in customize_airootfs.sh"

# --- Performance tuning (Carlos: XFCE super fast, max optimization, Dec 7) ---
# Compositor: no vsync wait, outline-only window move/resize (weak hardware).
assert '<property name="vblank_mode" type="string" value="off"/>' in customize_text, "xfwm4 vblank_mode must be off (performance tuning)"
assert '<property name="box_move" type="bool" value="true"/>' in customize_text, "xfwm4 box_move must be on (performance tuning)"
assert '<property name="box_resize" type="bool" value="true"/>' in customize_text, "xfwm4 box_resize must be on (performance tuning)"
# GTK animations off in both settings.ini heredocs (instant menus/windows).
assert customize_text.count("gtk-enable-animations=false") == 2, "gtk-enable-animations=false must be in both gtk-3.0 and gtk-4.0 settings.ini"
# Kernel/IO/journal tuning files ship in the live airootfs...
_sysctl = root / "airootfs/etc/sysctl.d/99-venom-tuning.conf"
assert _sysctl.exists(), "Missing sysctl performance tuning file"
_sysctl_text = _sysctl.read_text()
for _kv in ("vm.swappiness=10", "vm.dirty_background_ratio=5", "vm.dirty_ratio=10", "vm.vfs_cache_pressure=50", "vm.page-cluster=0", "kernel.nmi_watchdog=0"):
    assert _kv in _sysctl_text, f"sysctl tuning missing {_kv}"
_udev = root / "airootfs/etc/udev/rules.d/60-venom-ioscheduler.rules"
assert _udev.exists() and 'ATTR{queue/scheduler}="none"' in _udev.read_text(), "Missing SSD I/O scheduler udev rule"
_journal = root / "airootfs/etc/systemd/journald.conf.d/99-venom-limits.conf"
assert _journal.exists() and "SystemMaxUse=100M" in _journal.read_text(), "Missing journald size caps"
# Shutdown must not stall on the stock 90s stop timeout (weak hardware).
_mgr = root / "airootfs/etc/systemd/system.conf.d/10-venom-timeouts.conf"
assert _mgr.exists() and "DefaultTimeoutStopSec=15s" in _mgr.read_text(), "Missing systemd manager stop-timeout tuning"
# ...and venom-pacstrap copies them into the installed system (the
# live-only volatile-storage.conf must never be installed).
for _f in ("99-venom-tuning.conf", "60-venom-ioscheduler.rules", "99-venom-limits.conf", "10-venom-timeouts.conf"):
    assert _f in pacstrap_script, f"venom-pacstrap must copy {_f} into the installed system"
assert "journald.conf.d/volatile-storage.conf" not in pacstrap_script, "venom-pacstrap must NOT install the live-only volatile journal config"
# Icon caches must be regenerated at build time for the themes that
# customize_airootfs.sh creates/modifies AFTER pacstrap (the venom
# overlay is generated there and would ship with no cache at all,
# Papirus-Dark is recolored by papirus-folders, hicolor receives the
# build-iso.sh app icons) — without a valid icon-theme.cache, GTK
# re-scans the theme directories on icon lookups at every login.
assert "gtk-update-icon-cache -f" in customize_text, "customize_airootfs.sh must regenerate icon caches at build time"
assert "for _venom_theme in venom Papirus-Dark hicolor" in customize_text, "icon cache refresh must cover the venom, Papirus-Dark and hicolor themes"
# Tumbler video thumbnailers must be capped at 100 MiB in the live
# system (stock MaxFileSize=0 decodes multi-GB videos for a thumbnail
# and stalls the weak CPU) and venom-pacstrap must carry the edited
# tumbler.rc into the installed system.
assert customize_text.count("MaxFileSize=104857600") == 2, "customize_airootfs.sh must cap both tumbler video thumbnailers at 100 MiB"
assert "FfmpegThumbnailer" in customize_text and "GstThumbnailer" in customize_text, "tumbler cap must target the Ffmpeg and Gst thumbnailer sections"
assert "xdg/tumbler/tumbler.rc" in pacstrap_script, "venom-pacstrap must copy the capped tumbler.rc into the installed system"

# --- Live mirrors, keyring, WiFi, hostname, clock (full audit, Dec 6, 2026) ---
# Without uncommented mirrors the live pacman cannot sync and venom-pacstrap
# cannot download anything — the installer would fail after a good boot.
_mirror_hook = root / "airootfs/etc/pacman.d/hooks/uncomment-mirrors.hook"
assert _mirror_hook.exists(), "Live airootfs is missing the uncomment-mirrors pacman hook"
assert "Server = https:" in _mirror_hook.read_text(), "uncomment-mirrors hook must uncomment HTTPS mirrors"
assert (root / "airootfs/etc/pacman.d/hooks/zzzz99-remove-custom-hooks-from-airootfs.hook").exists(), "Live airootfs is missing the remove-custom-hooks pacman hook"
# The live keyring must be initialized at boot or live pacman/Shelly fail
# signature checks.
assert (root / "airootfs/etc/systemd/system/pacman-init.service").exists(), "Live airootfs is missing pacman-init.service"
assert (root / "airootfs/etc/systemd/system/etc-pacman.d-gnupg.mount").exists(), "Live airootfs is missing the gnupg tmpfs mount"
assert "systemctl enable pacman-init.service" in customize_text, "customize_airootfs.sh must enable pacman-init.service"
# The installer must populate the target keyring instead of depending on a
# keyserver at install time (pacstrap -K alone leaves it empty).
assert "--populate archlinux" in pacstrap_script, "venom-pacstrap must populate the target keyring (pacstrap -K alone leaves it empty)"
# WiFi: NetworkManager has no WiFi backend without wpa_supplicant.
for _lst in ("packages.x86_64", "airootfs/usr/share/venom/installed-packages.x86_64"):
    _pkgs = (root / _lst).read_text().splitlines()
    assert "wpa_supplicant" in _pkgs, f"{_lst} must include wpa_supplicant (WiFi backend)"
    assert "wireless-regdb" in _pkgs, f"{_lst} must include wireless-regdb"
# UEFI memtest entry must name the file mkarchiso actually installs.
assert "memtest86x64.efi" in (root / "efiboot/loader/entries/venom-x86_64-memtest86+.conf").read_text(), "UEFI memtest entry must reference memtest86x64.efi"
# Hostname and clock.
assert (root / "airootfs/etc/hostname").read_text().strip() == "venom", "Live hostname must be venom"
assert "ln -sf /usr/share/zoneinfo/America/Sao_Paulo /etc/localtime" in customize_text, "customize_airootfs.sh must set the live clock to America/Sao_Paulo"
assert "INCLUDE archiso_tail.cfg" in (root / "syslinux/archiso_pxe.cfg").read_text(), "PXE menu must include archiso_tail.cfg"

# --- Live session + desktop fixes (QEMU test of build #116, Dec 6, 2026) ---
# Autologin needs the `autologin` group (LightDM PAM requires it) and the
# session pinned to X11 `xfce`: without the group the live system stops at
# the greeter, and without the pin LightDM picks the xfce-wayland session,
# which fails (no labwc) and drops back to the greeter.
_autologin = root / "airootfs/etc/lightdm/lightdm.conf.d/10-autologin.conf"
assert _autologin.exists(), "Live LightDM autologin drop-in is missing"
_autologin_text = _autologin.read_text()
assert "autologin-user=liveuser" in _autologin_text, "Live autologin must target liveuser"
assert "autologin-session=xfce" in _autologin_text, "Live autologin must use the X11 xfce session (xfce-wayland has no labwc and fails)"
assert "user-session=xfce" in _autologin_text, "Live greeter must default to the X11 xfce session"
assert "groupadd -r autologin" in customize_text and "usermod -aG autologin liveuser" in customize_text, "customize_airootfs.sh must create the autologin group and add liveuser to it"
# The installed system gets the same session pin (no autologin: liveuser
# does not exist there).
assert "20-venom-session.conf" in pacstrap_script, "venom-pacstrap must write the LightDM session drop-in into the installed target"
assert "printf '[Seat:*]\\nuser-session=xfce\\n'" in pacstrap_script, "Installed session drop-in must pin user-session=xfce (X11, not xfce-wayland)"
# The Settings desktop file is `xfce-settings-manager.desktop` (no "4"):
# with the wrong name the Whisker favorite fails to load (proven in the
# QEMU test of build #116, when the panel's launcher plugin had the wrong
# name and the panel showed a "(null)" plugin error at first boot). The
# gear is referenced once (Whisker favorite) — the separate launcher plugin
# (was plugin-3) is gone: the gear is a Docklike pinned icon now.
_panel_text = (root / "airootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml").read_text()
assert _panel_text.count("xfce-settings-manager.desktop") == 1, "Panel must reference the Settings app once (Whisker favorite) as xfce-settings-manager.desktop"
assert "xfce4-settings-manager.desktop" not in _panel_text, "Panel must not reference xfce4-settings-manager.desktop (that file does not exist; it is xfce-settings-manager.desktop)"
# Venom wallpaper (Carlos, Dec 6, 2026): the blue snake face on pure
# black is now the desktop background — image-style 5 (zoomed) with the
# image set. (Before the wallpaper existed, 0 showed the solid colour;
# 5 with no image made xfdesktop fall back to its default wallpaper.)
_desktop_text = (root / "airootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml").read_text()
assert '<property name="image-style" type="int" value="5"/>' in _desktop_text, "Desktop backdrop must use image-style 5 (zoomed) with the Venom wallpaper set"
assert 'name="image-path" type="string" value="/usr/share/backgrounds/venom/venom-wallpaper.png"' in _desktop_text, "Desktop backdrop must point at the Venom wallpaper"
# "(null)" plugin dialog, root cause (QEMU retest of build #117, Dec 6, 2026):
# the panel XML defined plugins 1/3/4/6/10 TWICE (string value + empty
# container); xfconf kept only the empty one, so the panel read NULL for
# the first plugin and halted all plugin loading (empty panel). Each
# plugin-N must be defined exactly once, value + sub-properties nested.
for _n in (1, 2, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13):
    assert _panel_text.count(f'name="plugin-{_n}"') == 1, f"Panel must define plugin-{_n} exactly once (no duplicate empty container)"
# Clipman: the panel looks the plugin up by .desktop filename, and the
# package ships xfce4-clipman-plugin.desktop, not clipman.desktop — so
# plugin-9 ("clipman") never loads. customize_airootfs.sh copies the
# package file to clipman.desktop in the live system at build time (no
# static file to drift); venom-pacstrap copies it into the installed
# system from the live path (applications loop above).
assert 'name="plugin-9" type="string" value="clipman"' in _panel_text, "Panel plugin-9 must be clipman"
assert "xfce4-clipman-plugin.desktop" in customize_text and "clipman.desktop" in customize_text, "customize_airootfs.sh must copy the clipman plugin descriptor to clipman.desktop"
assert "usr/share/xfce4/panel/plugins/clipman.desktop" in pacstrap_script, "venom-pacstrap must copy clipman.desktop into the installed system"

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
apply_text = (root / "airootfs/usr/local/bin/venom-apply-desktop").read_text()
assert "Refusing to continue: target /etc/skel/" in apply_text, "venom-apply-desktop must refuse an incomplete target skel"

aur_builder = (root / "scripts/build-aur-packages.sh").read_text()
for package in ("papirus-folders", "python-clickgen", "bibata-cursor-theme", "calamares", "shelly", "grub-btrfs-git", "ckbcomp"):
    assert f"build_aur {package}" in aur_builder, f"AUR build is missing {package}"
# bigicons-papient is NOT in the AUR (AUR RPC returns resultcount 0), so
# it is NOT built via build_aur: it is built from BigLinux's own PKGBUILD
# (GitLab biglinux/bigicons-papient, pkgbuild/PKGBUILD).
assert "bigicons-papient" in aur_builder, "AUR build is missing bigicons-papient (BigCommunity icon theme)"
assert "gitlab.bigib.org/biglinux/bigicons-papient.git" in aur_builder, "bigicons-papient must be built from BigLinux's GitLab PKGBUILD (it is not in the AUR)"
# venom-mensagens is NOT in the AUR either: it is Venom's own package
# (published in the Venom repo, forja-updates-), staged into /repo by
# decoding its base64 transport in scripts/ — the same transport as
# the branding logos and the wallpaper — and the decode step must
# verify the pinned sha256 of the approved 1.0-2 package.
assert "venom-mensagens" in aur_builder, "Package staging is missing venom-mensagens (Venom's own WhatsApp+Telegram app)"
assert "venom-mensagens-1.0-2-any.pkg.tar.zst.b64" in aur_builder, "build-aur-packages.sh must decode the staged venom-mensagens package into /repo"
assert "682a36d2a8abe3af72affe5fb98e90b73d3d109251950f0fdfd9ae5687603b6b" in aur_builder, "build-aur-packages.sh must verify the staged venom-mensagens package against its pinned sha256"
import base64 as _b64_pkg
import hashlib as _hashlib_pkg
_mensagens_b64 = root / "scripts/venom-mensagens-1.0-2-any.pkg.tar.zst.b64"
assert _mensagens_b64.exists(), "Staged venom-mensagens package transport (scripts/venom-mensagens-1.0-2-any.pkg.tar.zst.b64) is missing"
_mensagens_pkg = _b64_pkg.b64decode(_mensagens_b64.read_text())
assert len(_mensagens_pkg) == 85804 and _hashlib_pkg.sha256(_mensagens_pkg).hexdigest() == "682a36d2a8abe3af72affe5fb98e90b73d3d109251950f0fdfd9ae5687603b6b", "Staged venom-mensagens package does not match the approved 1.0-2 package (size/sha256)"

iso_packages = [line.strip() for line in (root / "packages.x86_64").read_text().splitlines() if line.strip() and not line.lstrip().startswith("#")]
assert not ({"papirus-folders", "bibata-cursor-theme", "bigicons-papient", "calamares", "shelly", "grub-btrfs-git", "ckbcomp"} & set(iso_packages)), "AUR packages are appended dynamically by build-iso.sh; do not duplicate them in packages.x86_64"
assert "calamares" not in iso_packages, "Calamares is appended dynamically by build-iso.sh"
assert "xfce4" not in iso_packages and "xfce4-goodies" not in iso_packages, "Package groups cause interactive selection in CI"
assert not any(p.startswith("mate-") for p in iso_packages), "Live ISO package list must not contain MATE packages"
assert not ({"mate", "caja", "marco", "pluma", "eom", "atril", "engrampa", "mozo", "dconf"} & set(iso_packages)), "Live ISO package list must not contain MATE applications"
assert {"linux-firmware", "xorg-server", "mesa", "xfce4-panel", "xfwm4", "xfdesktop", "xfce4-session", "thunar", "xfce4-terminal", "firefox", "arch-install-scripts", "xfce4-docklike-plugin", "xfce4-whiskermenu-plugin", "xfce4-clipman-plugin", "xfce4-pulseaudio-plugin", "thunar-media-tags-plugin", "thunar-shares-plugin", "lightdm", "lightdm-gtk-greeter"} <= set(iso_packages), "Live ISO is missing firmware, the graphical stack, XFCE, LightDM or Firefox"
assert "linux-lts" in iso_packages and "linux-lts-headers" in iso_packages, "Live ISO must run the LTS kernel (linux-lts)"
assert "linux" not in set(iso_packages), "Regular linux kernel must never be in the live ISO package list (LTS only)"
assert "linux" not in generated_package_names, "Regular linux kernel must never be appended to the live ISO packages (LTS only)"
assert not any("plank" in p or "brave" in p or "ashyterm" in p for p in iso_packages), "Live ISO package list must not contain Plank, Brave or ashyterm"
assert "snapd" not in iso_packages, "Live ISO package list must not contain Snap (Flatpak and Arch Linux only)"
assert {"mkinitcpio-nfs-utils", "nbd", "curl", "gnupg", "openssl", "pv"} <= set(iso_packages), "Archiso PXE hooks are missing their official runtime dependencies"
assert len(iso_packages) == len(set(iso_packages)), "ISO package list contains duplicates"
assert len(iso_packages) == 136, "ISO package list must contain the full 136-package live set (update this count when the live list changes)"
# Live list additions vs the old Arch profile (the flat profile has no
# releng base underneath, so filesystem tools, firmware and the boot
# entries' packages must be listed explicitly here).
assert {"dosfstools", "e2fsprogs", "exfatprogs", "ntfs-3g", "cryptsetup", "device-mapper", "linux-firmware-marvell", "sof-firmware", "alsa-firmware", "usbutils", "smartmontools", "nano", "less", "wget", "rsync", "unzip", "inxi", "memtest86+", "memtest86+-efi", "efitools", "xorg-xinit", "btop", "xdg-user-dirs", "pipewire-alsa", "gvfs-afc", "gvfs-gphoto2"} <= set(iso_packages), "Live ISO is missing filesystem tools, firmware, diagnostics or boot packages"
# No Endeavour / KDE / dracut packages on the live ISO (exact names).
_eos_packages = {"endeavouros-keyring", "endeavouros-mirrorlist", "endeavouros-branding", "eos-hooks", "eos-quickstart", "eos-log-tool", "eos-packagelist", "eos-rankmirrors", "eos-apps-info", "reflector-simple", "rate-mirrors", "yay", "welcome", "dracut", "eos-dracut", "kernel-install-for-dracut"}
assert _eos_packages.isdisjoint(set(iso_packages)), f"Live ISO must not contain Endeavour packages: {sorted(_eos_packages & set(iso_packages))}"
_kde_packages = {"plasma-desktop", "plasma-workspace", "plasma-nm", "plasma-pa", "plasma-disks", "plasma-systemmonitor", "plasma-login-manager", "plasma-browser-integration", "dolphin", "dolphin-plugins", "konsole", "kate", "kcalc", "okular", "gwenview", "spectacle", "sddm", "kdeconnect", "kio-extras", "kio-admin", "kio-fuse", "breeze-gtk", "kde-gtk-config", "kwallet-pam", "powerdevil", "xdg-desktop-portal-kde", "ark", "bluedevil", "kinfocenter", "kscreen", "kdeplasma-addons", "kde-cli-tools", "kdenetwork-filesharing", "print-manager", "haruna", "ffmpegthumbs", "fwupd", "endeavouros-konsole-colors", "tesseract-data-eng", "kdegraphics-thumbnailers", "kimageformats", "kwayland-integration"}
assert _kde_packages.isdisjoint(set(iso_packages)), f"Live ISO must not contain KDE/Plasma (Venom is XFCE only): {sorted(_kde_packages & set(iso_packages))}"
assert "dracut" not in set(iso_packages), "Live ISO must not contain dracut (Venom uses mkinitcpio)"
assert not (root / "airootfs/etc/dracut.conf.d").exists(), "dracut config must not be in the live system"
assert not (root / "airootfs/usr/lib/endeavouros-release").exists(), "EOS release file must not be in the live system"

# No MATE panel layout: XFCE uses its stock panel. The old layout file must be gone.
assert not (root / "airootfs/usr/share/mate-panel/layouts/central-modern.layout").exists(), "MATE panel layout was not removed"
assert not (root / "airootfs/usr/share/mate-panel").exists(), "MATE panel directory was not removed"
assert not (root / "airootfs/etc/xdg/autostart/mate-panel-central.desktop").exists(), "Do not start a second panel through autostart"

# customize_airootfs.sh is the single source of truth for the live
# session (no heredoc rewrite in build-iso.sh anymore): theme, locale,
# keyboard, compositing and the live-user copies must all be here, and
# NOT in build-iso.sh.
assert "Materia-dark" in customize_text and "gtk-icon-theme-name=venom" in customize_text and "Noto Sans" in customize_text, "XFCE/GTK defaults are missing from customize_airootfs.sh"
# The active icon theme is the Venom overlay (Carlos chose the BLUE
# version, Dec 6, 2026): GTK 3.0 + GTK 4.0 settings.ini and both
# xsettings IconThemeName entries must name it — bigicons-papient-dark
# survives only as the theme the overlay inherits from, and Papirus-Dark
# only as the base theme whose folders papirus-folders recolors blue,
# never as IconThemeName.
assert customize_text.count("gtk-icon-theme-name=venom") == 2, "GTK 3.0 and GTK 4.0 settings.ini must both set the Venom icon theme"
assert customize_text.count('IconThemeName" type="string" value="venom"') == 2, "xsettings (Net and Gtk) must both set the Venom icon theme"
assert 'IconThemeName" type="string" value="Papirus-Dark"' not in customize_text, "Papirus-Dark must no longer be the active icon theme"
assert 'IconThemeName" type="string" value="bigicons-papient-dark"' not in customize_text, "bigicons-papient-dark must no longer be the active icon theme (it is only the overlay's parent)"
# Venom icon-theme overlay (Carlos chose the BLUE version, Dec 6, 2026):
# the tray icons are the BigCommunity theme's icons recolored to Venom
# blue #2588ff, so the bar is Venom's own look, not a copy of Big Linux.
# The overlay is GENERATED at build time by customize_airootfs.sh from
# the installed theme files — it must NOT ship as 83 static files in
# airootfs (not viable through the GitHub web UI). The generation block
# must contain the source paths, the recolor to 2588ff and the
# index.theme heredoc inheriting bigicons-papient-dark.
assert not (root / "airootfs/usr/share/icons/venom").exists(), "Venom icon-theme overlay must be generated at build time, not shipped as static airootfs files"
assert "/usr/share/icons/venom/22x22/symbolic/status" in customize_text, "customize_airootfs.sh must generate the Venom overlay status dir"
assert "notification*.svg" in customize_text and "audio-volume*.svg" in customize_text and "battery*.svg" in customize_text, "customize_airootfs.sh must copy the notification/volume/battery icons into the Venom overlay"
assert "clipman-symbolic.svg" in customize_text and "input-keyboard.svg" in customize_text, "customize_airootfs.sh must copy the clipman/keyboard icons into the Venom overlay"
assert "s/#dfdfdf/#2588ff/g" in customize_text, "customize_airootfs.sh must recolor the overlay icons to Venom blue"
assert "s/#bebebe/#2588ff/g" in customize_text, "customize_airootfs.sh must recolor clipman-symbolic to Venom blue"
assert "Inherits=bigicons-papient-dark" in customize_text, "customize_airootfs.sh must write the overlay index.theme inheriting bigicons-papient-dark"
assert "Name=Venom" in customize_text, "customize_airootfs.sh must write the overlay index.theme naming the theme Venom"
assert "Venom overlay source dir is missing" in customize_text, "customize_airootfs.sh must fail loudly if an overlay source dir is absent"
assert "xsettings.xml" in customize_text, "XFCE xfconf defaults are missing from customize_airootfs.sh"
assert ".config/gtk-4.0/settings.ini" in customize_text, "GTK4 settings are missing from customize_airootfs.sh (Shelly would render light and the install lock would refuse)"
assert "gtk-application-prefer-dark-theme=1" in customize_text, "GTK4 dark preference is missing from customize_airootfs.sh"
assert "papirus-folders -C blue" in customize_text, "Blue Papirus folders step is missing from customize_airootfs.sh"
assert "xfwm4.xml" in customize_text, "xfwm4 compositing config is missing from customize_airootfs.sh"
assert "use_compositing" in customize_text, "xfwm4 compositing must be enabled in customize_airootfs.sh"
assert "pt_BR.UTF-8" in customize_text and "LANG=pt_BR.UTF-8" in customize_text, "Live pt-BR locale is missing from customize_airootfs.sh"
assert "KEYMAP=br-abnt2" in customize_text, "Live console keymap br-abnt2 is missing from customize_airootfs.sh"
# Brazilian-only: every other UTF-8 locale line is commented out before
# pt_BR is enabled, so no other language is installed on the live ISO.
assert "s/^[^#].*UTF-8/#&/" in customize_text, "Live ISO must disable all non-Brazilian locales in customize_airootfs.sh"
assert "en_US" not in customize_text, "No other locale (en_US) may be enabled in customize_airootfs.sh"
assert "gtk-4.0/gtk.css" in customize_text, "customize_airootfs.sh must copy the Venom GTK4 accent to the live user"
assert "cp /etc/skel/.config/gtk-3.0/gtk.css" not in customize_text, "customize_airootfs.sh must NOT copy any gtk-3.0/gtk.css to the live user (no GTK3 user CSS ships — see the guard below)"
assert ".config/shelly" in customize_text, "customize_airootfs.sh must copy the Shelly settings to the live user"
assert "xfce4-panel.xml" in customize_text and "docklike-2.rc" in customize_text and "xfce4-desktop.xml" in customize_text and "uca.xml" in customize_text and "xfwm4.xml" in customize_text, "customize_airootfs.sh must copy the skel panel/desktop/Thunar/xfwm4 config to the live user"
assert "xfce4" in customize_text and "Thunar" in customize_text, "customize_airootfs.sh must copy the skel XFCE/Thunar config to an existing live user"
assert ".config/gtk-4.0/settings.ini" not in build_script, "build-iso.sh must not contain the GTK4 settings (customize_airootfs.sh is the single source of truth)"
assert "papirus-folders -C blue" not in build_script, "build-iso.sh must not contain the Papirus folders step (customize_airootfs.sh is the single source of truth)"
assert "LANG=pt_BR.UTF-8" not in build_script, "build-iso.sh must not contain the locale setup (customize_airootfs.sh is the single source of truth)"

# --- Brazilian keyboard (Calamares) ---
# Live X keyboard is Brazilian ABNT2 (layout br, variant abnt2, model abnt2),
# copied from Venom's own stable branch; the Calamares keyboard module
# guesses "br" from the pt_BR live locale (guessLayout).
keyboard_conf = yaml.safe_load((root / "calamares/modules/keyboard.conf").read_text())
assert keyboard_conf.get("guessLayout") is True, "Calamares keyboard module must guess the layout from the locale"
assert keyboard_conf.get("xOrgConfFileName") == "/etc/X11/xorg.conf.d/00-keyboard.conf", "Calamares keyboard module must write the standard X11 keyboard file"
xkb_conf = (root / "airootfs/etc/X11/xorg.conf.d/00-keyboard.conf").read_text()
assert '"XkbLayout" "br"' in xkb_conf and '"XkbVariant" "abnt2"' in xkb_conf and '"XkbModel" "abnt2"' in xkb_conf, "Live X keyboard must be Brazilian ABNT2 (br/abnt2/abnt2)"
assert "org/mate" not in customize_text and "Marco" not in customize_text and "dconf" not in customize_text and "mate-panel" not in customize_text, "MATE configuration remains in customize_airootfs.sh"

assert 'aur_packages=("${REPO_SRC}"/*.pkg.tar.zst)' in build_script, "Repository assembly must include split/debug package artifacts"
assert 'pacman -Qp "$package_file" | awk \'{print $1}\'' in build_script, "AUR artifacts must be validated by package metadata"
required_block = re.search(r"required_packages=\(\s*(.*?)\s*\)", build_script, re.S)
assert required_block is not None, "Build script must declare the required AUR package list"
required_names = set(re.findall(r"[A-Za-z0-9@._+-]+", required_block.group(1)))
assert required_names == {"papirus-folders", "bibata-cursor-theme", "bigicons-papient", "calamares", "shelly", "grub-btrfs-git", "ckbcomp", "venom-mensagens"}, "Build script required package list is incomplete or unexpected"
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
recovery_script = root / "airootfs/usr/local/lib/venom/configure-recovery"
assert recovery_script.exists(), "Timeshift first-boot setup script is missing"
recovery_text = recovery_script.read_text()
assert '"schedule_weekly": "true"' in recovery_text, "Timeshift weekly snapshots are not enabled"
assert '"schedule_daily": "true"' in recovery_text, "Timeshift daily snapshots are not enabled"
assert '"count_weekly": "2"' in recovery_text, "Timeshift weekly rotation (keep 2, small SSD) is not configured"
assert '"count_daily": "3"' in recovery_text, "Timeshift daily rotation (keep 3, small SSD) is not configured"
assert '"count_boot": "3"' in recovery_text, "Timeshift boot rotation (keep 3, small SSD) is not configured"
assert "timeshift --create" in recovery_text, "First snapshot is not created at first boot"
assert (root / "airootfs/etc/systemd/system/venom-recovery-setup.service").exists(), "First-boot recovery service is missing"
assert (root / "airootfs/etc/systemd/system/grub-btrfsd.service.d/override.conf").exists(), "grub-btrfsd override is missing"
services_text = (root / "calamares/modules/services-systemd.conf").read_text()
for service in ("cronie.service", "grub-btrfsd.service", "venom-recovery-setup.service"):
    assert service in services_text, f"Calamares does not enable {service} on the installed system"
apply_desktop = (root / "airootfs/usr/local/bin/venom-apply-desktop").read_text()
assert "configure-recovery" in apply_desktop and "venom-recovery-setup.service" in apply_desktop, "venom-apply-desktop does not copy the recovery files into the installed system"
assert {"timeshift", "cronie"} <= set(iso_packages), "Live ISO is missing Timeshift or cronie"
assert "fastfetch" in iso_packages, "Live ISO is missing fastfetch"
assert "grub-btrfs-git" in build_script, "grub-btrfs-git must be installed into the target system"

# --- Fastfetch (Venom system info) ---
# Config + V logo copied from the Venom stable branch; fastfetch is an
# official Arch package. The config must reach the installed user's home,
# so venom-pacstrap and venom-apply-desktop copy .config/fastfetch too.
ff_config = root / "airootfs/etc/skel/.config/fastfetch/config.jsonc"
ff_logo = root / "airootfs/etc/skel/.config/fastfetch/logo.txt"
assert ff_config.exists() and ff_logo.exists(), "Fastfetch config or logo is missing from /etc/skel"
assert "#2588ff" in ff_config.read_text(), "Fastfetch theme colour (Venom blue #2588ff) is missing"
assert "fastfetch" in apply_desktop, "venom-apply-desktop does not copy .config/fastfetch into the installed system"
assert ".config/fastfetch" in pacstrap_script, "venom-pacstrap does not seed .config/fastfetch into the target /etc/skel"

# --- Venom store (Shelly): dark with Venom blue accents ---
# Shelly 3.4.2 ships its own "Pearl" theme: by default it renders its
# own purple-accented dark palette and ignores the desktop GTK theme.
# The Venom look comes from its "system" theme mode (settings.json),
# which reads the desktop palette — including the Venom blue accent
# from the user's gtk-4.0/gtk.css. The settings file is tolerant JSON:
# a partial file loads fine and everything else keeps Shelly's
# defaults, so a two-field file is enough.
shelly_settings = root / "airootfs/etc/skel/.config/shelly/settings.json"
assert shelly_settings.exists(), "Shelly settings are missing from /etc/skel"
import json as _json
shelly_cfg = _json.loads(shelly_settings.read_text(encoding="utf-8"))
assert shelly_cfg.get("ThemeMode") == "system", "Shelly must run in system theme mode for the Venom look"
gtk_css = root / "airootfs/etc/skel/.config/gtk-4.0/gtk.css"
assert gtk_css.exists(), "Venom GTK4 accent override is missing from /etc/skel"
assert "accent_bg_color #2588ff" in gtk_css.read_text(encoding="utf-8"), "GTK4 accent must be Venom blue #2588ff"

# --- Rejected black theme REMOVED (Carlos, Dec 8, 2026) + NO GTK3
# user CSS at all (panel-rounding exception TRIED and REMOVED) ---
# The CSS-override theme ("barra pretona" / venom-tema 1.0-1.1) was
# rejected by Carlos on his installed v1 and ordered removed, back to
# the stock v1 look: no user gtk.css paints the windows or menus, the
# bar is stock Materia-dark, the GTK4 file in skel is ONLY the Shelly
# accent above (the exact v1 file), and the Docklike indicators are
# the stock v1 values — the v1 docklike-2.rc carries no
# indicatorColor keys at all (the active indicator takes the theme
# color by default) and the stock gray inactiveColor.
# A later exception — a shape-only gtk-3.0/gtk.css carrying one
# .xfce4-panel border-radius rule to round the floating bar's END
# corners — was tried, bench-proven for the corners, and then REMOVED
# the same day: the bench A/B showed the radius ALSO wraps every
# external-plugin icon (Whisker, Docklike, notification, pulseaudio,
# power, clipman) in a dark disk that does not exist in v1's bar.
# The disks are painted by the panel/plug rendering path once the
# toplevel carries a border-radius (flattening every descendant via
# CSS did not remove them), so rounded corners and v1-straight icons
# cannot coexist in this GTK3/XFCE stack. Carlos's standing rule is
# icons perfectly straight, exactly as v1 — so NO gtk-3.0/gtk.css
# may exist in skel at all. The blanket ban below locks both the
# rejected theme AND the rounding rule out.
gtk3_css_path = root / "airootfs/etc/skel/.config/gtk-3.0/gtk.css"
assert not gtk3_css_path.exists(), "No gtk-3.0/gtk.css may ship in /etc/skel — no user GTK3 CSS at all (the rejected black theme AND the icon-wrapping panel border-radius both stay out; icons render exactly as v1)"
assert "window_bg_color" not in gtk_css.read_text(encoding="utf-8"), "The rejected black-theme palette must not ship in the GTK4 accent file"
docklike_rc = (root / "airootfs/etc/skel/.config/xfce4/panel/docklike-2.rc").read_text(encoding="utf-8")
assert "inactiveColor=rgb(119,118,123)" in docklike_rc, "Docklike inactive indicator must be the stock v1 gray rgb(119,118,123)"
assert "indicatorColor=rgb(37,136,255)" not in docklike_rc, "Docklike must not pin the rejected theme's blue indicator color"
assert ".config/shelly" in pacstrap_script, "venom-pacstrap must seed .config/shelly into the target /etc/skel"
assert ".config/shelly" in apply_desktop, "venom-apply-desktop must copy .config/shelly into the installed system"

# --- Loja Venom: the store is called "Loja Venom", not "Shelly" ---
# Shelly is the engine (package and binary stay "shelly"), but the user
# only ever sees "Loja Venom": its own launcher, the Venom snake icon,
# and Shelly's own menu entry hidden.
loja_desktop = root / "airootfs/usr/share/applications/loja-venom.desktop"
assert loja_desktop.exists(), "Loja Venom launcher is missing"
loja_text = loja_desktop.read_text(encoding="utf-8")
assert "Name=Loja Venom" in loja_text, "Store launcher must be named Loja Venom"
assert "Name=Shelly" not in loja_text, "Store launcher must not be named Shelly"
assert "Exec=/usr/bin/shelly-ui" in loja_text, "Loja Venom must launch Shelly's GUI binary shelly-ui (not the shelly CLI)"
assert "Icon=venom" in loja_text, "Loja Venom launcher must use the Venom icon"
assert "pamac" not in loja_text.lower(), "Loja Venom launcher must not mention Pamac"
# Shelly's own menu entry must be hidden — but NOT by a static file in
# airootfs/usr/share/applications: mkarchiso copies airootfs into the live
# root before pacstrap, so the shelly package then refuses to install
# ("com.shellyorg.shelly.desktop exists in filesystem", run #107). The
# hiding is applied in customize_airootfs.sh after the package is
# installed, and venom-pacstrap copies the hidden file into the installed
# system from the live root.
shelly_override = root / "airootfs/usr/share/applications/com.shellyorg.shelly.desktop"
assert not shelly_override.exists(), "Shelly menu-entry override must NOT ship as a static airootfs file (it breaks pacstrap; hide it in customize_airootfs.sh instead)"
assert "com.shellyorg.shelly.desktop" in customize_text, "customize_airootfs.sh must hide Shelly's own menu entry"
assert "NoDisplay=true" in customize_text, "Shelly's own menu entry must be hidden (NoDisplay=true) in customize_airootfs.sh"
assert "usr/share/applications/loja-venom.desktop" in pacstrap_script, "venom-pacstrap must copy the Loja Venom launcher into the installed system"
assert "usr/share/applications/com.shellyorg.shelly.desktop" in pacstrap_script, "venom-pacstrap must copy the Shelly menu-entry override into the installed system"

# --- "Sobre o Venom OS": Venom's own system panel (Carlos, Dec 6, 2026) ---
# Replaces the generic XFCE system info: install date, days-using counter,
# live memory + processor bars, system info rows. python/python-gobject
# are in the installed manifest for it (the live session cannot run it).
sobre_app = root / "airootfs/usr/local/bin/venom-sobre"
assert sobre_app.exists(), "Sobre o Venom OS app is missing"
_sobre_text = sobre_app.read_text(encoding="utf-8")
assert "venom-install-date" in _sobre_text, "Sobre app must read the install date"
assert "Você usa o Venom OS há" in _sobre_text, "Sobre app must show the days-using counter"
sobre_launcher = root / "airootfs/usr/share/applications/sobre-venom.desktop"
assert sobre_launcher.exists(), "Sobre o Venom OS launcher is missing"
_sobre_launcher_text = sobre_launcher.read_text(encoding="utf-8")
assert "Name=Sobre o Venom OS" in _sobre_launcher_text, "Sobre launcher must be named Sobre o Venom OS"
assert "Exec=/usr/local/bin/venom-sobre" in _sobre_launcher_text, "Sobre launcher must run venom-sobre"
assert "venom-install-date" in pacstrap_script, "venom-pacstrap must record the install date in the target"
assert "/usr/local/bin/venom-sobre" in pacstrap_script, "venom-pacstrap must copy the Sobre app into the installed system"
assert "usr/share/applications/sobre-venom.desktop" in pacstrap_script, "venom-pacstrap must copy the Sobre launcher into the installed system"
assert "python" in packages and "python-gobject" in packages, "Installed manifest must include python + python-gobject for the Sobre app"
assert "usr/share/icons/hicolor/256x256/apps/venom.png" in pacstrap_script, "venom-pacstrap must copy the Venom icon into the installed system"
assert "venom-icon.png" in build_script and "hicolor/256x256/apps/venom.png" in build_script, "build-iso.sh must generate the Venom icon from the branding PNG (no binary in the profile)"
assert not (root / "airootfs/usr/share/icons/hicolor/256x256/apps/venom.png").exists(), "Venom icon must be generated at build time, not stored as a binary (the GitHub push cannot carry binaries)"

# --- Whisker (Iniciar) button: round serpent-face logo (Carlos, Dec 8, 2026) ---
# The menu button uses its own icon name "venom-menu" (the round
# serpent-face logo, same art as the browser icon), generated by
# build-iso.sh from the Calamares branding PNG exactly like the
# "venom" icon above, and copied into the installed system by
# venom-pacstrap. The rendered size comes from the panel icon-size
# (see the panel-1 icon-size in xfce4-panel.xml), which is 22 — the
# v1 value: the logo art is full-bleed (the disc fills the canvas, no
# transparent margin), so it renders at the full 22px, unlike the old
# "venom" icon whose glyph measured only ~16px inside its canvas. A
# bigger button is NOT possible without enlarging every standalone
# right-side plugin too: xfce4-panel's icon-size is per-panel only
# (see the panel icon-size assertion below).
assert 'name="button-icon" type="string" value="venom-menu"' in _panel_text, "Whisker button-icon must be the round serpent logo (venom-menu)"
assert "usr/share/icons/hicolor/256x256/apps/venom-menu.png" in pacstrap_script, "venom-pacstrap must copy the Whisker menu icon into the installed system"
assert "venom-menu.png" in build_script and "hicolor/256x256/apps/venom-menu.png" in build_script, "build-iso.sh must generate the Whisker menu icon from the branding PNG (no binary in the profile)"
assert not (root / "airootfs/usr/share/icons/hicolor/256x256/apps/venom-menu.png").exists(), "Whisker menu icon must be generated at build time, not stored as a binary (the GitHub push cannot carry binaries)"
assert (root / "calamares/branding/venom/venom-menu.png.b64").exists(), "Whisker menu logo transport (venom-menu.png.b64) is missing from the Calamares branding"

# --- "Modo Noturno": Venom's own night light for XFCE (Carlos, Dec 7, 2026) ---
# GNOME's night light is the gsd-color plugin driving the compositor's
# gamma; XFCE has no such service, so the Venom tool applies the color
# temperature through XRandR gamma (the Redshift technique). The GUI is
# a GTK 4 window in the Venom look; the schedule is followed by the
# --watch loop started from the session autostart entry (this profile
# wires no systemd user units anywhere — system services only — so the
# autostart pattern of venom-wallpaper is the house pattern).
nightlight_app = root / "airootfs/usr/local/bin/venom-nightlight"
assert nightlight_app.exists(), "Modo Noturno tool is missing"
_nightlight_text = nightlight_app.read_text(encoding="utf-8")
assert "Modo Noturno" in _nightlight_text, "Night light tool must be titled Modo Noturno"
assert "kelvin_to_rgb" in _nightlight_text, "Night light tool must convert Kelvin to RGB gamma"
assert "sun_times" in _nightlight_text, "Night light tool must compute sunrise/sunset offline (GNOME parity: sunset-to-sunrise schedule)"
assert '"temperature": 4000' in _nightlight_text, "Night light default temperature must be 4000 K (GNOME's default)"
assert "xrandr" in _nightlight_text, "Night light tool must apply gamma through xrandr"
assert '"--apply" in argv' in _nightlight_text and '"--watch" in argv' in _nightlight_text, "Night light tool must support the --apply and --watch modes"
assert "nightlight.conf" in _nightlight_text, "Night light tool must persist settings in ~/.config/venom/nightlight.conf"
assert '["/usr/local/bin/venom-nightlight"]="0:0:755"' in profiledef_text, "profiledef must mark venom-nightlight executable"
nightlight_launcher = root / "airootfs/usr/share/applications/venom-nightlight.desktop"
assert nightlight_launcher.exists(), "Modo Noturno launcher is missing"
_nightlight_launcher_text = nightlight_launcher.read_text(encoding="utf-8")
assert "Name=Modo Noturno" in _nightlight_launcher_text, "Night light launcher must be named Modo Noturno"
assert "Exec=/usr/local/bin/venom-nightlight" in _nightlight_launcher_text, "Night light launcher must run venom-nightlight"
nightlight_autostart = root / "airootfs/etc/xdg/autostart/venom-nightlight-apply.desktop"
assert nightlight_autostart.exists(), "Modo Noturno autostart entry is missing"
_nightlight_autostart_text = nightlight_autostart.read_text(encoding="utf-8")
assert "Exec=/usr/local/bin/venom-nightlight --watch" in _nightlight_autostart_text, "Night light autostart entry must run venom-nightlight --watch"
assert "/usr/local/bin/venom-nightlight" in pacstrap_script, "venom-pacstrap must copy the Modo Noturno tool into the installed system"
assert "usr/share/applications/venom-nightlight.desktop" in pacstrap_script, "venom-pacstrap must copy the Modo Noturno launcher into the installed system"
assert "etc/xdg/autostart/venom-nightlight-apply.desktop" in pacstrap_script, "venom-pacstrap must copy the Modo Noturno autostart entry into the installed system"
assert "xorg-xrandr" in packages, "Installed manifest must include xorg-xrandr (the Modo Noturno tool drives xrandr)"

# --- Calamares installer: visible on the live desktop + its scripts executable ---
# (Carlos, Dec 6, 2026: the installer must be seen and must install Venom.)
# The live desktop shows an "Instalar o Venom OS" icon (skel/Desktop is
# copied into the live user's home; venom-pacstrap does not copy Desktop/,
# so the icon is live-only). Since Dec 7, 2026 the icon launches Venom's
# OWN graphical installer (venom-installer, Carlos's order — Calamares
# stays in the ISO for now but nothing on the desktop launches it).
installer_icon = root / "airootfs/etc/skel/Desktop/install-venom.desktop"
assert installer_icon.exists(), "Live desktop installer icon is missing"
_installer_text = installer_icon.read_text(encoding="utf-8")
assert "Name=Instalar o Venom OS" in _installer_text, "Installer icon must be named Instalar o Venom OS"
assert "Exec=pkexec /usr/local/bin/venom-installer" in _installer_text, "Installer icon must launch venom-installer elevated via pkexec"
assert "Icon=venom" in _installer_text, "Installer icon must use the Venom snake icon"
# Git stores every file as 0644 and mkarchiso copies airootfs with those
# modes — but Calamares shellprocess execs venom-pacstrap and
# venom-apply-desktop directly (no shell), and venom-os-release is guarded
# by [[ -x ]]. Without a build-time chmod the install itself would fail
# with Permission denied (found in the pre-build verification of Dec 6).
assert "chmod 0755 /usr/local/bin/venom" in customize_text, "customize_airootfs.sh must chmod the Venom scripts executable in the live ISO"
# The installer launcher must be executable in the live system: a
# non-executable .desktop file on the Desktop makes XFCE show the
# "untrusted application launcher" dialog and Calamares never opens
# (QEMU retest of build #119, Dec 6, 2026). Git stores every file as
# 0644, so customize_airootfs.sh sets +x on the skel copy and on the
# live user's copy at build time.
assert "chmod 0755 /etc/skel/Desktop/install-venom.desktop" in customize_text, "customize_airootfs.sh must make the installer launcher executable in the live system (skel copy)"
assert "chmod 0755 /home/liveuser/Desktop/install-venom.desktop" in customize_text, "customize_airootfs.sh must make the installer launcher executable in the live system (live-user copy)"
assert "s/#444444/#2588ff/g" in customize_text, "Venom overlay generation must recolor the ColorScheme-Text #444444 (6 icons use it as the main color, the rest use #dfdfdf)"
assert '"/usr/local/bin/venom-pacstrap' in (root / "calamares/modules/pacstrap.conf").read_text(encoding="utf-8"), "Calamares pacstrap step must run venom-pacstrap (installs Venom, never bare Arch)"
assert '"/usr/local/bin/venom-apply-desktop' in (root / "calamares/modules/venom-desktop.conf").read_text(encoding="utf-8"), "Calamares desktop step must run venom-apply-desktop (applies the Venom look)"
# The Venom monitor replaces the XFCE one: the generic "Sobre o Xfce"
# entry (xfce4-about.desktop, from libxfce4ui) is hidden with NoDisplay
# in the live system (customize) and in the installed system (pacstrap),
# so the menu shows only "Sobre o Venom OS" as the system information.
assert "about_desktop=/usr/share/applications/xfce4-about.desktop" in customize_text, "customize_airootfs.sh must hide the generic XFCE About entry in the live system"
assert "$target_root/usr/share/applications/xfce4-about.desktop" in pacstrap_script, "venom-pacstrap must hide the generic XFCE About entry in the installed system too"

# --- Venom XFCE bottom bar, desktop icons and Thunar actions (skel) ---
# Authored fresh for Venom; no BigCommunity files were copied.
panel_path = root / "airootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml"
assert panel_path.exists(), "Venom XFCE panel config is missing"
panel = panel_path.read_text(encoding="utf-8")
assert 'value="p=10' in panel, "Panel must use the floating bottom position (p=10)"
assert '<property name="size" type="uint" value="40"/>' in panel, "Panel must be 40px"
# Floating bar (Carlos, Dec 8, 2026): length 97 leaves ~20px margins
# per side. The bar's end corners stay SQUARE: the CSS border-radius
# that rounded them also wrapped every external-plugin icon in a
# dark disk (bench A/B, Dec 8, 2026) and was removed — see the gtk.css
# guard above. The middle of the bar and every icon render exactly
# as v1.
assert '<property name="length" type="uint" value="97"/>' in panel, "Panel must float at length 97"
for plugin in ("whiskermenu", "docklike", "separator", "notification-plugin", "systray", "pulseaudio", "power-manager-plugin", "clipman", "clock", "showdesktop"):
    assert f'value="{plugin}"' in panel, f"Panel is missing plugin {plugin}"
# No separate launcher plugin (was plugin-3, the Settings gear): the gear
# is a Docklike pinned icon (docklike-2.rc), so its window groups under it
# instead of duplicating beside it (QEMU retest of build #119, Dec 6, 2026).
assert 'value="launcher"' not in panel, "Panel must not use a separate launcher plugin (pinned apps live in Docklike)"
# Two visible separator lines between the Whisker button and Docklike
# (Carlos, Dec 8, 2026: "duas barrinhas" setting the menu apart from
# the file manager). They are plugin-12 and plugin-13 — NEW ids, so no
# existing plugin was renumbered (docklike stays plugin-2, its
# docklike-2.rc depends on it). Separator style enum (xfce4-panel 4.20
# separator plugin; order verified in the style list of the
# separator-dialog.glade embedded in libseparator.so):
# 0=Transparent, 1=Separator (drawn line), 2=Handle, 3=Dots.
# expand=false keeps them thin. plugin-4 remains the transparent
# expanding spacer (style 0) before the right-side plugins.
import re as _re
_ids = [int(v) for v in _re.findall(r'<property name="plugin-ids" type="array">(.*?)</property>', panel, _re.S)[0].replace('<value type="int" value="', ' ').replace('"/>', ' ').split()]
assert _ids == [1, 12, 13, 2, 4, 5, 6, 7, 8, 9, 10, 11], f"Panel plugin order must be Whisker, the two separator lines, Docklike, spacer, then the right side (got {_ids})"
for _sep in (12, 13):
    _m = _re.search(rf'<property name="plugin-{_sep}" type="string" value="separator">\s*<property name="expand" type="bool" value="false"/>\s*<property name="style" type="uint" value="1"/>\s*</property>', panel)
    assert _m, f"Panel plugin-{_sep} must be a thin visible separator line (separator, expand=false, style=1)"
assert panel.count('value="separator"') == 3, "Panel must have exactly three separator plugins (the two visible lines plugin-12/13 + the transparent spacer plugin-4)"
assert '<property name="plugin-4" type="string" value="separator">' in panel and '<property name="expand" type="bool" value="true"/>' in panel and '<property name="style" type="uint" value="0"/>' in panel, "plugin-4 must stay the transparent expanding spacer (separator, expand=true, style=0)"
assert 'value="%R"' in panel, "Clock must use 24h format (%R)"
# Clock click opens the Venom calendar (Carlos, Dec 8, 2026: the stock
# XFCE calendar popup is "muito feio"; the big Cinnamon-style Venom
# calendar replaces it). Mechanism: the stock clock plugin's OWN
# supported "command" property — verified in the configure dialog
# embedded in libclock.so (xfce4-panel 4.20.8): "If set, this command
# is run when the plugin is left-clicked, instead of displaying the
# default calendar." The clock plugin, its %R format and its position
# stay exactly as v1; only the click action changes. plugin-10 must
# carry command=venom-calendario, and the app must exist in the profile.
_m = _re.search(r'<property name="plugin-10" type="string" value="clock">(.*?)</property>', panel, _re.S)
assert _m and '<property name="command" type="string" value="venom-calendario"/>' in _m.group(1), "Clock plugin-10 must run venom-calendario on left-click (its own supported 'command' property)"
assert (root / "airootfs/usr/local/bin/venom-calendario").exists(), "venom-calendario must exist in the profile (the clock's click command)"
assert 'install -D -m 0755 /usr/local/bin/venom-calendario "$target_root/usr/local/bin/venom-calendario"' in pacstrap_script, "venom-pacstrap must copy venom-calendario into the installed system (the panel config travels there; the tool must travel too, or the installed clock click does nothing)"
# General guard for that defect class: EVERY Venom tool invoked by a
# desktop config that venom-pacstrap copies into the installed system
# (launchers, autostart entries, the panel clock command) must itself
# be in venom-pacstrap's copy list — a target config pointing at a
# tool the target never receives is a dead control (the build #147
# QEMU install test caught exactly this with the clock).
_referenced_tools = set()
for _cfg_path in (root / "airootfs/usr/share/applications/sobre-venom.desktop",
                  root / "airootfs/usr/share/applications/venom-nightlight.desktop",
                  root / "airootfs/etc/xdg/autostart/venom-nightlight-apply.desktop",
                  root / "airootfs/etc/xdg/autostart/venom-wallpaper.desktop"):
    _referenced_tools.update(_re.findall(r"Exec=(?:/usr/local/bin/)?(venom-[a-z-]+)", _cfg_path.read_text(encoding="utf-8")))
_referenced_tools.update(_re.findall(r'name="command" type="string" value="(venom-[a-z-]+)"', panel))
assert "venom-calendario" in _referenced_tools, "The audit must see the panel clock's venom-calendario reference (else it guards nothing)"
for _tool in sorted(_referenced_tools):
    assert f'install -D -m 0755 /usr/local/bin/{_tool} "$target_root/usr/local/bin/{_tool}"' in pacstrap_script, f"venom-pacstrap must copy {_tool} into the installed system (a desktop config that travels there invokes it)"
# Panel icon-size 22 — the v1 (build #128) value (Carlos, Dec 6 +
# Dec 8, 2026). xfce4-panel's icon-size is a PER-PANEL setting
# (upstream design since 4.13.4); the standalone right-side plugins
# (notification, pulseaudio, power-manager, clipman) have NO
# per-plugin icon-size: all four size their button from
# xfce_panel_plugin_get_icon_size() (verified in the plugin
# binaries), and an "icon-size" property under /plugins/plugin-N in
# xfconf is ignored by the panel (verified empirically in the chroot
# bench, int and uint alike). At panel icon-size 35 the Whisker
# round serpent logo renders ~35px, but ALL FOUR right-side plugins
# render ~31-33px with it — Carlos rejected that bar (Dec 8, 2026).
# At 22 the whole bar renders exactly as v1 and the logo renders at
# 22px (full-bleed art). The systray keeps its OWN 22px (Dec 6,
# 2026: tray items small and neat; 30px was tried live for them and
# rejected as too giant/ugly). Exactly two "icon-size" properties
# may exist in the panel config: panel-1's and the systray's — a
# third one under a plugin would be dead config (the panel ignores
# it), so forbid it here.
assert '<property name="icon-size" type="uint" value="22"/>' in panel, "Panel icon-size must be 22px (v1 value; xfce4-panel icon-size is per-panel only — 35 also enlarges all right-side plugins, rejected by Carlos)"
assert panel.count('name="icon-size"') == 2, "Panel config must carry exactly two icon-size properties (panel-1 + systray); per-plugin icon-size is ignored by xfce4-panel and must not be added as dead config"
assert '<property name="icon-size" type="int" value="22"/>' in panel, "Systray icons must be 22px (small and neat, Carlos Dec 6, 2026)"
assert '<property name="square-icons" type="bool" value="true"/>' in panel, "Systray icons must be square"
assert '<property name="symbolic-icons" type="bool" value="true"/>' in panel, "Systray icons must be symbolic"
# Battery tray look, copied from Big Linux Community (Dec 6, 2026):
# icon only (no percentage label) and no legacy systray icon of its own,
# so the panel plugin is the only battery icon. Their tray look is
# otherwise the bigicons-papient-dark icon theme (package
# bigicons-papient, BigLinux GitLab) — installed since Carlos approved it
# (Dec 6, 2026) — but the active theme is Venom's own BLUE overlay on
# top of it (Carlos chose the blue version, Dec 6, 2026): see the
# installed manifest, build-aur-packages.sh and the IconThemeName and
# overlay asserts above.
pm_path = root / "airootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-power-manager.xml"
assert pm_path.exists(), "xfce4-power-manager config is missing (battery tray look)"
pm = pm_path.read_text(encoding="utf-8")
assert '<property name="show-tray-icon" type="bool" value="false"/>' in pm, "Power manager must not show its own legacy systray icon (panel plugin is the only battery)"
assert '<property name="show-panel-label" type="int" value="0"/>' in pm, "Battery must show as icon only, with no percentage label"
assert "loja-venom.desktop" in panel, "Whisker favorites must include Loja Venom (loja-venom.desktop), not Pamac"
assert "com.shellyorg.shelly.desktop" not in panel, "Whisker favorites must not include Shelly's own desktop file (the store is Loja Venom)"
assert "venom-mensagens.desktop" in panel, "Whisker favorites must include Venom Mensagens (WhatsApp + Telegram)"
# Organized Whisker menu (not the jumbled defaults): fixed size, one clean
# line per favorite, no "Recently Used" page, search top / categories right /
# commands bottom, categories sorted, no hover-switching.
for prop, val in (("menu-width", "980"), ("menu-height", "650"), ("menu-opacity", "100"),
                  ("recent-items-max", "0"), ("view-mode", "1"), ("default-category", "0"),
                  ("launcher-icon-size", "3"), ("category-icon-size", "0")):
    assert f'<property name="{prop}" type="int" value="{val}"/>' in panel, f"Whisker menu must set {prop}={val}"
# Whiskermenu 2.10.1 layout (proven in the QEMU retest of build #119,
# Dec 6, 2026 — three live combinations were tried): categories-alternate
# reads the opposite way from its name (true = categories on the LEFT,
# false = RIGHT); commands-alternate=false puts the command buttons on the
# same row as the user profile, true moves them up next to the search box;
# profile-alternate=true moves the profile AND the command buttons to the
# bottom. The design (search top, commands bottom, categories right) needs
# categories-alternate=false, commands-alternate=false and
# profile-alternate=true — do not "fix" these back.
for prop in ("launcher-show-name", "category-show-name", "sort-categories",
             "show-command-settings", "show-command-lockscreen", "show-command-logout",
             "show-command-shutdown", "show-button-icon",
             "position-profile-alternate"):
    assert f'<property name="{prop}" type="bool" value="true"/>' in panel, f"Whisker menu must set {prop}=true"
for prop in ("launcher-show-description", "hover-switch-category", "favorites-in-recent",
             "position-search-alternate", "position-categories-alternate",
             "position-commands-alternate",
             "position-categories-horizontal",
             "stay-on-focus-out",
             "show-command-switchuser", "show-command-restart"):
    assert f'<property name="{prop}" type="bool" value="false"/>' in panel, f"Whisker menu must set {prop}=false"
docklike = (root / "airootfs/etc/skel/.config/xfce4/panel/docklike-2.rc").read_text()
assert "venom-mensagens" in docklike, "Docklike Taskbar must pin Venom Mensagens"
assert "xfce4-settings-manager" in docklike, "Docklike Taskbar must pin the Settings gear (xfce4-settings-manager)"
assert 'value="shelly.desktop"' not in panel, "Whisker favorites must use the Loja Venom desktop file loja-venom.desktop, not shelly.desktop"
assert "pamac" not in panel.lower(), "Whisker favorites must not include Pamac"
for forbidden in ("brave", "ashyterm", "plank", "comm-menu", "forja", "bigcommunity", "big-comm"):
    assert forbidden not in panel.lower(), f"Panel config must not contain {forbidden}"

docklike_path = root / "airootfs/etc/skel/.config/xfce4/panel/docklike-2.rc"
assert docklike_path.exists(), "Docklike pinned-apps config is missing"
docklike = docklike_path.read_text(encoding="utf-8")
assert "pinned=thunar;firefox;xfce4-terminal;venom-mensagens;xfce4-settings-manager" in docklike, "Docklike must pin thunar;firefox;xfce4-terminal;venom-mensagens;xfce4-settings-manager"
assert "brave" not in docklike and "ashyterm" not in docklike, "Docklike must not pin Brave or ashyterm"
assert "forceIconSize=false" in docklike, "Docklike must not force a fixed icon size (icons scale with the 40px panel, like Big Linux)"
assert "showPreviews=true" in docklike, "Docklike must show window previews on hover"

desktop_path = root / "airootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml"
assert desktop_path.exists(), "Venom desktop-icons config is missing"
desktop = desktop_path.read_text(encoding="utf-8")
assert 'name="show-home" type="bool" value="true"' in desktop, "Desktop must show the Home icon"
assert 'name="show-trash" type="bool" value="true"' in desktop, "Desktop must show the Trash icon"
assert "venom" in desktop.lower(), "Desktop config must use Venom branding"
assert "forja" not in desktop.lower(), "Desktop config must not contain the old distro name"
# Venom wallpaper (Carlos, Dec 6, 2026): blue snake face on pure black,
# centred. The desktop must point at the wallpaper file (zoomed) so the
# live and installed desktops show it instead of the stock XFCE image.
assert 'name="image-path" type="string" value="/usr/share/backgrounds/venom/venom-wallpaper.png"' in desktop, "Desktop must use the Venom wallpaper"
assert 'name="image-style" type="int" value="5"' in desktop, "Desktop wallpaper must be zoomed (image-style 5)"
# System-wide desktop default (build #120): the Venom wallpaper must also
# be the default in /etc/xdg, so a fresh user/session gets it even if the
# skel copy is not applied in time — the live session of build #119 showed
# the stock XFCE wallpaper on first boot.
xdg_desktop_path = root / "airootfs/etc/xdg/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml"
assert xdg_desktop_path.exists(), "System-wide xfce4-desktop default is missing (Venom wallpaper)"
xdg_desktop = xdg_desktop_path.read_text(encoding="utf-8")
assert 'name="image-path" type="string" value="/usr/share/backgrounds/venom/venom-wallpaper.png"' in xdg_desktop, "System-wide desktop default must set the Venom wallpaper"
assert 'name="image-style" type="int" value="5"' in xdg_desktop, "System-wide desktop default wallpaper must be zoomed (image-style 5)"

uca_path = root / "airootfs/etc/skel/.config/Thunar/uca.xml"
assert uca_path.exists(), "Thunar custom actions are missing"
uca = uca_path.read_text(encoding="utf-8")
assert "xfce4-terminal --working-directory=%f" in uca, "Thunar must offer Open Terminal Here with xfce4-terminal"
assert "sudo thunar %f" in uca, "Thunar must offer Open as root with sudo thunar"
assert "ashyterm" not in uca and "mystiq" not in uca, "Thunar actions must not need BigCommunity-only apps"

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

apply_path = root / "airootfs/usr/local/bin/venom-apply-desktop"
assert apply_path.exists(), "venom-apply-desktop script is missing from the live airootfs"
apply_script = apply_path.read_text(encoding="utf-8")
assert ".config/xfce4" in apply_script and ".config/Thunar" in apply_script and ".config/gtk-3.0" in apply_script, "venom-apply-desktop must copy the XFCE, Thunar and GTK skel config"
assert '"$target_root"/home/*' in apply_script, "venom-apply-desktop must iterate the target's user homes"
assert "uid < 1000" in apply_script, "venom-apply-desktop must only apply the desktop to regular users (UID >= 1000)"
assert "chown -R" in apply_script, "venom-apply-desktop must fix ownership of the copied config"
assert "/etc/skel" in apply_script, "venom-apply-desktop must seed the target's /etc/skel as a fallback"

# There is only one settings.conf (calamares/settings.conf); the old
# duplicate at airootfs/etc/calamares/settings.conf must stay gone —
# build-iso.sh installs the repo copy into the ISO at build time.
assert not (root / "airootfs/etc/calamares/settings.conf").exists(), "Duplicate airootfs Calamares settings.conf must stay removed"

# --- Calamares branding: Venom OS logo (from Carlos's installer screenshot) ---
branding_path = root / "calamares/branding/venom/branding.desc"
assert branding_path.exists(), "Venom Calamares branding is missing"
branding = yaml.safe_load(branding_path.read_text())
assert branding.get("componentName") == "venom", "Branding componentName must be venom"
# Calamares 3.4 format: names under strings:, images under images: (the
# old flat top-level keys are legacy). The slideshow key must exist:
# Calamares 3.4.2 fails on a missing slideshow (QEMU retest of build #117,
# Dec 6, 2026); ours is a single-image list (the logo), no QML needed.
_strings = branding.get("strings", {})
_images = branding.get("images", {})
assert _strings.get("productName") == "Venom OS", "Branding strings.productName must be Venom OS"
assert _images.get("productLogo") == "venom-logo.png", "Branding must use the Venom sidebar logo"
assert _images.get("productIcon") == "venom-icon.png", "Branding must use the Venom snake icon"
assert "productName" not in branding, "Branding must use the Calamares 3.4 strings: map, not the legacy flat productName key"
assert "productLogo" not in branding and "productIcon" not in branding, "Branding must use the Calamares 3.4 images: map, not legacy flat image keys"
assert branding.get("slideshow"), "Branding must define a slideshow (Calamares 3.4.2 fails without one)"
# The style: map is REQUIRED: without it Calamares 3.4.2 exits 1 with
# FATAL "invalid node: first invalid key: style" and the installer never
# opens (proven in the QEMU retest of build #119, Dec 6, 2026).
_style = branding.get("style", {})
assert _style.get("sidebarBackground") == "#05070a", "Branding sidebar must be near-black #05070a, matching Carlos's installer design photo (Dec 7, 2026)"
assert _style.get("sidebarText"), "Branding must define style.sidebarText"
assert _style.get("sidebarTextSelect"), "Branding must define style.sidebarTextSelect"
assert _style.get("sidebarTextHighlight"), "Branding must define style.sidebarTextHighlight"
# welcomeStyleCalamares is not a Calamares 3.4 key: with it present the
# installer exits 1 with FATAL "invalid node: first invalid key: style"
# (QEMU retest of build #119, Dec 6, 2026) and never opens.
assert "welcomeStyleCalamares" not in branding, "Branding must not set welcomeStyleCalamares (Calamares 3.4.2 rejects it)"
# The branding stylesheet darkens the content area to match the design
# photo (Carlos, Dec 7, 2026); Calamares applies a branding component's
# stylesheet.qss to the UI automatically.
_qss_path = root / "calamares/branding/venom/stylesheet.qss"
assert _qss_path.exists(), "Branding stylesheet.qss is missing (dark content area, Carlos, Dec 7, 2026)"
_qss = _qss_path.read_text()
assert "#101216" in _qss and "#2588ff" in _qss, "Branding stylesheet must paint the dark content area with Venom blue selections"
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
# Venom wallpaper (Carlos, Dec 6, 2026): blue snake face on pure black.
# Same base64 transport as the branding logos; the workflows decode it
# before the check runs, and venom-pacstrap copies it into the installed
# system (applications loop).
wallpaper_path = root / "airootfs/usr/share/backgrounds/venom/venom-wallpaper.png"
assert wallpaper_path.exists() and wallpaper_path.stat().st_size > 0, "Venom wallpaper file is missing"
wallpaper_b64 = root / "airootfs/usr/share/backgrounds/venom/venom-wallpaper.png.b64"
assert wallpaper_b64.exists(), "Encoded wallpaper is missing"
assert _b64.b64decode(wallpaper_b64.read_text()) == wallpaper_path.read_bytes(), "Encoded wallpaper .b64 does not match venom-wallpaper.png"
assert "usr/share/backgrounds/venom/venom-wallpaper.png" in pacstrap_script, "venom-pacstrap must copy the Venom wallpaper into the installed system"
for workflow_file in (".github/workflows/build-iso.yml", ".github/workflows/static-checks.yml"):
    workflow_text = (root / workflow_file).read_text()
    assert "base64 -d airootfs/usr/share/backgrounds/venom/venom-wallpaper.png.b64" in workflow_text, f"{workflow_file} must decode the Venom wallpaper before the check"
assert "productWallpaper" not in branding and "productWallpaper" not in _images, "Branding must not reference a wallpaper file that does not exist"
assert "calamares/branding" in build_script, "build-iso.sh must copy the Calamares branding into the live ISO"

# --- Venom wallpaper fallback + session-start hook (build #120) ---
# Root cause (QEMU retest of build #119, Dec 6, 2026): the skel and
# /etc/xdg xfce4-desktop.xml set image-path only under monitor0, but the
# real output is Virtual-1 (QEMU) / eDP-1 / HDMI-1 (real hardware), so
# xfdesktop 4.20 falls back to /usr/share/backgrounds/xfce/xfce-blue.jpg.
# Two mechanisms, both proven in the QEMU retest, make the snake render:
# (a) a genuine JPEG of the snake at xfce-blue.jpg (raw PNG bytes at a
# .jpg path render black); (b) a session-start hook that sets image-path
# for the real monitor name via xfconf-query and reloads xfdesktop.
# JPEG fallback: the JPEG travels as base64 (same transport as the
# wallpaper PNG); customize_airootfs.sh decodes it over the stock
# xfce-blue.jpg at build time, and venom-pacstrap copies the decoded
# file into the installed system too.
snake_b64 = root / "airootfs/usr/share/backgrounds/venom/snake.jpg.b64"
assert snake_b64.exists(), "Encoded snake JPEG fallback is missing"
_snake_jpg = _b64.b64decode(snake_b64.read_text())
assert len(_snake_jpg) > 0 and _snake_jpg[:3] == b"\xff\xd8\xff", "Encoded snake fallback must decode to a genuine JPEG (JFIF magic), not PNG bytes"
assert "snake.jpg.b64" in customize_text and "xfce-blue.jpg" in customize_text, "customize_airootfs.sh must decode the snake JPEG over the stock xfce-blue.jpg fallback"
assert "usr/share/backgrounds/xfce/xfce-blue.jpg" in pacstrap_script, "venom-pacstrap must copy the snake JPEG fallback into the installed system"
# Session-start hook: a script + XDG autostart entry (every user, live
# and installed). The script must wait for the session, read the
# connected output from xrandr, set image-path + image-style for that
# monitor via xfconf-query and reload xfdesktop — and must never fail
# the session (the JPEG fallback covers a hook failure).
hook_script = root / "airootfs/usr/local/bin/venom-wallpaper"
assert hook_script.exists(), "Venom wallpaper hook script is missing"
_hook_text = hook_script.read_text(encoding="utf-8")
assert "xfconf-query" in _hook_text and "xrandr" in _hook_text, "Wallpaper hook must use xrandr + xfconf-query to set the real monitor's wallpaper"
assert "xfdesktop --reload" in _hook_text, "Wallpaper hook must reload xfdesktop after setting the wallpaper"
assert "/usr/share/backgrounds/venom/venom-wallpaper.png" in _hook_text, "Wallpaper hook must set the Venom wallpaper image-path"
assert "image-style" in _hook_text, "Wallpaper hook must set the wallpaper image-style"
hook_desktop = root / "airootfs/etc/xdg/autostart/venom-wallpaper.desktop"
assert hook_desktop.exists(), "Venom wallpaper autostart entry is missing"
_hook_desktop_text = hook_desktop.read_text(encoding="utf-8")
assert "Exec=/usr/local/bin/venom-wallpaper" in _hook_desktop_text, "Wallpaper autostart entry must run venom-wallpaper"
assert "/usr/local/bin/venom-wallpaper" in pacstrap_script, "venom-pacstrap must copy the wallpaper hook script into the installed system"
assert "etc/xdg/autostart/venom-wallpaper.desktop" in pacstrap_script, "venom-pacstrap must copy the wallpaper autostart entry into the installed system"
# Tray blue (build #120): the systray network/bluetooth icons were
# missing from the Venom overlay in #119 (0 of 194 network-*.svg and 0
# of 5 bluetooth-*.svg), so nm-applet/blueman fell through to the gray
# parent theme — the wired icon in the #119 tray is
# network-wired-activated-symbolic (no network-wired-symbolic.svg
# exists in Papirus-Dark). The overlay generation must copy them too.
assert "network*.svg" in customize_text and "bluetooth*.svg" in customize_text, "customize_airootfs.sh must copy the systray network/bluetooth icons into the Venom overlay"

# The new script must be executable in the ISO image.
assert '["/usr/local/bin/venom-apply-desktop"]="0:0:755"' in profiledef_text, "profiledef must mark venom-apply-desktop executable"

# --- Delivery: the build ends at the GitHub artifact (expires in 1
# day); the public 24-hour link is created OUTSIDE the build by Muse
# (storage.to), because the old in-workflow bashupload step hung the
# run for hours (build #127) and bashupload truncates downloads
# (proven Dec 5, 2026). The checksum must go into the artifact folder
# too, so the artifact really contains ISO + checksum.
build_workflow = (root / ".github/workflows/build-iso.yml").read_text()
assert "retention-days: 1" in build_workflow, "GitHub artifact must expire after 1 day"
assert "name: venom-iso" in build_workflow, "Artifact must be named venom-iso"
assert "tee scripts/out/SHA256SUMS" in build_workflow, "Checksum must be written into scripts/out so it goes into the artifact"
assert "bashupload" not in build_workflow, "bashupload must stay out of the build (broken host: truncates downloads and hangs the run)"

print("Package, XFCE, Firefox, Shelly, Calamares configuration and AUR repository checks passed.")
PY
bash -n profiledef.sh airootfs/root/customize_airootfs.sh
bash -n scripts/build-aur-packages.sh
bash -n scripts/build-iso.sh
bash -n scripts/check-calamares.sh
bash -n airootfs/usr/local/bin/venom-pacstrap
bash -n airootfs/usr/local/bin/venom-apply-desktop
bash -n airootfs/usr/local/bin/venom-wallpaper
