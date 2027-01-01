#!/usr/bin/env python3
"""chrzanowy's menu logic (chrzanowy/mhi2-wireless-carplay, hmi/, GPL-3.0-or-later) for a menu that is not VW's:

    python3 -I part/change.py <checkout at a1b9937> <new folder>

Copies the classes that know sessions, screen, sound and keys, and leaves out those that reach into VW's own menu classes: MenuSi and
MenuCp do that work here. Each change must fit exactly as often as it says, or nothing is written.
"""
import os
import re
import sys

SRC = "hmi/src/com/wlcp/hmi/"
FILES = """BtDeletePort BtDeleteWatch BtPort BtReconnect BtReconnectPort BtTrustedPublisher CpPort CpRuntime HfpDrop Identity KvFile
Clock MonoClock MusicPause PhonesFile Session SiInterceptor SiPort StandIn WlFiles WlRuntime WlState""".split()
VW = "de.vw.mib.asl.framework.api.dsiproxy.DSIProxyInterceptor"
CHANGES = [   # file, text, how often, new text
    ("WlRuntime", '"/mnt/persist/wlcp/HMI_DISABLED"', 1, '"/mnt/ota/aabt/menu/HMI_DISABLED"'),
    ("WlRuntime", '"/mnt/ota/wlcp/logs/hmi.log"', 1, '"/mnt/ota/aabt/menu/hmi.log"'),
    ("WlRuntime", "lock.wait(left);", 1, "lock.wait(lastGood == null ? left + 1500L : left);   // mib2h: 2 s without a phone"),
    ("WlRuntime", "new FactoryCp()", 1, "Wireless.carplay"),
    ("WlRuntime", "new FactorySi()", 1, "Wireless.phones"),
    ("WlRuntime", "FactorySi.SI", 2, "MenuSi.SI"),
    ("WlRuntime", "Identity.LOADED, Identity.EXPECTED", 1, "null, null"),
    ("BtDeleteWatch", "FactoryBtDsi.BTL", 1, '"org.dsi.ifc.bluetooth.DSIBluetoothListener"'),
    ("BtDeleteWatch", "FactoryBtDsi.BT,", 1, '"org.dsi.ifc.bluetooth.DSIBluetooth",'),
    ("BtReconnect", "FactoryBtDsi.BTL", 1, '"org.dsi.ifc.bluetooth.DSIBluetoothListener"'),
    # four older menus (K2569, K2570, K2588, K2589) have no size in there: asking for it must not end the start of CarPlay
    ("StandIn", "int w = c == null ? 0 : c.xResolution, h = c == null ? 0 : c.yResolution;", 1,
     "int w = 0, h = 0; try { if (c != null) { w = c.xResolution; h = c.yResolution; } } catch (NoSuchFieldError old) { w = 0; h = 0; }"),
    ("Identity", "FirmwareValues.IDENTITY", 1, '""'),
]


def main():
    root, out = sys.argv[1:]
    text = {f: open(os.path.join(root, SRC, f + ".java")).read() for f in FILES}
    for f, a, n, b in CHANGES:
        if text[f].count(a) != n:
            sys.exit("%s: %r is there %d times, not %d. Nothing written." % (f, a, text[f].count(a), n))
        text[f] = text[f].replace(a, b)
    # the Bluetooth extras are VW's: without them nothing is switched off or forgotten behind the menu's back
    text["WlRuntime"], n = re.subn(r"            BtPort fbt = null;\n.*?(?=        \}\n        return instance;)", "", text["WlRuntime"], flags=re.S)
    if n != 1:
        sys.exit("WlRuntime: the Bluetooth extras are not where they were. Nothing written.")
    for f in FILES:
        text[f] = text[f].replace("import %s;\n" % VW, "").replace(VW, "DSIProxyInterceptor")
        text[f] = re.sub(r"\bDSIProxyInterceptor\b", "CallFilter", text[f])
        if re.search(r"^import de\.vw|new Factory", text[f], re.M):
            sys.exit("%s still needs VW's menu. Nothing written." % f)
    os.makedirs(os.path.join(out, "com/wlcp/hmi"))
    for f in FILES:
        open(os.path.join(out, "com/wlcp/hmi", f + ".java"), "w").write(text[f])
    print("%d classes of chrzanowy's, %d places changed" % (len(FILES), len(CHANGES) + 1))


if __name__ == "__main__":
    main()
