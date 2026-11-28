#!/usr/bin/env bash
iso_name="central-arch"
iso_label="CENTRAL_ARCH_$(date +%Y%m)"
iso_publisher="Central Arch"
iso_application="Central Arch Live ISO"
iso_version="$(date +%Y.%m.%d)"
install_dir="arch"
buildmodes=('iso')
bootmodes=('uefi-x64.systemd-boot' 'bios.syslinux')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '15')
file_permissions=(
  ["/root/customize_airootfs.sh"]="0:0:755"
  ["/usr/local/bin/central-arch-pacstrap"]="0:0:755"
)
