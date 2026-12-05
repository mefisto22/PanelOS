# Sonoff NSPanel Pro 120: hardware notes

Status: offline analysis only. Nothing in this file has been booted on the
120 hardware yet. Tags: **[measured]** from the running stock system or its
backup, **[stock DT]** read from the panel's own vendor device tree,
**[reversed]** from the stock kernel binary, **[assumption]** not proven.

Unit: firmware `NSPanel120P_4.4.0`, Android 8.1, kernel 4.4.138, `rk3326`
(PX30 family), stock DT model "Rockchip PX30 evb ddr3 board".

## Which stock DT [measured]

"Stock DT" in this file is `rk-kernel.dtb` from the `resource` partition.
The stock system does not boot with that copy: `boot.img` (and
`recovery.img`, the same file) carry their own resource with a DTB that
differs in four properties only: `gpio_i2c@3`, its `aht20@38` and `twi.1`
are `disabled`, and the RK809 `pmic-reset-func` is 0 instead of 1. The
running system's `/sys/firmware/fdt` is that boot DTB plus the usual U-Boot
changes (memory, initrd, display logo/timing, CPU clocks, `bus-apll`
disabled). None of the four differs in a value `tools/check_nspanel120_dtb.py`
looks at; the 120 DTB passes the checker against both copies (measured).

## eMMC layout [measured]

`mmcblk1`, 20 partitions; names from `/dev/block/by-name`, start/size in
512-byte sectors from `/sys/class/block`. Identical to the 86 layout in
docs/hardware.md.

| dev | name | start | sectors |
|---|---|---:|---:|
| p1 | uboot | 16384 | 8192 |
| p2 | trust | 24576 | 8192 |
| p3 | misc | 32768 | 8192 |
| p4 | resource | 40960 | 32768 |
| p5 | kernel | 73728 | 65536 |
| p6 | boot | 139264 | 65536 |
| p7 | recovery | 204800 | 131072 |
| p8 | backup | 335872 | 229376 |
| p9 | security | 565248 | 8192 |
| p10 | cache | 573440 | 786432 |
| p11 | system | 1359872 | 3145728 |
| p12 | metadata | 4505600 | 32768 |
| p13 | vendor | 4538368 | 786432 |
| p14 | oem | 5324800 | 524288 |
| p15 | frp | 5849088 | 1024 |
| p16 | smatek | 5850112 | 32768 |
| p17 | keypart | 5882880 | 512 |
| p18 | STSN | 5883392 | 512 |
| p19 | stback | 5883904 | 2097152 |
| p20 | userdata | 7981056 | 7288799 |

## Display

- Controller: **Jadard JD9365**. [measured] The stock U-Boot reads the panel
  ID over DSI and passes `mipi_id=0x93` on the kernel command line; 0x93 is
  the JD9365 ID1, and the init sequences start with the JD9365 page/password
  commands `E0 00, E1 93, E2 65, E3 F8` and `80 03` (4 lanes).
- 750x1334 portrait, 4 lanes, RGB888, 67 MHz, H 750+20+20+40 = 830,
  V 1334+12+2+8 = 1356, about 59.5 Hz. [stock DT]
- `dsi,flags = 0x803` = video, burst, LPM (4.4 flag bits); EoT packets
  on. [stock DT]
- Reset GPIO3_A0, active low; power `vcc3v3_lcd` (RK809 SWITCH_REG1); all
  panel delays 120 ms. [stock DT]
- `width-mm/height-mm = 72/70` in the stock DT cannot match a 750x1334
  panel (probably copied from the 86); physical size not measured.

### Init sequence selection [reversed]

The stock DT has two sequences. The stock panel driver (prepare, kernel
offsets 0x4470fc..0x447250) does: enable GPIO, reset asserted, reset delay,
reset released, init delay, then `mipi_dsi_dcs_read(0xDA, 1 byte)`:

- ID1 == 0x93 → `panel-init-sequence` (958 bytes, 192 commands,
  sha256 `cc8232a5e681fbe2cfeb4641aa2a78e1a8b438b4dfdee00ff01d6fa3827cc657`)
- anything else → `panel-init-sequence-new` (1254 bytes, 251 commands,
  sha256 `1517b954b9162d5a75c43d8d66a045ecdf0699deb464264bee1e57419685b52e`)
