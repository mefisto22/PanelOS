# Restore plan: Sonoff NSPanel Pro 120

Status: plan only. Nothing in this file has been tried on a 120 yet. No
PanelOS image may be written to or booted on a 120 before gates G1 to G6
below have passed on that unit. docs/restore.md describes the 86 and is not
proven on the 120.

Tags: **[measured]** on the unit or its backup, **[code]** read from the
stock firmware (U-Boot, device tree, ramdisk), **[assumption]** not proven,
**[open]** unknown.

## What the way back rests on

| level | situation | way back | 120 status |
|---|---|---|---|
| L0 | stock Android runs | ADB root, write unmounted partitions back (`misc`, `recovery`) | [measured] ADB root and safe reads work; writes not tried |
| L1 | PanelOS runs | `nspanel-bootmode android`, then the stock Android repairs `recovery` | [open] no PanelOS on the 120 yet |
| L2 | nothing starts, U-Boot intact | U-Boot rockusb Loader mode over USB, write `misc` (and `recovery`) | [code] present in the stock U-Boot; entry not tried (G2 to G5) |
| L3 | U-Boot or idbloader broken | boot ROM MaskROM mode, PX30 loader blob, write the first 8 MiB, `uboot`, `trust` | [open] entry method unknown; the first 8 MiB are backed up since G1 |

PanelOS only ever writes `recovery`, `misc` (boot command) and, with Android
removed, `boot` and `userdata`. It never writes `uboot`, `trust` or the first
8 MiB, so L2 stays available in every PanelOS failure. L3 is only for damage
PanelOS cannot cause; it is still prepared (G1, G7) because L2 then depends on
a single copy of U-Boot.

## Backup coverage [measured]

- 18 partitions in `~/NSPanelPro120-backup-<panel>/`, each checked by
  SHA-256 (`SHA256SUMS`). The seven boot-chain images (`uboot`, `trust`,
  `misc`, `resource`, `kernel`, `boot`, `recovery`) re-checked: OK.
- `uboot.img.partial` (4 203 872 bytes) is a broken transfer: **never write
  it**. The good copy is `uboot.img` (4 194 304 bytes, `LOADER` header).
- Not backed up: `cache`, `userdata` (personal data, factory reset restores
  the stock state). Sectors 0 to 16383 (GPT, idbloader, vendor storage):
  `emmc-head.img` since G1.
- The eMMC map is the same as on the 86 (docs/hardware-120.md): `misc` at
  sector 32768, `recovery` at 204800, `uboot` at 16384.
- A backup belongs to this one panel (serial, keys, MAC addresses). Never
  write it to another unit and never upload it anywhere.

## Offline findings for the plan

- **`misc` is all zero** [measured]: no boot command is set on the stock
  system. Writing `misc.img` back clears any boot command PanelOS sets.
- **The stock Android repairs `recovery` itself** [code]: the boot ramdisk
  has `service flash_recovery /system/bin/install-recovery.sh`, and
  `system.img` contains `recovery-from-boot.p`. Same as on the 86.
