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
| L0 | stock Android runs | ADB root, write unmounted partitions back (`misc`, `recovery`) | [measured] ADB root and safe reads work; `recovery` written and verified over ADB in every test boot (tests 1–23); `misc` not written over ADB |
| L1 | PanelOS runs | `nspanel-bootmode android`, then the stock Android repairs `recovery` | [open] PanelOS runs on the 120 since test 23 (one-shot boot, misc all zero); `nspanel-bootmode open`/`android` not tried yet (G8) |
| L2 | nothing starts, U-Boot intact | U-Boot rockusb Loader mode over USB, write `misc` | [measured] entry via `adb reboot loader` and reads below sector 65536 work (G4b, G5); reads above return 0xCC; `wl` to `misc` accepted and read back equal (G6a, identical content); writes above 65536 not tried (G6b) |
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
- **`rkdeveloptool` on a Mac** [measured]: Docker on macOS cannot pass USB
  devices through, so it is built natively (2026-11-21, Apple silicon):
  - source rockchip-linux/rkdeveloptool at commit
    `304f073752fd25c854e1bcf05d8e7f925b1f4e14` (2025-03-07), unmodified;
  - Homebrew `libusb` 1.0.30, `automake`, `autoconf`, `pkgconf`;
  - `autoreconf -i && ./configure && make CXXFLAGS="-g -O2
    -Wno-vla-cxx-extension"` (clang rejects two variable-length arrays in
    `main.cpp` under the project's `-Werror`; the flag only silences that
    warning, the code is unchanged);
  - result `rkdeveloptool ver 1.32`; `ld` without a device prints "not found
    any devices!" (exit 1). The binary is kept outside the repository
    (`~/PanelOS120-work/tools-src/rkdeveloptool/`); record its SHA-256 next
    to the G4 result.
- **Length unit of `rl`** [code]: in this upstream build `rl <BeginSec>
  <SectorLen> <File>` takes the length in **sectors** (`read_lba` passes it
  straight to `RKU_ReadLBA`). `tools/restore_test.sh` (86) assumes the
  Ubuntu 1.32+pine64 build (length in bytes) and multiplies by 512: **never
  run it on the 120**. G5 and G6 use `tools/restore_test_120.sh`, which
  measures the unit.

## Gate results

| gate | date | result |
|---|---|---|
| G1 | 2026-11-21 | **passed** |
| G2 | 2026-11-21 | **passed** (read part; button press not tried) |
| G3 | 2026-11-21 | **passed** together with G3b |
| G3b | 2026-11-21 | **passed**: starts from micro-USB alone; `UBOOT` to `GND` pulls SARADC channel 2 to raw 8 |
| G4b | 2026-11-21 | **passed**: `adb reboot loader` → `Loader` 2207:330d, `rfi` 15 269 888 sectors, `rd` → stock Android |
| G4 | 2026-11-21 | **passed** on try 4: `UBOOT` held at power-on → `Loader` 2207:330d, `rfi` 15 269 888 sectors, `rd` → stock Android (tries 1 to 3 booted Android) |
| G5 | 2026-11-21 | **passed with a limit**: rockusb reads only sectors 0 to 65535 (0xCC above); `uboot`, `trust`, `misc`, `resource` head equal to the backup; `recovery` checked from Android: equal |
| G6a | 2026-11-21 | **passed with a limit**: `wl 32768` of the all-zero `misc` accepted, read back equal over USB and from Android; an identical-content write cannot prove the data reached the eMMC |
| G7 | 2026-11-21 | **prepared** (not tried on the unit): RK3326 loader `rk3326_loader_v2.07.135.bin` (sha256 `d92a1aba…`) from the rkbin blobs that the stock idbloader holds byte for byte; no dedicated MaskROM pad seen |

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

**G3** [photos], the display unit opened without power (details in
docs/hardware-120.md, "Board, connectors and test pads"):

- Board `NSPANEL PRO 120-V1.2`. Micro-USB connector `USB`; pads `VCC` /
  `DM` / `DP` (USB) and `GND` / `RST` / `UBOOT`. No BOOT push button was
  seen: `UBOOT` is the candidate download key (to be shorted to `GND`).
- UART2 pads `GND` / `RX2` / `TX2` (stock console, 1 500 000 baud): a serial
  console for G4 and the first test boot.
- The header to the wall part carries `5V`, `GND` and `RL1`..`RL4`: the
  board is supplied with 5 V from the wall part [assumption from the
  labels].
- Open after the photos: does the board start from micro-USB alone; does
  `UBOOT` pull SARADC channel 2 down. Both answered by G3b.

**G3b** [measured], read only, the stock Android running:

- Mains off, nothing on the header to the wall part, only the micro-USB
  `USB` connector powered: the stock Android started and ADB answered over
  Wi-Fi (uptime 63 s at the first read). **The display unit runs from
  micro-USB alone**, so G4 needs no other supply.
- SARADC channel 2 sampled about once a second for 180 samples: idle 1015
  to 1021 (about 1.79 V). The user shorted `UBOOT` to `GND` about three
  times; two of them show in the samples (one sample, then two in a row)
  at **8** (about 14 mV, below the 17 mV "volume up" threshold), each
  followed by 1018. A short press can fall between two 1 s samples.
- So `UBOOT` is the download key the stock U-Boot reads as "volume up".
  Nothing was written, the panel was not restarted.

**G4 / G4b** [measured], micro-USB from the panel straight to the Mac (USB-C
adapter, no hub), `rkdeveloptool` 1.32 built natively (see above):

- First G4 try (`UBOOT` shorted, cable plugged in): the Mac saw no USB
  device at all, the panel later started Android. The panel's log showed
  only `new device is full-speed` and the gadget stayed `DISCONNECTED`: the
  cable carried power only. With another cable the stock ADB enumerates as
  2207:0006 `px30_evb`, high speed, `CONFIGURED`. **Use a known data cable
  and no hub.** Whether the pad try reached Loader mode is unknown.
- G4b: `adb reboot loader` over USB ADB at 21:06:42. 11 s later `ld`:
  `DevNo=1 Vid=0x2207,Pid=0x330d Loader` (USB name "USB download gadget",
  vendor "Rockchip"). `rfi`: SAMSUNG eMMC, 15 269 888 sectors (7456 MB),
  the same as `/sys/block/mmcblk1/size` in G1.
- `rd` at 21:07:03: the panel restarted into the stock Android
  (`sys.boot_completed` = 1, uptime matching the reset time). On macOS
  `rkdeveloptool rd` does not return after the reset (the device goes away
  under it); stop it after the panel has left Loader mode.
- So the cable-only way into U-Boot's rockusb works on the 120 and the
  stock U-Boot is intact. Still open: entry with the `UBOOT` pad at power-on
  (G4 proper), needed only when Android cannot start.

**G4, pad tries** [measured], data cable, no write:

- Watcher on the Mac (USB IDs every 0.5 s). Try 1: unplugged 21:54:57,
  `UBOOT` shorted to `GND` while replugging, released after about 3 to 5 s;
  21:55:33 2207:0006 (stock Android ADB), no 2207:330d in between. Try 2:
  the same, pad held about 10 s; power-on about 21:55:57 (Android uptime),
  21:56:11 2207:0006 again, no 2207:330d.
  Try 3 (factory micro-USB, pad held 10 to 15 s): power-on about 22:02:01
  (Android uptime), 22:02:13 2207:0006, no 2207:330d; SARADC channel 2
  afterwards 1018 (released).
- User observation after try 3: while the pad is held the panel does not
  start; on release the stock Android starts.
- Try 4 (factory micro-USB, logging every USB device on the Mac every
  0.3 s): unplugged 22:11:47; 22:12:29 `2207:330d "USB download gadget"`,
  `ld` `Loader` (the pad held at power-on). `rfi` at 22:13:25: SAMSUNG,
  15 269 888 sectors. `rd` 22:13:25 (`Reset Device OK.`), 22:13:34
  2207:0006, `sys.boot_completed` = 1. Once in `Loader` the panel stayed
  there after the pad was released, until `rd`.
- So the pad entry works [measured]; why tries 1 to 3 missed it is not
  known [open] (pad contact or timing at power-on). Practical rule: short
  `UBOOT` to `GND` first, keep it shorted while plugging in, and keep it
  until the Mac shows 2207:330d.
- Stock U-Boot (`uboot.img` of the backup, two identical embedded DTBs)
  [code]: `adc-keys` on SARADC channel 2, `keyup-threshold-microvolt`
  1 800 000, one key `vol-up-key` (`linux,code` 115) with
  `press-threshold-microvolt` 10 000. Strings: `download %skey pressed... `,
  `enter Rockusb!`, `boot mode: recovery (key)`, `rockusb 0 ${devtype}
  ${devnum}`. So the download key is the `UBOOT` pad (G3b: raw 8, about
  14 mV); whether 14 mV counts as pressed depends on the margin in the
  vendor key driver, not checked [open].
- Why both tries booted normally is not known [open]: pad contact, the
  moment U-Boot samples the key, a vbus condition, or the 14 mV versus
  10 mV threshold. The UART2 log (1 500 000 baud) would show which.

**G5** [measured], Loader mode via `adb reboot loader`, nothing written:

- First run (script reading `uboot` and `recovery`): `uboot` OK (sha256
  `b5f84fa3…`, equal to the backup), `recovery` MISMATCH.
- Cause: **the stock U-Boot's rockusb returns 0xCC for every sector from
  65536 (32 MiB) on.** Sector 65535 reads real data, 65536 reads 0xCC
  (also 65532+8 read as one request: four sectors data, four 0xCC); the same
  at 98304, 204800, 1359872 and 7981056. `rl` reports success. `rfi` still
  reports the whole eMMC. Below the limit everything matches the backup:
  `trust`, `misc` and sectors 40960 to 65535 of `resource` byte for byte.
- `recovery` itself is intact: from the stock Android after the reset,
  `md5sum /dev/block/mmcblk1p7` = md5 of the backup `recovery.img`, and the
  partition starts with `ANDROID!`.
- Why U-Boot limits reads is not known [open]. Whether it also limits
  writes is not known [open] (G6b).
- The script now reads only below sector 65536 (`uboot`, `trust`, `misc`,
  `resource` head) and checks the window; it resets the panel also after a
  mismatch (the first version stopped and left the panel in Loader mode;
  it was reset by hand with `rd`, Android started).
- Second run with the revised script (21:35, `adb reboot loader` → script
  → `rd`): `uboot`, `trust`, `misc` and the `resource` head `OK`, sector
  65536 still 0xCC, `result: all OK`, the stock Android back after 25 s
  (`sys.boot_completed` = 1). `rkdeveloptool` 1.32 sha256 `a9e17ca1…`.
- Consequence for L2: `misc` (sector 32768) is inside the window, so the
  boot command can be checked over USB. `recovery` cannot be read back over
  USB; L2 must not rely on writing it.

**G6a** [measured], Loader mode via `adb reboot loader`, one write:

- Before (stock Android, uptime 75 s): `md5sum /dev/block/mmcblk1p3` =
  `b5cfa9d6c8febd618f91ac2843d50a1c`, equal to the backup `misc.img`
  (8192 zero sectors).
- 21:48:24 `adb reboot loader`, 21:48:31 `Loader` 2207:330d, `rfi`
  15 269 888 sectors. Read-back as in G5: `uboot`, `trust`, `misc`,
  `resource` head `OK`; sector 65536 still 0xCC.
- `wl 32768 misc.img`: progress to 100 %, no error. Read again: `misc`
  sha256 `bb9f8df6…` = backup. `rd`: `Reset Device OK.`, `result: all OK`,
  script exit 0 at 21:49:04.
- After: the stock Android up 33 s later (`sys.boot_completed` = 1);
  `misc` md5 `b5cfa9d6…` and `recovery` md5 `ab68a37a…` both equal to the
  backup. USB ADB and Wi-Fi ADB both back.
- Limit [conclusion]: the content written equals the content there, so the
  test proves that rockusb accepts `wl` inside the window, completes it
  without error and leaves the partition and the boot intact; it does not
  prove that the data reached the eMMC. A test with different content
  (for example a known boot command in `misc`, then clearing it) would; it
  is not planned without a separate agreement.
- Note: before this run the USB data link and the Wi-Fi ADB were lost
  (adbd `offline`, no USB device on the Mac) while Android ran; unplugging
  and replugging the micro-USB brought both back.

**G7** [measured unless tagged], offline, nothing done on the unit:

- Stock idbloader (`emmc-head.img`, sector 64; the same in all five
  copies): sector 68 holds `rk3326_ddr_333MHz_v2.07.bin` ("DDR V2.07
  20220531", 333 MHz) and sector 88 `rk3326_miniloader_v1.35.bin` (built
  2022-01-17, FTL 6.0.24), both byte for byte equal to rockchip-linux/rkbin
  commit `3968b8eb04e365e64480a6b24f776273c6708e95` (2022-06-13, "Update
  ddr bin to V2.07 20220531"). The chip is an RK3326 (vendor storage
  serial prefix); the px30 ddr bin of that commit is identical, its
  miniloader is not.
- Loader for `rkdeveloptool db`: `RKBOOT/RK3326MINIALL.ini` of that commit
  (471 ddr v2.07, 472 `rk3326_usbplug_v1.36.bin`, FlashData ddr v2.07,
  FlashBoot miniloader v1.35), merged with `tools/rockchip/boot_merger.c`
  of rockchip-linux/u-boot next-dev `1c535d65` built natively (the
  prebuilt x86 `boot_merger` of rkbin was not run). The `[FLAG] RC4_OFF`
  section was dropped: that merger does not know it and has RC4 off for
  IDB data by default. Result `rk3326_loader_v2.07.135.bin`, 354 638
  bytes, sha256
  `d92a1aba4ca4ad1269ac78baca86bc42d5ad3ff1ed91b6ec7b6b650cc7163867`;
  `--unpack` gives the four blobs byte for byte plus zero padding. Kept in
  the backup directory under `maskrom/` with `PROVENANCE.txt` and
  `SHA256SUMS`.
- Forcing MaskROM: the G3 photos show no MaskROM or eMMC-clock test pad;
  `RST` and `UBOOT` are not it (`UBOOT` gives the U-Boot `Loader`, G4).
  [conclusion] With a broken idbloader the boot ROM falls into MaskROM on
  its own; with an intact idbloader and a broken `uboot` the miniloader
  normally offers its own rockusb `Loader`. Shorting the eMMC clock at
  power-on would need the eMMC under its shield located first [open].
- Not tried: `db` on the unit (would only be done with a dead U-Boot).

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

### G3b: USB power alone and the `UBOOT` pad (read only, stock Android)

1. Wall part without mains (fuse off) or the display unit removed from it.
   Nothing on the header to the wall part.
2. Micro-USB from the Mac (or a 5 V USB supply) to the `USB` connector. Pass
   for the power part: the stock Android starts and ADB answers (Wi-Fi or
   USB). If it does not start, stop: no bench supply on the header before
   its `5V` pins and their current draw are known.
3. While a second person (or a probe clip) shorts `UBOOT` to the `GND` pad
   next to it for a few seconds, read channel 2 once a second:

```
adb -s <panel> shell -n "su -c 'for i in 1 2 3 4 5 6 7 8 9 10; do cat /sys/bus/iio/devices/iio:deviceN/in_voltage2_raw; sleep 1; done'"
```

Pass: idle about 1018, near 0 while shorted (below the 17 mV "volume up"
threshold, i.e. raw < 10). If the value does not move, `UBOOT` is something
else: stop and look again before G4. Nothing is written and the panel is
not restarted; release the short before any reboot (holding it at power-on
enters download mode).

Optional: a 3.3 V USB-UART on `GND` / `RX2` / `TX2` (adapter TX to `RX2`,
RX to `TX2`, adapter VCC not connected), 1 500 000 baud 8N1, read only.

### G4: enter Loader mode, enumerate only (no write)

Short `UBOOT` to `GND` (G3b), connect the micro-USB cable (it also powers
the board), release after about 3 s.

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

Panel in Loader mode (`adb reboot loader`, G4b), data cable straight to the
Mac:

```
RKDEVELOPTOOL=~/PanelOS120-work/tools-src/rkdeveloptool/rkdeveloptool \
  tools/restore_test_120.sh ~/NSPanelPro120-backup-<panel>
```

The stock rockusb reads only sectors 0 to 65535 (G5 result above), so the
script works only there. Before reading it checks `uboot.img`, `trust.img`,
`misc.img` and `resource.img` against `SHA256SUMS` and the partition sizes;
exactly one device, 2207:330d, in `Loader` mode (stops on `Maskrom`); `rfi`
reports 15 269 888 sectors (G1). It measures the `rl` length unit (reads 512
units from sector 16384: 262 144 bytes = sectors, 512 bytes = bytes; a forced
`RL_UNIT` that disagrees stops it), refuses any read above sector 65535,
compares `uboot`, `trust`, `misc` and the first 24 576 sectors of `resource`
with the backup (SHA-256), reports whether sector 65536 still reads as 0xCC,
and resets the panel (`rd`, not waited for, see G4b) also after a mismatch.
Pass: `result: all OK`, the stock Android starts. `recovery` is checked from
the running Android instead (`md5sum /dev/block/mmcblk1p7` against the
backup).

Offline test [measured, 2026-11-21]: against a fake `rkdeveloptool` on a
sparse disk image with random partition contents (no backup data) that
returns 0xCC from sector 65536: all `OK` with both length units; a changed
byte in `trust` on the "eMMC" → `MISMATCH`, write skipped, panel still
reset, `result: FAILED`; a fake without the 0xCC window → reported;
`Maskrom` → stop before any read; a forced wrong `RL_UNIT` → stop and reset;
the reset finishes although `rd` never returns. The first version of the
script (reading `recovery`) had passed the same kind of test, which did not
model the read window: the real G5 found it.

### G6a: write test with identical content, `misc`

```
RKDEVELOPTOOL=~/PanelOS120-work/tools-src/rkdeveloptool/rkdeveloptool \
  tools/restore_test_120.sh ~/NSPanelPro120-backup-<panel> --write
```

Everything of G5; only if all of it is `OK`: checks that `misc.img` is all
zero (stops otherwise), writes it back (`wl 32768`, inside the read window),
reads it again and compares. Pass: all `OK`, the stock Android starts. This
is the write PanelOS recovery needs most (clearing a boot command in `misc`,
case C of docs/restore.md). The offline test issued only `wl 32768`.

### G6b: write above the read window [open]

Whether the stock rockusb writes sectors from 65536 on (`recovery`, `boot`)
is not known, and a write with identical content cannot show it: the eMMC
looks the same whether the write happened or not. Not planned until there
is a test that tells the cases apart without risk. Meanwhile `recovery` is
never written over USB; the stock Android repairs it itself (see above).

### G7: MaskROM preparation (no test on the unit)

- Fetch the PX30 loader from rockchip-linux/rkbin at a pinned commit, record
  its SHA-256, keep it with the backup.
- Write down how the 120 can be forced into MaskROM (eMMC clock or data line
  to ground at power-on, a test pad if the board has one): from the G3
  photos. Not tried on purpose: it is only for a dead U-Boot.
- Loader: `maskrom/rk3326_loader_v2.07.135.bin` in the backup directory (see
  the G7 result).
- Restore order there: `rkdeveloptool db <loader>`, then `wl 0 emmc-head.img`
  (G1), `wl 16384 uboot.img`, `wl 24576 trust.img`, then `misc`.

## After the gates

`tools/flash_recovery_adb.sh` and the other 86 tools are never run on the
120. The 120 has its own tools: `tools/build_test_image_120.sh` and
`tools/flash_recovery_adb_120.sh`.

### First test boot: bring-up image in `recovery` [planned, needs consent]

