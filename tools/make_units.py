#!/usr/bin/env python3
"""Which trains can the card be offered to? Read from unpacked factory firmware, nothing guessed.

    python3 -I tools/make_units.py --tools DIR UNPACKED GOLF [--write]

UNPACKED: one folder per firmware (<TRAIN>_MU<nnnn>/ with pkg/, info.txt), GOLF: the name of the folder of the
car-tested train. --tools: the folder with qnx6.py, qnx_ifs.py and lzoz.py (mib-cluster-map's tools/).
Firmware stays outside this repository; only names, sizes, addresses and ports are written.

A train is taken only when ALL of these hold:
  usb        its USB system's own driver has the car-tested train's code and data, byte for byte: the interface
             our driver uses is then the same one. It is in the boot image, or in /mnt/app (four trains, whose boot
             image has an older one too that their start script leaves alone: read 2026-12-27)
  btstack    every function is found in exactly one place (btstack_find.py), and the car's own address too
  hotspot    start-ap.sh is the same file, uaputl and the settings tool are there, the interface is uap0,
             the car's own Wi-Fi is mlan0
  firewall   the factory rules let a phone on the hotspot reach the port we listen on (7501, or else 49152)
  phone      the unit has the Android Auto program, and smartphone_integrator watches /dev/io-usb/io-usb
With --write: card/units/<train>.conf for each (TESTED=no), btstacks_auto.h, and unit_known.h: what wlaa_unit.c asks the
same questions with, on a unit whose firmware we don't have. A .conf with TESTED=yes is kept.
With --unit-tool PROGRAM (wlaa_unit.c built for this computer with -DWLAA_TEST): every firmware is laid out as on a unit, and
the program has to say the same as this script for each: the same yes or no, reasons, and facts.
"""
import argparse
import glob
import hashlib
import os
import re
import struct
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import btstack_find as bf  # noqa: E402

USB_DRIVER = "devu-tegra3-ehci-arc.so"
ADDRESS_AT = 0x1b4c            # the car's own Bluetooth address inside the exported record "bt" (btstacks.h: own)


# CarPlay's picture on the main screen: width, height, and the same in mm, as the train's own menu software hands
# them to the factory CarPlay (carplay.target.ASLHandler.sendStartService). iOS draws larger on a "smaller" screen.
# Newer trains: mm = pixels * 0.1631 (9.2" screen) or * 0.2178 (8"), cut to whole mm; older ones: 174 x 105, fixed.
# The menu software knows a 6.5" screen too (0.177); which one a car has is only seen in the car.
PICTURE = {}
for size, trains in {
    (1264, 640, 206, 104): "CN_VW48X_P0841 CN_VW48X_P1102 ER_SKG13_P4518 ER_SKG13_P4526 ER_VWG13_K4525 ER_VWG13_P4521 "
                          "US_VWG13_P3659",
    (800, 480, 174, 104): "ER_SEG11_K4522 ER_SEG11_P4193 ER_SEG11_P4517 ER_SEG11_P4708 ER_SEG11_P4709",
    (800, 480, 174, 105): "CN_VW48X_P0627 ER_SEG11_P3302 ER_SKG11_K3333 ER_SKG11_K3343 ER_VWG11_K3332 ER_VWG11_K3342 "
                          "ER_VWG11_P3301",
}.items():
    for name in trains.split():
        PICTURE["MHI2_" + name] = size