- **U-Boot download mode** [code]: the stock U-Boot (2017.09, built
  2026-02-10) contains rockusb ("USB download gadget", "Use the rockusb
  Protocol"), "entering download mode" on a key press, and "Enter rockusb
  failed, fallback to bootrom". It also reads the Android boot command from
  `misc` (`boot-recovery`).
- **Download key** [code + assumption]: the stock DT has `adc-keys` on SARADC
  channel 2 with "volume up" at a press threshold of 17 mV. Rockchip's U-Boot
  takes "volume up" as its download key. The board's BOOT button very
  probably pulls SARADC channel 2 to ground (as on other PX30 boards); not
  seen on the 120 board yet.
- **Software entry** [code]: the stock DT has `reboot-mode` with
  `mode-loader = 0x5242c301`, so `reboot loader` from the running Android
  should start U-Boot's rockusb mode without the button. It reboots the
  panel, so it is a gate of its own (G4b), never a casual test.
- **`rkdeveloptool` on a Mac** [open]: Docker on macOS cannot pass USB
  devices through. Options: rkdeveloptool built natively with Homebrew's
  libusb, or a Linux VM in Parallels Desktop with the USB device attached to
  the VM.

## Gate results

| gate | date | result |
|---|---|---|
| G1 | 2026-11-21 | **passed** |
| G2 | 2026-11-21 | **passed** (read part; button press not tried) |

**G1** [measured], read only over ADB, the panel kept running:

- `emmc-head.img`, 8 388 608 bytes, md5 on the panel = md5 on the Mac
  (`adf2c015d1ef465f44683b53e39c5aad`); SHA-256 in `emmc-head.sha256` next
  to it. The temporary copy on the panel was removed.
- `mmcblk1` has 15 269 888 sectors; `mmcblk1boot0`, `mmcblk1boot1` and
  `mmcblk1rpmb` exist (not used by the Rockchip boot chain, not read).
- Protective MBR (type 0xEE) and primary GPT at sector 1, header and entry
  CRCs valid, backup header at sector 15 269 887, usable 34 to 15 269 854.
  The 20 GPT entries match the measured partition table exactly (names,
  start sectors, sizes).
- idbloader: five identical copies at sectors 64, 1088, 2112, 3136 and 4160
  (RC4 header tag 0x0FF0AA55, the Rockchip ID block).
- **Rockchip vendor storage** at sector 7168 (`DVKR`, four copies of 128
  sectors up to sector 7679). It holds the unit's identity data (serial
  number, MAC addresses and the like): `emmc-head.img` is as private as
  `STSN`/`keypart`. Never publish it, never write it to another unit.
- Everything else in the 8 MiB is zero.

**G2** [measured], read only:

- `iio:device0` is `ff288000.saradc`; channel 2 reads 1017 to 1019 at
  1.7578 mV per step, about 1.79 V: no key pressed (the lowest press
  threshold is 1.31 V, "volume up" 17 mV).
- The running kernel has `adc-keys` as an input device with KEY_ESC,
  KEY_HOME, KEY_VOLUMEDOWN, KEY_VOLUMEUP and KEY_MENU, besides
  `rk8xx_pwrkey` and `gpio_keys`.
- Open: which physical button pulls channel 2 down. Needs a person at the
  panel (`getevent -l` while pressing) or G3.

## Gates before the first PanelOS write

Every gate: the user agrees first, it is run on this unit only, and the
result (with hashes) goes into docs/hardware-120.md. A failed gate stops the
plan.

### G1: read the first 8 MiB (read only, panel keeps running)

Closes the L3 gap. Same method as the proven backup: a shell-created file in
`/data/local/tmp`, root `dd` into it, `adb pull`, hashes on both sides.

```
adb -s <panel>:5555 shell -n 'touch /data/local/tmp/emmc-head.img'
adb -s <panel>:5555 shell -n "su -c 'dd if=/dev/block/mmcblk1 of=/data/local/tmp/emmc-head.img bs=512 count=16384'"
adb -s <panel>:5555 shell -n "su -c 'md5sum /data/local/tmp/emmc-head.img'"
adb -s <panel>:5555 pull /data/local/tmp/emmc-head.img
md5 emmc-head.img
shasum -a 256 emmc-head.img
adb -s <panel>:5555 shell -n "su -c 'rm /data/local/tmp/emmc-head.img'"
```

Pass: 8 388 608 bytes, the md5 on the panel and on the Mac equal (the
SHA-256 goes into `SHA256SUMS`); the GPT in it (sector 1 `EFI
PART`) lists the 20 partitions at the measured start sectors; the idbloader
header sits at sector 64. Also note `/sys/block/mmcblk1/size` and whether
`mmcblk1boot0/1` exist. The file holds the disk GUID: keep it local, like the
rest of the backup.

### G2: read the button line (read only, panel keeps running)

```
adb -s <panel>:5555 shell -n "su -c 'for d in /sys/bus/iio/devices/iio:device*; do echo \$d \$(cat \$d/name); done'"
adb -s <panel>:5555 shell -n "su -c 'cat /sys/bus/iio/devices/iio:deviceN/in_voltage2_raw'"
```