The goal is to learn whether the stock U-Boot of the 120 starts a mainline
kernel with our DTB, and what the kernel finds. It is not PanelOS yet: the
image is a kernel plus a small test init, with no rootfs and no network.

**Image** [measured, build of 2026-11-21]: `tools/build_test_image_120.sh`
(sha256 `0e78c5fe2fbe6184136f7b9ed308786563587b3f40bbf76c787c7bb932bf013a`)
in the `panelos-kbuild` container, with no network and with
`STOCK_RESOURCE` set to the `resource.img` of this panel's backup.

- `recovery-test-120.img`: 19 124 224 bytes, sha256
  `06dadca397d7039264cd4af1144360c700fe955ece19810c050117a37d6e6ea6`.
  The partition is 67 108 864 bytes.
- The stock DT check of `build_kernel_120.sh` passed, with one note:
  "GPIO2_C5 function 1, stock 2".
- The self-check passed 8 of 8:
  - header v0, page 2048, and the same addresses and os_version as the stock
    120 images
  - Image at blob offset 0x180000, with the first instruction a branch there
  - 0x00280000 + 0x180000 is on a 2 MiB boundary
  - DTB in the second stage as `rk-kernel.dtb`
  - `rdinit=/init` in the cmdline
- cmdline: `earlycon=uart8250,mmio32,0xff160000 console=ttyS2,1500000n8
  console=tty0 loglevel=8 panic=10 clk_ignore_unused pd_ignore_unused
  regulator_ignore_unused rdinit=/init`.
- ramoops: the DTB has `ramoops@110000`, the same region as the stock kernel
  [code]. The stock Android reads it in `/sys/fs/pstore` after a warm reboot.

**Test init** (`testinit/init.c`, sha256 `264ccbd7…`) [code]:

1. Logs to `/dev/kmsg`, so the log ends up in ramoops.
2. Waits 3 s, then sets the backlight to 200.
3. Waits 10 s, then draws colour bars on `/dev/fb0`.
4. Holds for 40 s.
5. Does a warm reboot with no argument. The reboot-mode register then holds
   no boot command, so U-Boot starts the stock Android.

`panic=10` reboots 10 s after a kernel panic, also warm.

**Writing and booting**: `tools/flash_recovery_adb_120.sh` (sha256
`bd6d43e18aef65ec9281ca66ea4fd2d885a527ad0930b9d78e4874cb9e375c62`).
It writes nothing until all of these checks pass:

- The backup's `recovery.img` matches its `SHA256SUMS`.
- The image fits in 64 MiB.
- `sys.boot_completed` is 1.
- mmcblk1 has 15 269 888 sectors, and by-name/recovery points to mmcblk1p7
  with 64 MiB.
- `misc` is all zero.
- `recovery` holds this backup's stock recovery or the image itself.

It then:

1. pushes the image and checks its md5
2. writes it with `cat` as root
3. checks the md5 of the written head
4. with `--boot`, runs `adb reboot recovery`

`adb reboot recovery` is a one-shot boot [code]: it sets the reboot-mode
register, not `misc`. The next normal start goes to the stock Android.

Steps, each only with the user's consent:

1. **Dry run with writes blocked**: run the tool with
   `ADB=<scratchpad>/adb-readonly.sh`. It checks everything and stops at the
   push.
2. **Write and boot**:
   `tools/flash_recovery_adb_120.sh <USB-serial> ~/NSPanelPro120-backup-<panel> <out>/recovery-test-120.img --boot`.
   Watch the panel from the side. Note the time when the backlight comes on
   and when the colour bars appear.
3. **Back in Android** (after about 60 to 90 s): run
   `tools/read_pstore_adb.sh <serial> pstore-test1.txt`. The log stays on the
   Mac and is not uploaded anywhere.
4. **Check the state**:
   - `misc` md5 is still the all-zero md5.
   - Read the md5 of `recovery`. Either the stock Android has repaired it
     (`install-recovery.sh` from `recovery-from-boot.p`), or the test image is
     still there.
   - If it is neither the stock recovery nor the test image, write the stock
     one back:
     `tools/flash_recovery_adb_120.sh <serial> <backup> <backup>/recovery.img`.

**Success criteria**:

- **S1**: the panel leaves the stock boot path. There is no Android boot
  animation in the first 20 s.
- **S2**: the backlight comes on. This means the kernel and init are running.
- **S3**: the colour bars are visible. This means the DSI panel driver
  works.
- **S4**: after the warm reboot, Android starts by itself.
- **S5**: pstore holds the kernel log of the test boot.
- **S6**: `misc` is unchanged.

If S1 holds but S2 and S5 fail, the kernel did not get as far as the console.
The next step is then the UART console, with GND and panel TX2 only
(`docs/hardware-120.md`).

**When it goes wrong** [conclusion]:

- If the panel hangs (dark, or still on the logo after 2 minutes), unplug
  the micro-USB for 10 s and plug it back in. That is a cold start, and the
  reboot-mode register is lost. U-Boot then starts the stock Android from
  `boot`, because `misc` is zero.
- If the panel still does not come back, enter Loader with the `UBOOT` pad
  (G4). Then `wl` the backup's `recovery.img` from sector 204800 and `misc`
  from its own sector (the G6a path, approved again for this case).
- MaskROM is only for a dead U-Boot (G7). This test does not write U-Boot.

**Rules**:

- Power comes from the micro-USB only. The 230 V wall part stays
  disconnected.
- No audio, no microphone.
- The pstore log can hold the device's identity (for example the serial
  number in the cmdline). It stays private, like the backup.

**Result of test 1 (2026-11-21)** [measured]: failed at S2, the way back
works.

- 22:42:38: the write-blocked dry run had passed before. The real run passed
  every check, pushed the image, wrote it and verified it (md5
  `5b1e7780c5e21fd60e3362a959134574`).
- 22:42:45: `adb reboot recovery`. 22:42:51: the panel left USB.
- The display stayed dark: no backlight, no colour bars. There was no warm
  reboot back to Android within 4.5 min (S1 unknown, S2 to S5 failed).
- 22:54: cold start (micro-USB unplugged for 10 s). 22:55:30: Android ADB
  was back. 22:55:49: `boot_completed=1` (S4 by cold start).
- `/sys/fs/pstore` was empty, as expected after a cold start (S5 not
  measurable).
- `misc` md5 was still `b5cfa9d6…`, all zero (S6 passed).
- `recovery` still holds the test image: the md5 of the head equals the
  image. The stock Android had not repaired it 30 s after the boot.
- 2026-11-22: after another Android start, `recovery` held the stock
  recovery again: full md5 `ab68a37a…`, the backup's own. The stock
  `install-recovery.sh` repair works on the 120 too. Every test boot
  therefore needs a fresh write.
- UART2 console at 1 500 000 baud works with the CP2102 adapter, receive
  only (GND, panel TX2). The stock kernel log was readable.
- Open [open]: did U-Boot load the image at all, and where did the kernel
  stop? Without a console this cannot be told apart. The stock U-Boot logo
  comes from the resource of the image being booted, and ours has none, so a
  dark screen does not even show whether U-Boot ran.

**Result of test 2 (2026-11-22, with a UART console)** [measured]: the
kernel runs, and a thermal power-off stops it. The log is in the backup
directory under `tests/uart-test2.bin` and is private, because the cmdline
holds the serial number.

- 19:09:29: written and verified (md5 `5b1e7780…`), then
  `adb reboot recovery`. The first try of the tool stopped before the write
  because the ADB link dropped; nothing was written then.
- Stock path:
  - `reboot: Restarting system with command 'recovery'`
  - DDR V2.07
  - Boot1 1.35
  - U-Boot 2017.09
  - `ANDROID: reboot reason: "recovery"`
  - "Found DTB in recovery part, DTB: rk-kernel.dtb"
  - "Model: Sonoff NSPanel Pro 120"
- U-Boot loads the image as planned:
  - "Booting IMAGE kernel at 0x00280000 with fdt at 0x08300000"
  - ramdisk at 0x0a200000
  - "RELOCATE Kernel from 0x00280000 to 0x00200000"
  - "Starting kernel"
  - It also logs "can't found rockchip,drm-logo" (no U-Boot logo, as
    expected).
- The mainline kernel 7.3.1 starts:
  - 4 CPUs at EL2
  - console on ttyS2
  - touch probed (`Chipsemi CHSC5xxx touchscreen`, input0)
  - eMMC probed
  - the test init starts at 1.19 s
- **Stop**:
  - 0.865 s: "thermal_zone0: soc-thermal: critical temperature reached",
    then "HARDWARE PROTECTION shutdown (Temperature too high)"
  - 1.058 s: the same for gpu-thermal
  - 1.217 s: "reboot: Power down"
  - The panel is off, which explains the dark screen and why there was no
    warm reboot. [conclusion] The TSADC reading is wrong; the panel was not
    hot. Before it: "rockchip-thermal: Missing tshut-polarity property,
    using default (low)".
- **Display**:
  - "rk_iommu ff470f00.iommu: Error during raw reset"
  - "vop_bind failed to get pm runtime: -14"
  - display-subsystem bind failed
  - jadard-jd9365da probe failed with -14
  - The init's inventory shows `/sys/class/backlight/backlight`.
- **Regulators**: the kernel moved several rails away from what U-Boot left:
  - vcc_3v0 from 3.3 V to 3.0 V
  - vcc3v0_pmu from 3.4 V to 3.0 V
  - vdd_logic from 0.95 V to 1.1 V
  - vccio_sd from 3.4 V to 3.3 V
  - it switched on the DVP camera rails (2.8/1.8/1.5 V)
  - panfrost GPU OPPs were "not supported by regulator"
  - Checked on 2026-11-22: every regulator constraint equals the stock DT
    (`rk-kernel.dtb` from the backup's `resource.img`), except two. Ours has
    `vdd_logic` min 1.1 V (stock 0.85 V) and `vdd_arm` min 0.95 V (stock
    0.85 V). The 3.0 V rails are 3.0 V in the stock DT too. [conclusion]
    The regulators do not explain the stop.
- Thermal, checked on 2026-11-22 [measured/code]:
  - The tsadc node and the trip points (70/85/115 °C) equal the stock DT and
    the 86 DTS.
  - The mainline px30 driver data (rk3328 code table, v4 initialize with
    `GRF_CON_TSADC_CH_INV`) is the same as on the 86.
  - The stock Android reads 43.7 °C on both zones.
  - [open] Why does the mainline driver read ≥ 115 °C on the 120?
- Display, checked on 2026-11-22: the VOP, VOP MMU and DSI nodes equal the
  86 DTS. [open] Why the VOPL IOMMU reset fails on the 120.
- Proposed test 3, a diagnostic DTB for the test image only:
  - The critical trips become "hot", so a wrong reading cannot shut the
    panel down. The hardware TSHUT at 120 °C (CRU reset) stays as the
    hardware guard.
  - `vopl` and `vopl_mmu` are disabled, so the DSI is bound through `vopb`
    alone.
  - The test init logs `/sys/class/thermal/*/temp` every few seconds.
- Test 3 image, built 2026-11-22 [measured]:
  - Built with `DIAG=1 tools/build_test_image_120.sh` (sha256 `34deba26…`).
    The `testinit/init.c` thermal log has sha256 `6d0c0a99…`.
  - `recovery-diag-120.img`: 19 124 224 bytes, sha256
    `5f076af7a3072a2518a8d09ee13225ac2a7d5ac7c3df24b74909eaf140cde49d`,
    md5 `1425b7d12c842311d12a0a8e5a0afc28`.
  - The decompiled diag DTB differs from the base DTB in exactly 4 lines:
    2 critical trips are "hot", and `vop@ff470000` and `iommu@ff470f00` are
    disabled.
  - The stock check and the self-check (8/8) passed.
  - Not written yet.

**Result of test 3 (2026-11-22, `recovery-diag-120.img`, UART)** [measured]:
the display chain binds, and a hard reset stops the test at 1.75 s. The log
is private, in the backup's `tests/uart-test3.bin`.

- 20:10:24: written and verified (md5 `1425b7d1…`), then
  `adb reboot recovery`.
- No software thermal shutdown this time: the trips are "hot".
- **Display** without vopl:
  - "bound ff460000.vop", "bound ff450000.dsi", "[drm] Initialized
    rockchip"
  - `card0-DSI-1` is "connected" with mode 750x1334
  - "fb0: rockchipdrmfb frame buffer device"
  - The panel commands failed: "dw-mipi-dsi Timeout during read operation",
    "panel ID1 read failed (-110), using the 0x93 sequence", "failed to
    write command FIFO", "sending dcs data e2 65 failed: -110".
  - In the next normal start, the stock U-Boot read the same panel's ID 0x93
    over DSI (444 Mbps x 4 lanes).
  - [open] Why our DSI host gets no answer from the panel.
- The test init ran from 1.65 s. Its last line was at 1.752 s (the backlight
  list).
- Then "DDR V2.07" came with no kernel message: a hard reset, with no
  "Power down" and no panic. U-Boot then printed `user_reboot_count =
  0x80000001`; after the clean `reboot recovery` of test 2 it was `0x0`.
- U-Boot started the stock Android normally ("reboot reason: (none)"), and
  ADB came back by itself. No cold start was needed.
- [conclusion, not proven] The reset is most likely the TSADC hardware
  shutdown (CRU mode, `rockchip,hw-tshut-temp` 120 °C). The software
  reading had already been ≥ 115 °C in test 2, and the reset came about
  1.2 s after the tsadc probe (0.59 s). A watchdog or the rtw88 Wi-Fi probe
  (which failed for lack of firmware at 1.73 to 1.75 s) is not ruled out.
- Next proposal, test 4: `tsadc` disabled in the diag DTB. If the reset
  goes away, the TSADC is the cause, and the display test can run to its
  end. The thermal protection is off for that test, at most 1 to 2 minutes
  with an idle CPU. The stock Android reads 44 °C.
- Test 4 image, built 2026-11-22 [measured]:
  - Built with `DIAG=2 tools/build_test_image_120.sh` (sha256 `20e7acf2…`).
  - `recovery-diag2-120.img`: 19 124 224 bytes, sha256
    `1a381e77e53d89c23543bd5e3710fdaa55aa1c9c1b846fa74ae0ea25f6394b67`,
    md5 `bf64fffb9b592624d3cb0b85289f9609`.
  - The DTB differs from the base in exactly 5 lines:
    - `soc-crit` and `gpu-crit` are "hot"
    - `tsadc@ff280000`, `vop@ff470000` and `iommu@ff470f00` are disabled
  - The stock check and the self-check (8/8) passed.

**Result of test 4 (2026-11-22, `recovery-diag2-120.img`, UART)** [measured]:
the whole test ran, and the warm reboot works. The log is private, in the
backup's `tests/uart-test4.bin`.

- 20:21:29: written and verified (md5 `bf64fffb…`), then
  `adb reboot recovery`.
- With the tsadc disabled there was no reset. The init ran to its end:
  - 14.72 s: "fb0: 750x1334, 32 bpp, line 3008 bytes"
  - 14.76 s: "colour bars drawn"
  - 54.78 s: "rebooting", then "reboot: Restarting system"
  - U-Boot then started the stock Android ("reboot reason: (none)"), which
    reached `boot_completed=1` without a cold start (S4 passed).
  - `misc` is still all zero (S6 passed).
- [conclusion] The 1.75 s reset of test 3 was the TSADC: with it disabled,
  the reset is gone. `user_reboot_count = 0x80000001` appears after this
  clean reboot too, so it says nothing about the cause.
- The display chain is the same as in test 3: the panel ID read times out,
  and the first panel command fails with -110.
- Most of the test init's lines are missing between 1.71 s and 14.72 s (the
  regulator, DRM and thermal lists, inventory t=3s, the backlight). This is
  the `/dev/kmsg` rate limit for user space [conclusion]. The next test
  image gets `printk.devkmsg=on` in the cmdline.
- [open] Why the mainline TSADC reads ≥ 115 °C on the 120. Why the DSI
  host gets no answer from the panel.

**Offline analysis after test 4 (2026-11-22): the SoC is a PX30S.**

- [measured] The stock DTB in `resource.img` points `cpu@0` at the PX30
  OPP table (phandle 0x03). The live stock device tree points it at
  `px30s-cpu0-opp-table` (0xd6). The stock U-Boot made that change. With our
  DTB it prints "Failed to get px30s-cpu0-opp-table node" in every test.
- [measured] The stock kernel has `rockchip,px30s-tsadc`,
  `rockchip,px30s-video-phy` and "cpu is px30s". The stock U-Boot has
  `rockchip,px30s-video-phy`.
- [conclusion] The Rockchip U-Boot does this fixup only on a PX30S, so this
  120 has a PX30S. Mainline knows only the PX30.
- What the PX30S changes, from the Rockchip vendor kernel (develop-4.19,
  public source) [code]:
  - **DSI PHY** (`phy-rockchip-inno-video-combo-phy.c`): the 2.5 GHz PLL
    and timing table, the same as the RK3568, and the TXCLKESC inversion
    turned off (digital register 0x01, bit 1).
  - **TSADC** (`rockchip_thermal.c`, `px30s_tsadc_data`):
    - a linear code: temperature = (code − 2796) × 1000 / 2699 °C, instead
      of the RK3328 table
    - GRF `SOC_CON0` gets a TDC mode bit and trim value 7
    - no `Q_SEL`, and a 4 MHz tsadc clock instead of 50 kHz
    - [conclusion] This explains the ≥ 115 °C reading and the hardware
      shutdown of tests 2 and 3.
- [code] The stock DT panel node fits ours:
  - reset GPIO3_A0 active low, all delays 120 ms
  - `vcc3v3_lcd` = RK809 `SWITCH_REG1`
  - `dsi,flags 0x803` = video, burst, LPM; 4 lanes
- [conclusion] Failed writes ("failed to write command FIFO") do not depend
  on the panel. In LP mode the host does not wait for an answer, so the host
  or the PHY sent nothing. This points to the PHY, not the panel.
- [code] Mainline dw-mipi-dsi logs "failed to wait phy lock state" only at
  DRM debug level. That is why test 4 shows no PHY message.
- [open] The stock kernel also says "need configed strength 0x3" for the
  PX30S. Pin drive strength is not handled yet.

**Test 5 image, built 2026-11-22 [measured]**: PX30S DSI PHY.

- New: `kernel/patches/0006-phy-rockchip-inno-dsidphy-add-PX30S-support.patch`
  adds `rockchip,px30s-dsi-dphy` to the mainline inno-dsidphy driver, with
  the vendor settings above.
- The 120 DTS uses `compatible = "rockchip,px30s-dsi-dphy"` on `&dsi_dphy`.
- `tools/build_test_image_120.sh` changes:
  - every test image gets `printk.devkmsg=on`
  - new `DIAG=3`: the DIAG=2 DTB (tsadc, vopl and its IOMMU disabled,
    trips "hot") plus `drm.debug=0x02`, so PHY lock errors are logged
- `recovery-diag3-120.img`: 19 124 224 bytes, sha256
  `f2dbd01697236c7ca034bdd1cdf425ebeaeabcf1bf0455ea7c445229458eb14b`,
  md5 `0a968847ce8ca8bf8cc51e4008d36fc6`.
- The diag3 DTB (sha256 `f2a0eaaa…`) and the kernel both contain
  `rockchip,px30s-dsi-dphy`. All 6 patches applied, and the self-check
  passed 8/8.
- The TSADC stays disabled in this test, so a thermal error cannot hide the
  display result. The PX30S TSADC patch comes after it, in test 6.
- Success criterion: colour bars on the panel, and no "failed to write
  command FIFO" or PHY lock error in the log. The user watches the display.

**Result of test 5 (2026-11-22, `recovery-diag3-120.img`, UART)** [measured]:
the PX30S PHY settings alone do not fix the display. The log is private,
in the backup's `tests/uart-test5.bin`.

