#!/usr/bin/env bash
# Restore test for the Sonoff NSPanel Pro 120 over USB (U-Boot rockusb Loader
# mode): gates G5 and G6a of docs/restore-120.md.
#
#   G5 (default): read uboot, trust, misc and the first 24576 sectors of
#      resource back from the eMMC and compare them with the backup; check
#      that the read window of the stock U-Boot still ends at sector 65536.
#      Nothing is written.
#   G6a (--write): additionally write misc.img back (all zero, identical
#      content) and read it again.
#   Finally the panel is reset into the stock Android, also after a mismatch.
#
# The stock U-Boot's rockusb returns 0xCC for every sector from 65536 (32 MiB)
# on (measured in G5, 2026-11-21): recovery (204800) and everything after it
# cannot be read back over USB, so this script reads and writes only below
# sector 65536. Whether writes above it work is not known (G6b, verified from
# Android, not here).
#
# Usage (macOS or Linux, panel in Loader mode, e.g. after `adb reboot loader`):
#   tools/restore_test_120.sh <backup-dir-of-THIS-panel> [--write]
#
# Environment:
#   RKDEVELOPTOOL  rkdeveloptool binary (default: rkdeveloptool in PATH)
#   RL_UNIT        length unit of `rkdeveloptool rl`: auto (default), sectors
#                  or bytes. Upstream rockchip-linux 1.32 takes sectors, the
#                  Ubuntu 1.32+pine64 build takes bytes. The unit is always
#                  measured; a forced value that disagrees stops the script.
#
# Differences from tools/restore_test.sh (86): the rl length unit is
# measured, the device must be in Loader mode and report the eMMC size of the
# 120 measured in G1, the backup files are checked against SHA256SUMS and the
# 120 partition sizes first, SHA-256 instead of md5sum (macOS has none), only
# sectors below 65536 are touched, and the final reset does not wait for
# `rkdeveloptool rd` (it does not return on macOS after the device resets).
#
# Partition map (docs/hardware-120.md, measured): uboot 16384+8192,
# trust 24576+8192, misc 32768+8192, resource 40960+32768 (512-byte sectors).
set -euo pipefail

BACKUP="${1:?usage: $0 <backup-dir> [--write]}"
WRITE="${2:-}"
RK="${RKDEVELOPTOOL:-rkdeveloptool}"
RL_UNIT="${RL_UNIT:-auto}"
EMMC_SECTORS=15269888   # G1 and G4b, this panel model's eMMC
WINDOW=65536            # first sector the stock rockusb does not read (G5)

case "$WRITE" in ""|--write) ;; *) echo "unknown option: $WRITE" >&2; exit 2 ;; esac
case "$RL_UNIT" in auto|sectors|bytes) ;; *) echo "RL_UNIT must be auto, sectors or bytes" >&2; exit 2 ;; esac

