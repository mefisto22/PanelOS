#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""
Safety gate for the NSPanel Pro 120 board DTB: compares the mainline DTB
built from kernel/dts/px30-sonoff-nspanel-pro-120.dts against the panel's own
stock DTB (rk-kernel.dtb from its resource partition) and fails on anything
that could put a wrong voltage on a rail or drive the wrong pin.

Checks:
  - every RK809 regulator: same regulator-name as the stock rail on the same
    PMIC output; voltage range inside the stock range; fixed stock voltages
    kept exactly; always-on / boot-on not dropped
  - no "rockchip,system-power-controller" unless --allow-spc
  - panel: 4 lanes in the stock DT, reset on GPIO3_A0, supply = the
    SWITCH_REG1 rail of the stock DT
  - backlight on the same PWM controller and period as stock
  - Wi-Fi lines GPIO0_A2 and GPIO3_B2 as in the stock DT
  - audio: the pins of I2S1, PDM and the RK809 codec clock are pins the
    stock DT gives to its own audio nodes (function differences listed)
  - keys: gpio-keys on the stock lines with the stock polarity; adc-keys on
    the stock SARADC channel; SARADC reference = the stock rail
  - none of GPIO3_C2..C5 (stock "relay" outputs) used: not as a GPIO, not
    as a gpio-hog, not in the pinctrl of an enabled node