- The panel was offline at first (no USB, no ping, no UART traffic). After
  the user replugged it, the stock Android was ready in 40 s.
- 20:38:53: written and verified (md5 `0a968847…`), then
  `adb reboot recovery`. One try was enough.
- The same as test 4:
  - "Timeout during read operation"
  - "panel ID1 read failed (-110)"
  - "failed to write command FIFO", then -110
- New with `drm.debug=0x02`: "[drm:dw_mipi_dsi_mode_set] failed to wait
  phy lock state" at 0.78 s.
  - [code] This line proves nothing by itself. With an external PHY (PX30,
    RK3568), mainline waits for the lock in `dw_mipi_dsi_dphy_enable`
    before `phy_ops->power_on` switches the inno PHY on. The Rockchip glue's
    `phy_init` returns 0 at once for an external PHY.
- The test init ran to its end, and the kmsg rate limit is gone:
  - inventory at 1.7 s and 4.8 s; `actual_brightness` 200
  - colour bars at 14.95 s, "rebooting" at 54.97 s
  - The user did not report a picture. [open] What the display showed.
- The warm reboot went back to the stock Android (`boot_completed` after
  about 40 s). `misc` is all zero (md5 `b5cfa9d6…`).
- Stock reference, from debugfs (read only) [measured]:
  - VOPB active, 750x1334p60, dclk 67 MHz from `cpll` (536 MHz)
  - `pclk_mipi_dsi` 100 MHz; `clk_mipidsiphy_ref` 24 MHz
  - `pclk_mipidsiphy` is prepared but not enabled while the stock panel
    runs, so the PHY registers cannot be read safely on stock.
- [open] Why the DSI host sends nothing. The next step compares the DSI
  host registers: stock (`io`, read only, only the DSI host and one GRF
  word) against ours (the test init reads the same addresses).

**Stock DSI host registers (2026-11-22, user consent, read only)**
[measured]:

- Read with `su -c '/system/xbin/io -4 -r -l 0x100 0xff450000'` while the
  stock panel was showing a picture. The DSI pclk was enabled, so the read
  was safe.
- The GRF words `0xff140430..3c` are all 0: `PD_VO_CON1` selects VOPB, with
  no forced lane modes. Mainline writes the same.
- No PHY registers were read: their pclk is gated on stock.
- The non-zero values (dw-mipi-dsi 1.30a, `0x00` = `0x3133302a`):

| Offset | Register | Stock value | Meaning |
|---|---|---|---|
| 0x04 | PWR_UP | 0x1 | on |
| 0x08 | CLKMGR_CFG | 0xa03 | TO div 10, TX_ESC div 3 (byte clk 55.5 MHz, so 444 Mbps) |
| 0x10 | DPI_COLOR_CODING | 0x5 | 24 bit |
| 0x14 | DPI_CFG_POL | 0x6 | hsync and vsync active low |
| 0x18 | DPI_LP_CMD_TIM | 0x00040004 | |
| 0x2c | PCKHDL_CFG | 0x1d | EoTp TX, BTA, ECC RX, CRC RX |
| 0x34 | MODE_CFG | 0x0 | video mode |
| 0x38 | VID_MODE_CFG | 0xbf02 | burst, all LP enables, LP_CMD_EN |
| 0x3c | VID_PKT_SIZE | 0x2ee | 750 |
| 0x48..0x60 | HSA/HBP/HLINE, VSA/VBP/VFP/VACT | 0x11 0x21 0x2b0, 2 8 12 0x536 | |
| 0x68 | CMD_MODE_CFG | 0x70000 | DCS short writes and reads in LP |
| 0x6c | GEN_HDR | 0x2905 | last packet: DCS 0x29 (display on) |
| 0x74 | CMD_PKT_STATUS | 0x15 | FIFOs empty |
| 0x78 | TO_CNT_CFG | 0x03e803e8 | |
| 0x8c | BTA_TO_CNT | 0xd00 | |
| 0x94 | LPCLK_CTRL | 0x1 | HS clock request, no auto clock lane control |
| 0x98 | PHY_TMR_LPCLK_CFG | 0x00400040 | |
| 0x9c | PHY_TMR_CFG | 0x14102710 | HS2LP 0x14, LP2HS 0x10, max read 10000 |
| 0xa0 | PHY_RSTZ | 0x7 | enable clock, out of reset and shutdown |
| 0xa4 | PHY_IF_CFG | 0x2003 | 4 lanes, stop wait 0x20 |
| 0xb0 | PHY_STATUS | 0x1529 | PHY lock = 1 |

- [code] Mainline for comparison: the lane rate is 67 × 6 × 10 / 8 =
  502 Mbps (stock: 444), and the TX_ESC divider is 502/8/20 + 1 = 4. Neither
  explains a host that sends nothing at all.

**Test 6 image, built 2026-11-22 [measured]**: register dump under mainline.

- `testinit/init.c` reads registers read-only through `/dev/mem`
  (`O_RDONLY`, `PROT_READ`, page-aligned) after inventory t=3s and after the
  colour bars:
  - the DSI host `0xff450000` (0x100 bytes)
  - the GRF `0xff140430` (0x10 bytes)
  - the inno DSI PHY `0xff2e0000` (0x400 bytes)
- A block is read only while its clock's debugfs `clk_enable_count` is above
  0 (`pclk_mipi_dsi`, `pclk_mipidsiphy`), so a gated block is never read.
  The kernel has `DEVMEM`, `STRICT_DEVMEM` without `IO_STRICT_DEVMEM`, so
  MMIO reads are allowed.
- `DIAG=4` is the DIAG=3 image (the same DTB, sha256 `f2a0eaaa…`,
  `drm.debug=0x02`) under its own name.
- `recovery-diag4-120.img`: 19 124 224 bytes, sha256
  `82286457f39207796a77d8978a9680bdbd7bfaeb95d2044aae0ee03659a04f67`,
  md5 `35e4951cf3b93a37a0254f677bf911ef`. The stock check and the
  self-check (8/8) passed.
- Goal: compare our DSI host values with the stock table above, and read
  the PHY PLL state.

**After a successful first test**: the full PanelOS 120 image (kernel plus
rootfs, `S41testboot` network safety net), in the same one-shot way.

## Never

- Write `uboot`, `trust`, the first 8 MiB or `uboot.img.partial`, except in
  the L3 procedure of G7 with a dead U-Boot.
- Write a backup of another panel, or an 86 image or DTB, to this unit.
- Write `system`, `vendor` or the running `boot` while Android runs.
- Work on the open display unit with the wall part powered.

**Result of test 6 (2026-11-22)** [measured, private log
`tests/uart-test6.bin`]:

- The image was written (md5 `35e4951c…` verified) and booted once. The
  test init ran to the end ("rebooting" at 55.5 s) and the panel returned
  to the stock Android. Afterwards misc was all zero and recovery held the
  stock image again (md5 `ab68a37a…`): the stock install-recovery repaired
  it.
- The kernel log matches test 5:
  - `failed to wait phy lock state` (the expected debug line before
    `power_on`)
  - the panel ID1 read (DCS 0xDA) timed out: `Timeout during read
    operation`, -110
  - then `failed to write command FIFO` for the first init command (`e2 65`)
- Both register dumps (t=3s and after the colour bars) are identical.
  Both clocks were enabled, so all three blocks were read.

Our DSI host registers (dw-mipi-dsi, mainline 7.3.1) against the stock values:

| Offset | Ours | Stock | Note |
|---|---|---|---|
| 0x08 CLKMGR_CFG | 0x4 | 0xa03 | [code] mainline writes TO_CLK_DIVISION(0): timeout counters off |
| 0x18 DPI_LP_CMD_TIM | 0x00100004 | 0x00040004 | |
| 0x38 VID_MODE_CFG | 0x3f02 | 0xbf02 | LP_CMD_EN (bit 15) not set |
| 0x48..0x50 HSA/HBP/HLINE | 0x13/0x26/0x30a | 0x11/0x21/0x2b0 | follows the lane rate, 502 against 444 Mbps |
| 0x68 CMD_MODE_CFG | 0x010f7f00 | 0x70000 | all commands in LP, no ACK request |
| 0x6c GEN_HDR | 0x0065e215 | 0x2905 | last packet: DCS short write `e2 65` |
| 0x74 CMD_PKT_STATUS | 0x15 | 0x15 | FIFOs empty (the video-mode switch resets the host) |
| 0x78 TO_CNT_CFG | 0x0 | 0x03e803e8 | [code] mainline: HSTX_TO 0, LPRX_TO 0 |
| 0x98 PHY_TMR_LPCLK | 0x0024004f | 0x00400040 | |
| 0x9c PHY_TMR_CFG | 0x183f2710 | 0x14102710 | |
| 0xa0 PHY_RSTZ | 0xf | 0x7 | + FORCEPLL |
| **0xb0 PHY_STATUS** | **0x1fbb** | 0x1529 | see below |

Decoding PHY_STATUS:

- 0x1fbb:
  - bit 0 phy_lock = 1, so the PHY PLL locks (patch 0006 works or was not
    needed)
  - **bit 1 phy_direction = 1**: data lane 0 is in receive direction
  - bit 2 stopstateclklane = 0: the clock lane is in HS
    (PHY_TXREQUESTCLKHS)
  - the data lanes are in stop state (LP-11)
- Stock 0x1529: lock, direction 0, the lanes in HS video.

[conclusion] The host handed lane 0 to the panel with the BTA of the
ID1 read, the panel never returned it, and the lane stayed in receive
direction. Mainline does not reset the PHY afterwards, and its LP RX
timeout is off (TO_CNT_CFG 0). Every later write therefore stops: "failed
to write command FIFO". The PHY PLL and the HS clock are not the problem.

[open] Why the panel does not answer the BTA. Candidates:
- the panel is not yet out of reset or not powered at the time of the read
- the PX30S PHY does not drive the LP escape signals properly
- a different panel ID read order in the stock kernel

Next step: a test without the ID read (the 0x93 sequence directly). The
init writes need no BTA (no ACK request), so they show whether the panel
receives LP commands at all.

**Test 7 image, built 2026-11-22 [measured]**: no ID1 read.

- Patch 0003 (jadard) gains a bring-up switch: with
  `panel_jadard_jd9365da_h3.nspanel_skip_id_read=1` on the command line,
  the driver sends the 0x93 init sequence directly, with no DCS 0xDA read
  and so no bus turn-around. Without the switch the behaviour is unchanged.
- `DIAG=5` is the DIAG=4 image (the same DTB, sha256 `f2a0eaaa…`,
  `drm.debug=0x02`, register dumps) with this switch.
- `recovery-diag5-120.img`: 19 124 224 bytes, sha256
  `e08577005cd1cf7375e1e93cc65bf35fdc265fbcd004c63f37e87fdb8be43002`,
  md5 `1f8227ae6f749fd1d4ddcb080899bd14`; Image sha256 `d622bdbf…`. The
  self-check (8/8) passed, and the switch is in the command line.
- Expected outcomes:
  - The init writes go out (no "failed to write command FIFO"), so the
    panel receives LP commands. Then the display decides: colour bars, or
    the panel starts but shows no picture.
  - The writes still fail, so the fault is in LP transmission (PHY or
    host), not in the read.

**Result of test 7 (2026-11-22)** [measured, private log
`tests/uart-test7.bin`]:

- The image was written (md5 `1f8227ae…` verified) and booted once. The
  test init ran to the end ("rebooting" at 55.7 s).
- `panel ID1 read skipped, using the 0x93 sequence`. **There is no "failed
  to write command FIFO" and no read timeout**: the whole init sequence
  went out.
- The DSI host after the init and the colour bars:
  - GEN_HDR `0x2905`, so the last packet was DCS 0x29 (display on), as on
    stock
  - CMD_PKT_STATUS `0x15`: FIFOs empty
  - **PHY_STATUS `0x1529`**, the same value as stock: PHY lock, direction 0,
    the clock and data lanes in HS video
  - 0xc0 `0x800` after the colour bars, as on stock
- The remaining differences from stock are only in the timing values that
  follow the lane rate (502 against 444 Mbps).
- [conclusion] The DSI link works under mainline with the PX30S PHY patch.
  The fault in tests 5 and 6 was the ID1 read: the panel did not answer
  the BTA, and lane 0 stayed in receive direction.
- [measured] The stock U-Boot of the following start reads the panel ID
  successfully ("mipi_dsi_dcs_read ID=0x93").
- [open] Why the read fails under mainline (the read timing, or the BTA
  timeout counters, which mainline leaves at 0). Until that is known, the
  final image sends the 0x93 sequence without reading.

**Test 7 repeated (2026-11-22)** so the user could watch the display. The
stock install-recovery had restored the recovery in the meantime, so the
same image was written again (md5 verified) and booted once. The test init
ran to the end again with no DSI error. The UART bytes of this run are
split between `tests/uart-test7.bin` and `tests/uart-test7b.bin`: the first
capture was still running.

**What the display showed in test 7** (user observation, repeated run):

- The backlight lit, but the picture stayed black for the whole test (no
  colour bars).
- Then came the Sonoff logo (stock U-Boot) and the stock Android started.

[conclusion] Backlight and PWM work. The DSI host sends the init and video
"successfully", but the panel does not show a picture. Together with the
unanswered ID1 read in tests 5 and 6, the likely reading is that the panel
does not hear the commands at all (it never leaves sleep). Possible causes:

- the reset line (GPIO3_A0) or the panel supply is not in the state the
  panel needs
- the PX30S PHY sends the LP escape signals wrongly

The DSI host side cannot tell these apart (writes without ACK always
"succeed").

**Stock reference** (2026-11-22, read-only debugfs through ADB) [measured]:

- `pin 96 (gpio3-0)`: MUX UNCLAIMED, GPIO; output level 1 (out of reset),
  pull down, drive 6 mA, schmitt on.
- `vcc3v3_lcd`: on, 2 users.

**Test 8 image, built 2026-11-22 [measured]**: panel reset pin, supply and
DRM state under mainline.

- `testinit/init.c` `panel_state()`, called after the DSI register dumps
  (t=3s and after the colour bars), logs from debugfs, read only:
  - the `(gpio3-0)` lines of `pinctrl/*/pinmux-pins` and `pinconf-pins`
  - the reset lines of `/sys/kernel/debug/gpio`
  - the `lcd` lines of `regulator/regulator_summary`
  - the crtc/plane/connector lines of `dri/0/state`
- `DIAG=6` is the DIAG=5 image (no ID1 read, `drm.debug=0x02`, the same
  DTB `f2a0eaaa…`) under its own name.
- `recovery-diag6-120.img`: 19 126 272 bytes, sha256
  `9a0da24d56896d74f88989d44e2ad568ca17f4c046a4e2615e45a9945b96fd8e`,
  md5 `8412b61b9a8c5844de5af61244bec298`. Image sha256 `f0b76323…`:
  the same source, rebuilt with a new build timestamp. Self-check 8/8.
- Comparison: the stock reference above (gpio3-0 output level 1, pull
  down, 6 mA; vcc3v3_lcd on).

**Result of test 8 (2026-11-22)** [measured, private log
`tests/uart-test8.bin`]:

- The image was written (md5 `8412b61b…` verified) and booted once. The
  test init ran to the end ("rebooting" at 56 s), with no DSI error. The
  panel then returned to the stock Android, and misc was all zero.
- The same values at t=3s and after the colour bars:

| What | Mainline (test 8) | Stock |
|---|---|---|
| `pin 96 (gpio3-0)` mux | MUX UNCLAIMED, GPIO | MUX UNCLAIMED, GPIO |
| level | output 1 (gpiolib: `panel-reset`, out hi, ACTIVE LOW) | output 1 |
| bias, drive, schmitt | pull down, **12 mA**, on | pull down, **6 mA**, on |
| `vcc3v3_lcd` | on, 3 users | on, 2 users |

- DRM state:
  - crtc-0 has enable=1 and active=1, with mode `750x1334` at 67000 kHz
    (750 770 790 830 / 1334 1346 1348 1356, flags 0xa = NHSYNC|NVSYNC)
  - plane-0 is on crtc-0 with fb 44, 750x1334
  - DSI-1 is connected to crtc-0
- [conclusion] The reset line, the panel supply and the DRM pipeline (VOP
  crtc, plane, connector) are in the expected state. The reset drive
  strength (12 against 6 mA) does not matter for a static level. So the
  cause of the black picture is not reset, power or a missing DRM
  pipeline. What is left: the DSI signals themselves (the LP escape
  signals and/or the HS video of the PX30S PHY at 502 Mbps) or the VOP
  output configuration.

**Web source after test 8 (2026-11-22)** [code, public source]:

- Rockchip patch series "DSI Controller improvements for Rockchip
  platforms" by Chaoyi Chen (Rockchip): v4 dated 2026-08-12, v5 dated
  2026-09-14, not in 7.3.1. Patch 2/3 "drm/rockchip: dsi: Add
  dphy_get_timing support for multiple PHY types".
- [code] Mainline uses the RK3288/RK3399 hstt table for every SoC, which
  does not suit the inno PHY of the PX30 and later. For PX30, RK3568 and
  RK3506 the patch uses fixed values instead:
  `clk_lp2hs = 0x40, clk_hs2lp = 0x40, data_lp2hs = 0x10, data_hs2lp = 0x14`.
- [measured] **These are exactly the stock register values**:
  - PHY_TMR_LPCLK_CFG `0x00400040`
  - PHY_TMR_CFG `0x1410....`
- [measured] Ours under mainline: `0x0024004f` and `0x183f....` (from the
  hstt table at 502 Mbps).
- [conclusion] With the wrong LP↔HS switch times, the panel may not
  recognise the start of the HS burst. Then the video never arrives,
  however well the LP commands go out. This fits the black picture with
  the backlight on, and the "successful" host side.
- Patch 3/3 ("Relax the lane rate margin requirements") touches the lane
  rate calculation (mainline 502 Mbps, stock 444 Mbps).
- Source: https://ratatoskr.run/linux-rockchip/2026/08/17400378/t

**Test 9 image, built 2026-11-22 [measured]**: fixed PX30 D-PHY timing.

- New patch `kernel/patches/0007-drm-rockchip-dsi-PX30-fixed-D-PHY-timing.patch`:
  - `rockchip_dw_dsi_chip_data` gains `dphy_timing`
  - `dw_mipi_dsi_phy_get_timing()` returns it when it is set
  - PX30 gets `clk_lp2hs/clk_hs2lp 0x40, data_lp2hs 0x10, data_hs2lp 0x14`
    (as in the Rockchip series patch 2/3, reduced to PX30)
  - the other SoCs keep the hstt table
- `DIAG=7` is the DIAG=6 image (no ID1 read, `drm.debug=0x02`, register
  and debugfs dumps, DTB `f2a0eaaa…`) with the 0007 kernel.
- `recovery-diag7-120.img`: 19 126 272 bytes, sha256
  `39cb214064e34fd348c10ae57294bad783029d00261307fa0f2316f0e378c1d7`,
  md5 `5c691d0269f1a9972c506896f6fd8fa5`; Image sha256 `2f94432f…`.
  All 7 patches applied, no warning, self-check 8/8.
- Expected:
  - the DSI register dump shows PHY_TMR_LPCLK_CFG `0x00400040` and
    PHY_TMR_CFG `0x1410....`, as on stock
  - if the timing was the cause, the colour bars are visible from about
    15 s after the kernel starts

**Test 9 result, 2026-11-22 [measured; UART log
`~/NSPanelPro120-backup-<panel>/tests/uart-test9.bin`, kept private]**

- Written with `tools/flash_recovery_adb_120.sh`, md5 verified; the panel
  came back to the stock Android (boot_completed=1, misc unchanged).