BACKUP="$(cd "$BACKUP" && pwd)"
case "$RK" in */*) RK="$(cd "$(dirname "$RK")" && pwd)/$(basename "$RK")" ;; esac
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"   # rkdeveloptool writes a log/ directory into the current directory

sha() { shasum -a 256 "$1" | cut -d' ' -f1; }
fsize() { wc -c < "$1" | tr -d ' '; }

# name start_sector size_sectors (size compared: whole image or its head)
PARTS_READ=("uboot 16384 8192" "trust 24576 8192" "misc 32768 8192" "resource 40960 24576")
# name full_size_sectors
SIZES=("uboot 8192" "trust 8192" "misc 8192" "resource 32768")

echo "== backup"
[ -f "$BACKUP/SHA256SUMS" ] || { echo "no SHA256SUMS in the backup directory" >&2; exit 1; }
for spec in "${SIZES[@]}"; do
  read -r name size <<< "$spec"
  f="$BACKUP/$name.img"
  [ -f "$f" ] || { echo "missing $name.img" >&2; exit 1; }
  want=$(awk -v n="$name.img" '$2==n || $2=="*"n {print $1; exit}' "$BACKUP/SHA256SUMS")
  [ -n "$want" ] || { echo "$name.img not listed in SHA256SUMS" >&2; exit 1; }
  [ "$(sha "$f")" = "$want" ] || { echo "$name.img does not match SHA256SUMS" >&2; exit 1; }
  [ "$(fsize "$f")" -eq $((size * 512)) ] ||
    { echo "$name.img is $(fsize "$f") bytes, expected $((size * 512))" >&2; exit 1; }
  echo "$name.img: SHA256SUMS and size OK"
done
if [ "$WRITE" = "--write" ]; then
  # misc must be all zero (measured on the stock 120): no boot command restored by mistake
  [ "$(sha "$BACKUP/misc.img")" = "$(head -c $((8192 * 512)) /dev/zero | shasum -a 256 | cut -d' ' -f1)" ] ||
    { echo "misc.img is not all zero; stopping" >&2; exit 1; }
fi

echo "== device"
out=$("$RK" ld 2>&1 || true)
echo "$out"
if echo "$out" | grep -qi maskrom; then
  echo "Device is in Maskrom mode: U-Boot did not start. Stopping (see G7)." >&2; exit 1
fi
[ "$(echo "$out" | grep -c 'DevNo=')" -eq 1 ] || { echo "need exactly one device" >&2; exit 1; }
echo "$out" | grep -q 'Vid=0x2207,Pid=0x330d' || { echo "not a PX30 (2207:330d)" >&2; exit 1; }
echo "$out" | grep -q 'Loader' || { echo "not in Loader mode" >&2; exit 1; }
rfi=$("$RK" rfi 2>&1 || true)
echo "$rfi"
echo "$rfi" | grep -q "Flash Size: $EMMC_SECTORS Sectors" ||
  { echo "eMMC is not $EMMC_SECTORS sectors: not the measured 120 eMMC. Stopping." >&2; exit 1; }

reset_panel() {
  echo "== reset"
  # rkdeveloptool rd does not return on macOS once the device has reset
  "$RK" rd &
  local rdpid=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$rdpid" 2>/dev/null || break; sleep 1; done
  kill "$rdpid" 2>/dev/null || true
  wait "$rdpid" 2>/dev/null || true
  if "$RK" ld 2>&1 | grep -q 'DevNo='; then
    echo "device still in rockusb mode after rd" >&2; return 1
  fi
  echo "the panel is restarting into the stock Android"
}

echo "== rl length unit"
# 512 as length reads 512 sectors (262144 bytes) or 512 bytes. From uboot.
"$RK" rl 16384 512 "$WORK/unit.img" >/dev/null
case "$(fsize "$WORK/unit.img")" in
  262144) measured=sectors ;;
  512) measured=bytes ;;
  *) echo "cannot tell the rl unit ($(fsize "$WORK/unit.img") bytes read)" >&2; reset_panel; exit 1 ;;
esac
rm -f "$WORK/unit.img"
if [ "$RL_UNIT" != auto ] && [ "$RL_UNIT" != "$measured" ]; then
  echo "RL_UNIT=$RL_UNIT but this rkdeveloptool takes $measured. Stopping." >&2; reset_panel; exit 1
fi
RL_UNIT=$measured
echo "rl length in $RL_UNIT"

rl() { # start size_sectors file
  [ $(($1 + $2)) -le "$WINDOW" ] || { echo "refusing to read above sector $WINDOW" >&2; return 1; }
  local len=$2
  [ "$RL_UNIT" = bytes ] && len=$(($2 * 512))
  "$RK" rl "$1" "$len" "$3" >/dev/null
  [ "$(fsize "$3")" -eq $(($2 * 512)) ] || { echo "rl $1: $(fsize "$3") bytes, expected $(($2 * 512))" >&2; return 1; }
}

check() { # name start size_sectors tag; compares with the head of the backup image
  local name=$1 start=$2 size=$3 tag=$4 a b
  rl "$start" "$size" "$WORK/$name.$tag.img" || { echo "$name ($tag): READ FAILED"; return 1; }
  a=$(sha "$WORK/$name.$tag.img")
  b=$(head -c $((size * 512)) "$BACKUP/$name.img" | shasum -a 256 | cut -d' ' -f1)
  rm -f "$WORK/$name.$tag.img"
  if [ "$a" = "$b" ]; then
    echo "$name ($tag, $size sectors): OK  sha256=$a"
  else
    echo "$name ($tag, $size sectors): MISMATCH  eMMC=$a backup=$b"
    return 1
  fi
}

fail=0
echo "== read-back"
for p in "${PARTS_READ[@]}"; do
  # shellcheck disable=SC2086
  check $p readback || fail=1
done

echo "== read window"
# sector 65535 is resource data (just compared); 65536 must still read as 0xCC
rl $((WINDOW - 1)) 1 "$WORK/w.img" && "$RK" rl "$WINDOW" "$([ "$RL_UNIT" = bytes ] && echo 512 || echo 1)" "$WORK/w2.img" >/dev/null
if [ "$(od -An -tx1 -v "$WORK/w2.img" | tr -d ' \n' | tr -d 'c')" = "" ]; then
  echo "sector $WINDOW reads as 0xCC: window unchanged"
else
  echo "sector $WINDOW does NOT read as 0xCC: the read window changed, check docs/restore-120.md"
fi

if [ "$fail" -eq 0 ] && [ "$WRITE" = "--write" ]; then
  echo "== write test: misc (all zero, identical content)"
  "$RK" wl 32768 "$BACKUP/misc.img"
  check misc 32768 8192 afterwrite || fail=1
elif [ "$WRITE" = "--write" ]; then
  echo "== write test skipped: read-back failed"
fi

reset_panel || fail=1
[ "$fail" -eq 0 ] && echo "result: all OK" || { echo "result: FAILED"; exit 1; }