- read error → prepare fails.

The `id-gpios` line (GPIO3_B3) is requested as input in probe but never
read; it reads low on the measured unit. The `mipi_id=` kernel parameter
only feeds a sysfs attribute of the vendor "smatek" driver (0x93 → 0,
0x56 → 1), not the panel driver. On the measured unit (ID 0x93) the first
sequence runs.

Both sequences contain only DCS packets whose type matches their length
(0x05 = 1 byte, 0x15 = 2 bytes, 0x39 = 3+ bytes), so the mainline
`mipi_dsi_dcs_write_seq_multi()` sends the same packets.
`tools/gen_nspanel120_panel_init.py` generates the C code from the stock DTB;
kernel/patches/0003 adds the panel to `panel-jadard-jd9365da-h3.c` with the
same ID selection (read failure: keeps the 0x93 sequence and warns).

## RK809 PMIC [stock DT]

I2C0 0x20, IRQ GPIO0_A7 level low. The stock DT has
`rockchip,system-power-controller`; left out as on the 86 (reboot-mode
flag), not verified on the 120.

| output | stock name | stock voltage | 86 board | mainline 120 DTS |
|---|---|---|---|---|
| DCDC_REG1 | vdd_logic | 0.85-1.35 V | 1.1-1.35 V | 1.1-1.35 V |
| DCDC_REG2 | vdd_arm | 0.85-1.35 V | 0.95-1.35 V | 0.95-1.35 V |
| DCDC_REG3 | vcc_ddr | - | - | - |
| DCDC_REG4 | vcc_3v0 | 3.0 V | 3.0 V | 3.0 V |
| DCDC_REG5 | vcc3v3_sys | 3.3 V | 3.3 V | 3.3 V |
| LDO_REG1 | vcc_1v0 | 1.0 V | 1.0 V | 1.0 V |
| LDO_REG2 | vcc1v8_soc | 1.8 V | 1.8 V | 1.8 V |
| LDO_REG3 | vcc1v0_soc | 1.0 V | 1.0 V | 1.0 V |
| LDO_REG4 | vcc3v0_pmu | 3.0 V | 3.0 V | 3.0 V |
| LDO_REG5 | vccio_sd | 1.8-3.3 V | 1.8-3.3 V | 1.8-3.3 V |
| LDO_REG6 | vcc_sd | 3.3 V | 3.3 V | 3.3 V |
| LDO_REG7 | vcc2v8_dvp | 3.3 V | 3.3 V | 3.3 V |
| LDO_REG8 | vcc1v8_dvp | 1.8 V | 1.8 V | 1.8 V |
| **LDO_REG9** | vdd1v5_dvp | **1.5 V** | **3.0 V** | **1.5 V** |
| **SWITCH_REG1** | **vcc3v3_lcd** | switch | vcc5v0_host | vcc3v3_lcd |
| **SWITCH_REG2** | **vcc5v0_host** | switch | vcc3v3_lcd | vcc5v0_host |

The two variable rails keep the 86 ranges (inside the stock 120 range):
mainline has no DDR frequency scaling, and the 86 board runs with these.
[assumption: safe on the 120 too]

`tools/check_nspanel120_dtb.py NEW_DTB STOCK_DTB` compares every RK809
output (name, voltage range, always-on/boot-on), the panel reset and supply,
the backlight PWM and the Wi-Fi lines with the stock DTB, and fails
otherwise. It fails on the unchanged 86 DTB (LDO9 3.0 V, switches swapped).