- Patch 0007 works:

  | DSI register | Test 8 | Test 9 | Stock |
  |---|---|---|---|
  | PHY_TMR_LPCLK_CFG (0x98) | 0x0024004f | 0x00400040 | 0x00400040 |
  | PHY_TMR_CFG (0x9c) | 0x183f2710 | 0x14102710 | 0x14102710 |
  | PHY_STATUS (0xb0) | 0x1529 | 0x1529 | 0x1529 |

- One `dw_mipi_dsi_mode_set: failed to wait phy lock state` at 0.80 s, as
  in test 8 (one occurrence in each). The panel init (ID1 read skipped) runs
  at 1.13 s.
- Colour bars drawn at 15.6 s, held until the reboot at 56.1 s.
- Display observation (the user, watching the panel): **black picture with the
  backlight on**, as in tests 7 and 8. The fixed D-PHY timing alone does not
  bring up a picture.
- Checked afterwards [code]: the 0x93 init sequence in patch 0003 is
  byte-identical to the stock DT `panel-init-sequence` (192 commands, 120 ms
  after 0x11, 5 ms after 0x29). The reset pin ends physically high (panel out
  of reset), as on stock.
- What still differs from stock [measured]: lane rate 502 against 444 Mbps,
  and with it the horizontal timings in lane byte clocks (HSA/HBP/HLINE
  0x13/0x26/0x30a against 0x11/0x21/0x2b0). Also VID_MODE_CFG LP_CMD_EN,
  CMD_MODE_CFG, TO_CNT_CFG and PHY_RSTZ FORCEPLL.
- [inference] The LP command path works: the last packet is DCS 0x29. A black
  picture then points at the HS video path, that is the PHY PLL and HS
  output at 502 Mbps on the PX30S.

**Test 10 image, built 2026-11-22 [measured]**: PX30 lane rate as on stock.

- New patch `kernel/patches/0008-drm-rockchip-dsi-PX30-lane-rate-margin-as-vendor.patch`:
  - `rockchip_dw_dsi_chip_data` gains `lane_margin_permille` (external PHY
    only; 0 keeps 1 / 0.8)
  - PX30 gets 1100: 67 × 6 × 1.1 = 442 Mbps for the host timings, and the
    D-PHY is configured for 442.2 MHz (stock: 444 Mbps, before: 502)
- `DIAG=8` is the DIAG=7 image (patch 0007, no ID1 read, the dumps) with
  the 0008 kernel.
- `recovery-diag8-120.img`: 19 126 272 bytes, sha256
  `9c9ab0dab81fcb1cd3ea5d8c67708eb59371f9ae8c83ec0f23a972017672f58a`,
  md5 `fac4d166a8a8ada9bf6508363442b1d1`; Image sha256 `b0f5e986…`, DTB
  `f2a0eaaa…` (unchanged). All 8 patches applied, no warning, self-check 8/8.
- Expected [inference]:
  - CLKMGR_CFG TX_ESC divider 3
  - HSA/HBP/HLINE close to the stock 0x11/0x21/0x2b0
  - if the HS path at 502 Mbps was the cause, colour bars from about 15 s

**Test 10 result, 2026-11-22 [measured; UART log `uart-test10.bin`, kept
private]**

- Written and verified (md5 `fac4d166…`). The panel came back to the stock
  Android; misc unchanged.
- Patch 0008 works: CLKMGR_CFG 0x3 (TX_ESC div 3, as stock), HSA/HBP/HLINE
  0x11/0x21/0x2ad (stock 0x11/0x21/0x2b0), D-PHY reg 0x10 0x53 → 0x49.
  PHY_TMR and PHY_STATUS (0x1529) as in test 9. Last packet DCS 0x29.
- One `failed to wait phy lock state` at 0.80 s, as in tests 8 and 9.
- Colour bars drawn at 15.6 s, reboot at 56.1 s.
- Display (the user): **black picture with the backlight on**. The lane
  rate is not the cause on its own.

**Offline check after test 10, 2026-11-22**: is the PX30S PHY set up as in the
vendor kernel?

- [code] Rockchip `develop-4.19` `phy-rockchip-inno-video-combo-phy.c`
  against mainline `phy-rockchip-inno-dsidphy.c` with patch 0006:
  - same PLL search (fref = 24 MHz / 2, prediv/fbdiv)
  - same 2.5 GHz extras: PLL_POST_DIV_ENABLE, clock lane VOD max range
  - same TXCLKESC inversion off on the PX30S
  - same 2.5 GHz timing table; the vendor looks it up by lane Mbps, mainline
    by PLL rate in Hz (the same row)
- [measured] The test 10 PHY dump decodes to exactly the vendor values for
  that rate:
  - prediv 2, fbdiv 73: 12 / 2 × 73 = 438 Mbps
  - row "500": LPX 3, HS prepare 0x7c, HS zero 0x1b clock / 0x07 data,
    HS trail 0x08
- Only the turnaround counters (TA_GO/SURE/WAIT) and the escape rounding
  differ (ROUND_UP against ROUND_CLOSEST). These matter for reads, not for
  the video.
- [inference] The DSI host is now close to stock, the PHY equals the vendor
  setup, and the init sequence, reset and supply equal stock. That leaves
  the VOP → DSI pixel path as the least checked part: VOPB output
  mode/polarity/enable. Nothing of the VOP has been compared with stock yet.

**Stock VOPB registers, 2026-11-22 [measured]**

- Read with `su -c '/system/xbin/io -4 -r -l 0x400 0xff460000'` while the
  stock Android showed a picture. `aclk_vopb`, `hclk_vopb` and `dclk_vopb`
  (67 MHz) were enabled, so the read was safe.
- The full dump is kept with the private backup
  (`tests/stock-vopb-regs.txt`).
- Decoded with the PX30 register layout (mainline `rockchip_vop_reg.c`;
  vendor `develop-4.19` has the same bits):

| Offset | Register | Stock | Meaning |
|---|---|---|---|
| 0x20 | DSP_CTRL0 | 0x03010001 | bit 0 rgb_en, bit 16 lvds_en (vendor layout), bit 24 mipi_en, bit 25 mipi_dclk_pol, mipi_pin_pol 0 (hsync/vsync negative) |
| 0x28 | DSP_CTRL2 | 0x01800040 | out_mode 0 (P888), dither_down_mode 1, not blanked |
| 0x100 | HTOTAL_HS_END | 0x033e0014 | 830 / 20 |
| 0x104 | HACT_ST_END | 0x003c032a | 60 / 810 |
| 0x108 | VTOTAL_VS_END | 0x054c0002 | 1356 / 2 |
| 0x10c | VACT_ST_END | 0x000a0540 | 10 / 1344 |

- [code] Mainline for our mode (NHSYNC | NVSYNC, DSI) sets mipi_en 1,
  mipi_dclk_pol 1, mipi_pin_pol 0 and out_mode P888. It does not set
  rgb_en or lvds_en. The vendor kernel sets only the mipi bits for DSI too,
  so bits 0 and 16 probably come from the stock U-Boot [inference]. The
  timings follow from the same mode, so they should be equal.
- [open] Our VOP registers have never been dumped. Test 11 would add that
  dump (`0xff460000`, 0x400 bytes) to the test init, with the DIAG=8 kernel.

**Test 11 image, built 2026-11-22 [measured]**: VOPB dump.

- `testinit/init.c`: `dsi_regs()` also dumps VOPB (`0xff460000`, 0x300
  bytes) read-only, only while `hclk_vopb` is enabled.
- `DIAG=9`: the DIAG=8 kernel (patches 0001–0008, rebuilt, Image sha256
  `5481639a…`) and the same DTB `f2a0eaaa…`.
- `recovery-diag9-120.img`: sha256
  `6bfb06247ebda7908144880ea4b07e1f057babfe4154d2928cbd8de372173524`,
  md5 `2d68e66842d2448e0e6be6097e77c110`. 8 patches applied, no warning,
  self-check 8/8.
- Expected: the display stays black as in test 10. The VOPB dump can then be
  compared with the stock table above.

**Test 11 result, 2026-11-22 [measured; UART log `uart-test11.bin`, kept
private]**

- Written and verified (md5 `2d68e668…`). The panel came back to the stock
  Android; misc unchanged. Colour bars at about 15.6 s, reboot at about 56 s.
  The display was not watched this time; tests 7–10 were black.
- Our VOPB against the stock table (same both times, t=3s and after the
  colour bars):

| Offset | Register | Ours | Stock | Note |
|---|---|---|---|---|
| 0x20 | DSP_CTRL0 | 0x03010001 | 0x03010001 | equal: mipi_en, dclk_pol, pin_pol 0 (rgb/lvds bits from U-Boot) |
| 0x18 | SYS_CTRL2 | 0x6000 | 0x6000 | equal |
| 0x100–0x10c | timings | equal | | 830/20, 60/810, 1356/2, 10/1344 |
| 0x14 | SYS_CTRL1 | 0 | 0x001e1000 | AXI outstanding not set by mainline |
| 0x28 | DSP_CTRL2 | 0x09000000 | 0x01800040 | out_mode P888 in both; layer select and dither differ |
| 0x3c | INTR_STATUS | 0x301c0000 | 0x301d0000 | raw line flag 0/1 set: the VOP scans out frames |
| 0x50 | WIN0_CTRL0 | 0x1 | 0x1000 | ours: win0 on, ARGB8888 (stock Android uses win2) |
| 0x5c | WIN0_VIR | 0x2f0 | | 752 words = 3008 bytes, fits the fb |
| 0x60 | WIN0_YRGB_MST | **0x00000000** | (win2: 0x00a85000) | see below |
| 0x68–0x70 | WIN0 ACT/DSP/ST | 749×1333 at 60/10 | same | |

- [code] WIN0_YRGB_MST 0 is an IOVA: mainline rockchip-drm sets up its own
  IOMMU address space (`drm_mm` from the aperture start, 0), so the first
  buffer is at IOVA 0. This is only correct if the VOPB IOMMU is really
  translating. If it is not, the VOP reads physical address 0. That is the
  firmware area below 0x200000, which the kernel shows as unavailable, and
  a secure region would read back as zeros, a black picture.
- [inference] Everything up to the panel matches stock, and the VOP scans
  out. That leaves the memory path (IOMMU) as the next thing to check:
  - A black buffer would give exactly this picture: DSI link up, panel on,
    backlight on.
  - A DTB with the VOPB IOMMU disabled answers it. rockchip-drm then uses a
    CMA buffer at a physical address (CMA 32 MiB at 0x7da00000).

**Test 12 image, 2026-11-22 (DIAG=10, VOPB IOMMU off) [measured]**

- Built with `DIAG=10 tools/build_test_image_120.sh` (Docker, `--network none`, patches 0001–0008). Self-check all ok.
- The kernel and test init sources are the same as for test 11. The DTB differs from the test 11 DTB in one line only (decompiled diff): `iommu@ff460f00` `status = "disabled"`. The vop@ff460000 keeps `iommus`, so rockchip-drm sees an unavailable IOMMU and uses CMA (physical addresses).
- Expected: colour bars at about 15–56 s if the IOMMU path was the cause, black otherwise. The VOPB dump shows the WIN0_YRGB_MST physical address.

| File | SHA-256 |
|---|---|
| recovery-diag10-120.img | `91c4816623bf8b405c0ac1c495b860c6c78022e690f266e8fea7f6d57d2b8461` (md5 `8dcbda5acd327691bb0eec5e1792402b`) |
| Image | `ee79d5fba723dcc95bf32343193d3bd651b49d253ce12bd6ba1d10a49a17015f` |
| px30-sonoff-nspanel-pro-120-diag10.dtb | `ed8951fc838b02557abf1daa9c9ebac120cbf862738ec8d8f99c97b54dcbf38f` |

Not written to the panel yet.

**Test 12 result, 2026-11-22 [measured; UART log `uart-test12.bin`, kept private]**

- Written and verified (md5 `8dcbda5a…`). The test init rebooted at about 56 s, and the stock Android came back (boot_completed=1). misc unchanged (`b5cfa9d6…`).
- The VOPB was not added to any IOMMU group (only the video codec, group 0). The DRM bound, fb0 is 750x1334 at 32 bpp, and the colour bars were drawn at 15.79 s.
- **WIN0_YRGB_MST = 0x7db00000**: a physical address inside the CMA (32 MiB at 0x7da00000). The VOP now reads a real, filled buffer.
- Every other VOPB register equals the test 11 values: DSP_CTRL0 0x03010001, DSP_CTRL2 0x09000000, SYS_CTRL1 0, the timings, and WIN0 ACT/DSP/ST. The single "failed to wait phy lock state" at 0.77 s is still there.
- Display (user, watched): **black with the backlight on**, no colour bars. So the IOMMU path (IOVA 0) was not the cause: the VOP now reads the filled CMA buffer and the picture is still black.

**Test 13 image, 2026-11-22 (DIAG=11, DSI video pattern generator) [measured]**

- Built with `DIAG=11 tools/build_test_image_120.sh` (Docker, `--network none`). Patches 0001–0008, self-check all ok.
- The DTB is byte-identical to the test 12 DTB (same SHA-256, VOPB IOMMU off). The kernel source is unchanged.
- `testinit/init.c` adds this sequence after the VOP colour bars (about 16 s):
  1. 10 s more of the VOP bars.
  2. Debugfs `ff450000.dsi/vpg`=1: the DSI host's own pattern, vertical bars, plus a DSI register dump. Shown at about 26–41 s.
  3. `vpg_horizontal`=1: horizontal bars, at about 41–56 s.
  4. vpg=0, then reboot.
- [code] Mainline `dw_mipi_dsi_debugfs_write` writes VID_MODE_CFG bit 16 (and bit 24) straight into the register.
- Reading the result:
  - A pattern visible means the DSI link and the panel work. The fault is then between the VOP and the DSI host, the DPI pixel data (see INT_ST1 dpi_pld_wr_err).
  - Black means the DSI link or panel set-up is at fault.
- The packed initramfs contains the new strings (checked).

| File | SHA-256 |
|---|---|
| recovery-diag11-120.img | `faa26992400af7acf09f705ff9e8c600ba8483de1d504ea4f9209e5c0ebf62b6` (md5 `f950cadd40c2e2fd098369ad421447f9`) |
| Image | `c029ede3ae969e18ac81eb2c559efcac412dbb44c165fb1c6cc16904028a7c49` |
| px30-sonoff-nspanel-pro-120-diag11.dtb | `ed8951fc838b02557abf1daa9c9ebac120cbf862738ec8d8f99c97b54dcbf38f` |

Not written to the panel yet.

**Offline analysis after test 12, 2026-11-22 (no panel access)**

- [measured] INT_ST1 across tests 9–12:
  - 0x880 at the t=3s dump, 0x800 at the dump after the colour bars.
  - INT_ST1 clears on read. So bit 7 (dpi_pld_wr_err, DPI payload FIFO overflow) happened only once, at start-up, and not during the 13 s in between.
  - Bit 11 (gen_pld_rd_err) comes from our own dump reading GEN_PLD_DATA.
  - [inference] The DSI host drains the VOP pixels at the line rate. There is no ongoing overflow.
- [measured] PHY_STATUS 0x1529 equals stock: PHY locked, no lane in stop state, so the lanes are in HS.
- Remaining DSI host differences from stock:
  - LP_CMD_EN, CMD_MODE_CFG, TO_CNT_CFG and FORCEPLL in PHY_RSTZ (0xf against 0x7);
  - HLINE 0x2ad against 0x2b0, which follows from the lane rate of 438 against 444 Mbps.
  - [inference] None of these changes the HS video stream.
- [code] Vendor 4.19 `drivers/gpu/drm/rockchip/dw-mipi-dsi.c` against mainline:
  - The vendor driver releases PHY_RSTZ, then powers the inno PHY on. Then it waits for PHY lock and for all data lanes in stop state.
  - Mainline releases PHY_RSTZ and waits for the lock while the external PHY is still off, which gives the "failed to wait phy lock state" on every boot. It calls `phy_power_on()` only after that, through `phy_ops->power_on`, at the end of `dw_mipi_dsi_mode_set`.
  - The panel prepare runs after that, with `prepare_prev_first` set in the jadard driver. With the 145 ms reset sequence first, the PHY has settled before the first command.
  - [inference] The order differs, but it is unlikely to be the cause.
  - The vendor PX30 GRF fields (0x434 DPIUPDATECFG/DPICOLORM/DPISHUTDN, 0x438 FORCETXSTOPMODE/FORCERXMODE/TURNDISABLE/VOPSEL) are all 0 on stock and under mainline (measured).
- [open, now the main question] Does the panel receive the LP commands at all?
  - In tests 5 and 6 (old D-PHY timing, 502 Mbps) the panel did not answer the ID1 read (BTA timeout).
  - Since patches 0007 and 0008 no read has been tried.
  - A panel that never got the init sequence stays black whatever the video stream holds, which matches every result so far.

**Patch 0009 (prepared, not built yet)**

- `kernel/patches/0009-drm-panel-jadard-NSPanel-Pro-120-read-back-switch.patch` adds the module parameter `panel_jadard_jd9365da_h3.nspanel_read_back` (default off).
- With the parameter set, after the whole 0x93 sequence (sleep out, display on) the driver reads and logs:
  - DCS 0x0A, the power mode; it should be 0x9c;
  - DCS 0xDA, ID1; it should be 0x93.
- Nothing is sent after the reads.
- A dry run against the kernel tree (patches 0001–0008 applied) applied cleanly.
- The result is in the log, so the test needs nobody watching the display. An answer means the LP path and panel init work, and the fault is in HS video. A timeout means the panel does not hear the LP commands.

**Test 13 result, 2026-11-25 [measured; UART log `uart-test13.bin`, kept private]**

- The first flash attempt did not run. The panel had restarted by itself just before, so `adb devices` returned no serial, and `flash_recovery_adb_120.sh` stopped at its argument check (`${1:?usage}`). Nothing was written or rebooted. Retried with a checked serial.
- Written and verified (md5 `f950cadd…`). The test init rebooted at 56.4 s, and the stock Android came back (boot_completed=1). misc unchanged (`b5cfa9d6…`).
- Timeline: VOP colour bars at 15.75 s, DSI pattern generator vertical at 26.33 s, horizontal at 41.41 s, off at 56.42 s.
- VID_MODE_CFG (0x38) went from 0x00003f02 to **0x00013f02**: vpg_en is set, so the pattern generator was really switched on.
- PHY_STATUS (0xb0):
  - 0x1529: phy_lock 1, clock lane and all four data lanes out of stop state, i.e. in HS.
  - 0x1fb9 (other sample): data lanes in stop state (LP-11 in blanking), clock lane HS.
  - The link toggles between HS and LP as expected for burst video mode.
- INT_ST1 (0xc0, clear on read):
  - bit 11 (gen_pld_rd_err) every time: an artefact of the dump reading GEN_PLD_DATA.
  - bit 7 (dpi_pld_wr_err) set in the 0–5 s and 15.8–26.4 s windows, not in 5.1–15.75 s.
- Display (user, watched): **black with the backlight on during the whole run**, no VOP bars and no DSI pattern. [inference] The fault is after the DSI host's pixel input: in the DSI link (PHY electrical or timing, or the HS clock) or in the panel set-up. It is not in the VOP or the memory path.

**Stock kernel analysis, 2026-11-25 [code; stock kernel from the private `boot.img` backup, symbolised with vmlinux-to-elf 1.4.0 in a network-less docker; nothing published]**

- The stock DSI PHY power-on (`inno_video_phy_power_on`) and the PX30 GRF field writes (`px30_dsi_grf_reg_fields`) do the same register writes as mainline `phy-rockchip-inno-dsidphy.c` (with patch 0006) and `dw-mipi-dsi-rockchip.c`. [code] No difference found there.
- `panel_simple_probe` parses both `panel-init-sequence` (stored at panel+160) and `panel-init-sequence-new` (panel+168).
- `panel_simple_prepare`, after the reset delays:
  - `mipi_dsi_dcs_read(0xDA, 1 byte)`, then printk `***** huage mipi_dsi_dcs_read ID=%x`;
  - ID == 0x93: sends `panel-init-sequence`;
  - any other ID: sends `panel-init-sequence-new`.
