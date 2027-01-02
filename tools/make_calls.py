#!/usr/bin/env python3
"""Writes btcalls_auto.h: where a btstack has what wcp_call.h needs to open the iPhone's channel itself.

    python3 -I tools/make_calls.py KNOWN FOLDER

KNOWN is the P4521 btstack; FOLDER holds other trains' btstacks, one file each. Found by shape, as in btstack_find.py:
an entry is written only when all five functions are in exactly one place. The last one is btstack's look through its
table of connected phones: the same instructions mean the same table, so its layout (wcp_call.h) holds there too.
Reads files only. Known addresses: chrzanowy/mhi2-wireless-carplay, firmware/MU1367/bthook_ids_client.h.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import btstack_find as bf  # noqa: E402

KNOWN = {"C_QUERY": 0x1d0c20, "C_PARSE": 0x1d0228, "C_OPEN": 0x2774dc, "C_CLOSE": 0x277410, "C_TABLE": 0x1d9b68}
PART = {"C_TABLE": 6}        # the four words we keep start here: they hold the size of an entry and the place of its state
WANT = (0xe3a09f8d, 0xe7965008, 0xe5d53386)


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    sigs = bf.signatures(sys.argv[1], KNOWN)
    sigs["C_TABLE"] = sigs["C_TABLE"][:26]
    reg = bf.signatures(sys.argv[1])
    found, left = {}, []
    for f in [sys.argv[1]] + sorted(os.path.join(sys.argv[2], x) for x in os.listdir(sys.argv[2])):
        name = "P4521" if f == sys.argv[1] else os.path.basename(f)
        entry, va, words, hit = bf.solve(f, {**sigs, "F_RF_REGISTER": reg["F_RF_REGISTER"]})
        if va != bf.BASE or any(len(h) != 1 for h in hit.values()):
            left.append(name)
            continue
        e = [(n, va + 4 * (hit[n][0] + PART.get(n, 0)), words[hit[n][0] + PART.get(n, 0):][:4]) for n in KNOWN]
        assert e[4][2][:3] == WANT, name
        key = (entry, va + 4 * hit["F_RF_REGISTER"][0], tuple(e))
        found.setdefault(key, []).append(name)
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "btcalls_auto.h"), "w") as o:
        o.write("/* Written by tools/make_calls.py from factory firmware. Don't edit. */\n")
        for (entry, r, e), names in sorted(found.items(), key=lambda x: (x[1][0] != "P4521", x[1][0])):
            o.write("    { %#x, %#x, {      /* %s%s */\n" % (entry, r, names[0], " and %d more" % (len(names) - 1) if len(names) > 1 else ""))
            for n, a, w in e:
                o.write("        [%s] = { %#x, { %s } },\n" % (n, a, ", ".join("0x%08x" % x for x in w)))
            o.write("    } },\n")
    print("%d btstacks, %d different entries; not in: %s" % (sum(map(len, found.values())), len(found), ", ".join(left) or "none"))


if __name__ == "__main__":
    main()