`tools/build_kernel_120.sh` builds the kernel Image and the 120 DTB
(nspanel.config + kernel/configs/nspanel-pro-120.config) and runs this check
against rk-kernel.dtb from `STOCK_RESOURCE` (the 120's own resource.img); it
stops on a failed check, also when the resource is from another panel. It
builds no boot image. [measured: v7.3.1 at 79a9076, 0001-0003 apply, Jadard
driver clean with W=1, all checks pass; with an 86 DTB as stock it fails]

## Backlight [stock DT + measured]

`pwm-backlight` on pwm1 (ff200010), 25 us period, linear table 0..255,
default 120. Running stock system: brightness 255 of 255.

## Touch [measured]

Chipsemi CHSC5xxx, I2C1 0x2e, stock compatible `chipsemi,chsc_cap_touch`,
driver `semi_touch`; INT GPIO0_B5 level low, RST GPIO0_B4. Input range
0..750 x 0..1334, 5 slots, no axis swap. The stock driver contains firmware
update code (`semi_touch_update_updfile`, burn mode); mainline has no
driver. The exact part number is not proven.

Protocol [reversed, stock kernel offsets 0x630ad8, 0x631160, 0x633c94]:

- 32-bit register addresses, big endian. Read: one `i2c_transfer` with two
  messages (4-byte address write, then read), at most 512 bytes per
  transfer. Write: one message, address followed by the data.
- Report: 28 bytes at 0x2000002c. Byte 0 event type (0xfc..0xfe are
  status/gesture reports without points), byte 1 bits 3..0 number of points,
  then five points of 5 bytes: x low, y low, size, x/y high nibbles
  (x bits 3..0, y bits 7..4), id (bits 3..0) and event (bits 7..4, 0x4 =
  lift).
- Reset: RST low about 5 ms, then high. 0x20000080 holds the IC
  information/configuration block (read in probe as a presence check).

kernel/patches/0004 adds `drivers/input/touchscreen/chipsemi_chsc5xxx.c`
(written from this protocol, GPL-2.0), the binding
`chipsemi,chsc5xxx.yaml` and the `chipsemi` vendor prefix. Generic
compatible `chipsemi,chsc5xxx`, because the part number is unknown. The
DTS sets `touchscreen-size-x/y = <751>/<1335>` so the reported range is
0..750 x 0..1334 like the stock driver. No firmware update, no gestures,
suspend holds the controller in reset. [measured: builds with W=1 without
warnings, checkpatch clean, dt_binding_check and dtbs_check without
findings for the node; never run on hardware]
`tools/check_nspanel120_dtb.py` also checks that the touch reset and
interrupt lines match the stock node.

## Wi-Fi / Bluetooth

- Realtek RTL8723DS, SDIO `024c:d723`, driver 8723ds. [measured] The
  `wifi_chip_type = "AIC8800"` in the stock DT is wrong for this unit.
- Two lines, both driven high on the running stock system [measured]:
  GPIO0_A2 (pwrseq `reset-gpios`, active low; debugfs label "reset") and
  GPIO3_B2 (`wifi_en`). The 86 board only has GPIO0_A2. Which one is
  WL_REG_ON is not known; the DTS switches both (two chained fixed
  regulators).
- Bluetooth: stock reset GPIO0_C1 (gpio-17, high), wake GPIO0_A1, host wake
  GPIO0_B2; UART1. Not tested.

## Light / proximity [measured]

Sensortek STK3A5X at I2C2 0x46 (`ls_stk3a5x`, `ps_stk3a5x`, polled every
50 ms, `irq_enable = 0`, no interrupt line in the stock DT). The 86 has an
STK3x3x at 0x47.

Stock driver [reversed, sensor_operate structs at image offsets 0x1209110
(ls) and 0x1209340 (ps), init at 0x6401e0 / 0x64210c]:

- Same data and control registers as the STK3310: STATE 0x00, PSCTRL 0x01,
  ALSCTRL 0x02, LEDCTRL 0x03, INT 0x04, WAIT 0x05, FLAG 0x10, PS data
  0x11/0x12, ALS data 0x13/0x14 (2 bytes, big endian), product ID 0x3E,
  revision 0x3F.
- Start-up: WAIT = 0x1F and read back (bus test), software reset (0x80 = 0),
  13-15 ms wait, ID check (accepted PIDs 0x10, 0x20, 0x30, 0x50, 0x60),
  STATE 0x00, PSCTRL 0x33, ALSCTRL 0x12 (ls) or 0x21 (ps), LEDCTRL 0xA0,
  WAIT 0x20, INT 0, then 0x4E = 0x20 (ps only), 0x4F = 0x3F, 0xA0 = 0x10,
  0xAA = 0x64, 0xA1 = 0x7F, 0xDB = 0x01, 0xFA = 0x01, 0xF6 = 0x82. The
  registers from 0x4E up are not publicly documented.
- Both stock drivers set ALSCTRL; which value is active on the running
  stock system depends on the probe order. [open]
- The actual PID of this unit is not known: the boot messages have left the
  kernel log, and reading the chip over I2C was not done (read-only rule).

kernel/patches/0005 adds a `sensortek,stk3a5x` variant to the mainline
`stk3310` IIO driver: register map up to 0xFF, software reset with the
stock wait, the stock PID list, and the stock start-up values above
(ALSCTRL 0x12 from the light driver; gain and integration time remain
settable through IIO). The DTS has `light-sensor@46` without an
interrupt. `tools/check_nspanel120_dtb.py` checks that I2C2 devices only
use addresses the stock DT uses. [measured: builds with W=1 without
warnings, dt_binding_check and dtbs_check without findings; never run on
hardware; lux scaling uses the STK3310 tables and is not calibrated]

## Audio [stock DT + measured]

Stock DT (`rk-kernel.dtb`): `i2s1_2ch` (ff070000) with MCLK, SCLK, LRCK and
SDO on GPIO2_C3, C2, C1, C4; `pdm` (ff0a0000, no interrupt) with clk0m1
(GPIO2_C6), clk1 (GPIO3_C7), sdi0m1 (GPIO2_C5), sdi1..3 (GPIO3_D0..D2); the
RK809 codec subnode with the I2S1 MCLK, `mic-in-differential`,
`pdmdata-out-enable`, `adc-for-loopback`, hp-volume 0, spk-volume 8,
capture-volume 0x14; `rk809-sound` with an I2S link and a PDM link. No
speaker amplifier or mute GPIO anywhere in the stock DT.

Running stock system (read only, no stream opened):

- One card, `rockchip,rk809-codec`: PCM 0 `ff070000.i2s-rk817-hifi`
  (playback and capture), PCM 1 `ff0a0000.pdm-rk817-hifi` (capture only).
- Mixer controls: `Playback Path`, `Capture MIC Path`, `Resume Path`, all
  OFF while idle.
- `/vendor/etc`: `AEC_ch4-2-ch2_1ref.bin` (the same file as on the 86),
  `aispeech_audio_device.xml` (builtin_Mic: Playback Path SPK, Capture MIC
  Path Main Mic), `mixer_paths.xml` (speaker -> SPK, headphones ->
  HP_NO_MIC).

This is the 86 audio setup unchanged, so the DTS takes the 86 nodes: a
`simple-audio-card` "rk809" (RK809 codec on I2S1, speaker on SPKO), the
RK809 MCLK clock and pin, the `mic-in-differential` codec subnode, a PDM
node with the stock values, a `dmic-codec` and a second card "pdm-mics".
As on the 86, PDM data line 0 (GPIO2_C5) is not muxed: mainline reads the
codec's echo reference on that pin as I2S1 SDI (function 1; the stock DT
uses function 2, PDM). All three remaining data lines are muxed because the
microphone line of the 120 is not measured (86: line 1).