- **Correction (after test 14): the earlier reading "the stock firmware reads ID=0" was wrong.** The search pattern `ID=[0-9a-f]+` stopped at the `x` of `0x93`.
  - [measured] With a full hex pattern, every stock boot in the private UART logs (tests 3–14) shows `***** huage mipi_dsi_dcs_read ID=0x93`.
  - [measured] That line has no kernel timestamp, and the kernel's `=====mipi_id=0x93` comes about 700 lines later. So it comes from the **stock U-Boot**, not the stock kernel.
  - [measured] The stock kernel's own `ID=%x` printk does not appear on the UART at all (probably below the console log level).
- [inference] On this unit the panel answers ID1 = 0x93, so both stock stages most likely send `panel-init-sequence`. That is the same sequence as our `nspanel_pro_120_init_id93`, which tests 3–13 sent. The patch 0003 comment is correct after all.
- [open] The stock kernel may not send any init sequence: it may keep the panel the U-Boot already set up (logo hand-over). This is not checked.
- Test 14 was built and run on the wrong premise. It is still a valid measurement of the second sequence.

**Test 14 (built 2026-11-25, not written to any panel)**

- New module parameter, e.g. `panel_jadard_jd9365da_h3.nspanel_force_other=1`: send `nspanel_pro_120_init_other` (the `-new` sequence, with its 255 ms and 200 ms delays) without the ID1 read.
- Otherwise the same as test 13 (DTB, VOP bars, DSI pattern generator), so a picture in either phase shows the sequence was the fault.
- Later, if it works: make `-new` the default when the ID1 read fails or returns anything but 0x93, as the stock driver does.

**Test 14 image**

- Patch `0010-drm-panel-jadard-NSPanel-Pro-120-force-second-sequence.patch` (sha256 `46297a6b…`): module parameter `nspanel_force_other`, sends `nspanel_pro_120_init_other` without the ID1 read and logs `panel ID1 read skipped, forced second init sequence`.
- `tools/build_test_image_120.sh` (sha256 `44861cb9…`): DIAG=12, the DIAG=11 DTB and test init, with the command line carrying `panel_jadard_jd9365da_h3.nspanel_force_other=1` instead of `nspanel_skip_id_read=1`.
- `~/PanelOS120-work/build/k120diag12/recovery-diag12-120.img`: sha256 `e607c3f9347f4934ab98fb2033c849143d95e01072a0e0a12dd93e44e976ee2a`, md5 `2a490a72129a070639379b9377c3143d`.
  - Image `98c9637c…`; DTB `ed8951fc…`, the same as in tests 12 and 13.
  - Patches 0001–0010 applied; the Image contains the parameter, and the command line contains only `nspanel_force_other=1`.
- What to watch: the same timeline as test 13 (VOP colour bars from about 16 s, the DSI pattern generator from about 26 s and 41 s, reboot at about 56 s).

**Test 14 run, 2026-11-25 [measured; UART log `uart-test14.bin`, kept private]**

- Written and verified (md5 `2a490a72…`). The test init rebooted at 56.8 s, and the stock Android came back (boot_completed=1). misc unchanged (`b5cfa9d6…`).
- `panel ID1 read skipped, forced second init sequence` at 1.09 s, with no send error. Timeline: VOP bars at 16.7 s, pattern generator at 26.7 s and 41.8 s, off at 56.8 s.
- `dw_mipi_dsi_mode_set: failed to wait phy lock state` at 0.77 s, the same as in tests 12 and 13. The PHY_STATUS dump at 3 s reads 0x1529 (locked).
- Display (user, watched): **black with the backlight on during the whole run**, the same as tests 3–13. (A first reading of a photo as "a uniform blue field" was wrong. The camera rendered the backlit black panel as blue; the user corrected it.)
- [measured] So `panel-init-sequence-new` gives the same result as the 0x93 sequence. The init sequence alone is not the cause.
- [open] Which ID the stock kernel really reads and which sequence it sends. U-Boot prints 0x93, yet the `-new` sequence is the one that lights the panel.

**Static comparison after test 14, 2026-11-25 [code / inference]**

- Panel node, stock DT vs our DTS [code]:
  - Power: the stock `power-supply` is `vcc3v3_lcd` (SWITCH_REG1). Ours is `vdd-supply` and `vccio-supply`, both `vcc3v3_lcd`.
  - Reset: stock `gpio3 0 active-low`; ours `gpio3 RK_PA0 GPIO_ACTIVE_LOW`.
  - The stock ID GPIO (GPIO3_B3) is requested but never read.
  - The stock timing0 is the same as our mode: 67 MHz, hsync 20/hbp 40/hfp 20, vsync 2/vbp 8/vfp 12, sync active low.
- Mainline jadard `prepare` sets reset 0 → 1 (10 ms) → 0 (130 ms), then init. With the active-low flag, the last state is physically high, so the panel is out of reset. [code] The upstream mt8395 Radxa panel uses the same flag. No error here.
- `failed to wait phy lock state` is expected in mainline dw-mipi-dsi on Rockchip. `dw_mipi_dsi_dphy_enable` polls for lock before `phy_ops->power_on` (where the external inno PHY is configured and powered). [code] Not a fault by itself; PHY_STATUS later reads locked.
- Our DSI host registers at 3 s (test 14) [measured]:
  - DPI_COLOR_CODING 5 (24 bit), DPI_CFG_POL 6 (h/vsync active low), PCKHDL_CFG 0x1d (EoTp tx, BTA, ECC, CRC);
  - VID_MODE_CFG 0x3f02 (burst, all LP), VID_PKT_SIZE 750;
  - HSA 17, HBP 33, HLINE 685 lane-byte cycles (lane rate about 442 Mbit/s); VSA 2, VBP 8, VFP 12, VACTIVE 1334;
  - CLKMGR_CFG 3 (escape clock about 18.4 MHz), LPCLK_CTRL 1 (continuous HS clock);
  - PHY_TMR_LPCLK_CFG 0x00400040, PHY_TMR_CFG 0x14102710, PHY_IF_CFG 0x2003 (4 lanes).
  - [inference] All are consistent with the mode. Nothing obviously wrong is visible without the stock values.
- [open] The stock DSI host register values. There is no stock dump of 0xff450000. The stock VOPB dump (`stock-vopb-regs.txt`) was taken read-only with `/system/xbin/io -4 -r`. The same read of 0xff450000–0xff4500ff (DSI host only, not the PHY) on the running stock Android would give a direct diff. That needs the user's consent.

**Stock DSI host register read, 2026-11-25 [measured; user consent; read-only `/system/xbin/io -4 -r -l 0x100 0xff450000` on the running stock Android; DSI host only, not the PHY; kept private as `tests/stock-dsi-regs.txt`]**

| Reg | Stock | Ours (test 14, 3 s) | Meaning |
|---|---|---|---|
| 0x08 CLKMGR_CFG | 0x0a03 | 0x0003 | timeout clock div 10 vs 0; esc div 3 both |
| 0x18 DPI_LP_CMD_TIM | 0x00040004 | 0x00100004 | outvact LP cmd time 4 vs 16 |
| 0x38 VID_MODE_CFG | 0xbf02 | 0x3f02 | bit 15 lp_cmd_en on stock |
| 0x50 VID_HLINE_TIME | 0x2b0 (688) | 0x2ad (685) | stock lane rate about 444 vs 442 Mbit/s |
| 0x68 CMD_MODE_CFG | 0x00070000 | 0x010f7f00 | stock sends most commands in HS after init |
| 0x6c GEN_HDR | 0x2905 | 0xe015 | last command sent |
| 0x78 TO_CNT_CFG | 0x03e803e8 | 0 | HS TX / LP RX timeouts |
| 0xa0 PHY_RSTZ | 0x7 | 0xf | bit 3 forcepll set by mainline |
| 0xc8 INT_MSK1 | 0x80 | 0 | stock masks dpi_pld_wr_err |

- Identical: PWR_UP, DPI_COLOR_CODING 5, DPI_CFG_POL 6, PCKHDL_CFG 0x1d, VID_PKT_SIZE 750, HSA 17, HBP 33, VSA/VBP/VFP/VACTIVE, LPCLK_CTRL 1, PHY_TMR_LPCLK_CFG, PHY_TMR_CFG, PHY_IF_CFG (4 lanes), PHY_STATUS 0x1529.
- [measured] GEN_HDR 0x2905: the **last command of the stock kernel is the DCS short write 0x29** (display on). That is the end of `panel-init-sequence` (the 0x93 sequence ends with 0x11, 0x29). The `-new` one ends with `e0 00`. This confirms that the stock kernel sends the 0x93 sequence, the same as tests 3–13.
- [code] The stock DT and the live DT name the PHY `rockchip,px30-video-phy`. However, the stock `inno_video_phy_probe` replaces the match data with `px30s_video_phy_plat_data` when `rockchip_soc_id & 0xffff00ff == 0x33260001`. [inference] On this PX30S it uses the px30s variant, as our patch 0006 does.
- [inference] The DSI host digital set-up matches the stock one apart from timeouts, LP-command settings during video, forcepll and a 0.4 % lane rate difference. None of them is a likely cause of a black screen. What remains: the analog PHY settings (stock values not read; reading the PHY on stock is not allowed) and the PHY PLL/lane-rate values.

**Static PHY comparison, 2026-11-25 [code / measured / inference; no device access]**

- [code] The stock `inno_video_phy` selects `px30s_video_phy_plat_data` on this SoC: type 1, the timing table `inno_mipi_dphy_timing_table_max_2_5GHz` with 19 entries, flag 1. That table is byte for byte the mainline `inno_mipi_dphy_timing_table_max_2_5ghz`, which our patch 0006 uses. No difference there.
- [measured] PLL in our test 14 PHY dump: analog reg 3 = 0x02 (prediv 2, fbdiv bit 8 = 0) and analog reg 4 = 0x49 (fbdiv 73). PLL output = 24 MHz / 2 / 2 × 73 = **438 Mbit/s per lane**.
- [code] Mainline `inno_dsidphy_pll_calc_rate` truncates fbdiv (`tmp = fout * prediv / fref`), so the PHY rate is at or below the requested 442.2 Mbit/s (67 MHz × 24 / 4 × 1.1).
- [code] With an external PHY, `dw-mipi-dsi-rockchip` sets `lane_mbps` to the *target* rate, not the PLL result. So the host computes VID_HLINE_TIME = 685 byte cycles for about 442 Mbit/s.
- [inference] At the real 438 Mbit/s the DSI line lasts 685 × 8 / 438 MHz = **12.51 µs**, but the VOP line (830 / 67 MHz) lasts **12.39 µs**. The DSI host is about 1 % slower than its pixel input. Its DPI FIFO overruns every frame; that matches the `dpi_pld_wr_err` (INT_ST1 bit 7) seen in tests 13 and 14. The pattern generator also runs on the DPI timing, so it is affected too.
- [measured] Stock: VID_HLINE_TIME = 688. [inference] This fits a PHY at 444 Mbit/s (fbdiv 74, rounded up): 688 × 8 / 444 MHz = 12.40 µs ≈ 12.39 µs. The vendor driver takes the lane rate from the PHY clock it really set.
- [inference] **Prime suspect: the PHY lane rate is below what the DSI host assumes (438 vs 442 Mbit/s).**

**Test 15 (built 2026-11-25, not written to any panel)**

- New patch 0011, `phy-rockchip-inno-dsidphy`: round fbdiv up (`DIV_ROUND_UP`), so the PLL is at or above the requested rate. For this mode: fbdiv 74, 444 Mbit/s, the same as stock. The host keeps HLINE 685 → 12.34 µs per line, slightly faster than the 12.39 µs input, as burst mode requires.
- The 0x93 sequence as stock (`nspanel_skip_id_read=1`, i.e. the DIAG=11 command line); DTB and test init the same as tests 13 and 14.
- What to watch: the same timeline (VOP bars from about 16 s, DSI pattern from about 26 s / 41 s). The dump should show analog reg 4 = 0x4a, and INT_ST1 bit 7 should stay clear.

**Test 15 image**

- Patch `0011-phy-rockchip-inno-dsidphy-round-PLL-feedback-divider-up.patch` (sha256 `a33e44aa…`).
- `tools/build_test_image_120.sh` DIAG=13 (sha256 `42461fdc…`): the DIAG=11 DTB, test init and command line (`nspanel_skip_id_read=1`, 0x93 sequence).
- `~/PanelOS120-work/build/k120diag13/recovery-diag13-120.img`: sha256 `4eb048660e9d23c63c308e9299a73661123fa8a50e092c61c51147555ebc8360`, md5 `dc50958c53bba40bcb5b72174637e191`.
  - Image `b50bfd28…`; DTB `ed8951fc…`, the same as tests 12–14.
  - Patches 0001–0011 applied.

**Test 15 flash attempt, 2026-11-25: failed before the write, nothing written [measured]**

- `adb push` of the test 15 image stopped twice with "failed to read copy response: EOF", and the device dropped off ADB. `tools/flash_recovery_adb_120.sh` stopped at the md5 check of the pushed copy, before the `dd` to recovery.
- `adb reconnect offline` and restarting the adb server did not bring it back. The UART still showed the stock Android running, with no reboot.
- Later the panel rebooted at least twice on its own (UART and `/proc/uptime`: about 74 s, then 15 s). Cause not known [open]: unstable micro-USB link or power is the likely candidate [inference]. After that it stayed up (uptime above 150 s at the last check), and ADB came back, with short drop-outs.
- Read-only checks afterwards:
  - misc md5 `b5cfa9d6c8febd618f91ac2843d50a1c`, unchanged. One read during a drop-out gave another hash; the re-read gave the full 4194304 bytes and the expected hash.
  - The first 19126272 bytes of recovery hash to md5 `d4de31727062111219ff00741127940b`, the same as the stock backup `recovery.img`, not the test 15 image (`dc50958c…`). Recovery is still stock.
- Left in `/data/local/tmp`: a partial `recovery-new.img` (12779520 bytes) from this attempt and an empty `panelos120_stage_*.img` from 2026-11-20. Not removed yet.
- `uart-test15.bin` (private) holds only stock Android output, not a test boot.

**Test 15 run, 2026-11-25 (second attempt) [measured / inference]**

- The write succeeded: recovery written and verified (md5 `dc50958c…`), one boot into recovery, then back to the stock Android (misc unchanged). The UART capture is in the private `uart-test15b.bin`.
- **Display: black with the backlight on, as in tests 12–14** (seen by the user).
- [measured] PLL: analog reg 3 = 0x01, reg 4 = 0x25, i.e. prediv 1 and fbdiv 37 → 24 MHz / 1 / 2 × 37 = **444 Mbit/s**. Patch 0011 works: the rate is now the stock one. The calculation picked prediv 1 / fbdiv 37, not the prediv 2 / fbdiv 74 expected above; the rate is the same.
- [measured] DSI host otherwise unchanged from test 14 (HLINE 685, same configuration).
- [measured] INT_ST1 = 0x880 at t = 3 s and at t = 26 s (VOP colour bars), 0x800 just after the colour bars were drawn: **bit 7 (`dpi_pld_wr_err`) still appears**, exactly as in test 14.
- [inference] The lane rate mismatch was real, but it is not the (only) cause of the black screen, and the DPI FIFO error does not come (only) from the 438/442 Mbit/s difference. The PLL hypothesis is closed as the sole cause.
- [open] Why the DPI write error persists; and why the panel shows nothing even from the DSI pattern generator.

**Analysis after test 15, 2026-11-25 (static, no panel access)**

- [measured] Stock normal boot: the stock U-Boot (2017.09) cold-initialises the display itself ("Rockchip UBOOT DRM driver", "final DSI-Link bandwidth: 444 Mbps x 4", panel ID read 0x93). In our recovery test boots it does not, because our DTB has no U-Boot display route nodes; our kernel does the cold init.
- [code] The stock kernel has `panel_simple_loader_protect`, `dw_mipi_dsi_loader_protect`, `dw_mipi_dsi_encoder_loader_protect` and `vop_crtc_loader_protect`. [inference] It takes the display over from U-Boot, so the stock register dump mostly shows the U-Boot programming, and the stock kernel's own cold init is not what makes the stock display work.
- [code] Stock U-Boot PHY PLL (disassembly of the stock binary): fref 12 MHz, fout clamped to 1 GHz, prediv 1..2, fbdiv = floor(fout × prediv / 12 MHz), no write to the post divider (reg 0x2a). Same as the stock kernel and as mainline: prediv 1, fbdiv 37, 444 Mbit/s. The newer public Rockchip U-Boot (VCO 1–3 GHz with post divider) is not what the stock binary runs. **The PLL is not a difference.**
- [measured] The stock U-Boot PHY timing table (old struct format, mbps / lpx / hs_prepare / clk_zero / data_zero / hs_trail) has the same values as the mainline 2.5 GHz table; our test 15 PHY dump matches its 500 Mbit/s row.
- [measured] Patch 0009 (`nspanel_read_back`) has never run: every UART log (tests 9, 10, 11, 15) shows only "panel ID1 read skipped". [open] Whether the panel accepts the LP init commands at all is still unmeasured.
- [code] The init commands are physically sent: mainline `dw_mipi_dsi_gen_pkt_hdr_write` waits for the command and payload FIFOs to drain after each packet and logs an error on timeout, and no such error appears in any log.
- [measured] Test 15 log: "[drm:dw_mipi_dsi_mode_set] failed to wait phy lock state". [code] Mainline enables the host D-PHY interface and polls for lock *before* `phy_ops->power_on` powers the external Inno PHY, so this message is expected with an external PHY. Nothing waits for lock or lane stop state after the PHY power-on. The stock U-Boot (`mipi_dphy_power_on`) powers the PHY, then waits for PLL lock, 200 µs, all lanes in stop state, 10 µs.
- [code] **Clock lane difference.** Mainline `dw_mipi_dsi_set_mode(dsi, 0)` (command mode, end of `pre_enable`) writes LPCLK_CTRL = PHY_TXREQUESTCLKHS: the clock lane runs continuous HS from before the panel reset, through the whole LP init, unless the panel sets `MIPI_DSI_CLOCK_NON_CONTINUOUS` (then AUTO_CLKLANE_CTRL). The stock U-Boot `dw_mipi_dsi_transfer` clears PHY_TXREQUESTCLKHS for every LPM message, so the clock lane is in LP while the panel is reset and initialised; the continuous HS clock starts only in video mode.
- [code] Our NSPanel desc has VIDEO | BURST | LPM (stock dsi,flags 0x803). Every other panel in the mainline jadard driver (Radxa, Anbernic RG DS on a dw-mipi-dsi host, Waveshare, …) uses `MIPI_DSI_CLOCK_NON_CONTINUOUS`.
- [inference] **New suspect: the JD9365 does not take LP commands (or the reset) with the HS clock running.** That would explain a black screen even with the DSI pattern generator, and the BTA timeout of the early ID reads.
- [measured] Leftovers in `/data/local/tmp` (partial `recovery-new.img`, empty `panelos120_stage_*.img`) were removed later on 2026-11-25, at the user's request.

**Test 16 (prepared 2026-11-25, not built, not written to any panel)**

