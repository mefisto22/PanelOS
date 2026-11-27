#!/usr/bin/env bash
# Write an image to the recovery partition of a Sonoff NSPanel Pro 120 from
# its running stock Android over ADB (USB or Wi-Fi), with checks before and
# after; optionally boot it once (`adb reboot recovery`, one-shot: the next
# normal start goes to the stock Android).
#
# Usage (macOS or Linux):
#   tools/flash_recovery_adb_120.sh <adb-serial> <backup-dir-of-THIS-panel> <image> [--boot]
# Restore the stock recovery:
#   tools/flash_recovery_adb_120.sh <serial> <backup-dir> <backup-dir>/recovery.img
#
# Differences from tools/flash_recovery_adb.sh (86), which is never run on the
# 120: it stops unless the device is this panel model and in the expected
# state. Checked first, nothing written before:
#   - mmcblk1 has 15 269 888 sectors (G1), by-name/recovery is mmcblk1p7,
#     64 MiB;
#   - the recovery partition holds either the stock recovery of THIS panel's
#     backup (md5 = recovery.img of the backup; or its first bytes up to the
#     boot image length, as stock Android rewrites them at every start) or
#     the image to be written;
#     anything else stops the script (an unknown state, or another panel);
#   - misc (mmcblk1p3) is all zero, so no boot command is pending;
#   - the backup's recovery.img matches its SHA256SUMS.
# md5 on the Mac with `md5 -q` (macOS) or md5sum (Linux).
# Set ADB=/path/to/adb if adb is not on PATH.
set -euo pipefail

usage="usage: $0 <adb-serial> <backup-dir> <image> [--boot]"
SERIAL="${1:?$usage}"
BACKUP="${2:?$usage}"
IMAGE="${3:?$usage}"
BOOT="${4:-}"
ADB="${ADB:-adb}"
TMP=/data/local/tmp/recovery-new.img
PART=/dev/block/by-name/recovery
EMMC_SECTORS=15269888
LIMIT=$((131072 * 512))
case "$BOOT" in ""|--boot) ;; *) echo "$usage" >&2; exit 2 ;; esac

md5() { if command -v md5sum >/dev/null; then md5sum < "$1" | cut -d' ' -f1; else command md5 -q "$1"; fi; }
sha() { if command -v sha256sum >/dev/null; then sha256sum < "$1" | cut -d' ' -f1; else shasum -a 256 < "$1" | cut -d' ' -f1; fi; }
dsh() { "$ADB" -s "$SERIAL" shell -n "$1" | tr -d '\r'; }
# Read-only commands only: ADB over USB on this panel sometimes drops long
# reads (empty output, exit 255), so retry up to six times.
dshr() {
  local out i
  for i in 1 2 3 4 5 6; do
    out=$("$ADB" -s "$SERIAL" wait-for-device shell -n "$1" 2>/dev/null | tr -d '\r') || true
    [ -n "$out" ] && { printf '%s\n' "$out"; return 0; }
    sleep 5
  done
  echo "no answer from the device: $1" >&2
  return 1
}

