#!/usr/bin/env bash
# Run in a private staging directory containing Image-dtb.
set -euo pipefail
DIR=$(cd "$(dirname "$0")/.." && pwd)
BOOT_IMG=./boot.img
RAMDISK=${1:-/dev/null}
OFFSET=${2:-0x8000}

# Make boot image
"${PYTHON:-python}" "$DIR/tools/mkbootimg" \
  --kernel Image-dtb \
  --ramdisk "$RAMDISK" \
  --cmdline "console=ttyMSM0,115200n8 isolcpus=6,7 quiet loglevel=3 earlycon=msm_geni_serial,0xA84000 androidboot.hardware=qcom androidboot.console=ttyMSM0 ehci-hcd.park=3 lpm_levels.sleep_disabled=1 service_locator.enable=1 androidboot.selinux=permissive firmware_class.path=/lib/firmware/updates net.ifnames=0 dyndbg=\"\"" \
  --pagesize 4096 \
  --base 0x80000000 \
  --kernel_offset 0x8000 \
  --ramdisk_offset "$OFFSET" \
  --tags_offset 0x100 \
  --output $BOOT_IMG.nonsecure

# le signing
openssl dgst -sha256 -binary $BOOT_IMG.nonsecure > $BOOT_IMG.sha256
openssl pkeyutl -sign -in $BOOT_IMG.sha256 -inkey "$DIR/vble-qti.key" -out $BOOT_IMG.sig -pkeyopt digest:sha256 -pkeyopt rsa_padding_mode:pkcs1
dd if=/dev/zero of=$BOOT_IMG.sig.padded bs=2048 count=1
dd if=$BOOT_IMG.sig of=$BOOT_IMG.sig.padded conv=notrunc
cat $BOOT_IMG.nonsecure $BOOT_IMG.sig.padded > $BOOT_IMG