- New patch `0012-drm-panel-jadard-NSPanel-Pro-120-non-continuous-clock-switch.patch` (sha256 `89f16177…`): module parameter `panel_jadard_jd9365da_h3.nspanel_clk_lp_idle=1` adds `MIPI_DSI_CLOCK_NON_CONTINUOUS` to the NSPanel mode flags, so the clock lane is in LP-11 when idle (reset, LP init, and blanking in video mode). Default off; other panels unchanged.
- `tools/build_test_image_120.sh` DIAG=14 (sha256 `1fb6ba0a…`): DTB and test init as DIAG=13; command line `nspanel_skip_id_read=1 nspanel_clk_lp_idle=1 nspanel_read_back=1`. Output `recovery-diag14-120.img`.
- What to read from it:
  - picture (VOP bars about 16 s, DSI pattern about 26 s / 41 s) → the clock lane was the cause;
  - "read back: power mode 0x9c" → the panel took the init; if still black, look at the HS video path;
  - "read back: … failed" → the panel does not answer the BTA. Next: wait for PHY lock / stop state after the PHY power-on before the panel reset (as U-Boot), or let the stock U-Boot initialise the panel (U-Boot display route nodes plus a `simple-panel-dsi` fallback compatible in our DTB).

**Test 16 image (built 2026-11-25, not written to any panel)**

- `~/PanelOS120-work/build/k120diag14/recovery-diag14-120.img`: sha256 `c993f6467d1fc088e8a930b1baa7594edc79cd0110bcef7cf4aca3fee1854df8`, md5 `e3ef950b9939ae933f2ccd2f88a47260`.
  - Image `523db6ee…` (patches 0001–0012); DTB `ed8951fc…`, the same as tests 12–15.
  - Command line checked in the image header: `drm.debug=0x02 nspanel_skip_id_read=1 nspanel_clk_lp_idle=1 nspanel_read_back=1` (all `panel_jadard_jd9365da_h3.`).

**Test 16 run, 2026-11-26: THE DISPLAY WORKS [measured / inference]**

- First flash attempt stopped at the script's device check ("recovery partition is not 64 MiB"): the panel had just restarted on its own (uptime 45 s) and `su` did not answer yet. Nothing written. The retry a minute later: recovery written and verified (md5 `e3ef950b…`), one boot into recovery, then back to the stock Android. UART capture in the private `uart-test16.bin`.
- **[measured] The user saw everything on the display**: the VOP colour bars, then the DSI pattern generator vertical and horizontal bars.
- [measured] Read back after the init: "power mode 0x18" (sleep out, normal mode), "ID1 0x93". The panel receives the LP commands and answers the bus turn-around.
- [measured] DSI host: LPCLK_CTRL (0x94) = 0x3 (HS clock request + AUTO_CLKLANE_CTRL); everything else as in test 15 (HLINE 685, VID_MODE_CFG 0x3f02, PHY 444 Mbit/s). INT_ST1 0x880 at t = 3 s, 0x800 after the colour bars: bit 7 (`dpi_pld_wr_err`) is still set once at start-up, but the picture is fine, so it is not harmful.
- [inference] **Root cause of tests 3–15: the continuous HS clock during the panel reset and the LP init.** With `MIPI_DSI_CLOCK_NON_CONTINUOUS` (clock lane LP-11 when idle) the JD9365 initialises and shows video. Patch 0011 (PLL rounded up) may not be needed; that is not tested on its own [open].
- [measured] After the test: stock Android running, misc md5 `b5cfa9d6…` unchanged. The recovery partition is the **stock recovery again** (first MiB md5 = backup `recovery.img`): the stock Android restores it at every normal start (`/system/bin/install-recovery.sh` with `/system/recovery-from-boot.p`). This also explains why the flash script found the stock recovery before the test 16 write.
- Next: make `MIPI_DSI_CLOCK_NON_CONTINUOUS` the default in the NSPanel desc (fold into patch 0003, drop the 0012 switch); decide about patches 0009–0011 (bring-up switches); then the PX30S TSADC and the full PanelOS 120 image.

**Fix made permanent, 2026-11-26 [code]**

- Patch 0003 (sha256 `ec542360…`): the NSPanel Pro 120 desc now has `MIPI_DSI_MODE_VIDEO | MIPI_DSI_MODE_VIDEO_BURST | MIPI_DSI_MODE_LPM | MIPI_DSI_CLOCK_NON_CONTINUOUS`, with a comment on why.
- Patch 0012 (the `nspanel_clk_lp_idle` switch) removed from `kernel/patches`; its parameter is no longer on the DIAG=14 command line (`tools/build_test_image_120.sh`, sha256 `bd00ba1b…`).
- [measured] Patches 0001–0011 apply cleanly with `git apply` on the kernel tree, and the NSPanel desc carries the flag. Not built yet: the test 16 image (`c993f646…`) was built with the old 0003 plus 0012, so this exact series is untested on the panel [open].
- Still in the series as bring-up switches: 0009 (read back), 0010 (force second sequence); 0011 (PLL round-up) is untested on its own.

**Test 17 image (final series, built 2026-11-26, not written to any panel)**

- `~/PanelOS120-work/build/k120diag14b/recovery-diag14-120.img`: sha256 `4de8c8b33c7f7347a485de92eca5cbac0254d11645c10d193518a98413a7b18c`, md5 `97019bb852862abc0abd7d4ee7e4eaf5`.
  - Image `18e9b963…` (patches 0001–0011, the non-continuous clock in 0003, no 0012 parameter in the kernel); DTB `ed8951fc…`, the same as tests 12–16.
  - Command line: `drm.debug=0x02 nspanel_skip_id_read=1 nspanel_read_back=1`.
- What to watch: the same as test 16 (picture; "read back: power mode … / ID1 0x93").

**Test 17 run, 2026-11-26: final series confirmed [measured]**

- First flash attempt stopped silently in the device checks (the script runs with `set -euo pipefail`; an `adb` call that drops out ends it without a message). Nothing written. The retry: recovery written and verified (md5 `97019bb8…`), one boot into recovery, then back to the stock Android. UART capture in the private `uart-test17.bin`.
- **The user saw everything that was expected**: VOP colour bars and both DSI pattern generator phases.
- Log as in test 16: "read back: power mode 0x18", "ID1 0x93"; LPCLK_CTRL 0x3; INT_ST1 0x880 at t = 3 s, 0x800 after the colour bars.
- After the test: stock Android running, misc md5 `b5cfa9d6…` unchanged, recovery restored to the stock one by the stock Android (first MiB = backup `recovery.img`).
- **The display bring-up of the 120 is done with patches 0001–0011.** Open: whether 0011 (PLL round-up) is needed; cleaning up the bring-up switches 0009/0010 before the full image.

**Bring-up clean-up, 2026-11-26 [code]**

- Patch 0003 (sha256 `32745031…`): the `nspanel_skip_id_read` switch is removed. The driver now always reads DCS 0xDA (ID1) after the reset, as the stock firmware: 0x93 → first stock sequence, another answer → second sequence, failed read → first sequence with a warning. With the non-continuous clock the read works (tests 16–17 read back ID1 0x93 after the init) [measured]. Whether it also works *before* the init, right after the reset, is still untested [open].
- Patches 0009 (read back) and 0010 (force second sequence) removed from `kernel/patches`. The series is now 0001–0008 and 0011; the numbers are kept so the test notes above stay valid.
- `tools/build_test_image_120.sh` DIAG=15 (sha256 `0d414712…`): DTB and test init as DIAG=14, command line `drm.debug=0x02` only. Test 18, `recovery-diag15-120.img`.
- [measured] All 9 patches apply with `git apply` on the kernel tree, and no bring-up parameter is left in the jadard driver. Not built yet.
- Open after that: whether 0011 (PLL round-up) is needed; one more test without it would tell.

**Test 18 image (series without bring-up switches, built 2026-11-26, not written to any panel)**

- `~/PanelOS120-work/build/k120diag15/recovery-diag15-120.img`: sha256 `1b117f590f6900a2787e1d0e6c32cdd1a969216ed8d04a35785723ca4ed78ef1`, md5 `080e854a0f9b5d87c78a42845dbe4547`.
  - Image `cd512761…` (patches 0001–0008, 0011; no bring-up parameter in the kernel); DTB `ed8951fc…`, as tests 12–17.
  - Command line: `drm.debug=0x02` only.
- What to watch: picture as in tests 16–17; in the log no "panel ID1 read failed" warning (the ID1 read right after the reset works) and no "second init sequence" line.

**Test 18 run, 2026-11-26 (first boot; picture not watched) [measured / inference]**

- The flash script stopped silently after `cat … > recovery` (ADB drop-out). Read-only check: the recovery head hashed to the image md5 (`080e854a…`), misc unchanged, no reboot. The remaining steps (`sync`, removing `/data/local/tmp/recovery-new.img`, `adb reboot recovery`) were run by hand. UART capture in the private `uart-test18.bin`.
- [measured] Log: no jadard line at all, so neither "panel ID1 read failed" nor "second init sequence". [inference] The ID1 read right after the reset answered 0x93 (that branch only logs at debug level) and the first stock sequence was sent, as in the stock firmware.
- [measured] DSI registers as in tests 16–17 (LPCLK_CTRL 0x3, INT_ST1 0x880 / 0x800); the pattern generator ran from 26 s to 56 s.
- [open] The picture was not watched by the user. After the boot the stock Android restored the stock recovery again (full md5 `ab68a37a…`), misc unchanged (one read during an ADB drop-out gave a wrong hash; two re-reads of the full 4 MiB gave `b5cfa9d6…`).

### Test 18 – second boot (2026-11-26, display watched)

- [MÉRT] User report: "működik minden" – VOP colour bars, DSI pattern generator vertical and horizontal bars all visible on the panel with the cleaned series (0001–0008 + 0011, NON_CONTINUOUS clock, no bring-up switches).
- [MÉRT] UART: same DSI register values as tests 16–17 (ff450094 = 0x3 LPCLK_CTRL auto clock lane, INT_ST1 0x880 → 0x800), pattern generator ON at ~26 s / ~41 s, OFF at ~56 s; no jadard warning (ID1 read succeeded, 0x93 sequence used) [KÖVETKEZTETÉS].
- [MÉRT] "failed to wait phy lock state" appears once per boot in tests 16, 17 and 18 as well; the display works regardless [NYITOTT: cosmetic, timing of the PLL lock poll].
- Note: an earlier capture process was still running, so the second-boot bytes are interleaved between `tests/uart-test18.bin` (which also holds the complete first boot) and `tests/uart-test18b.bin`. Both are private.
- Result: the cleaned series is confirmed working. Stock Android restores the stock recovery on the next normal boot.

### Test 19 – cleaned series without patch 0011 (2026-11-26)

- Image: `build/k120diag15no11/recovery-diag15-120.img` (DIAG=15, patches 0001–0008 only), sha256 `e63d25347c2f6997139a1784217be4ea9391515c961f73032ed5d022320e0663`, md5 `c5c26c51c4c471c35b8a937c8571b841`; Image `4289ac6cd0648b9f7734383e0382bc7558e15ccf29840f4ff83121c15c95b2c4`; DTB `ed8951fc838b02557abf1daa9c9ebac120cbf862738ec8d8f99c97b54dcbf38f` (same as test 18).
- [MÉRT] User report: "működik" – the picture is the same as in test 18.
- [MÉRT] UART: DSI registers identical to tests 16–18 (ff450094 = 0x3, INT_ST1 0x880 → 0x800 → 0x880 at pattern start), pattern generator ON 26 s / 41 s, OFF 56 s, no jadard warning, one "failed to wait phy lock state" as before. The panel then booted stock Android (stock recovery restored on that boot).
- [KÖVETKEZTETÉS] Patch 0011 (PLL feedback divider rounded up) is not needed for the display on this unit; the black screen was caused only by the continuous HS clock. Whether to keep it (PLL never below the requested lane rate, as the vendor kernel) is a design choice [NYITOTT].
- Decision (2026-11-26): patch 0011 removed from the series. The NSPanel Pro 120 kernel now carries 0001–0008; the test 19 image is the reference build of this series.

### Test 20 – PX30S TSADC (2026-11-26)

- Root cause of the earlier TSADC failures (tests 2–3) [KÖVETKEZTETÉS]: the SoC is a PX30S, and the mainline driver treated it as a PX30 (rk3328 code table, Q_SEL, channel inversion, 50 kHz clock). The PX30S sensor is linear (code = 2796 + 2.699·T, Rockchip vendor kernel `px30s_tsadc_data`), so a room-temperature code (~2900) read ≥ 115 °C on the PX30 table.
- Fix: kernel patch `0009-thermal-rockchip-add-PX30S-TSADC-support.patch` (sha256 `644a5345e67b83aec15a13a2040a97548e85ac6679cbebdcc57de5dd3e314d56`): new compatible `rockchip,px30s-tsadc`, linear code table (−40…125 °C, 5 °C steps), GRF SOC_CON0 TDC mode + trim, tsadcv2 control (no Q_SEL), no channel inversion. Board DTS (sha256 `fffc4d09…`): px30s compatible, 4 MHz TSADC clock, hw-tshut-mode 0 (CRU), hw-tshut-temp 120 °C. The vendor 2.1 ms conversion-time delay is not ported [NYITOTT].
- Image: `build/k120diag16/recovery-diag16-120.img` (DIAG=16: as DIAG=15, but tsadc enabled, critical trips turned to "hot", HW TSHUT armed), sha256 `24efaa952843d7fc13c6b0df64bef71ec432a1e28b964bce86876bd3fbdec550`, md5 `91029d3bfc4b46b823ab86876ab5ea07`; Image `a7d7a769af9b498c115ab28c9051565d4746eb4c7759fcd233671fbc030d660b`; DTB `2f8640ce1d617980155325a1cb99859d251f31a00710499056e1e02077d4ae06`. Patches 0001–0009 applied.
- Flash: the first run of `flash_recovery_adb_120.sh` stopped silently in the device checks (transient ADB failure, nothing written); all checks passed by hand and the second run wrote and verified the image.
- [MÉRT] UART (private `tests/uart-test20.bin`): driver probed (only note: "Missing tshut-polarity property, using default (low)"), no reset, no critical shutdown. thermal_zone0/1: 41.8 °C at 1.9 s, then 37.3 → 36.2 °C over 5–51 s (steps of 0.385 °C = one ADC code). Display as in test 19.
- [MÉRT] Stock Android afterwards (Android running, 97 s uptime): 40.7 °C on both zones. The mainline readings are in the same range [KÖVETKEZTETÉS: the PX30S TSADC works].

### Test 21 – first full PanelOS image (2026-11-26)

- Build: `tools/build_image_120.sh` (new; kernel stage = `build_kernel_120.sh`, rootfs stage = Buildroot `nspanel_pro_86_defconfig` + the app, pack stage as the test images: mainline DTB as rk-kernel.dtb in the resource, Image at 0x180000 behind a branch, no chain loader). The app's final rustc step needs more than 11.6 GB of RAM (the generated Slint UI code `app.rs` is 76 MB); it finished with 11.6 GB RAM + 20 GB swap in the build VM [MÉRT: peak 11.09 GiB resident].
- Image: `recovery-dev-120.img`, sha256 `14a3bf13eb6a55bdd2ae7fcf322f67a5414d22d2e5ff5b0282e891db148d480e`, md5 `71c2872922c7019cc5c1778883bdf8b4`; Image `4cdff8202f493a9d0b262dba6fbe19b66895e17173af9b351cb32cdca660c0a0`; DTB `362c58c795cec8048e8b5c91f1766ceda70afb24e86d0f634900362d01545798`; rootfs.cpio.gz `75b802f803052c50a341169554b70d232160e231fb8219a87c3ed89befa45f40`. Self-check of the packed image: all ok.
- Flash: first run stopped silently in the device checks (ADB `su -c md5sum` returned 255, nothing written); second run wrote and verified. Boot: `adb reboot recovery`, misc not touched.
- [MÉRT] UART (private `tests/uart-test21.bin`): the kernel and the Buildroot system started (dropbear, syslog, getty), touch, adc/gpio keys, ALSA card, TSADC and rtw88 (firmware 48.0.0) probed. S10persist mounted `cache` (mmcblk0p10) read-write at /mnt/persist; S40wifi mounted `userdata` (p20) read-only and imported the stock network into the saved config.
- [MÉRT] No display: `rk_iommu ff470f00.iommu: Error during raw reset`, `vop_bind … failed to get pm runtime: -14`, rockchip-drm bind failed, jadard probe -14. The app then exited every 2 s with `Os { code: 95 … "Operation not supported" }` [KÖVETKEZTETÉS: no KMS device].
- Cause [MÉRT, DTB comparison]: the repository DTS enables `vopl`, `vopl_mmu` and `vopb_mmu`. Every working test image (DIAG ≥ 10) disabled vopl and its IOMMU (DIAG ≥ 1) and the VOPB IOMMU (DIAG 10–16) in the test DTB only. The full image used the repository DTS unchanged.
- [MÉRT] No Wi-Fi connection within 90 s (no CTRL-EVENT-CONNECTED in the log); S41testboot rebooted at 95.8 s and the stock Android started (ADB back). [NYITOTT] Why Wi-Fi did not connect.

### Test 22 – full image with the VOP fix (2026-11-26)

