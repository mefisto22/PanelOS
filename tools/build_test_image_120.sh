#!/usr/bin/env bash
# Build the bring-up test image for the recovery partition of the Sonoff
# NSPanel Pro 120 (first test boot, docs/restore-120.md "First test boot").
#
# The kernel, the device tree and the safety check against the panel's own
# stock device tree come from tools/build_kernel_120.sh (it fails when the
# check fails). This script then packs the same way as
# tools/build_test_image.sh does for the 86: testinit/init.c as the only
# program in an initramfs, the DTB as rk-kernel.dtb in a resource image in the
# boot image's second stage, and the Image behind a branch so it starts on a
# 2 MiB boundary.
#
# 120 specifics [code, stock U-Boot 2017.09 built 2026-02-10, backup
# uboot.img]: the default environment has kernel_addr_r=0x00280000 (the 86
# U-Boot: 0x02080000) and no kernel_addr_no_low_bl32_r, fdt_addr_r=0x08300000,
# ramdisk_addr_r=0x0a200000. 0x00280000 + 0x180000 = 0x00400000, a 2 MiB
# boundary, so the 86 offset fits. The boot image header values (v0, page
# 2048, base 0x10000000, OS 8.1.0 / 2019-07) equal the stock 120 boot and
# recovery images.
#
# The test init logs to /dev/kmsg (kept in ramoops), switches the backlight
# on, draws colour bars, waits and does a warm reboot into the stock Android,
# which then shows the log in /sys/fs/pstore.
#
# Nothing is written to a panel here. Writing the image is a separate,
# agreed step (tools/flash_recovery_adb_120.sh, see docs/restore-120.md).
#
# Environment (defaults):
#   REPO  this repository                  KSRC  mainline kernel source tree (git)
#   OUT   output directory                 JOBS  parallel jobs
#   STOCK_RESOURCE  resource.img from a backup of THIS 120 panel (required)
#   CROSS_COMPILE   aarch64-linux-gnu- (empty on an aarch64 host)
#   DIAG=1  diagnostic DTB for test 3 (docs/restore-120.md, test 2 result):
#           the critical thermal trips become "hot" (a wrong reading cannot
#           power the panel off; the TSADC hardware shutdown at
#           rockchip,hw-tshut-temp stays), and vopl + its IOMMU are disabled
#           so the DSI is bound through vopb alone. Only the test image gets
#           this DTB; the DTS in the repository is not changed.
#   DIAG=2  as DIAG=1, and the tsadc is disabled too (test 4, test 3 result):
#           no thermal driver and no TSADC hardware shutdown for the short
#           test. Output recovery-diag2-120.img.
#   DIAG=3  as DIAG=2, and drm.debug=0x02 on the command line (test 5, PX30S
#           DSI PHY): the DSI host logs PHY lock and lane stop-state
#           failures only at debug level. Output recovery-diag3-120.img.
#   DIAG=4  the same image as DIAG=3, named recovery-diag4-120.img (test 6:
#           the test init also dumps the DSI host, GRF and DSI PHY registers
#           read-only through /dev/mem).
#   DIAG=5  as DIAG=4, and panel_jadard_jd9365da_h3.nspanel_skip_id_read=1
#           (test 7, test 6 result): the panel driver sends the 0x93 init
#           sequence without the ID1 read, whose bus turn-around left DSI
#           lane 0 in receive direction. Output recovery-diag5-120.img.
#   DIAG=6  the same image as DIAG=5, named recovery-diag6-120.img (test 8:
#           the test init also logs the panel reset pin, the panel supply
#           and the DRM state read-only from debugfs).
#   DIAG=7  the same image as DIAG=6, named recovery-diag7-120.img (test 9:
#           the kernel now carries patch 0007, the fixed PX30 D-PHY timing).
#   DIAG=8  the same image as DIAG=7, named recovery-diag8-120.img (test 10:
#           the kernel also carries patch 0008, the PX30 lane rate at 1.1 x
#           the RGB bandwidth, 442 Mbps, near the stock 444 Mbps).
#   DIAG=9  the same image as DIAG=8, named recovery-diag9-120.img (test 11:
#           the test init also dumps the VOPB registers read-only).
#   DIAG=10 as DIAG=9, and the VOPB IOMMU (iommu@ff460f00) is disabled too
#           (test 12, test 11 result: WIN0_YRGB_MST was IOVA 0). With no
#           enabled IOMMU behind any VOP, rockchip-drm allocates the frame
#           buffer from CMA at a physical address. recovery-diag10-120.img.
#   DIAG=11 the same image as DIAG=10, named recovery-diag11-120.img (test 13:
#           the test init also switches on the video pattern generator of
#           the DSI host through debugfs, vertical then horizontal bars).
#   DIAG=12 the same DTB and test init as DIAG=11, but the command line has
#           panel_jadard_jd9365da_h3.nspanel_force_other=1 instead of
#           nspanel_skip_id_read=1 (test 14, patch 0010): the panel gets the
#           stock "panel-init-sequence-new" (the stock firmware reads ID1
#           0x93 here and sends the first one). recovery-diag12-120.img.
#   DIAG=13 the same image as DIAG=11 (0x93 sequence, nspanel_skip_id_read=1),
#           named recovery-diag13-120.img (test 15: the kernel also carries
#           patch 0011, the PHY PLL rounded up to 444 Mbit/s as stock;
#           0011 was removed after test 19 showed it is not needed).
#   DIAG=14 the same DTB and test init as DIAG=13, and the command line also
#           has panel_jadard_jd9365da_h3.nspanel_clk_lp_idle=1 (patch 0012:
#           non-continuous DSI clock, clock lane LP-11 during the panel
#           reset and the LP init) and panel_jadard_jd9365da_h3.
#           nspanel_read_back=1 (patch 0009: DCS 0x0A and 0xDA read back
#           after the init). Test 16, recovery-diag14-120.img: the display
#           works. The non-continuous clock is now the default in patch
#           0003 and patch 0012 is gone, so the command line no longer
#           carries nspanel_clk_lp_idle.
#   DIAG=15 the same DTB and test init as DIAG=14, command line with
#           drm.debug=0x02 only: the series without bring-up switches
#           (0009 and 0010 removed, nspanel_skip_id_read removed from 0003),
#           so the driver reads ID1 and picks the init sequence, as the
#           stock firmware. Test 18, recovery-diag15-120.img. The earlier
#           DIAG values still pass the removed parameters; the kernel
#           ignores them.
#   DIAG=16 as DIAG=15, but the tsadc stays enabled (PX30S TSADC, kernel
#           patch 0009, compatible rockchip,px30s-tsadc at 4 MHz). The
#           critical trips stay "hot", so a wrong reading cannot power
#           the panel off; the hardware TSHUT (120 degC, CRU reset) stays
#           armed. The test init logs every thermal zone. Test 20.
# All test images log with printk.devkmsg=on, so no line of the test init
# is rate-limited away (test 4 result).
# Output: $OUT/recovery-test-120.img (DIAG=1: recovery-diag-120.img) and
#         $OUT/SHA256SUMS-test-120 (DIAG=1: SHA256SUMS-diag-120)
set -euo pipefail