# Audi and Porsche: size, place on the screen (x, y) and mm, from each menu's own EvoTMConfiguration or TerminalModeConfigurationImpl
# (the firmware index, ports/screens.tsv). K1006, K3324 and K5512 have the same class, byte for byte, as K3663, K3341 and P5107.
# By car, and a card cannot tell: an R8 has y 95, a Bentley 174 x 104 mm, a right-hand drive Porsche of the POG24 kind x 506.
# K3331 names no mm: those of P5099, the same car with the same picture.
OWN = {}
for size, trains in {
    (1024, 480, 188, 88, 0, 0): "CN_AUG22_K0730 ER_AU276_P5088 ER_AUG22_K3344 ER_AUG22_K3346 ER_AUG22_P3241 US_AU276_P5083 US_AUG22_K3345 US_AUG22_K3347",
    (1024, 480, 152, 91, 0, 0): "US_AU62X_K2569 US_AU62X_K2588",
    (800, 480, 152, 91, 0, 0): "ER_AU37X_P4203 ER_AU37X_P5089 US_AU37X_K5512 US_AU37X_P4219 US_AU37X_P5107 ER_AU57X_K2570 ER_AU57X_K2589 "
                               "CN_POG11_K0816 ER_POG11_K4185 ER_POG11_K5126 US_POG11_K5186",
    (780, 468, 174, 105, 20, 5): "CN_AU57X_K1006 ER_AU57X_K3663 ER_AU57X_P3634 US_AU57X_K3324 US_AU57X_K3341",
    (720, 360, 145, 73, 360, 105): "ER_AU43X_P5098 ER_AU62X_K3331 ER_AU62X_P5099 US_AU43X_P5124 US_AU43X_P5180 US_AU62X_P5125 US_AU62X_P5181",
    (800, 480, 162, 97, 134, 55): "ER_POG24_K4196 ER_POG24_K4224 ER_POG24_K5137 US_POG24_K5136",
}.items():
    for name in trains.split():
        OWN["MHI2_" + name] = size


# One firmware under two names: every file of the two update packages is the same (compared 2026-12-29). The second name
# gets the first one's facts.
OTHER_NAMES = {"MHI2_ER_AUG22_K3346": ["MHI2_ER_AUG22_K3344"]}


# CarPlay's menu part (menu/): which build fits. The ports are ours on every train (card/cp/ports.sh); the
# class it replaces and the 20 it relies on were compared in all 19 trains that have them (menu/README.md).
MENU = {}
for build, trains in {
    "eu": "CN_VW48X_P0841 CN_VW48X_P1102 ER_SEG11_K4522 ER_SEG11_P4193 ER_SEG11_P4517 ER_SEG11_P4708 ER_SEG11_P4709 ER_SKG13_P4518 "
          "ER_SKG13_P4526 ER_VWG13_K4525 ER_VWG13_P4521",
    "us": "US_VWG13_P3659",
    "old": "CN_VW48X_P0627 ER_SEG11_P3302 ER_SKG11_K3333 ER_SKG11_K3343 ER_VWG11_K3332 ER_VWG11_K3342 ER_VWG11_P3301",
}.items():
    for name in trains.split():
        MENU["MHI2_" + name] = build


def menu(train, port, lsd):
    if train in OWN:       # our own part (part/): it replaces no class, so the size of lsd.jxe says nothing
        return "CP_MENU=own\n"
    if train not in MENU:
        return ""
    assert lsd, "%s: size of lsd.jxe not found" % train
    return "CP_MENU=%s\nLSD_SIZE=%d\n" % (MENU[train], lsd)


def picture(train):
    if train in OWN:
        return ("CP_WIDTH=%d\nCP_HEIGHT=%d\nCP_WIDTH_MM=%d\nCP_HEIGHT_MM=%d\nCP_X=%d\nCP_Y=%d\n" % OWN[train]
                + ("CP_TOUCH=yes\n" if "_POG" in train else ""))
    if train not in PICTURE:
        return ""
    return "CP_WIDTH=%d\nCP_HEIGHT=%d\nCP_WIDTH_MM=%d\nCP_HEIGHT_MM=%d\n" % PICTURE[train]


def headers(d):
    ph, = struct.unpack_from("<I", d, 28)
    n, = struct.unpack_from("<H", d, 44)
    return ph, [struct.unpack_from("<8I", d, ph + 32 * i) for i in range(n)]