echo "== local files"
[ -f "$BACKUP/recovery.img" ] && [ -f "$BACKUP/SHA256SUMS" ] || { echo "no recovery.img or SHA256SUMS in $BACKUP" >&2; exit 1; }
want=$(awk '$2=="recovery.img" || $2=="*recovery.img" {print $1; exit}' "$BACKUP/SHA256SUMS")
[ -n "$want" ] && [ "$(sha "$BACKUP/recovery.img")" = "$want" ] || { echo "backup recovery.img does not match SHA256SUMS" >&2; exit 1; }
stock_md5=$(md5 "$BACKUP/recovery.img")
# Length of the stock boot image itself (header v0: page, kernel, ramdisk,
# second stage, each padded to the page size).
stock_len=$(python3 -I -c '
import struct, sys
d = open(sys.argv[1], "rb").read(48)
assert d[:8] == b"ANDROID!"
k, _, r, _, s, _, _, pg = struct.unpack("<8I", d[8:40])
al = lambda x: (x + pg - 1) // pg * pg
print(pg + al(k) + al(r) + al(s))' "$BACKUP/recovery.img")
stock_head_md5=$(head -c "$stock_len" "$BACKUP/recovery.img" > "${TMPDIR:-/tmp}/stockhead.$$" && md5 "${TMPDIR:-/tmp}/stockhead.$$"; rm -f "${TMPDIR:-/tmp}/stockhead.$$")
size=$(wc -c < "$IMAGE" | tr -d ' ')
[ "$size" -le "$LIMIT" ] || { echo "image is larger than the recovery partition" >&2; exit 1; }
img_md5=$(md5 "$IMAGE")
echo "image: $size bytes, md5 $img_md5; stock recovery md5 $stock_md5"

echo "== device"
case "$SERIAL" in *:*) "$ADB" connect "$SERIAL" >/dev/null 2>&1 || true ;; esac
[ "$(dshr 'getprop sys.boot_completed')" = 1 ] || { echo "stock Android not fully started" >&2; exit 1; }
[ "$(dshr 'cat /sys/block/mmcblk1/size')" = "$EMMC_SECTORS" ] || { echo "eMMC is not $EMMC_SECTORS sectors: not the 120" >&2; exit 1; }
[ "$(dshr "readlink $PART")" = /dev/block/mmcblk1p7 ] || { echo "$PART is not mmcblk1p7" >&2; exit 1; }
[ "$(dshr "su -c 'blockdev --getsize64 $PART'")" = "$LIMIT" ] || { echo "recovery partition is not 64 MiB" >&2; exit 1; }
misc_md5=$(dshr "su -c 'md5sum /dev/block/mmcblk1p3'" | cut -d' ' -f1)
zero_md5=$(head -c $((8192 * 512)) /dev/zero > "${TMPDIR:-/tmp}/zero.$$" && md5 "${TMPDIR:-/tmp}/zero.$$"; rm -f "${TMPDIR:-/tmp}/zero.$$")
[ "$misc_md5" = "$zero_md5" ] || { echo "misc is not all zero (boot command pending?); stopping" >&2; exit 1; }
cur_full=$(dshr "su -c 'md5sum $PART'" | cut -d' ' -f1)
cur_head=$(dshr "su -c 'head -c $size $PART | md5sum'" | cut -d' ' -f1)
cur_stock=$(dshr "su -c 'head -c $stock_len $PART | md5sum'" | cut -d' ' -f1)
if [ "$cur_full" = "$stock_md5" ]; then
  echo "recovery now: the stock recovery of this backup"
elif [ "$cur_head" = "$img_md5" ]; then
  echo "recovery now: already this image"
elif [ "$cur_stock" = "$stock_head_md5" ]; then
  # Stock Android rewrites the recovery partition at every start
  # (init service flash_recovery, /system/bin/install-recovery.sh), but only
  # the boot image itself: behind it the rest of an earlier image stays.
  echo "recovery now: the stock recovery of this backup, rewritten by stock Android (first $stock_len bytes)"
else
  echo "recovery holds neither this panel's stock recovery nor the image (md5 $cur_full); stopping" >&2
  exit 1
fi

echo "== write"
"$ADB" -s "$SERIAL" push "$IMAGE" "$TMP"
[ "$(dshr "md5sum $TMP" | cut -d' ' -f1)" = "$img_md5" ] || { dsh "rm -f $TMP"; echo "push corrupted" >&2; exit 1; }
dsh "su -c 'cat $TMP > $PART && sync'"
written=$(dshr "su -c 'head -c $size $PART | md5sum'" | cut -d' ' -f1)
dsh "rm -f $TMP"
if [ "$written" != "$img_md5" ]; then
  echo "VERIFY FAILED: recovery md5 $written. Write the stock recovery back:" >&2
  echo "  $0 $SERIAL <backup-dir> <backup-dir>/recovery.img" >&2
  exit 1
fi
echo "recovery partition written and verified (md5 $written)"

if [ "$BOOT" = "--boot" ]; then
  echo "booting into recovery once (the next normal start returns to the stock Android)"
  "$ADB" -s "$SERIAL" reboot recovery
fi