`tools/check_nspanel120_dtb.py` now checks that the pins of I2S1, PDM and
the RK809 node are pins the stock DT gives to its own audio and PMIC nodes
(GPIO2_C5 is listed as a function difference), and that no enabled node
muxes GPIO3_C2..C5. Both rules were tested with deliberately wrong DTBs
(another PDM clock pin, a relay pin): the checker fails. [measured:
dtbs_check gives the same single PDM finding as the 86 DTB, `interrupts`
missing; the stock DT has none and the driver uses DMA only. Never run on
hardware]

## Keys [stock DT + measured]

Stock DT:

- `adc-keys` on SARADC channel 2 (SARADC reference `vcc1v8_soc`, RK809
  LDO_REG2), polled every 100 ms, key-up at 1.8 V: ESC 1.31 V, MENU
  0.987 V, HOME 0.624 V, VOLUMEDOWN 0.30 V, VOLUMEUP 17 mV.
- `gpio_keys`, autorepeat, no pinctrl: "GPIO Key 1" GPIO3_B0 KEY_F2,
  "GPIO Key 2" GPIO3_A6 KEY_F3, "GPIO Key 3" GPIO3_A7 KEY_F4, all active
  high.
- The RK809 `pwrkey` subnode is enabled.

Running stock system (read only): input devices `rk8xx_pwrkey` (KEY_POWER),
`adc-keys`, `gpio_keys` (F2..F4); GPIO3_A6, A7, B0 claimed by gpio_keys
and low; SARADC channel 2 at raw 1017 (1.79 V, no key pressed).