Usage: check_nspanel120_dtb.py NEW_DTB STOCK_DTB [--allow-spc]
Reads both files only. Exit status 0 = all checks passed.
"""
import struct
import sys


def parse(path):
    """Return {node_path: {prop: bytes}} and {phandle: node_path}."""
    blob = open(path, "rb").read()
    magic, _t, off_struct, off_strings = struct.unpack(">IIII", blob[:16])
    if magic != 0xD00DFEED:
        raise SystemExit("%s: not a DTB" % path)
    strings = blob[off_strings:]
    nodes, stack, i = {}, [], off_struct
    while True:
        (tag,) = struct.unpack(">I", blob[i:i + 4])
        i += 4
        if tag == 1:
            end = blob.index(b"\0", i)
            stack.append(blob[i:end].decode())
            nodes["/".join(stack) or "/"] = {}
            i = (end + 4) & ~3
        elif tag == 2:
            stack.pop()
        elif tag == 3:
            ln, no = struct.unpack(">II", blob[i:i + 8])
            i += 8
            name = strings[no:strings.index(b"\0", no)].decode()
            nodes["/".join(stack) or "/"][name] = blob[i:i + ln]
            i = (i + ln + 3) & ~3
        elif tag == 4:
            continue
        elif tag == 9:
            break
    phandles = {}
    for p, props in nodes.items():
        if "phandle" in props:
            phandles[struct.unpack(">I", props["phandle"])[0]] = p
    return nodes, phandles


def u32s(v):
    return list(struct.unpack(">%dI" % (len(v) // 4), v))


def s(v):
    return v.rstrip(b"\0").decode()


def find(nodes, suffix):
    hits = [p for p in nodes if p.endswith(suffix)]
    if len(hits) != 1:
        raise SystemExit("expected one node ending in %s, found %s" % (suffix, hits))
    return hits[0]


GPIO_BANKS = {"ff040000": "gpio0", "ff250000": "gpio1", "ff260000": "gpio2", "ff270000": "gpio3"}


def gpio_ref(nodes, phandles, prop):
    """(bank name, pin) of a <&gpioN pin flags> property, by unit address."""
    if not prop or len(prop) < 8:
        return None
    ph, pin = u32s(prop)[:2]
    if ph not in phandles:
        return None
    addr = phandles[ph].split("/")[-1].partition("@")[2]
    return GPIO_BANKS.get(addr, phandles[ph]), pin


ERRORS = []


def check(cond, msg):
    print(("ok    " if cond else "FAIL  ") + msg)
    if not cond:
        ERRORS.append(msg)


def pins(nodes, phandles, path):
    """{(bank, pin): func} from the pinctrl-0 groups of a node."""
    out = {}
    for ph in u32s(nodes[path].get("pinctrl-0", b"")):
        grp = phandles.get(ph)
        if grp is None:
            continue
        v = u32s(nodes[grp].get("rockchip,pins", b""))
        for i in range(0, len(v) - 3, 4):
            out[(v[i], v[i + 1])] = v[i + 2]
    return out


def pin_name(bp):
    return "GPIO%d_%s%d" % (bp[0], "ABCD"[bp[1] // 8], bp[1] % 8)


def enabled(props):
    return s(props.get("status", b"okay")) in ("okay", "ok")


def regulators(nodes, pmic):
    out = {}
    base = pmic + "/regulators/"
    for p, props in nodes.items():
        if p.startswith(base) and p.count("/") == base.count("/"):
            out[p[len(base):]] = props
    return out


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    new, new_ph = parse(sys.argv[1])
    old, old_ph = parse(sys.argv[2])

    new_pmic = find(new, "/pmic@20")
    old_pmic = find(old, "/pmic@20")
    check("rockchip,system-power-controller" not in new[new_pmic] or "--allow-spc" in sys.argv,
          "no rockchip,system-power-controller on the RK809")

    nr, orr = regulators(new, new_pmic), regulators(old, old_pmic)
    check(set(nr) == set(orr), "same RK809 outputs as stock: %s" % sorted(orr))
    for out in sorted(orr):
        if out not in nr:
            continue
        o, n = orr[out], nr[out]
        check(s(n["regulator-name"]) == s(o["regulator-name"]),
              "%s named %s (stock %s)" % (out, s(n["regulator-name"]), s(o["regulator-name"])))
        if "regulator-min-microvolt" in o:
            omin = u32s(o["regulator-min-microvolt"])[0]
            omax = u32s(o["regulator-max-microvolt"])[0]
            nmin = u32s(n["regulator-min-microvolt"])[0] if "regulator-min-microvolt" in n else None
            nmax = u32s(n["regulator-max-microvolt"])[0] if "regulator-max-microvolt" in n else None
            check(nmin is not None and nmax is not None and omin <= nmin <= nmax <= omax,
                  "%s %s-%s uV inside stock %d-%d uV" % (out, nmin, nmax, omin, omax))
            if omin == omax:
                check(nmin == nmax == omin, "%s fixed at stock %d uV" % (out, omin))
        else:
            check("regulator-min-microvolt" not in n, "%s: no voltage set (none in stock)" % out)
        for flag in ("regulator-always-on", "regulator-boot-on"):
            if flag in o:
                check(flag in n, "%s keeps %s" % (out, flag))

    # Panel
    new_panel = find(new, "/dsi@ff450000/panel@0")
    old_panel = find(old, "/dsi@ff450000/panel@0")
    check(u32s(old[old_panel]["dsi,lanes"])[0] == 4, "stock panel has 4 lanes")
    check(gpio_ref(new, new_ph, new[new_panel].get("reset-gpios")) == ("gpio3", 0) ==
          gpio_ref(old, old_ph, old[old_panel].get("reset-gpios")), "panel reset on GPIO3_A0 as stock")
    lcd_stock = old_ph[u32s(old[old_panel]["power-supply"])[0]].split("/")[-1]
    for sup in ("vdd-supply", "vccio-supply"):
        if sup not in new[new_panel]:
            check(False, "panel has %s" % sup)
            continue
        rail = new_ph[u32s(new[new_panel][sup])[0]].split("/")[-1]
        check(rail == lcd_stock == "SWITCH_REG1", "panel %s on %s (stock %s)" % (sup, rail, lcd_stock))

    # Backlight
    nb, ob = find(new, "/backlight"), find(old, "/backlight")
    npwm, opwm = u32s(new[nb]["pwms"]), u32s(old[ob]["pwms"])
    check(new_ph[npwm[0]].split("/")[-1] == old_ph[opwm[0]].split("/")[-1] and npwm[2] == opwm[2],
          "backlight on %s, period %d ns as stock" % (new_ph[npwm[0]].split("/")[-1], npwm[2]))

    # Wi-Fi lines
    pwrseq = "/sdio-pwrseq"
    stock_lines = {gpio_ref(old, old_ph, old[pwrseq]["reset-gpios"]),
                   gpio_ref(old, old_ph, old[pwrseq]["wifi_en-gpios"])}
    new_lines = {gpio_ref(new, new_ph, new[p]["gpio"]) for p in new
                 if p.split("/")[-1] in ("regulator-vcc-wl", "regulator-vcc-wl-en")}
    check(new_lines == stock_lines == {("gpio0", 2), ("gpio3", 10)},
          "Wi-Fi enable lines %s as stock %s" % (sorted(new_lines), sorted(stock_lines)))

    # Touch controller on I2C1 0x2e: same reset and interrupt lines as stock
    def i2c1_dev(nodes):
        hits = [p for p in nodes if "/i2c@ff190000/" in p and p.endswith("@2e")]
        return hits[0] if len(hits) == 1 else None
    nt, ot = i2c1_dev(new), i2c1_dev(old)
    if nt is None:
        check(True, "no touch node at I2C1 0x2e (nothing to compare)")
    else:
        check(ot is not None, "stock DT has a device at I2C1 0x2e")
        if ot is not None:
            o_rst = gpio_ref(old, old_ph, old[ot].get("chipsemi,rst-gpio"))
            o_int = gpio_ref(old, old_ph, old[ot].get("chipsemi,int-gpio"))
            n_rst = gpio_ref(new, new_ph, new[nt].get("reset-gpios"))
            irq = u32s(new[nt].get("interrupts", b""))
            par = new[nt].get("interrupt-parent")
            n_int = None
            if irq and par:
                addr = new_ph.get(u32s(par)[0], "").split("/")[-1].partition("@")[2]
                n_int = (GPIO_BANKS.get(addr), irq[0])
            check(n_rst == o_rst == ("gpio0", 12),
                  "touch reset %s as stock %s" % (n_rst, o_rst))
            check(n_int == o_int == ("gpio0", 13),
                  "touch interrupt %s as stock %s" % (n_int, o_int))

    # Light sensor on I2C2: only at an address the stock DT uses
    nl = sorted(p.split("@")[-1] for p in new if "/i2c@ff1a0000/" in p and "@" in p.split("/")[-1])
    ol = sorted(p.split("@")[-1] for p in old if "/i2c@ff1a0000/" in p and "@" in p.split("/")[-1])
    check(set(nl) <= set(ol), "I2C2 devices %s at stock addresses %s" % (nl, ol))

    # Audio pins: only pins the stock DT gives to its audio nodes
    new_audio, old_audio = {}, {}
    for suffix in ("/i2s@ff070000", "/pdm@ff0a0000", "/pmic@20", "/pmic@20/codec"):
        n = [p for p in new if p.endswith(suffix)]
        o = [p for p in old if p.endswith(suffix)]
        if n and enabled(new[n[0]]):
            new_audio.update(pins(new, new_ph, n[0]))
        if o and enabled(old[o[0]]):
            old_audio.update(pins(old, old_ph, o[0]))
    extra = sorted(pin_name(bp) for bp in set(new_audio) - set(old_audio))
    check(not extra, "audio and PMIC pins are stock audio/PMIC pins (extra: %s)" % extra)
    for bp in sorted(set(new_audio) & set(old_audio)):
        if new_audio[bp] != old_audio[bp]:
            print("note  %s function %d, stock %d" % (pin_name(bp), new_audio[bp], old_audio[bp]))

    # Keys
    def key_lines(nodes, phandles, parent):
        out = set()
        for p, props in nodes.items():
            if p.startswith(parent + "/") and "gpios" in props:
                ref = gpio_ref(nodes, phandles, props["gpios"])
                out.add((ref, u32s(props["gpios"])[2]) if ref else None)
        return out
    ng = [p for p in new if p.split("/")[-1] == "gpio-keys"]
    og = [p for p in old if p.split("/")[-1] in ("gpio-keys", "gpio_keys")]
    if ng:
        nl_ = key_lines(new, new_ph, ng[0])
        ol_ = key_lines(old, old_ph, og[0]) if og else set()
        check(nl_ == ol_ and None not in nl_, "gpio-keys lines and flags %s as stock %s" % (sorted(nl_), sorted(ol_)))
    na = [p for p in new if p.split("/")[-1] == "adc-keys"]
    oa = [p for p in old if p.split("/")[-1] == "adc-keys"]
    if na:
        nch, och = u32s(new[na[0]]["io-channels"]), u32s(old[oa[0]]["io-channels"]) if oa else [0, -1]
        check(nch[1] == och[1], "adc-keys on SARADC channel %d as stock %d" % (nch[1], och[1]))
    ns = find(new, "/saradc@ff288000")
    if enabled(new[ns]):
        os_ = find(old, "/saradc@ff288000")
        nv = new_ph.get(u32s(new[ns].get("vref-supply", b"\0\0\0\0"))[0])
        ov = old_ph.get(u32s(old[os_].get("vref-supply", b"\0\0\0\0"))[0])
        nn = s(new[nv]["regulator-name"]) if nv else None
        on = s(old[ov]["regulator-name"]) if ov else None
        check(nn is not None and nn == on, "SARADC reference %s as stock %s" % (nn, on))

    # Nothing on the stock relay outputs (GPIO3_C2..C5 = gpio3 pins 18..21)
    relay = {("gpio3", p) for p in range(18, 22)}
    muxed = set()
    for p, props in new.items():
        if "pinctrl-0" in props and enabled(props):
            muxed |= {("gpio%d" % b, n) for b, n in pins(new, new_ph, p)}
    check(not (muxed & relay), "GPIO3_C2..C5 in no pinctrl of an enabled node")
    used = set()
    for p, props in new.items():
        for k, v in props.items():
            if (k.endswith("-gpios") or k == "gpio" or k == "gpios") and len(v) >= 8:
                ref = gpio_ref(new, new_ph, v)
                if ref and ref[0] in GPIO_BANKS.values():
                    used.add(ref)
    check(not (used & relay), "GPIO3_C2..C5 not used (stock relay outputs)")
    hogs = set()
    for p, props in new.items():
        if "gpio-hog" in props and "gpios" in props:
            bank = p.split("/")[-2].partition("@")[2]
            hogs.add((GPIO_BANKS.get(bank), u32s(props["gpios"])[0]))
    check(not (hogs & relay), "no gpio-hog on GPIO3_C2..C5")

    print("\n%d check(s) failed" % len(ERRORS) if ERRORS else "\nall checks passed")
    sys.exit(1 if ERRORS else 0)


if __name__ == "__main__":
    main()
