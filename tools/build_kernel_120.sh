#!/usr/bin/env bash
# Build the mainline kernel and device tree for the Sonoff NSPanel Pro 120 and
# check the device tree against the panel's own stock device tree.
#
# Kernel only, on purpose: no boot image, nothing to flash. The 120 port has
# not been booted yet (docs/hardware-120.md); a flashable image comes after a
# tested recovery path.
#
# Steps: patches (kernel/patches), board DTS, config (arm64 defconfig +
# kernel/configs/nspanel.config + kernel/configs/nspanel-pro-120.config),
# Image + DTB, then tools/check_nspanel120_dtb.py against rk-kernel.dtb from
# the 120's stock resource partition. The build fails when the check fails,
# also when STOCK_RESOURCE is the backup of a different panel (an 86).
#
# Environment (defaults):
#   REPO  this repository                  KSRC  mainline kernel source tree (git)
#   OUT   output directory                 JOBS  parallel jobs
#   STOCK_RESOURCE  resource.img from a backup of THIS 120 panel (required)
#   CROSS_COMPILE   aarch64-linux-gnu- (empty on an aarch64 host)
# Output: $OUT/Image, $OUT/px30-sonoff-nspanel-pro-120.dtb, $OUT/config-120,
#         $OUT/SHA256SUMS-120
set -euo pipefail

REPO="${REPO:-$(cd "$(dirname "$0")/.." && pwd)}"
KSRC="${KSRC:-/root/nspanel/src/linux}"
OUT="${OUT:-/root/nspanel/out-120}"
JOBS="${JOBS:-$(nproc)}"
DTB_NAME=px30-sonoff-nspanel-pro-120
STOCK_RESOURCE="${STOCK_RESOURCE:-}"
if [ "$(uname -m)" = aarch64 ]; then
  export CROSS_COMPILE="${CROSS_COMPILE:-}"
else
  export CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
fi
export ARCH=arm64

if [ -z "$STOCK_RESOURCE" ] || [ ! -f "$STOCK_RESOURCE" ]; then
  echo "ERROR: set STOCK_RESOURCE to resource.img from a backup of this 120 panel." >&2
  echo "The device tree is checked against the panel's own stock device tree." >&2
  exit 1
fi

mkdir -p "$OUT"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "== stock device tree: $STOCK_RESOURCE"
python3 -I "$REPO/tools/extract_rk_resource.py" "$STOCK_RESOURCE" "$WORK/res" >/dev/null
STOCK_DTB="$WORK/res/rk-kernel.dtb"
[ -f "$STOCK_DTB" ] || { echo "ERROR: no rk-kernel.dtb in $STOCK_RESOURCE" >&2; exit 1; }

cd "$KSRC"
echo "== kernel: patches"
for p in "$REPO"/kernel/patches/*.patch; do
  if git apply --check -R "$p" 2>/dev/null; then
    echo "already applied: $(basename "$p")"
  else
    git apply "$p"
    echo "applied: $(basename "$p")"
  fi
done

echo "== kernel: device tree"
cp "$REPO/kernel/dts/$DTB_NAME.dts" arch/arm64/boot/dts/rockchip/
grep -q "$DTB_NAME.dtb" arch/arm64/boot/dts/rockchip/Makefile ||
  echo "dtb-\$(CONFIG_ARCH_ROCKCHIP) += $DTB_NAME.dtb" >> arch/arm64/boot/dts/rockchip/Makefile

echo "== kernel: config"
make defconfig >/dev/null
# merge_config.sh cannot handle spaces in paths, so use copies
cp "$REPO/kernel/configs/nspanel.config" "$WORK/nspanel.config"
cp "$REPO/kernel/configs/nspanel-pro-120.config" "$WORK/nspanel-pro-120.config"
scripts/kconfig/merge_config.sh -m .config "$WORK/nspanel.config" "$WORK/nspanel-pro-120.config" >/dev/null
make olddefconfig >/dev/null
missing=0
for o in DRM_ROCKCHIP ROCKCHIP_VOP ROCKCHIP_DW_MIPI_DSI PHY_ROCKCHIP_INNO_DSIDPHY \
         DRM_PANEL_JADARD_JD9365DA_H3 DRM_FBDEV_EMULATION FRAMEBUFFER_CONSOLE BACKLIGHT_PWM \
         PWM_ROCKCHIP I2C_RK3X MFD_RK8XX_I2C REGULATOR_RK808 MMC_DW_ROCKCHIP PSTORE_RAM \
         PSTORE_CONSOLE ROCKCHIP_THERMAL SYSCON_REBOOT_MODE BLK_DEV_INITRD \
         CFG80211 MAC80211 RTW88_8723DS PWRSEQ_SIMPLE RESET_GPIO REGULATOR_FIXED_VOLTAGE \
         EXT4_FS DW_WATCHDOG TOUCHSCREEN_CHIPSEMI_CHSC5XXX STK3310 \
         ROCKCHIP_SARADC KEYBOARD_ADC KEYBOARD_GPIO; do
  grep -q "^CONFIG_$o=y" .config || { echo "NOT BUILT IN: CONFIG_$o"; missing=1; }
done
[ "$missing" -eq 0 ] || exit 1
cp .config "$OUT/config-120"

echo "== kernel: build"
make -j"$JOBS" Image "rockchip/$DTB_NAME.dtb" 2>&1 | grep -E "error|warning" || true
DTB="arch/arm64/boot/dts/rockchip/$DTB_NAME.dtb"
ls -la arch/arm64/boot/Image "$DTB"

echo "== safety check against the stock device tree"
python3 -I "$REPO/tools/check_nspanel120_dtb.py" "$DTB" "$STOCK_DTB"

cp arch/arm64/boot/Image "$DTB" "$OUT/"
(cd "$OUT" && sha256sum Image "$DTB_NAME.dtb" config-120 > SHA256SUMS-120 && cat SHA256SUMS-120)
echo "done: $OUT (kernel and device tree only, no boot image)"
