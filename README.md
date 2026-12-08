# Venom OS — ISO profile

Build profile for the **Venom OS** live ISO: Brazilian-only, XFCE,
always the LTS kernel, installer is upstream Calamares, store is Shelly
("Loja Venom"). The profile root is this repository root (flat layout):
`profiledef.sh`, `packages.x86_64`, `pacman.conf`, `airootfs/`,
`syslinux/`, `efiboot/`, `calamares/`, `scripts/`.

The layout is a flat archiso profile structure; the build itself uses
plain upstream archiso (`mkarchiso` from the `archiso` package) with
mkinitcpio and `linux-lts` — no forked mkarchiso, no dracut, no
third-party repository. Only Venom OS identity appears anywhere in
the ISO: the base distribution is only a build base, and nothing of
it is identified, branded or credited in the system.

## Hard rules

- **Brazilian-only**: live session is `pt_BR.UTF-8` only, keyboard
  ABNT2 (`br` / `abnt2` / `abnt2`); Calamares opens in Portuguese.
- **Always LTS kernel**: `linux-lts` + `linux-lts-headers` everywhere;
  the regular `linux` package is blocked by `IgnorePkg = linux` in
  every pacman.conf. Syslinux and systemd-boot entries boot
  `vmlinuz-linux-lts` / `initramfs-linux-lts.img`.
- **XFCE only**: bottom panel (Whisker Menu + Docklike Taskbar),
  Materia-dark + Venom icons (blue tray icons) + Bibata-Modern-Classic, Noto Sans.
- **Apps only**: Firefox, Shelly (as "Loja Venom"), Timeshift,
  Venom Mensagens. No LibreOffice, no Pamac, no Snap — Flatpak yes.
- **Installer installs Venom only**: Calamares runs
  `venom-pacstrap` (shellprocess@pacstrap) with the full Venom
  manifest; the locks in `venom-pacstrap` and `venom-apply-desktop`
  refuse to install a bare system or a stock-looking desktop.
  `scripts/check-calamares.sh` asserts all of this, including that
  no branding, package, repository or configuration from the base
  distribution reaches the live or the installed system (the base
  stays only a base, never identified).
- **System updates are Arch-only** (`pacman -Syu`); Venom apps update
  through the separate terminal commands `venom` / `venom-update` /
  `venom-install` (see `airootfs/etc/pacman-venom.conf`).

## Build

Inside an Arch Linux system or container:

```sh
bash scripts/check-calamares.sh   # static checks (needs python3-yaml)
bash scripts/build-aur-packages.sh  # builds papirus-folders,
                                    # python-clickgen, bibata-cursor-theme,
                                    # calamares, shelly, grub-btrfs-git,
                                    # ckbcomp into /repo and stages the
                                    # venom-mensagens package there
bash scripts/build-iso.sh           # assembles the profile and runs mkarchiso
```

The ISO appears in `scripts/out/`. GitHub Actions builds it on push
(`.github/workflows/build-iso.yml`, manual dispatch too) and publishes
a download link valid for 24 hours (artifact retention 1 day +
bashupload with 24h expiry).

## Known gaps

- **Wallpaper**: the Venom wallpaper (black background, blue snake
  face) is integrated — desktop background in the live and installed
  system; the boot menu (syslinux) and GRUB still use plain dark
  colours (no branded boot image yet).
- **Boot path is the same as the old Arch ISO** (syslinux BIOS flow),
  so this re-base alone does not prove the VM boot failure fixed —
  the ISO still needs a real boot test (QEMU/VM) before it can be
  trusted to boot on Carlos's machine.