def exported(d, want):
    _, seg = headers(d)
    def off(a):
        return next(a - s[2] + s[1] for s in seg if s[0] == 1 and s[2] <= a < s[2] + s[4])
    dyn = next(s for s in seg if s[0] == 2)
    tag = {}
    for q in range(dyn[1], dyn[1] + dyn[4], 8):
        t, v = struct.unpack_from("<iI", d, q)
        if t == 0:
            break
        tag.setdefault(t, v)
    count, = struct.unpack_from("<I", d, off(tag[4]) + 4)
    for i in range(1, count):
        nm, v, _, _, _, sx = struct.unpack_from("<IIIBBH", d, off(tag[6]) + 16 * i)
        o = off(tag[5]) + nm
        if sx and d[o:d.index(b"\0", o)] == want:
            return v
    return 0


def loaded(d):
    """SHA-1 of what is loaded of a program: address, sizes, flags and bytes of every part, without the file's headers."""
    ph, seg = headers(d)
    h = hashlib.sha1()
    for t, off, va, _, fsz, msz, fl, _ in seg:
        if t == 1:
            h.update(struct.pack("<4I", va, fsz, msz, fl) + d[max(off, ph + 32 * len(seg)):off + fsz])
    return h.digest()


def movw(w):
    return (w & 0x0ff00000) == 0x03000000 and (w >> 4 & 0xf000 | w & 0xfff)


def address_user(words):
    """The function that compares a phone's address with the car's own: 16 instructions from its start, for every
    place that uses ADDRESS_AT. The known build has one."""
    at = [i for i, w in enumerate(words) if movw(w) == ADDRESS_AT and (w & 0x0ff00000) == 0x03000000]
    return [tuple(bf.shape(w) if k != i else w for k, w in enumerate(words[i - 5:i + 11], i - 5)) for i in at]


def first(t, pattern):
    return sorted(p for p in glob.glob(t + "/pkg/**/" + pattern, recursive=True) if os.path.isfile(p))