- Fix: the repository DTS now disables `vopl`, `vopl_mmu` and `vopb_mmu` (only VOPB drives the DSI panel). Kernel and pack stages rebuilt, rootfs unchanged. [MÉRT, DTB parsed] `vop@ff460000` okay, `dsi@ff450000` okay, `iommu@ff460f00`, `vop@ff470000`, `iommu@ff470f00` disabled. `check_nspanel120_dtb.py`: all ok.
- Image: `recovery-dev-120.img`, sha256 `05aad48ae2bd634d7e143c8711f6473617e3d29f77176364d37b0be1be1f95d2`, md5 `6a1365bb3a082f51a5d376d5c5c28786`; Image `78223064c0f9aac7cfbdd8b2faa03d69b1238498e4ad530f0f13ac15d33d4e07`; DTB `07402cb2548322e26cff6dfabd9702a7b79787eb42f2bb8e98726133e95746d9`; rootfs.cpio.gz `75b802f803052c50a341169554b70d232160e231fb8219a87c3ed89befa45f40` (same as test 21). Pack self-check: all ok.
- [MÉRT] Before the write, the recovery partition held the stock recovery up to its boot-image length (32 387 072 bytes, from the header of the backup's recovery.img), then the rest of the test 21 image, then zeros: stock Android's `flash_recovery` service (`install-recovery.sh`) rewrites only the boot image itself. `flash_recovery_adb_120.sh` stopped on this ("neither stock nor the image"); it now also accepts "first bytes equal the backup's stock boot image", and retries read-only ADB commands up to six times (ADB over USB on this panel drops long `su` reads: empty output, exit 255). Nothing was written before the check passed. Write verified (md5 `6a1365bb…`). Boot: `adb reboot recovery`, misc not touched.
- [MÉRT] UART (private `tests/uart-test22.bin`): `rockchip-drm` bound `ff460000.vop` and `ff450000.dsi`, `fb0: rockchipdrmfb`, `nspanel: backlight on`; the boot splash ran and handed the display over after 31.3 s. Touch (CHSC5xxx) found by the app, screen 750x1334, UI scale 1.5625.
- [MÉRT] The app panicked at start, every 2 s: `called Result::unwrap() on an Err value: Os { code: 2, NotFound }` at the generated `app.rs:763566`, which registers the font `/root/nspanel/panelos-ui/share/ui/fonts/Caveat[wght].ttf`. Cause [KÓD]: `tools/build_image_120.sh` built the app with `PANELOS_UI_DIR=$(dirname $BROUT)/panelos-ui/share/ui` instead of the panel path `/opt/panelos-ui/share/ui` (`tools/build_app.sh` default). Slint embeds fonts and pictures as absolute paths (`EmbedResourcesKind::AsAbsolutePath`), read at run time from the UI bundle mounted at `/opt/panelos-ui` (`S51panelos-ui`). [NYITOTT] The 120 has no UI bundle yet: with the right path the app still needs the fonts (6.4 MB) there; the whole `ui/` (81 MB) does not fit into the 64 MiB recovery image.
- [MÉRT] No Wi-Fi again: wpa_supplicant started, no connection events in the log; S41testboot rebooted at 96.3 s, stock Android started.

### Image after test 22 – app UI path, fonts, Wi-Fi import (2026-11-26, built, not flashed)

- `tools/build_image_120.sh`: the app is built with `PANELOS_UI_DIR=/opt/panelos-ui/share/ui` (the panel path, as `tools/build_app.sh`), and `app/ui/fonts` goes into the image at that path (the app stops at a missing font; missing pictures only stay empty). [MÉRT, rootfs cpio read back] no reference to the build path left in the app; all 10 fonts the app registers are in the image.
- [MÉRT, test 22 + read-only ADB] Stock Android has two saved networks; the first is not the one it connects to. S40wifi imported only the first. `S40wifi` now imports every saved WPA network (wpa_supplicant picks the one in range), marks the import (`# nspanel: imported from the stock Android`), and replaces a saved config from the old one-network import (no mark, no `priority=` line; the app writes `priority=` into every network it saves) once, when the stock config is readable. Tested offline in BusyBox 1.36 with made-up data (entities, open networks skipped, `#psk=` removed). (Later replaced by the upstream import, `usr/sbin/nspanel-android-wifi`, which picks the network in use; on the 120 the userdata partition is p20 as well.)
- Image: `recovery-dev-120.img`, sha256 `19b0a4f29689c96ac7b956386e3ce1fbf7173dd02b353b3eccf4a757d53953eb`, md5 `7407dcd620a599569ce32580c8823951`; Image and DTB as test 22; rootfs.cpio.gz `b17a92c741ad2e851f960360a8ed7cb06edc8ff250c69c7fee8c7886c767ea02`. Pack self-check: all ok. The app was compiled twice (cargo rebuilds it on every rootfs run, about 25 min with 12 GB RAM + 16 GB temporary swap).

### Test 23 – first working PanelOS on the 120 (2026-11-26)

- Image: the build above (`recovery-dev-120.img` sha256 `19b0a4f2…`, md5 `7407dcd6…`). Flash: `flash_recovery_adb_120.sh` recognised the stock recovery rewritten by Android, wrote and verified on the first run. Boot: `adb reboot recovery`, misc not touched.
- [MÉRT] UART (private `tests/uart-test23.bin`): display (fb0, backlight); S40wifi replaced the old one-network import with both saved networks and wpa_supplicant connected to the one in range at 8.5 s (country HU from the access point), DHCP address at once. Splash handed over with Wi-Fi up at 6.5 s after start of the splash; S41testboot: "network up, test boot kept", so the panel stays in PanelOS until the next restart (that one goes to the stock Android, which then restores its recovery).
- [MÉRT] App: started once and kept running (no exit, no panic in the log), touch CHSC5xxx, 750x1334 scaled 1.5625, mDNS `_esphomelib._tcp` and `_sendspin._tcp` announced, wake word models loaded, setup screen (no `app.json` yet). Pictures of the pages are missing (no UI bundle on the 120): the app logs "Error loading image" and leaves them empty, as intended.
- [MÉRT] From the LAN: TCP 22 (dropbear), 6053 (ESPHome API) and 8928 (sendspin) answer; ICMP echo does not.
- Open: UI bundle (pictures) for the 120, portrait layout check by eye, Home Assistant pairing, default boot (misc, gated), commit.
- [MÉRT] Later in the same log (to 93 s, then quiet; ports still answering minutes later): the clock was set from the network at ~60 s (crond "time disparity"), the app opened its Home Assistant pairing page and reloaded the dashboard, the proximity sensor reports approaches. wpa_supplicant logged CTRL-EVENT-BEACON-LOSS 7 times between 64 and 93 s without losing the connection; [NYITOTT] weak signal at the test place, or power save / rtw88 behaviour, to be checked.
- [MÉRT, by eye] The display reacts, but a little slowly. [MÉRT over SSH, read only, 6 min after start]:
  - cpufreq works (cpufreq-dt, schedutil, 600-1296 MHz); the CPU spent ~85 % of the time at 1296 MHz. (A first guess from the config files, "no cpufreq", was wrong.) 50 °C, 1.7 GB of 2 GB RAM free, no swap.
  - One core is 86 % busy, the others 1-5 %: the app's main thread, which has used ~72 % of one core since the start, with the setup screen showing. [KÓD] The image's app is the software renderer (`tools/build_app.sh` builds the GPU variant only with the web bundle's Mesa, which the 120 does not have yet), so the main thread draws the 750x1334 pixels on one Cortex-A35 core. [KÖVETKEZTETÉS] This is the slowness: the renderer is at the limit of one core.
  - GPU: panfrost devfreq runs at 480 MHz, its only OPP; the log rejects the lower ones (950-1050 mV against the 1.1 V minimum of vdd_logic). Not used by the software renderer.

### GPU bundle and GPU app for the 120 (built 2026-11-26/27, on the panel since 2026-11-27)

- `buildroot/configs/panelos_gpu_defconfig`: the web bundle without the browser, Mesa only (Panfrost, EGL, GLES, GBM). [KÓD] In Buildroot 2026.08.1 Panfrost depends on `BR2_PACKAGE_MESA3D_LLVM` and needs the precompiled CL kernels (host Mesa, clang, libclc, SPIR-V tools), so LLVM and clang are built twice (host and target): [MÉRT] 4 h 40 min in the amd64 build container on the Mac (emulated, 5 jobs, peak about 4.3 GB). Result `panelos-gpu.squashfs`, 80 683 008 bytes, sha256 `fad080f550c5de691dcbeee18fdc4f4b6b18a3ee2cdc0c50939ea71e11e234d7` (libgbm, libEGL, libGLESv2, libgallium-26.1.8, gbm/dri_gbm.so, libLLVM-22).
- GPU app: `GPU=1 tools/build_app.sh` with `BRWEB` = this bundle's output, `PANELOS_UI_DIR=/opt/panelos-ui/share/ui`; 35 min 37 s, 6 warnings (unused code), Cargo.lock unchanged. NEEDED libgbm.so.1, RPATH `/opt/panelos-web/usr/lib`.
- UI bundle `panelos-ui.squashfs` (`bin/nspanel-app` + `share/ui`, zstd, all root): 93 949 952 bytes, sha256 `05f5e88efbb521e99e44fe9feadfd2b0163e2c070b4b41b0a7f1005844bbeee1`.
- Both go to `/mnt/persist` (the old Android cache partition, 351 MB free): `panelos-web.squashfs` (the GPU bundle under the web bundle's name, mounted by S50panelos-web) and `panelos-ui.squashfs` (S51panelos-ui). Without the browser helper in it the app keeps its native dashboard. If the GPU app ends within 30 s three times, S90nspanel-app goes back to the image's app until the next start.
- On the panel 2026-11-27 [MÉRT]: upload over SSH as `cat > file.tmp` (the panel's dropbear has no sftp-server, so plain `scp` fails), about 1.5 min per image over Wi-Fi; sha256 checked on the panel, then renamed. `/mnt/persist` then 49 % used (180 MB free). `S50panelos-web start`, `S51panelos-ui start`, `S90nspanel-app restart`, no reboot. S50 prints a harmless error: `/mnt/persist/panelos-web-data` does not exist (only the browser uses it).
- The app runs from `/opt/panelos-ui/bin/nspanel-app` and has libgallium-26.1.8, libEGL, libgbm, dri_gbm and libLLVM mapped, with `/dev/dri/renderD128` and `card0` open: it renders with Panfrost. Ready for the display after 951 ms, no exits in the first minutes.
- CPU [MÉRT]: the app's main thread at 61 % of one core with the dashboard idle (86 % with the software renderer), the whole system about 75 % idle; GPU stays at its only OPP, 480 MHz, 47 °C. [KÖVETKEZTETÉS] The GPU takes over the drawing, but the main thread is still busy with something other than rasterising (redraws while idle?). [NYITOTT] Whether the panel feels faster; what keeps the main thread at 61 % when nothing changes.
- Back to the software renderer: `touch /tmp/nspanel-gpu-off; /etc/init.d/S90nspanel-app restart` (until the next start), or remove the two files from `/mnt/persist` for good.
- Frame statistics 2026-11-27 (`NSPANEL_FRAME_STATS=1 /etc/init.d/S90nspanel-app restart`, the env reaches the app through S90; afterwards restarted without it) [MÉRT]:
  - Home page, nobody touching: 30 frames/s all the time, nearly all of them because an animation runs (not a property change, not a picture); render p50 33.0 ms, p99 33.8 ms; slow frames (40-60 ms) split as items 29-44 ms + flush 10-14 ms, flip wait 0.1 ms. So the frame rate is set by the CPU time of one frame, not by the display.
  - While paging and tapping: gaps between frames up to 380-424 ms (p99 250-300 ms) with renders of at most 73 ms (items 50 + flush 21): the main thread is busy for a few hundred ms with something other than drawing when a page changes. Other pages render in 15-18 ms p50 and animate less (down to 4.6 frames/s).
  - [KÓD] What animates on the home page: the weather icons (`WxIcon` in `ui/home.slint`, `animation-tick()` whenever the weather kind is not 0) and the clocks' breathing colon until `platform::calm()` (600 s without activity; the proximity sensor's approaches count as activity, every few minutes in the log).
  - [KÖVETKEZTETÉS] The 120's screen has about 4.3 times the pixels of the 86 (750×1334, UI scaled by 1.5625), and on one A35 core Skia's recording of the home page takes about 30 ms, so the endless home page animations keep the main thread busy and a tap waits behind them; the GPU only took over the rasterising. [NYITOTT] What blocks the main thread for 300-400 ms on a page change.

### Idle frame cap and main-loop timing (built and on the panel 2026-11-27)
- [KÓD] `app/src/platform.rs`: when UI_SCALE > 1.2 (the 120) and nobody has touched the screen for 2 s, the GPU loop draws a running animation at most every 100 ms (`NSPANEL_IDLE_FPS`: another gap in ms, 0 = off). Touches, glass frames and pending readbacks draw at once as before. With `NSPANEL_FRAME_STATS=1` the loop also logs `slow loop: N ms = jobs + timers + draw + input` above 80 ms, and `app/src/main.rs` logs `slow <part>` above 30 ms for refresh_pages, apply_panel_config, the page change handler and handle_event.
- UI bundle `panelos-ui.squashfs` 93 954 048 bytes, SHA-256 `5c0f9554649c63ab9e2fa2a18f040cec634df80d5adfcfe27815a86e4d4a1d2b` (the link needs swap on the build host: 16 GB, removed afterwards). Uploaded with `ssh 'cat > …tmp'`, hash checked on the panel, swapped in with S90 stop, S51 stop, mv, S51 start, S90 start.
- Results [MÉRT]:
  - Home page idle: 9.3 frames/s (was 30), render p50 19.3 ms, p99 30 ms; the app at about 27 % of one core (was 61 %).
  - Other pages idle: 4.2 frames/s, 250 ms apart.
  - While touching: 15-29 frames/s, render p50 16-17 ms (max 71 ms), but loops of 80-266 ms, almost all of it in the **input** part (70-250 ms; jobs 0-1, timers 0-15, draw 13-72). No `slow <part>` line: the app's own callbacks stay under 30 ms.
  - [KÖVETKEZTETÉS] The stalls are in handling the input fd and the display events after poll (reading touch events and Slint's pointer dispatch, or the display's event/flip handling), not in drawing or in the app's callbacks.
  - [NYITOTT] Which of these: needs a finer split of the input part (display events, touch read, per-event dispatch, screen requests).
- Finer split, UI bundle v3 (SHA-256 `474d24e1d6e682910cf7b3ffd0e0b572b8c453392e85ce858fbab8301d7985bb`, on the panel 2026-11-27; with FRAME_STATS also `slow touch <kind>: home_edit + slint + press` above 20 ms) [MÉRT]:
  - In the slow loops, 81 % of the time is the touch dispatch. Display events, touch reading, screen requests and the development input are all 0 ms. A slow loop dispatches 6.4 touch events on average (1-15).
  - Per event, almost all of it is Slint's `dispatch_event`. home_edit and the press callback take 0 ms. Move p50 22 ms (max 29, 42 events over 20 ms); down 22-23 ms; up p50 71 ms, max 148 ms.
  - [KÖVETKEZTETÉS] Every finger move costs Slint about 22 ms (pointer handling on the whole item tree), and the loop dispatches every move in the batch one after the other. Ten moves therefore hold the screen for about 250 ms. The up event (click, page change) costs 70-150 ms on its own.
  - [NYITOTT] Fix candidates: dispatch only the last move of a batch (the moves in between change nothing visible); then find what makes Slint's pointer handling and the click cost so much on the 120 (whether it is the same on the 86 has not been measured).
- Move coalescing, UI bundle v4 (SHA-256 `3b55a96cc3df112cc66a8e2521425de3cda139780aa4a7b28302fcf0e9b2388c`, on the panel 2026-11-27) [KÓD]: `coalesce_moves` in `app/src/platform.rs` dispatches only the last of consecutive moves of one touch read.
  - Comparison while tapping and dragging, about 30 s each [MÉRT]:

    | | v3 | v4 |
    |---|---|---|
    | Touch events dispatched per slow loop | 6.4 | 1.2 |
    | Slow loops | 47 | 37 |
    | Slow loop average | 181 ms | 119 ms |
    | Slow loop maximum | 435 ms | 266 ms |
    | Share of the touch dispatch in slow loops | 81 % | 61 % |

    Per event, Slint still takes 22-24 ms for a move or a down and p50 75 ms (max 126 ms) for an up. Once a loop of 266 ms came from drawing (draw 221 ms, jobs 41 ms), not from input.
  - [NYITOTT] The cost of the up (click, page change) in Slint; the single draws of about 220 ms (a first frame of a page?).
- CPU governor test 2026-11-27 (v4 bundle). The governor was set to `performance` (fixed 1296 MHz) until the test ended, then set back to `schedutil` [MÉRT]:
  - Under schedutil the CPU had spent most of its time since boot at the two lowest steps: 600 MHz about 36 %, 816 MHz about 42 %, 1296 MHz about 19 %.
  - Results, v4 under schedutil compared with performance:

    | | schedutil | performance |
    |---|---|---|
    | Move, p50 | 24 ms | 23 ms |
    | Down, p50 | 22 ms | 22 ms |
    | Up, p50 | 75 ms | 65 ms |
    | Up, max | 126 ms | 132 ms |
    | Slow loop average | 119 ms | 109 ms |
    | Slow loop maximum | 266 ms | 213 ms |
    | Home page idle render, p50 | 19.3 ms | 14.5 ms |

  - Temperature 40.7 °C at the start, 43.2 °C at the end.
  - [KÖVETKEZTETÉS] schedutil already runs at full speed while touching: the governor gains about 10 % and is not the lever. The per-event cost is Slint's work at full clock.
  - The kernel has `CONFIG_PERF_EVENTS`/`HW_PERF_EVENTS` and the A35 PMU (`armv8_cortex_a35`), with perf_event_paranoid 2 (root is not limited); there is no `perf` binary on the panel.
- perf on the panel 2026-11-27 [MÉRT]:
  - Build: `perf` from the kernel tree (7.3.1, `tools/perf`), built in the native arm64 `panelos-kbuild` container. The panel copy is static and without libelf: `NO_LIBELF=1` plus the other `NO_*` options, `LDFLAGS=-static`, about 20 s. It is in `build/perf120/perf-panel` (SHA-256 `bfc1a996c3e0929deab4a87acef441224ebf099d67815ac5b25d8724293dae37`). A second, dynamic copy with libelf reads the profile in the container (`perf-host`, SHA-256 `d7df0c95337601d2468cd44e06a3882a56066dd7360f6f373c46ef34b3d5b2b2`).
  - On the panel it runs from `/tmp/perf` (tmpfs, gone after a reboot). `perf stat` counts cycles and instructions.
  - Recording: `perf record -F 499 -g -p <app>` for 120 s, 39 124 samples. The first 55 s were idle, then from about 57 s tapping and swiping.
  - Main thread: idle about 20 % of a core; while swiping 85-91 %. The wake-word thread (tflite) takes about 12 % of all samples.
  - Main thread while swiping, by library: the app binary (Slint and Skia are linked in) 75 %, kernel 9.8 %, libgallium 7.6 %, libc 7.1 %. When idle: app 60 %, kernel 18 %, libgallium 12 %, libc 10 %.
  - [KÖVETKEZTETÉS] The swipe cost is CPU work inside the app binary itself, not the GPU driver and not the kernel.
  - [NYITOTT] Which functions: the release binary is stripped (`strip = true` in `[profile.release]`), so perf sees only addresses. A build with symbols is needed (`CARGO_PROFILE_RELEASE_STRIP=false`).
- Profile with symbols, 2026-11-27 [MÉRT]:
  - Build: `CARGO_PROFILE_RELEASE_STRIP=false`, offline (`docker run --network none`, `CARGO_NET_OFFLINE=true`).
    - A rebuild of every crate would make skia-bindings fetch its prebuilt binaries from GitHub again. So a local archive is made from the ones already fetched: `/root/nspanel/skia-cache/skia-binaries-<key>.tar.gz` on the `panelos-br` volume, with a `skia-binaries/` top directory. The build is pointed at it with `SKIA_BINARIES_URL=file:///root/nspanel/skia-cache/skia-binaries-{key}.tar.gz`.
    - 26 min 43 s. Binary 152 MB with `.symtab`. Bundle `panelos-ui-sym.squashfs` 101 MB, SHA-256 `95d9d4a9c6a8ad1d88153bdfac8eadabaa5297cfc14e58552b4e3809703ffb9f`.
    - On the panel only for the recording; v4 is back (`3b55a96c…`).
  - Recording: 150 s, 56 376 samples. Swiping and tapping from 10 s to 120 s, with the main thread at 78-89 % of a core.
  - Reading the profile: with `perf-host report --symfs` (the binary at `symfs/opt/panelos-ui/bin/nspanel-app`). The Rust code has no frame pointers, so the call chains are not usable; only self time.
  - Main thread while swiping, self time:
    - by library: app binary 71 % (spread over about 3 400 functions), kernel 8 %, libgallium 6 %, libc 6 %;
    - within the app, the generated UI code (`slint_generatedAppWindow::Inner*`) 32 %;
    - mostly repeaters and conditionals checked or made again: `Repeater::ensure_updated`, `ensure_instantiated` and dropping `Vec<VRc<ItemTree>>` (together about 15 %);
    - atomic reference counts (`__aarch64_ldadd4_acq_rel`, the VRc counts) 10 %;
    - Slint properties and bindings 10 %;
    - Skia 7.6 %;
    - layout 1.3 %, input handling itself 0.4 %.
  - `ensure_instantiated` ran in components of many pages, the off-screen ones among them: `PhotoSky`, `HomeGrid`, `MusicMenu`, `TimersPage`, the alarm and watch settings.
  - [KÖVETKEZTETÉS] Slint visits the whole item tree of all pages on a touch and on a frame, and checks every `if`/`for` repeater in it. The cost grows with the number of pages and elements, not with what changes. On the 120 one core does this in about 20 ms per event.
  - [NYITOTT] Whether the off-screen pages are entered at all (home-slot has `clip: true`, but no `visible:` from `on-view`). Fix candidates: `visible: self.on-view` on the page slots; or pages not made at all while far away. Call chains would need frame pointers (`-C force-frame-pointers=yes`, a full rebuild).
- v5 bundle: off-screen pages hidden, 2026-11-27 [MÉRT]:
  - Change in `app/ui/app.slint`, the page slot (`home-slot`): `visible: i == root.warm-page || (self.x > -root.width && self.x < root.width);`. It is the `on-view` test without the screensaver part, so the pages do not all go blank while the screensaver fades.
  - Build 24 min 21 s, bundle 93 962 240 bytes, SHA-256 `091a6e2ca0cdcf3afd3984764b91010343597aae9b98a8bb36f23bb9c2a974ad`. v4 kept locally as `panelos-ui.squashfs.v4.bak`.
  - Measured as before (`NSPANEL_FRAME_STATS=1`, about 2 min of swiping and tapping). Only the slow lines are logged, so the counts follow how much was tapped:

    | | v3 | v4 | v5 |
    |---|---|---|---|
    | slow loop avg / p90 / max (ms) | 181 / 316 / 435 | 119 / 141 / 266 | 106 / 117 / 293 |
    | events per slow loop | 6.4 | 1.2 | 1.4 |
    | touch down avg (ms) | 22 | 25 | 21 |
    | touch move avg (ms) | 22 | 26 | 23 |
    | touch up avg / max (ms) | 74 / 148 | 78 / 126 | 68 / 142 |
    | slow frame avg / max (ms) | 67 / 285 | 55 / 221 | 52 / 219 |

  - [KÖVETKEZTETÉS] Hiding the off-screen pages gains about 10 % (slow loop 119 → 106 ms, up 78 → 68 ms), a move still costs about 23 ms. So most of the per-event cost is not in the hidden pages; it is in what stays: the visible page(s), the always-present layers over the pager and the root.
  - [NYITOTT] Where the remaining ~20 ms per event and ~70 ms per up go. A profile with call chains (frame pointers) of v5 would tell.
- Profile with call chains (frame pointers), 2026-11-27 [MÉRT]:
  - Build: the v5 source with `RUSTFLAGS=-C force-frame-pointers=yes` (`build_app.sh` appends its own flags to it), `CARGO_PROFILE_RELEASE_STRIP=false`, offline as for the symbol build. 30 min. Binary 153 MB; the prologues set `x29` (checked in `Repeater::ensure_updated`). Bundle `panelos-ui-fp.squashfs` 100 855 808 bytes, SHA-256 `23546d0fad7ab10e4b3a951c1a6174ee736e3b4645585920760b0b81ca960493`. The unstripped binary for reading the profile is in `build/perf120/symfs-fp/`.
  - Recording: `perf record -F 499 --call-graph fp -p <app>` for 150 s, 21 077 samples. The call chains work: on average 44 frames, 14 % of them unresolved (Rust std, Skia and libc have no frame pointers).
  - The first swap attempt stopped the app, then the SSH session ended with no output, before the bundle swap and the start. Done again step by step (separate SSH calls, the init scripts with `</dev/null >/dev/null`), it worked. The app was down for about half a minute.
  - The recording caught no swiping: the main thread stayed at about 20 % of a core all through (the idle level). The tapping came after the 150 s window.
  - Idle, main thread, inclusive: rendering 91 %; inside it `ensure_tree_instantiated` 30 % (once per frame, it walks all instantiated `if`/`for` in the tree and checks their models). Almost all of that runs under the page slots (29 %) and in them the home grid (`HomeGrid`, 22 %), with a `visible:` element in the grid at 12 %. Skia's flush 29 %. Leaves: `Conditional::ensure_updated` 6.9 %, `Repeater::ensure_updated` 5.8 %, atomic reference counts 5.3 %, property updates 3.7 %, spread over many small conditionals (clock, details, music, weather widgets, cells).
  - [KÖVETKEZTETÉS] At rest, each frame spends about 6 ms only in re-checking the conditionals of the visible page. It is the number of `if`/`for` elements on the home grid, not one costly model.
  - [NYITOTT] The cost while swiping and of the up event: needs a recording while tapping. v5 is back on the panel.
- Profile with call chains while swiping, 2026-11-27 [MÉRT]:
  - Same fp bundle, `perf record -F 499 --call-graph fp` with a 10 min window, stopped early with `kill -INT` after the tapping. 58 376 samples. The active part (17-128 s, main thread about 90 % of a core, 49 452 samples) was read with `perf script --tid <main> --time A,B`. The v5 bundle is back on the panel.
  - Main thread while swiping, inclusive:
    - rendering 56.5 %, of it Skia's flush 15.8 %;
    - touch input (`dispatch_touch` → Slint `process_mouse_input`) 36.6 %; the hit test and the delivery to the items (`send_mouse_event_to_item`) only about 3.5 %;
    - `ensure_tree_instantiated` 52.6 % in all: 32.5 % called from `process_mouse_input` (once per touch event), 20.0 % from `draw_contents` (once per frame);
    - timers and animations 2.8 %; the app's own touch code (reading, coalescing, home edit) under 0.5 %.
  - Inside `ensure_tree_instantiated`: the page slots 50.8 %, and in them the home grid (`HomeGrid`) 37.3 %, of it a repeated element in the grid at 21.2 % and the widget cells at 7.6 %; the timers, music and photo-sky pages a few % each. Leaves: atomic reference counts 9.9 %, building `Vec<VRc>` lists of repeater instances 4.8 %, the condition checks of the `if` elements (`Conditional::ensure_updated`) and the `for` checks a few % each. Making new component instances: 3.6 %.
  - Each widget cell of the home grid (`HomeWidget`, `ui/home.slint`) has an `if` for every widget kind (13), and the widgets have more inside; all of them are checked on every walk.
  - [KÖVETKEZTETÉS] The stall per touch event is Slint 1.18.1's `process_mouse_input`, which first walks the whole instantiated item tree (`ensure_tree_instantiated`) to check every `if`/`for`. It costs about 20 ms on the 120 because of the number of conditionals on the home grid. Each frame does the same walk once more. The app's own code is not the cost.
  - [NYITOTT] Fix options: (1) a newer Slint, if it no longer walks the tree on every pointer event or does it cheaper; (2) a patched `i-slint-core` (vendored like the Skia renderer) that skips the walk when no repeater is dirty; (3) fewer conditionals in the home grid (for example the 13 widget `if`s per cell).

### v6: Slint skips unchanged `if`/`for` subtrees (patched i-slint-core)

The swipe profile showed Slint's instantiation walk (`WindowInner::ensure_tree_instantiated`,
before every pointer event and every frame) taking about half of the UI thread; Slint 1.19.1 and
master walk the whole tree the same way. `app/vendor/i-slint-core` (1.18.1, through
`[patch.crates-io]`) lets each `Repeater` and `Conditional` skip the walk of its instances when
nothing it read last time changed (`app/vendor/README.md`).

- `NSPANEL_SLINT_FULLWALK=1` brings back the full walk (to compare, or if something does not appear).
- With `NSPANEL_FRAME_STATS=1` the slow-loop lines end with `if/for subtrees walked N, skipped M`.
- Build: `panelos-ui.squashfs` 93888512 bytes,
  SHA-256 `9c7b8513e41ff491e3e0a0071875a6003cece9459c018efa772a0f4cfd85976c`.
- Measured on the 120 against v5 (`NSPANEL_FRAME_STATS=1`, about 1.5 minutes of swiping and tapping, slow lines only):
  turns of the event loop over 80 ms 2 (v5: 78; avg 86 ms, v5: 106 ms); touch release avg 35 ms, max 48 ms
  (v5: 68 / 142 ms); no touch move over the threshold (v5: 26, avg 23 ms); busiest 5 s while swiping
  46 frames/s, interval p99 72 ms (v5: 35/s, p99 137 ms). The slow loops walked 11–17 `if`/`for`
  subtrees and skipped 105–139.
- Checked by eye while measuring: every element appeared and updated as with v5.

### G8: default boot – PanelOS on every start (misc boot command) [planned, needs consent]

Until now every PanelOS start on the 120 was a one-shot boot (`adb reboot recovery`): the next normal
start runs the stock Android, which rewrites `recovery`, so PanelOS has to be flashed again. The 86 makes
PanelOS the default with `nspanel-bootmode open` (docs/bringup.md, "The recovery slot and the default
boot"). This gate does the same on the 120.

Findings before the gate (2026-11-27, read only):

- [MÉRT] `recovery` (mmcblk0p7) holds exactly the test 23 image: SHA-256 of its first 59 680 768 bytes =
  `19b0a4f2…` = `build/full120/recovery-dev-120.img`.
- [MÉRT] `misc` (mmcblk0p3, 8192 sectors) is all zero; `nspanel-bootmode status` on the panel:
  `default boot: normal (misc command: '')`. The tool is in the image (`/usr/sbin/nspanel-bootmode`, same
  file as the 86) and finds `misc` by its partition name.
- [KÓD] The stock 120 U-Boot (`U-Boot 2017.09 (Feb 10 2026 …)`) has the Rockchip boot-mode code with the
  BCB from `misc`: strings `boot mode: recovery (misc)`, `Load the Boot Control Block (BCB)`,
  `WARNING: Unable to load the BCB.`, next to `recovery (key)`, `(cmd)`, `(env)`, `(usb)`.
  [KÖVETKEZTETÉS] Same mechanism and BCB offset (16 KiB into `misc`) as on the 86, where it is measured.
- [KÖVETKEZTETÉS] `/mnt/persist` is the stock `cache` partition (mmcblk0p10). With the default boot set the
  stock Android no longer starts, so neither `recovery` nor `cache` is touched by it: the GPU bundle and the
  v6 UI bundle stay where they are. No new image is needed for this gate; since test 23 only the app (now in
  the UI bundle) and the GPU defconfig changed, not the kernel, the rootfs or the tools.
- [NYITOTT] Whether `reboot loader` (reboot-mode register) still reaches Loader mode while the `misc`
  command is set (in Rockchip's code the `misc` command may win over the register). The way back does not
  depend on it: L1 over SSH, or the `UBOOT` pad at power-on (G4, the key is checked before the boot mode).

Steps (each one only with the user's consent):

1. **Write the boot command** (`misc` write, over SSH, PanelOS keeps running):
   `p.sh 'nspanel-bootmode open'`, then `p.sh 'nspanel-bootmode status; dd if=/dev/mmcblk0p3 bs=512 skip=32 count=1 2>/dev/null | od -A d -c | head -8'`.
   Pass: `default boot: open system`; `boot-recovery` at offset 0 and `recovery\n` at offset 64 of the
   BCB; the rest of `misc` still zero.
2. **Warm restart** (`p.sh 'sync; reboot'`), optionally with a UART capture (receive only, new file name).
   Pass: SSH answers again, small uptime, `nspanel-bootmode status` = open system, `recovery` SHA-256
   unchanged, `/opt/panelos-web` and `/opt/panelos-ui` mounted, the GPU app runs; on UART
   `boot mode: recovery (misc)`.
3. **Cold start** (the user unplugs the micro-USB for 10 s). Pass: as in step 2.

Way back:

- PanelOS runs: `p.sh 'nspanel-bootmode android'`, then a restart → stock Android, which restores its
  `recovery` (L1). PanelOS is then gone until the next flash.
- PanelOS does not start: `UBOOT` pad to ground at power-on → Loader (G4), `rkdeveloptool wl 32768 misc.img`
  from the backup (G6a, inside the read window), `rd` → stock Android (L2).

#### G8 step 1 result (2026-11-27, with the user's consent)

- [MÉRT] `p.sh 'nspanel-bootmode open'` → `default boot: open system (misc command: boot-recovery)`, rc 0.
- [MÉRT] Read back: `status` = open system; BCB (sector 32 of `misc`) has `boot-recovery` at offset 0 and
  `recovery\n` at offset 64, 22 non-zero bytes in its 2048 bytes (13 + 9, nothing else); sectors 0–31 and
  36–8191 of `misc` still all zero. `recovery` unchanged (SHA-256 `19b0a4f2…`).
- PanelOS keeps running; no restart yet. Next: step 2 (warm restart), with consent.

#### G8 step 2 result (2026-11-27, warm restart, with the user's consent, no UART)

- [MÉRT] `p.sh 'sync; reboot'` at 23:09:18 (Mac time); SSH answered again at 23:09:35 with an uptime of
  10.8 s, so the panel was back in PanelOS about 17 s after the command.
- [MÉRT] After the restart: `nspanel-bootmode status` = open system; `recovery` unchanged (`19b0a4f2…`);
  `/mnt/persist` (ext4), `/opt/panelos-web` and `/opt/panelos-ui` mounted; UI bundle still v6
  (`9c7b8513…`); the app runs on the GPU (libgallium/panfrost mapped, renderD128 open), connected to Home
  Assistant and reloaded its dashboard within 20 s; Wi-Fi up; 43 °C. S41testboot logged nothing (default
  boot = open system, as intended).
- [KÖVETKEZTETÉS] The stock 120 U-Boot honours the `misc` command over the "normal" reboot mode the kernel
  writes. Not seen directly (no UART this time).
- Next: step 3 (cold start, micro-USB unplugged for 10 s), with consent.

#### G8 step 3 result (2026-11-27, cold start)

- The user unplugged the micro-USB for 10 s and plugged it back (reported by the user; pstore is not
  mounted on PanelOS, so a cold start cannot be told from a warm one in the log).
- [MÉRT] SSH answered at 23:13:47 with an uptime of 10.6 s. As in step 2: `nspanel-bootmode status` = open
  system, `recovery` unchanged (`19b0a4f2…`), `/mnt/persist`, `/opt/panelos-web` and `/opt/panelos-ui`
  mounted, UI bundle v6 (`9c7b8513…`), the app on the GPU connected to Home Assistant and reloaded its
  dashboard, Wi-Fi up, 44 °C, no panic or image error in the log.
- **G8 passed:** on the 120 PanelOS now starts on every start, warm or cold; the stock Android no longer
  runs and therefore no longer rewrites `recovery`. L1 (`nspanel-bootmode android`) is still untried.

### First image from `BOARD=120 tools/build_image.sh` (2026-12-05, PanelOS 0.1.0)

- Build: `BOARD=120 tools/build_image.sh` (development image) with the stock resource partition of this panel;
  the stock device tree check passed. `recovery-dev.img` 40 781 824 bytes (SHA-256 `b376f8a4…`): it fits the
  64 MiB recovery partition, not the 32 MiB boot partition of the stock table. Its packing is the one the panel
  has booted since test 22: the boot image header (kernel 18 808 832 bytes, a branch to 0x180000, second stage
  48 640 bytes, load addresses) is the same as that of `19b0a4f2…`. The command line adds `gpt`, `cma=64M`
  and `panelos.id`.
- The build needs `bison`, `flex`, `libssl-dev` and `libelf-dev` for the kernel (as the install guide lists).
- `tools/build_image_120.sh` (the staged build of tests 21–23) is gone: `BOARD=120 tools/build_image.sh`
  replaces it. `tools/build_kernel_120.sh` stays for the test images (`tools/build_test_image_120.sh`).
- Written with the user's consent from the running PanelOS: the image copied to `/tmp`, its SHA-256 checked,
  `dd` to `recovery` (`mmcblk0p7`), read back (`b376f8a4…`, the first 40 781 824 bytes), `reboot`.
- [MÉRT] SSH answered about 30 s after the command. `/etc/panelos-version` 0.1.0; CMA 65 536 kB, about 28 MB
  free with the app running, no `cma … alloc failed` (before: two at every app start, with 32 MiB); touch
  (CHSC5xxx), light sensor (stk3310 driver, STK3A5X variant), Wi-Fi up; the UI from
  `/mnt/persist/panelos-ui.squashfs` (the 0.1.0 GPU bundle), 750 x 1334 scaled by 1.5625; Home Assistant
  session made; first frame 4.8 s after the display was opened. The user checked display and touch by eye.
- `/mnt/data` is not mounted on the 120: its `userdata` partition is the stock Android's, without the
  `panelos-data` label (`S10persist`). Not needed while the 120 has no PanelOS partition table.

### Watchdog and pstore on the 120 (2026-12-05, read only)

- [MÉRT] The SoC watchdog does not run: `WDT_CR` (`0xff1e0000`) reads `0x00000008`, enable bit 0 clear
  (`WDT_TORR` `0x0F`); nothing has `/dev/watchdog` open. On the 86 the chain loader starts it
  (`docs/bringup.md`, Watchdog); the 120 boots without the chain loader, so nothing starts it, and
  `WATCHDOG_HANDLE_BOOT_ENABLED` only feeds a watchdog that already runs.
- [KÖVETKEZTETÉS] A kernel hang on the 120 is not reset: the panel stays frozen until it is powered off.
  `panic=10` still restarts after a panic. Starting the watchdog needs a change (the chain loader on the 120,
  or user space opening `/dev/watchdog`); untested, and a mistake there can reset the panel in a loop.

#### Watchdog started from user space (2026-12-05, with the user's consent)

- [MÉRT] On the running panel: `busybox watchdog -T 20 -t 5 /dev/watchdog` set `WDT_CR` to `0x09` (enabled);
  the panel ran on for a minute. `kill -STOP` of the daemon: the panel stopped answering after 19 s and was
  back in PanelOS 34 s after the command, uptime 0 min; the pstore console ends at the test's own kernel log
  line, with no panic and no restart message (a hardware reset).
- [MÉRT] `S01watchdog stop` (SIGTERM, magic close): `WDT_CR` stays `0x09` (dw-wdt cannot be switched off), the
  kernel feeds it from then on, the panel kept running past 40 s.
- `S01watchdog` (new) starts the daemon at boot on the 120 only (`sonoff,nspanel-pro-120` in the device tree's
  compatible); the 86 keeps the chain loader's watchdog.
- [MÉRT] pstore works: `mount -t pstore pstore /mnt` shows `console-ramoops-0` (the previous boot's console)
  after a warm restart. A cold start (power off) loses it. PanelOS does not mount pstore by itself.
- [MÉRT] Image with `S01watchdog` (`recovery-dev.img` 40 783 872 bytes, SHA-256 `fead97e5…`) written to
  `recovery` (read back equal) and started: `nspanel-watchdog: started` at 9 s, `WDT_CR` `0x09`, the app runs,
  no CMA failure. A normal `reboot` with the watchdog running: back in PanelOS after about 22 s, the
  watchdog started again.
- `S12pstore` (new, development build only): at boot it copies what pstore holds of the previous boot to
  `/mnt/persist/nspanel/pstore/boot-NNNNNN/` (gzip, root only, the last 5 boots), so the end of a boot that the
  watchdog reset can be read. [MÉRT] Run 7 times by hand on the panel: 7 folders made, the oldest 2 removed,
  each 9.5 kB packed (the console log of the boot before); the test folders were removed afterwards.

### AHT20 test boot (2026-12-05, with the user's consent)

- Image with the `i2c-aht` bus and `aosong,aht20` at 0x38 (`recovery-dev.img` 40 777 728 bytes, SHA-256
  `20e33b64…`), written to `recovery`, read back equal, started.
- [MÉRT] `i2c-gpio i2c-aht: using lines 575 (SDA) and 574 (SCL)` (GPIO1_D7, D6), bus `i2c-4`; device `4-0038`
  made but not bound (no hwmon); `i2cget -y 4 0x38`: no acknowledge; `i2cdetect -y -r 4`: no device at any
  address. Both lines idle high. Watchdog, pstore copy and app as before.
- [KÖVETKEZTETÉS] No AHT20 answers on this panel with SDA = GPIO1_D7, SCL = GPIO1_D6 (the stock resource DT's
  order); either it is not fitted (the stock boot DT disables it too) or the lines differ.
- [MÉRT] Swapped lines (test image only, the same kernel and ramdisk with SDA = GPIO1_D6, SCL = GPIO1_D7 in its
  DTB, `recovery-swap.img` SHA-256 `becaae6e…`): `using lines 574 (SDA) and 575 (SCL)`, `i2cdetect` again no
  device at any address, 0x38 no acknowledge.
- [KÖVETKEZTETÉS] No AHT20 is fitted on this 120. The `i2c-aht` node and `CONFIG_I2C_GPIO`/`CONFIG_SENSORS_AHT10`
  are taken out again.
