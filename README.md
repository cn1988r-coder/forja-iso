# Venom OS

Arch Linux x86_64 ISO built with the official Archiso profile. The project uses Arch repositories and does not depend on Manjaro repositories or packages.

## Desktop

XFCE desktop, one dark bottom bar (40px, full width):
- XFCE panel with WhiskerMenu on the left, docklike pinned apps
  (Thunar, Firefox, XFCE Terminal), a settings launcher, then systray,
  volume, power, clipboard, clock (24h, `%R`) and show-desktop on the right
- Desktop icons at the top-left: Home ("Início") and Trash ("Lixeira")
- Thunar file manager, XFCE Terminal, Mousepad and Ristretto
- Thunar custom actions: Open Terminal Here (xfce4-terminal) and Open as root
- Materia Dark GTK theme
- Papirus Dark icons with blue folders and Bibata Modern Classic cursor
- Noto Sans typography
- LightDM login and NetworkManager

The bottom-bar layout is adapted from the BigCommunity XFCE config
([big-comm/comm-xfce-config](https://github.com/big-comm/comm-xfce-config),
GPL-3.0) and from the Venom OS XFCE desktop screenshot Carlos sent, which
shows the same one-bottom-bar layout. Only the layout was used: no
BigCommunity or Venom branding, icons, wallpaper or apps were copied.
Venom keeps its own Materia-dark / Papirus-Dark with blue folders / Bibata-Modern-Classic theme instead of
BigCommunity's adw-gtk3-dark / bigicons-papient-dark,
and it uses Firefox and XFCE Terminal instead of Brave and ashyterm.
No Plank dock is used. The Venom menu icon and wallpaper art (dark
blue/black, centred VENOM wordmark) still need to be supplied; until then
the desktop uses a solid dark blue/black background and the WhiskerMenu
falls back to its default icon.

## Timeshift snapshots (Btrfs rollback)

The installed system ships Timeshift in Btrfs mode, cronie (its
scheduler) and grub-btrfs-git (GRUB menu entries for snapshots). On first
boot, `venom-recovery-setup.service` runs `configure-recovery` once: it
writes `/etc/timeshift/timeshift.json` with weekly snapshots (keep 3),
daily snapshots (keep 5), monthly (keep 2) and a boot snapshot (keep 5),
then creates the first snapshot. Old snapshots are deleted automatically
when the count is exceeded, so one new snapshot a week pushes the oldest
one out. If an update breaks the system, boot into a snapshot from the
GRUB menu (grub-btrfsd rebuilds it automatically) and restore with
Timeshift. Timeshift has no "on shutdown" schedule, so the boot snapshot
is used instead of a shutdown snapshot.

## Installer (Calamares)

Calamares installs the system from the live ISO:
- Display manager: LightDM; bootloader: GRUB (UEFI, with EFI fallback)
- Default filesystem: Btrfs, subvolumes `/@`, `/@home`, `/@cache`, `/@log`
- Default timezone: America/Sao_Paulo
- Services enabled on first boot: NetworkManager, bluetooth, lightdm
- Calamares is built from the AUR (`calamares`) and is present on the
  live ISO only — it is NOT installed on the target system.

Gap: Calamares branding is text-only (`calamares/branding/venom/branding.desc`
names Venom OS; `branding: venom` is set in `calamares/settings.conf`). No
logo, icon or wallpaper file is supplied — the Venom logo art still needs to
be provided by Carlos, and no image file was invented. The desktop screenshot
Carlos sent shows only the XFCE desktop, no Calamares window, so it says
nothing about the installer.

### What the installed system gets

Calamares installs the full distro, not a bare Arch install: the pacstrap
step calls `venom-pacstrap`, which installs the whole 65-package manifest
(`arch/airootfs/usr/share/venom/installed-packages.x86_64` — base, XFCE,
Thunar, Firefox, Shelly, LightDM, GRUB, Btrfs, Timeshift, theme packages;
the build appends Ferdium and grub-btrfs-git at build time, so the
installed system has 67 packages). It downloads using the live ISO's `/etc/pacman.conf`, which
includes the local `venom-aur` repository for the AUR packages, then
replaces the target's `/etc/pacman.conf` with the clean official-repo one
(`arch/pacman.conf`, core + extra only), so the installed system updates
from official Arch repos afterwards. It also writes
`GRUB_DISTRIBUTOR="Venom OS"` to the target's `/etc/default/grub`.

Known gap (fixed): the Venom XFCE panel, desktop-icons and Thunar configs
live in `/etc/skel` on the live ISO. They now reach the installed system in
two steps, because the Calamares exec order is pacstrap (before `users`) and
then `users`:
1. `venom-pacstrap` copies the live `/etc/skel/.config/{xfce4,Thunar,gtk-3.0}`
   into the target's `/etc/skel` before `users` runs, so the user created by
   `users` (via useradd -m, which copies /etc/skel into the new home) gets
   the Venom desktop.
2. A new Calamares step `shellprocess@venom-desktop`
   (`calamares/modules/venom-desktop.conf`, script
   `arch/airootfs/usr/local/bin/venom-apply-desktop`) runs immediately after
   `users` and copies the same config explicitly into every regular user's
   home (UID >= 1000), with the right UID:GID ownership — so the result does
   not depend on useradd having copied /etc/skel.

Name: Venom OS (confirmed Dec 5, 2026). The distro was previously called
Forja OS during development; the GitHub repos (forja-iso, forja-updates-,
etc.) have not been renamed yet — only the distro identity inside the ISO
was renamed to Venom.

Browser: Firefox, installed on the live ISO and on the installed system.

Store: Shelly (Shelly-ALPM), the modern GTK4 Arch package manager / app store.
It is installed on the installed system from the AUR package `shelly`
(Shelly is not in the official Arch repositories). Its real desktop file is
`com.shellyorg.shelly.desktop` (verified from the AUR `shelly` PKGBUILD
history — the AUR site itself blocks automated reads; the PKGBUILD installs
`/usr/share/applications/com.shellyorg.shelly.desktop`), which is the
filename used in the Whisker favorites, not `shelly.desktop`. Shelly is
the only store: Pamac was removed Dec 5, 2026, at Carlos's decision —
Pamac is Manjaro's store, and Shelly is the Arch-native one.

Identidade do sistema: o sistema instalado se identifica como Venom OS
(`/etc/os-release` com NAME="Venom OS", ID=venom, ID_LIKE=arch), escrito
pelo instalador (`venom-pacstrap` chama `venom-os-release`) e mantido por
um hook do pacman que o reescreve depois de cada atualização do pacote
`filesystem` (que é o dono original desse arquivo no Arch). A ISO live
também se identifica como Venom OS.

Trava anti-Arch puro: o instalador só consegue instalar o Venom. O
Calamares não tem os módulos `packages`/`unpack` (que instalariam o Arch
puro); o único passo que instala pacotes é o `venom-pacstrap`, que recusa
rodar se o manifesto não for o conjunto completo do Venom (base, linux-lts,
XFCE, Firefox, Shelly, LightDM, GRUB, Timeshift) e recusa rodar se a
configuração visual do Venom estiver faltando na ISO — em vez de instalar
um sistema pelado, ele para com erro. O `venom-apply-desktop` também recusa
continuar se a configuração do usuário estiver incompleta.

## Build and verification

The **Build ISO** workflow builds AUR packages, assembles the live image and publishes the ISO with a SHA-256 checksum.

Static validation checks the package manifests, installer configuration and local package repository. A successful static check or ISO build does **not** prove that the desktop has been visually tested or that Calamares can complete an installation. The installer remains unreleased until a full QEMU installation test succeeds.

## Repositório Venom (apps)

O repositório Venom é **totalmente separado** das atualizações do sistema:

- **Atualizações do sistema: só Arch Linux, com `pacman -Syu`.** O
  `pacman.conf` do sistema instalado (`arch/pacman.conf`) tem só `[core]` e
  `[extra]` — o `[venom]` não está lá, então o `pacman -Syu` nunca toca no
  repositório Venom.
- **Apps do Venom: só pelo terminal, com comandos próprios.** O sistema
  instalado recebe um arquivo de configuração separado
  (`/etc/pacman-venom.conf`, copiado pelo `venom-pacstrap`) e os comandos:
  `venom` — é só digitar isso, ele verifica e pergunta se você quer
  instalar —, `venom-check` (só vê se tem atualização, sem instalar),
  `venom-update` (atualiza só os apps do repositório Venom) e
  `venom-install <app>` (baixa um app do repositório). Nenhum deles
  atualiza o sistema, e nenhum deles aparece na Shelly — é só terminal,
  como o Carlos pediu.
- Hospedagem: `cn1988r-coder/forja-updates-`, servido em
  `https://raw.githubusercontent.com/cn1988r-coder/forja-updates-/main/x86_64`.
- O repositório em si (pacotes + banco `venom.db`) vive em
  `~/workspace/venom-repo/` — veja o README de lá para adicionar um app e
  publicar. Começou com 4 pacotes: ferdium, papirus-folders,
  python-clickgen e bibata-cursor-theme. A publicação no GitHub é feita por
  um workflow que roda lá dentro (`workflow/build-repo.yml`), porque os
  pacotes são binários e não dá para enviá-los pela conexão do Muse.
- **Não compilar a ISO antes de publicar o repositório**: enquanto o
  endereço não existir no GitHub, o `venom-update` não consegue sincronizar.
  (O `pacman -Syu` continua funcionando normalmente, porque ele nem sabe
  que o repositório Venom existe.)