REPO="${REPO:-$(cd "$(dirname "$0")/.." && pwd)}"
KSRC="${KSRC:-/root/nspanel/src/linux}"
OUT="${OUT:-/root/nspanel/out-120}"
DTB_NAME=px30-sonoff-nspanel-pro-120
if [ "$(uname -m)" = aarch64 ]; then
  CC_TARGET="${CROSS_COMPILE:-}gcc"
  STRIP_TARGET="${CROSS_COMPILE:-}strip"
else
  CC_TARGET="${CROSS_COMPILE:-aarch64-linux-gnu-}gcc"
  STRIP_TARGET="${CROSS_COMPILE:-aarch64-linux-gnu-}strip"
fi
LIMIT=$((131072 * 512))   # recovery partition of the 120 (G1: 204800+131072)

echo "==== kernel, device tree and stock check (build_kernel_120.sh)"
REPO="$REPO" KSRC="$KSRC" OUT="$OUT" bash "$REPO/tools/build_kernel_120.sh"
IMAGE="$OUT/Image"
DTB="$OUT/$DTB_NAME.dtb"
[ -f "$IMAGE" ] && [ -f "$DTB" ] || { echo "ERROR: kernel build output missing" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
NAME=test

case "${DIAG:-0}" in 0|1|2|3|4|5|6|7|8|9|10|11|12|13|14|15|16) ;; *) echo "ERROR: DIAG must be 0 to 16" >&2; exit 1 ;; esac
EXTRA_CMDLINE=""
if [ "${DIAG:-0}" != 0 ]; then
  echo "==== diagnostic DTB (DIAG=$DIAG)"
  NAME=diag; [ "$DIAG" != 1 ] && NAME=diag$DIAG
  case "$DIAG" in
    3|4|15|16) EXTRA_CMDLINE=" drm.debug=0x02" ;;
    5|6|7|8|9|10|11|13) EXTRA_CMDLINE=" drm.debug=0x02 panel_jadard_jd9365da_h3.nspanel_skip_id_read=1" ;;
    12) EXTRA_CMDLINE=" drm.debug=0x02 panel_jadard_jd9365da_h3.nspanel_force_other=1" ;;
    14) EXTRA_CMDLINE=" drm.debug=0x02 panel_jadard_jd9365da_h3.nspanel_skip_id_read=1 panel_jadard_jd9365da_h3.nspanel_read_back=1" ;;
  esac
  DTC="$KSRC/scripts/dtc/dtc"
  "$DTC" -q -I dtb -O dts -o "$WORK/base.dts" "$DTB"
  python3 -I - "$WORK/base.dts" "$WORK/diag.dts" "$DIAG" <<'PYEOF'