def facts(job):
    t, tools, work, trees = job

    def lay(path, data):
        if trees and data is not None:
            p = os.path.join(trees, os.path.basename(t), path.lstrip("/"))
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, "wb").write(data)
    sys.path.insert(0, tools)
    import qnx6
    import qnx_ifs
    r = {"dir": os.path.basename(t)}
    m = re.search(r"^train\s+(\S+)", open(t + "/info.txt").read(), re.M)
    r["train"] = re.sub(r"_[0-9]$", "", m.group(1).upper()) if m else ""
    st = sorted(glob.glob(t + "/*/stage2.ifs"))
    if st:
        i = qnx_ifs.Ifs(open(st[-1], "rb").read())
        for e in i.entries:
            b = e[0].rsplit("/", 1)[-1]
            if b == "io-usb" and (e[1] & 0o170000) == 0o100000:
                r["iousb"] = len(i.read(e[0]))
            elif b == USB_DRIVER and (e[1] & 0o170000) == 0o100000:
                r["driver"] = loaded(i.read(e[0]))
            elif b == "lsd.jxe" and (e[1] & 0o170000) == 0o100000:
                r["lsd"] = len(i.read(e[0]))
            if (b == "io-usb" or re.match(r"devu-.*\.so$", b)) and (e[1] & 0o170000) == 0o100000:
                lay(e[0], i.read(e[0]))
    apps = first(t, "app.img")
    if apps:
        fs = qnx6.Qnx6(apps[-1])
        for key, p in (("btstack", "/eso/bin/apps/btstack"), ("startap", "/eso/telephone/start-ap.sh"), ("gal", "/eso/bin/apps/gal"),
                       ("uaputl", "/armle/sbin/uaputl"), ("pc", "/eso/bin/apps/pc"), ("cm", "/eso/bin/apps/connectionmanager")):
            try:
                d = fs.read(p)
            except Exception:
                d = None
            if not d:
                continue
            lay("/mnt/app" + p, d if key in ("btstack", "startap") else b"x")
            if key == "btstack":
                r["bt_file"] = os.path.join(work, r["dir"])
                open(r["bt_file"], "wb").write(d)
                r["btstack"], r["bt_id"] = len(d), hashlib.sha256(d).hexdigest()
            elif key == "startap":
                r[key], r["startap_sha1"] = hashlib.sha256(d).hexdigest(), hashlib.sha1(d).digest()
            elif key == "cm":       # the hotspot setting 0x3f57b91d: movw 0xb91d, movt 0x3f57
                w = struct.unpack("<%dI" % (len(d) // 4), d[:len(d) // 4 * 4])
                r["cm"] = (any(x & 0x0fff0fff == 0x030b091d for x in w) and any(x & 0x0fff0fff == 0x03430f57 for x in w)) \
                    or struct.pack("<I", 1062713629) in d
            else:
                r[key] = len(d)
        try:
            d = fs.read("/armle/lib/dll/" + USB_DRIVER)
        except Exception:
            d = None
        if d:
            lay("/mnt/app/armle/lib/dll/" + USB_DRIVER, d)
            r.setdefault("driver", loaded(d))
    etc = b"\n".join(open(p, "rb").read() for p in first(t, "*") if "efs-sys" in p and "/RCC/" not in p.upper())
    rules = [x for x in re.findall(rb"[\t -~]{12,}", etc) if x.startswith(b"pass in") and b"$wlan_if" in x and b" tcp " in x and b"from any" in x]
    r["ifs"] = {x.decode() for x in re.findall(rb'wlan_if\s*=\s*"(\w+)"', etc)}
    r["ports"] = [p for p, s in ((7501, b"port 7500:7501"), (49152, b"port 49152 ")) if any(s in x for x in rules)]
    r["sta"] = bool(re.search(rb'ext_if\s*=\s*"mlan0"', etc))
    text = re.sub(rb"[^\t\n\r -~]+", b"\n", etc)      # the image as text: we can't unpack this file system
    lay("/mnt/system/etc/pf.conf", text)
    lay("/mnt/system/etc/eso/production/smartphone_integrator.json", text)
    r["watch"] = bool(re.search(rb'"stacks"\s*:\s*\[\s*"/dev/io-usb/io-usb:', etc))
    return r


def ask_unit_tool(program, tree, r, why, place):
    """wlaa_unit on this firmware, laid out as on a unit. 1 when it doesn't say what we say."""
    p = subprocess.run([program, r["train"] + "_1"], env={"WLAA_ROOT": tree}, stdout=subprocess.PIPE, universal_newlines=True)
    said = [x[4:] for x in p.stdout.splitlines() if x.startswith("no: ")]
    new = "btstack has the same functions in new places"
    if why and place and new in said:       # solved here too, but not in the table: the train is refused for another reason
        said.remove(new)
    if said == [new]:                       # built with WLAA_NO_TABLE: the places it found itself
        entry, words, hit, adr = place
        want = "place: entry %#x own %#x " % (entry, adr) + " ".join(
            "%#x:%s" % (bf.BASE + 4 * hit[n][0], ",".join("%08x" % x for x in words[hit[n][0]:hit[n][0] + 4])) for n in bf.NAMES)
        same = not why and p.returncode == 1 and want in p.stdout.splitlines()
    elif why:
        same = p.returncode == 1 and sorted(said) == sorted(why)
    else:
        conf = [x for x in p.stdout.splitlines() if not x.startswith("#")]
        same = p.returncode == 0 and not said and conf == [
            "TRAIN=" + r["train"], "TESTED=no", "BTSTACK_SIZE=%d" % r["btstack"], "IOUSB_SIZE=%d" % r["iousb"], "USB_NODE=/dev/io-usb/io-usb",
            "AP_IF=uap0", "AP_PORT=%d" % r["ports"][0], "STA_IF=mlan0"]
    if not same:
        print("    ON THE UNIT it says (%d): %s" % (p.returncode, " / ".join(p.stdout.splitlines())[:700]))
    return 0 if same else 1


def known(golf, sigs, sigs2, user):
    """unit_known.h: the car-tested train's files and functions as checksums, no line of the factory's code."""
    def c(b):
        return "{ " + ", ".join("0x%02x" % x for x in b) + " }"

    def fn(s):
        return "{ 0x%08x, %d, %s }" % (s[0], len(s), c(hashlib.sha1(struct.pack("<%dI" % len(s), *s)).digest()))
    with open(os.path.join(ROOT, "unit_known.h"), "w") as f:
        f.write("/* Written by tools/make_units.py from factory firmware. Don't edit. For wlaa_unit.c: SHA-1 of the car-tested train's files,\n"
                " * and of the shapes (tools/btstack_find.py) of the btstack functions we use: first instruction, how many, SHA-1. */\n"
                '#define KNOWN_DRIVER_NAME "%s"\n#define KNOWN_OWN %#xu\n' % (USB_DRIVER, ADDRESS_AT))
        for name, b in (("driver", golf["driver"]), ("startap", golf["startap_sha1"]),
                        ("own_user", hashlib.sha1(struct.pack("<%dI" % len(user), *user)).digest())):
            f.write("static const uint8_t known_%s[20] = %s;\n" % (name, c(b)))
        f.write("struct known_fn { uint32_t first, len; uint8_t sha[20]; };\nstatic const struct known_fn known_fns[2][F_COUNT] = {\n")
        for s in (sigs, sigs2):
            f.write("    {\n" + "".join("        [%s] = %s,\n" % (n, fn(s[n])) for n in bf.NAMES) + "    },\n")
        f.write("};\n")


def main():
    a = argparse.ArgumentParser()
    a.add_argument("--tools", required=True)
    a.add_argument("--work", required=True, help="an empty folder outside the repository for the unpacked btstacks")
    a.add_argument("--write", action="store_true")
    a.add_argument("--unit-tool", help="wlaa_unit.c built for this computer with -DWLAA_TEST")
    a.add_argument("unpacked")
    a.add_argument("golf")
    o = a.parse_args()
    dirs = sorted(p for p in glob.glob(o.unpacked + "/MHI2_*") if os.path.exists(p + "/DONE"))
    with ProcessPoolExecutor(6) as ex:
        trees = os.path.join(o.work, "trees") if o.unit_tool else ""
        found = list(ex.map(facts, [(d, o.tools, o.work, trees) for d in dirs]))
    golf = next(r for r in found if r["dir"] == o.golf)
    sigs = bf.signatures(golf["bt_file"])
    older = next(r for r in found if r.get("btstack") == 1830768 and r["train"].endswith("_K2570"))
    sigs2 = dict(sigs, **bf.signatures(older["bt_file"], bf.OLDER))
    _, _, gw = bf.load(golf["bt_file"])
    user = address_user(gw)
    assert len(user) == 1, "the address is used in %d places in the known btstack" % len(user)
    good, entries, solved, differs = [], {}, {}, 0
    for r in found:
        why = []
        if r.get("driver") != golf["driver"] or "iousb" not in r:
            why.append("the car's own USB driver is another build")
        if "btstack" not in r:
            why.append("no btstack")
        else:
            if r["bt_id"] not in solved:
                for s in (sigs, sigs2):
                    entry, va, words, hit = bf.solve(r["bt_file"], s)
                    ok = va == bf.BASE and all(len(h) == 1 for h in hit.values()) and bf.in_place(hit)
                    if ok:
                        break
                bt = exported(open(r["bt_file"], "rb").read(), b"bt")
                adr = ADDRESS_AT if bt and address_user(words).count(user[0]) == 1 else 0
                solved[r["bt_id"]] = (entry, words, hit, adr) if ok else None
            if not solved[r["bt_id"]]:
                why.append("btstack not solved")
            elif not solved[r["bt_id"]][3]:
                why.append("own Bluetooth address not found")
        if r.get("startap") != golf["startap"] or "uaputl" not in r or "pc" not in r or r["ifs"] != {"uap0"} or not r["sta"]:
            why.append("other hotspot")
        if not r["ports"]:
            why.append("no open port")
        if "gal" not in r:
            why.append("no Android Auto program")
        elif not r["watch"]:
            why.append("USB not watched")
        if not r["train"]:
            why.append("no train name")
        print("%-34s %-4s io-usb %-7s btstack %-8s port %-6s %s%s" % (r["dir"], "yes" if not why else "no", r.get("iousb"), r.get("btstack"),
              r["ports"][0] if r["ports"] else "-", ", ".join(why), "" if r.get("cm") else " [hotspot setting not seen in connectionmanager]"))
        if o.unit_tool:
            differs += ask_unit_tool(o.unit_tool, os.path.join(trees, r["dir"]), r, why, solved.get(r.get("bt_id")))
        if not why:
            good.append(r)
            entry, words, hit, adr = solved[r["bt_id"]]
            key = (entry, tuple((bf.BASE + 4 * hit[n][0], tuple(words[hit[n][0]:hit[n][0] + 4])) for n in bf.NAMES))
            e = entries.setdefault(key, {"adr": set(), "names": set()})
            e["adr"].add(adr)
            e["names"].add(r["train"])
    for e in entries.values():         # the library picks by the key: two places for one key would be a guess
        assert len(e["adr"]) == 1, "same functions, two places for the address: %s" % sorted(e["names"])
    print("%d of %d firmwares, %d trains, %d btstack entries" % (len(good), len(found), len({r["train"] for r in good}), len(entries)))
    if o.unit_tool:
        print("on the unit: %d of %d firmwares answered differently" % (differs, len(found)))
        if differs:
            return 1
    if not o.write:
        return 0
    known(golf, sigs, sigs2, user[0])
    with open(os.path.join(ROOT, "btstacks_auto.h"), "w") as f:
        f.write("/* Written by tools/make_units.py from factory firmware. Don't edit. None of these has run in a car. */\n")
        for (entry, fn), e in sorted(entries.items(), key=lambda x: min(x[1]["names"])):
            if golf["train"] in e["names"]:
                continue               # btstacks.h has it
            names = sorted(e["names"])
            f.write('    { "%s%s", %#x, {\n' % (names[0], " and %d more" % (len(names) - 1) if len(names) > 1 else "", entry))
            for n, (ad, w) in zip(bf.NAMES, fn):
                f.write("        [%s] = { %#x, { %s } },\n" % (n, ad, ", ".join("0x%08x" % x for x in w)))
            f.write("    }, %#x },\n" % next(iter(e["adr"])))
    sizes = {}
    for r in good:
        sizes.setdefault(r["train"], set()).add((r["btstack"], r["iousb"], r["ports"][0], r.get("lsd")))
    for first, names in OTHER_NAMES.items():
        for t in names:
            assert t not in sizes, "%s: its own firmware is here now, take it out of OTHER_NAMES" % t
            sizes[t] = sizes[first]
    for t, s in sorted(sizes.items()):
        assert len(s) == 1, "%s: two firmwares with other sizes" % t
        p = os.path.join(ROOT, "card", "units", t + ".conf")
        if os.path.exists(p) and "TESTED=yes" in open(p).read():
            continue
        bt, usb, port, lsd = next(iter(s))
        with open(p, "w") as f:
            f.write("# Written by tools/make_units.py from factory firmware: no car has run it. See PORTING.md.\n"
                    "TRAIN=%s\nTESTED=no\nBTSTACK_SIZE=%d\nIOUSB_SIZE=%d\nUSB_NODE=/dev/io-usb/io-usb\n"
                    "AP_IF=uap0\nAP_PORT=%d\nSTA_IF=mlan0\n%s" % (t, bt, usb, port, picture(t) + menu(t, port, lsd)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
