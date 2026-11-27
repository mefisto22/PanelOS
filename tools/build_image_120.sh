#!/usr/bin/env bash
# Build the PanelOS development image of the Sonoff NSPanel Pro 120 for the
# recovery slot: mainline kernel and device tree of the 120 (kernel/, patches
# 0001-0009) + the Buildroot root file system as initramfs, the same root
# file system as the 86 (buildroot/configs/nspanel_pro_86_defconfig: nothing
# in it is board specific beyond what both panels share, see below).
#
# Packing as the 120 test images (tools/build_test_image_120.sh), which are
# the only way the stock U-Boot of the 120 has been seen to start a mainline
# kernel: the mainline DTB as rk-kernel.dtb in the resource image (second
# stage), the Image unpacked at blob offset 0x180000 behind a branch. Not
# (yet) the 86 way with the chain loader, the stock device tree for U-Boot
# and an LZ4-packed kernel: untested on the 120, so the stock U-Boot shows no
# boot logo and takes longer to load the image.
#
# Stages (STAGE, default all), each can run in its own container:
#   kernel  patches, board DTS, config, Image + DTB, checked against the
#           panel's own stock device tree (tools/build_kernel_120.sh).
#           Any host: aarch64 natively, or x86-64 with aarch64-linux-gnu-.
#   rootfs  Buildroot root file system with the panel app and the wake word
#           models (as tools/build_image.sh). x86-64 host only (Bootlin
#           toolchain), case-sensitive file system for BRSRC/BROUT.
#   pack    resource + boot image + self-check. Any host with python3.
#
# What the shared root file system finds on the 120 (docs/hardware-120.md):
# eMMC mmcblk0 with the same 20 partitions (userdata p20 for the stock Wi-Fi
# config), RTL8723DS on SDIO (rtw88 firmware from linux-firmware), an RK809
# sound card "rk809" (S30audio), backlight "backlight", one touch screen. The
# app scales its 480 x 480 UI to the 750 pixels of the screen's width
# (app/src/main.rs, UI_SCALE); the boot splash is still 480 x 480, top left.
#
# Environment (defaults):
#   REPO   this repository               KSRC   mainline kernel source tree (git)
#   BRSRC  Buildroot source tree         BROUT  Buildroot output directory
#   BREXT  copy of the external tree     OUT    output directory
#   JOBS   parallel jobs                 STAGE  kernel | rootfs | pack | all
#   STOCK_RESOURCE  resource.img from a backup of THIS 120 panel (kernel stage)
#   NSPANEL_SSH_PUBKEY_FILE  public key for root SSH login (rootfs stage;
#                   without it the image has no SSH login)
# Output: $OUT/recovery-dev-120.img (+ SHA256SUMS-dev-120). Writes nothing to
# any panel.
set -euo pipefail

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

REPO="${REPO:-$(cd "$(dirname "$0")/.." && pwd)}"
KSRC="${KSRC:-/root/nspanel/src/linux}"
BRSRC="${BRSRC:-/root/nspanel/src/buildroot}"
OUT="${OUT:-/root/nspanel/out-120}"
BROUT="${BROUT:-/root/nspanel/br-out}"
BREXT="${BREXT:-/root/nspanel/br2-external}"
JOBS="${JOBS:-$(nproc)}"
STAGE="${STAGE:-all}"
DTB_NAME=px30-sonoff-nspanel-pro-120
LIMIT=$((131072 * 512))
mkdir -p "$OUT"

stage_kernel() {
  echo "######## kernel"
  REPO="$REPO" KSRC="$KSRC" OUT="$OUT" JOBS="$JOBS" bash "$REPO/tools/build_kernel_120.sh"
}

