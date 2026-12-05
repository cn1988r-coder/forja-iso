#!/usr/bin/env bash
iso_name="venom"
iso_label="VENOM_$(date +%Y%m)"
iso_publisher="Venom OS"
iso_application="Venom OS Live ISO"
iso_version="$(date +%Y.%m.%d)"
install_dir="arch"
buildmodes=('iso')
bootmodes=('uefi.systemd-boot' 'bios.syslinux')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '15')
file_permissions=(
  ["/root/customize_airootfs.sh"]="0:0:755"
  ["/usr/local/bin/venom-pacstrap"]="0:0:755"
  ["/usr/local/bin/venom-apply-desktop"]="0:0:755"
  ["/usr/local/bin/venom-update"]="0:0:755"
  ["/usr/local/bin/venom-install"]="0:0:755"
  ["/usr/local/bin/venom-check"]="0:0:755"
  ["/usr/local/bin/venom"]="0:0:755"
  ["/usr/local/bin/venom-os-release"]="0:0:755"
)