(`iio:deviceN` = the one named like `ff288000.saradc`.) Pass: an idle value near full scale (10-bit SARADC: about 1023). With a
person at the panel, `getevent -l` shows `KEY_VOLUMEUP` when the BOOT button
is pressed (this only needs the button reachable; if it is inside the case,
leave this to G3).

### G3: find the USB port and the BOOT button (physical, no power)

1. Switch the panel's circuit off at the fuse box (the wall part carries
   230 V). The display unit stays unpowered while it is open.
2. Open the display unit; photograph both sides of the board.
3. Find the USB data port (micro-USB `OTG` or test pads) and the BOOT /
   recovery button; check that the button connects to the SARADC line
   (continuity to the SoC pin is not needed: the G4 result proves it).
4. Find out whether the board runs from USB power alone (as the 86 does). If
   not, plan how to power it without mains on the open unit (the wall
   part's low-voltage connector from a bench supply, only with its measured
   voltage and pinout).

Pass: photos, port and button marked, power source decided.

### G4: enter Loader mode, enumerate only (no write)

Hold BOOT, connect USB (and power if G3 needs it), release after about 3 s.

```
rkdeveloptool ld
rkdeveloptool rfi
rkdeveloptool rd
```

Pass: `ld` shows `Loader` with USB ID `2207:330d` (not `Maskrom`); `rfi`
shows the eMMC size from G1; after `rd` the stock Android comes up normally.
If `ld` says `Maskrom`, stop: U-Boot did not start (go to G7 before anything
else).

G4b (optional, only with explicit consent, because it reboots the running
panel): `adb reboot loader` with the USB cable already connected; pass: the
same `ld` answer. It proves the cable-only way in for later tests.

### G5: read-back test (no write)

```
tools/restore_test.sh ~/NSPanelPro120-backup-<panel>
```

It reads `uboot` and `recovery` over rockusb and compares them with the
backup, then restarts the panel. Pass: both `OK`. Check the length unit of
the `rkdeveloptool` build first (bytes in the Ubuntu 1.32+pine64 build,
sectors in others); a wrong unit shows as a mismatch, not as damage.

### G6: write test with identical content

```
tools/restore_test.sh ~/NSPanelPro120-backup-<panel> --write
```

Writes the backed-up `recovery.img` back (the content it already has),
reads it again and compares. The stock Android starts without `recovery` and
repairs it at every start, so this is the lowest-risk write. Pass: all `OK`,
the stock Android starts. Then, in the same session, write `misc.img` back
(all zero, identical content) with `rkdeveloptool wl 32768` and confirm the
stock Android still starts. This proves case C of docs/restore.md on the
120.

### G7: MaskROM preparation (no test on the unit)

- Fetch the PX30 loader from rockchip-linux/rkbin at a pinned commit, record
  its SHA-256, keep it with the backup.
- Write down how the 120 can be forced into MaskROM (eMMC clock or data line
  to ground at power-on, a test pad if the board has one): from the G3
  photos. Not tried on purpose: it is only for a dead U-Boot.
- Restore order there: `rkdeveloptool db <loader>`, then `wl 0 emmc-head.img`
  (G1), `wl 16384 uboot.img`, `wl 24576 trust.img`, then `misc`.

## After the gates

Only after G1 to G6 have passed: a separate plan for the first PanelOS test
boot (one-shot boot command, `S41testboot` network safety net, serial console
if the board has pads, the image built by `tools/build_kernel_120.sh` plus a
rootfs). `tools/flash_recovery_adb.sh` and the other 86 tools are not run on
the 120 before they have a 120 check of their own.

## Never

- Write `uboot`, `trust`, the first 8 MiB or `uboot.img.partial`, except in
  the L3 procedure of G7 with a dead U-Boot.
- Write a backup of another panel, or an 86 image or DTB, to this unit.
- Write `system`, `vendor` or the running `boot` while Android runs.
- Work on the open display unit with the wall part powered.