import re, sys
lines = open(sys.argv[1]).read().split("\n")
path, out, n_trip, n_off = [], [], 0, 0
for l in lines:
    m = re.match(r"\s*([^\s{}]+) \{$", l)
    if m:
        path.append(m.group(1))
    elif re.match(r"\s*\};$", l):
        path.pop()
    if "thermal-zones" in path and l.strip() == 'type = "critical";':
        l = l.replace('"critical"', '"hot"')
        n_trip += 1
    off = ("vop@ff470000", "iommu@ff470f00") + (("tsadc@ff280000",) if sys.argv[3] in ("2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15") else ()) + (("iommu@ff460f00",) if sys.argv[3] in ("10", "11", "12", "13", "14", "15", "16") else ())
    if path and path[-1] in off and l.strip() == 'status = "okay";':
        l = l.replace('"okay"', '"disabled"')
        n_off += 1
    out.append(l)
print("critical trips made hot:", n_trip, "- nodes disabled:", n_off)
if n_trip != 2 or n_off != len(off):
    sys.exit("ERROR: expected 2 critical trips and %d nodes" % len(off))
open(sys.argv[2], "w").write("\n".join(out))
PYEOF
  "$DTC" -q -I dts -O dtb -o "$WORK/diag.dtb" "$WORK/diag.dts"
  DTB="$OUT/$DTB_NAME-$NAME.dtb"
  cp "$WORK/diag.dtb" "$DTB"
fi

echo "==== test init + initramfs"
"$CC_TARGET" -static -Os -Wall -o "$WORK/init" "$REPO/testinit/init.c"
"$STRIP_TARGET" "$WORK/init"
gcc -O2 -o "$WORK/gen_init_cpio" "$KSRC/usr/gen_init_cpio.c"
cat > "$WORK/initramfs.list" <<EOL
dir /dev 0755 0 0
nod /dev/console 0600 0 0 c 5 1
dir /proc 0755 0 0
dir /sys 0755 0 0
file /init $WORK/init 0755 0 0
EOL
"$WORK/gen_init_cpio" "$WORK/initramfs.list" | gzip -9n > "$WORK/initramfs.cpio.gz"

echo "==== resource (DTB) + boot image"
python3 -I "$REPO/tools/pack_rk_resource.py" "$WORK/resource.img" "rk-kernel.dtb=$DTB"
python3 -I "$REPO/tools/arm64_branch_pad.py" "$IMAGE" "$WORK/kernel.bin" --offset 0x180000
CMDLINE="earlycon=uart8250,mmio32,0xff160000 console=ttyS2,1500000n8 console=tty0 loglevel=8 panic=10 clk_ignore_unused pd_ignore_unused regulator_ignore_unused printk.devkmsg=on rdinit=/init$EXTRA_CMDLINE"
python3 -I "$REPO/tools/mkbootimg_v0.py" --kernel "$WORK/kernel.bin" \
  --ramdisk "$WORK/initramfs.cpio.gz" --second "$WORK/resource.img" \
  --cmdline "$CMDLINE" -o "$OUT/recovery-$NAME-120.img"

size=$(wc -c < "$OUT/recovery-$NAME-120.img" | tr -d ' ')
echo "recovery-$NAME-120.img: $size bytes (partition: $LIMIT)"
[ "$size" -le "$LIMIT" ] || { echo "ERROR: image does not fit the recovery partition" >&2; exit 1; }

echo "==== self-check of the packed image"
python3 -I - "$OUT/recovery-$NAME-120.img" "$DTB" "$IMAGE" <<'EOF'
import struct, sys
img = open(sys.argv[1], "rb").read()
dtb = open(sys.argv[2], "rb").read()
kernel = open(sys.argv[3], "rb").read()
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
br = struct.unpack_from("<I", img, koff)[0]
need(br == 0x14000000 | (0x180000 >> 2), "first instruction branches to +0x180000")
need((0x00280000 + 0x180000) % 0x200000 == 0, "kernel_addr_r 0x00280000 + 0x180000 is 2 MiB aligned")
soff = ps + (ks + ps - 1) // ps * ps + (rs + ps - 1) // ps * ps
need(dtb in img[soff: soff + ss], "DTB inside the second stage (resource)")
need(b"rdinit=/init" in img[64:64 + 512], "cmdline with rdinit=/init")
sys.exit(0 if ok else 1)
EOF

(cd "$OUT" && sha256sum "recovery-$NAME-120.img" Image "$(basename "$DTB")" > "SHA256SUMS-$NAME-120" && cat "SHA256SUMS-$NAME-120")
echo "done: $OUT/recovery-$NAME-120.img (not written to any panel)"