stage_rootfs() {
  echo "######## rootfs"
  [ "$(uname -m)" = x86_64 ] || { echo "ERROR: the rootfs stage needs an x86-64 host (Bootlin toolchain)" >&2; exit 1; }
  if [ -n "${NSPANEL_SSH_PUBKEY_FILE:-}" ] && [ -f "$NSPANEL_SSH_PUBKEY_FILE" ]; then
    export NSPANEL_SSH_PUBKEY_FILE
    echo "== SSH key: $(ssh-keygen -lf "$NSPANEL_SSH_PUBKEY_FILE" 2>/dev/null | awk '{print $2}')"
  else
    unset NSPANEL_SSH_PUBKEY_FILE
    echo "== no SSH key: the image will have no SSH login"
  fi
  mkdir -p "$BROUT"
  rm -rf "$BREXT"
  cp -r "$REPO/buildroot" "$BREXT"
  find "$BREXT" -type f -exec grep -Il . {} + | while IFS= read -r f; do sed -i 's/\r$//' "$f"; done
  find "$BREXT" -type f -exec chmod 644 {} +
  chmod 755 "$BREXT/board/nspanel/post-build.sh" "$BREXT"/board/nspanel/rootfs_overlay/etc/init.d/* \
    "$BREXT"/board/nspanel/rootfs_overlay/usr/sbin/*
  mkdir -p "$BREXT/board/nspanel/rootfs_overlay/usr/sbin"
  for c in "$BREXT"/board/nspanel/src/*.c; do
    bin="$BREXT/board/nspanel/rootfs_overlay/usr/sbin/$(basename "$c" .c)"
    aarch64-linux-gnu-gcc -static -Os -Wall -o "$bin" "$c" -lm
    aarch64-linux-gnu-strip "$bin"
    chmod 755 "$bin"
  done
  make -C "$BRSRC" O="$BROUT" BR2_EXTERNAL="$BREXT" nspanel_pro_86_defconfig >/dev/null
  # Everything first, not only the libraries tools/build_image.sh names: the
  # app also links alsa-lib (alsa-sys), which a fresh output directory does
  # not have yet. The second make below only adds the app and the models.
  echo "== Buildroot: everything except the app"
  make -C "$BRSRC" O="$BROUT" -j"$JOBS" host-rustc 2>&1 | tail -2
  make -C "$BRSRC" O="$BROUT" -j"$JOBS" 2>&1 | tail -2
  echo "== panel app"
  APPWORK="${APPWORK:-$(dirname "$BROUT")/app-build}"
  # build_app.sh writes Cargo.lock back into the repository it builds from:
  # build from a copy, so the repository can be mounted read-only.
  APPREPO="$(dirname "$BROUT")/app-repo"
  mkdir -p "$APPREPO"
  rsync -a --delete "$REPO/app/" "$APPREPO/app/"
  # The app reads its pictures and fonts at run time by the absolute path the
  # build saw them at, so the build must see them at the panel's path
  # /opt/panelos-ui/share/ui (the UI bundle, S51panelos-ui), as in
  # tools/build_app.sh. Never a path of the build host: test 22 (2026-11-26)
  # ran an app built with one and it stopped at its first font.
  BROUT="$BROUT" WORK="$APPWORK" CARGO_HOME="${CARGO_HOME:-$(dirname "$BROUT")/cargo-home}" \
    PANELOS_UI_DIR=/opt/panelos-ui/share/ui \
    REPO="$APPREPO" bash "$REPO/tools/build_app.sh" 2>&1 | tail -2
  cmp -s "$APPREPO/app/Cargo.lock" "$REPO/app/Cargo.lock" || echo "NOTE: Cargo.lock changed by the build ($APPREPO/app/Cargo.lock)"
  install -D -m 755 "$APPWORK/target/aarch64-unknown-linux-gnu/release/nspanel-app" \
    "$BREXT/board/nspanel/rootfs_overlay/usr/bin/nspanel-app"
  # The fonts go into the image too: the app registers each font of its pages
  # and stops when one is missing (missing pictures only stay empty). The 120
  # has no UI bundle yet; a mounted bundle covers this directory with its own
  # copy. All of ui/ (81 MB) does not fit into the 64 MiB recovery image, the
  # fonts (6.4 MB, about 3.5 MB compressed) do.
  echo "== UI fonts"
  mkdir -p "$BREXT/board/nspanel/rootfs_overlay/opt/panelos-ui/share/ui"
  cp -r "$REPO/app/ui/fonts" "$BREXT/board/nspanel/rootfs_overlay/opt/panelos-ui/share/ui/"
  find "$BREXT/board/nspanel/rootfs_overlay/opt" -type d -exec chmod 755 {} +
  find "$BREXT/board/nspanel/rootfs_overlay/opt" -type f -exec chmod 644 {} +
  echo "== wake word models"
  WW_CACHE="${WW_CACHE:-$(dirname "$BROUT")/wakeword-cache}"
  WW_ESPHOME=https://raw.githubusercontent.com/esphome/micro-wake-word-models/40ff33f57f8fc6ad71a75ef085abbf742495b225/models/v2
  WW_OHF=https://github.com/OHF-Voice/micro-wake-word/releases/download
  WW_DIR="$BREXT/board/nspanel/rootfs_overlay/usr/share/nspanel/wakewords"
  mkdir -p "$WW_DIR"
  rm -rf "$BROUT/target/usr/share/nspanel/wakewords"
  for entry in "okay_nabu $WW_OHF/okay_nabu_20241226.3" "stop $WW_OHF/stop" "hey_jarvis $WW_ESPHOME" \
               "hey_mycroft $WW_ESPHOME" "alexa $WW_ESPHOME" "hey_home_assistant $WW_ESPHOME/experiments" \
               "okay_computer $WW_ESPHOME/experiments" "choo_choo_homie $WW_ESPHOME/experiments" \
               "hey_peppa_pig $WW_ESPHOME/experiments"; do
    set -- $entry
    m=$1; base=$2
    cache="$WW_CACHE/$(echo "$base" | md5sum | cut -c1-8)"
    mkdir -p "$cache"
    for ext in tflite json; do
      [ -s "$cache/$m.$ext" ] || curl -fsSL -o "$cache/$m.$ext" "$base/$m.$ext"
      sum=$(awk -v f="$m.$ext" '$2 == f {print $1}' "$REPO/tools/wakewords.sha256")
      if [ -z "$sum" ] || ! echo "$sum  $cache/$m.$ext" | sha256sum -c --quiet; then
        echo "wake word model $m.$ext: checksum missing or wrong (tools/wakewords.sha256)" >&2
        exit 1
      fi
      install -m 644 "$cache/$m.$ext" "$WW_DIR/"
    done
  done
  echo "== Buildroot: root file system"
  make -C "$BRSRC" O="$BROUT" -j"$JOBS" 2>&1 | tail -5
  cp "$BROUT/images/rootfs.cpio.gz" "$OUT/rootfs.cpio.gz"
  ls -la "$OUT/rootfs.cpio.gz"
}

stage_pack() {
  echo "######## boot image"
  local work
  work="$(mktemp -d)"
  trap 'rm -rf "$work"' RETURN
  for f in Image "$DTB_NAME.dtb" rootfs.cpio.gz; do
    [ -f "$OUT/$f" ] || { echo "ERROR: $OUT/$f missing (kernel/rootfs stage)" >&2; exit 1; }
  done
  python3 -I "$REPO/tools/pack_rk_resource.py" "$work/resource.img" "rk-kernel.dtb=$OUT/$DTB_NAME.dtb"
  python3 -I "$REPO/tools/arm64_branch_pad.py" "$OUT/Image" "$work/kernel.bin" --offset 0x180000
  # As the 86 image: kernel messages on the serial console (and pstore) only,
  # the boot splash owns the screen.
  CMDLINE="earlycon=uart8250,mmio32,0xff160000 console=ttyS2,1500000n8 vt.global_cursor_default=0 loglevel=7 panic=10 clk_ignore_unused pd_ignore_unused regulator_ignore_unused rdinit=/init"
  python3 -I "$REPO/tools/mkbootimg_v0.py" --kernel "$work/kernel.bin" --ramdisk "$OUT/rootfs.cpio.gz" \
    --second "$work/resource.img" --cmdline "$CMDLINE" -o "$OUT/recovery-dev-120.img"
  size=$(wc -c < "$OUT/recovery-dev-120.img" | tr -d ' ')
  echo "recovery-dev-120.img: $size bytes (partition: $LIMIT)"
  [ "$size" -le "$LIMIT" ] || { echo "ERROR: image does not fit the recovery partition" >&2; exit 1; }
  echo "== self-check of the packed image"
  python3 -I - "$OUT/recovery-dev-120.img" "$OUT/$DTB_NAME.dtb" "$OUT/Image" "$OUT/rootfs.cpio.gz" <<'EOF'
import struct, sys
img = open(sys.argv[1], "rb").read()
dtb = open(sys.argv[2], "rb").read()
kernel = open(sys.argv[3], "rb").read()
rootfs = open(sys.argv[4], "rb").read()
magic, ks, ka, rs, ra, ss, sa, ta, ps = struct.unpack_from("<8s8I", img, 0)
ok = True
def need(cond, what):
    global ok
    print(("ok   " if cond else "FAIL ") + what)
    ok &= cond
need(magic == b"ANDROID!", "boot image magic")
need((ka, ra, sa, ta, ps) == (0x10008000, 0x11000000, 0x10F00000, 0x10000100, 2048),
     "header addresses and page size equal the stock 120 images")
need(struct.unpack_from("<I", img, 40)[0] == 0 and struct.unpack_from("<I", img, 44)[0] == 0x10040137,
     "header version 0, os_version 0x10040137 (stock)")
koff = ps
need(img[koff + 0x180000: koff + 0x180000 + len(kernel)] == kernel, "Image at blob offset 0x180000")
need(struct.unpack_from("<I", img, koff)[0] == 0x14000000 | (0x180000 >> 2), "first instruction branches to +0x180000")
roff = ps + (ks + ps - 1) // ps * ps
need(rs == len(rootfs) and img[roff: roff + rs] == rootfs, "Buildroot root file system as ramdisk")
soff = roff + (rs + ps - 1) // ps * ps
need(dtb in img[soff: soff + ss], "DTB inside the second stage (resource)")
need(b"rdinit=/init" in img[64:64 + 512], "cmdline with rdinit=/init")
sys.exit(0 if ok else 1)
EOF
  (cd "$OUT" && sha256sum recovery-dev-120.img Image "$DTB_NAME.dtb" rootfs.cpio.gz > SHA256SUMS-dev-120 && cat SHA256SUMS-dev-120)
  echo "done: $OUT/recovery-dev-120.img (not written to any panel)"
}

case "$STAGE" in
  kernel) stage_kernel ;;
  rootfs) stage_rootfs ;;
  pack) stage_pack ;;
  all) stage_kernel; stage_rootfs; stage_pack ;;
  *) echo "STAGE must be kernel, rootfs, pack or all" >&2; exit 1 ;;
esac