The DTS takes both key nodes unchanged and enables the SARADC with the
stock reference. `nspanel-pro-120.config` builds `ROCKCHIP_SARADC` and
`KEYBOARD_ADC` in (the defconfig has them as modules, and modules are never
installed); `build_kernel_120.sh` requires them and `KEYBOARD_GPIO`. The
RK809 power key (`INPUT_RK805_PWRKEY`) stays a module, as on the 86: what
a KEY_POWER event would do in PanelOS has not been looked at.

`tools/check_nspanel120_dtb.py` checks the gpio-keys lines and polarity,
the adc-keys channel and the SARADC reference rail against the stock DT;
tested with a flipped polarity, another channel and another rail (each
fails). [measured: build and dtbs_check without new findings. Never run
on hardware]

Not known: which physical buttons exist and what drives the three GPIO
inputs.

## Temperature / humidity sensors [stock DT + reversed + measured]

The stock kernel has drivers for two: AHT20 ("px30-aht20", at 0x38 on a
bit-banged I2C bus on GPIO1_D6/D7, `gpio_i2c@3`) and CHT8305 ("twi.1" /
"px30-cht_plat", creates `cht8305` at 0x40 on I2C1, exports
`temp1_input`/`humidity1_input`). The DTB the stock system boots with
disables both (see "Which stock DT"); on the running system there is no
I2C bus 3, no `twi.1` device and no `1-0040`, and GPIO1_D6/D7 are
unclaimed (measured). So the stock firmware does not use either sensor.

Measured on a 120 under PanelOS (2026-12-05, read only): GPIO1_D6 and D7
both read high, D6 with its internal pull-down on, so the bit-banged bus has
external pull-ups. I2C1 0x40 does not answer (registers 0xFE/0xFF: no
acknowledge): no CHT8305. Two test boots with the stock resource DT's
bit-banged bus (`i2c-gpio`, 2 us) found no device at any address, with
SDA = GPIO1_D7 / SCL = GPIO1_D6 (the stock order) and with the lines
swapped (docs/restore-120.md): no AHT20 on this panel either. Neither sensor
is in the 120 DTS.

## GPIOs on the running stock system [measured, read only]

From `/sys/kernel/debug/gpio`:

| gpio | pin | label | state |
|---|---|---|---|
| 2 | GPIO0_A2 | reset (Wi-Fi) | out hi |
| 17 | GPIO0_C1 | bt_default_reset | out hi |
| 96 | GPIO3_A0 | reset (panel) | out hi |
| 100 | GPIO3_A4 | sysfs | out lo |
| 102-104 | GPIO3_A6, A7, B0 | GPIO Key 2, 3, 1 | in lo |
| 106 | GPIO3_B2 | wifi_en | out hi |
| 107 | GPIO3_B3 | id (panel) | in lo |
| 114-117 | GPIO3_C2..C5 | relay1..4 pin | out lo |

GPIO3_A4 is exported to user space by some stock component, purpose
unknown.

## Relay outputs GPIO3_C2..C5 [stock DT + reversed + measured]

Stock DT node `st-relay-timer` ("px30-timer-ch2") with `relay1-gpio` ..
`relay4-gpio` = GPIO3_C2..C5, active high. The stock kernel driver
(`st_relay`):

- requests each line as an output at the inactive level;
- reads `ralaysave=r1,r2,r3,r4,mode` from the kernel command line. Without
  it, all four go low. With it, `mode` 1 sets all four high, `mode` 2 sets
  the saved r1..r4, any other value sets all four low;
- exposes `/sys/class/st_relay/relay1..4` and `mode` (0..2). After a
  change a work item reads the four lines back and writes r1..r4 and mode
  to Rockchip vendor storage item 11 (5 bytes).

