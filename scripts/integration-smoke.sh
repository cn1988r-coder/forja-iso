#!/usr/bin/env bash
set -euo pipefail
# Preliminary smoke harness. Full installer testing requires a booted VM with a writable
# virtual disk and is not claimed by this job yet.
command -v qemu-system-x86_64
echo "QEMU present. Full Calamares disk-install test is pending."