The stock U-Boot has matching strings ("relayN gpio request", "save read,
relay1 = ...", "ralaysave=%1d,%1d,%1d,%1d,%1d"). So it very probably reads
item 11, sets the lines before the kernel starts and builds the command
line argument [assumption, from strings only].

Running stock system (measured): `ralaysave=0,0,0,0,2` on the command line
(mode 2, "keep the last state", all four off); the four lines are held by
`relay1..4 pin` as outputs, low. The sysfs attributes are mode 0666, so any
stock app can switch the outputs.

The display board's header to the wall part carries `RL1`..`RL4` (G3
photos), so the relays are in the wall part; what they switch is not known.
Mainline:
the DTS only names the lines (`gpio-line-names` on `&gpio3`, also the key
inputs, the panel reset and ID and the Wi-Fi enable). Nothing requests or
drives them, so they keep the level U-Boot leaves [assumption: the
Rockchip GPIO driver does not reset an unrequested output at probe; to be
confirmed on the first test boot]. The checker fails on any use of
GPIO3_C2..C5: as a GPIO, as a `gpio-hog`, or in the pinctrl of an enabled
node (each case tested with a wrong DTB). Nothing in the 120 port writes vendor
storage, so the relay state saved by the stock firmware stays as it is.

Measured under PanelOS (2026-12-05, nothing connected to the relays): after
boot the four lines are inputs (GPIO3 `SWPORTA_DDR` 0xff270004 bits 18..21
clear), low. `nspanel-relay` (`buildroot/board/nspanel/src/nspanel-relay.c`,
in `/usr/sbin`) finds the lines by name (`relay1`..`relay4`) and drives them
through the GPIO character device:

    nspanel-relay status          # relay1: off ... (reads "as is")
    nspanel-relay 1 on            # GPIO3_C2 high
    nspanel-relay 1 off

Each line followed the command on the pin (`EXT_PORTA` bit 18..21) and kept
its level after the tool exited (the line is released, the output stays);
afterwards the four lines are outputs, low. Not measured: whether the relays
in the wall part switch (nothing connected, no click checked). A restart
leaves them to U-Boot again; nothing restores a state.

## Board, connectors and test pads [photos, G3]

From the user's photos of the opened display unit (2026-11-21). Positions
and labels are read from the silkscreen; no continuity was measured.

- Board marking `NSPANEL PRO 120-V1.2`, date 2024-09-27. RK809-5A PMIC.
- Micro-USB connector labelled `USB`.
- Pad group `GND` / `RST` / `UBOOT` and pad group `VCC` / `DM` / `DP`.
  `DM`/`DP` are the USB data lines, `VCC` the USB supply [assumption, from
  the names]. `UBOOT` is the download key, the line that the stock DT reads
  as "volume up" on SARADC channel 2 (measured in G3b, below). `RST` is a reset input
  [assumption].
- UART pads `GND` / `RX2` / `TX2`: UART2, the stock console (1 500 000
  baud, 3.3 V levels) [assumption for the level].
- Header to the wall part labelled `RL4` `5V` / `RL1` `5V` / `RL2` `GND` /
  `RL3` `GND`: the four relay lines leave the display board, and the board
  is supplied with 5 V through the same header [assumption from the
  labels]. The relays therefore sit in the wall part, not on this board.
- `SPK` connector with the speaker wired to it.
- Zigbee module `SM-044 V1.1`, ambient-light window, TP/LCD connector,
  pads `D0` / `GND`.

Measured in G3b (docs/restore-120.md): the board starts the stock Android
from the micro-USB supply alone, and shorting `UBOOT` to `GND` pulls SARADC
channel 2 from about 1018 to 8 (14 mV): `UBOOT` is the "volume up" /
download key. Not measured: the voltage on the header's `5V` pins in
operation.

## Open

- Physical recovery path (MaskROM / loader mode) on the 120: plan and
  gates in docs/restore-120.md.
- Touch driver on hardware (orientation, ID range, whether the 5 ms reset
  and 100 ms boot wait are enough), panel size.
- Relays (in the wall part, lines `RL1`..`RL4` on the header): what they
  switch, whether the outputs keep the
  U-Boot level through the mainline boot; a user-space control (and
  whether to keep the stock vendor-storage save) is a later decision.
- Keys on hardware: which buttons exist and pull SARADC channel 2 down,
  what drives GPIO3_A6, A7 and B0.
- AHT20 / CHT8305: fitted or not.
- Audio on hardware: speaker really on SPK (not HP), which PDM data line
  carries the microphones, the echo reference on I2S1 SDI, speaker volume
  limits.
- STK3A5X on hardware: PID, whether the STK3310 gain/integration tables
  fit, lux calibration, proximity interrupt line (if any).
- None of the above booted.
