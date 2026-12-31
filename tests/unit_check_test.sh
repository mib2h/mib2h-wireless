#!/bin/bash
# wlaa_unit.c on a computer (build.sh builds it as build/wlaa_unit_host, and build/wlaa_unit_finder without the library's table):
#   always: names that aren't a train, an empty unit, damaged files
#   with FIRMWARES=<folder of unpacked firmwares> and FW_TOOLS=<mib-cluster-map>/tools: every firmware, laid out as on a unit.
#   Both programs have to say what tools/make_units.py says about it, the second one with the places it found by itself.
set -u
cd "$(dirname "$0")/.."
P=$PWD/build/wlaa_unit_host; W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); }; bad() { FAIL=$((FAIL+1)); echo "FAIL: $*"; }
for t in "" "MHI2" "MHS2" "MHI2Q_ER_AUG22_P5092_1" "MST2_EU_VW_P0478_1" "MHS2X_ER_AU_P2035_1" "MHI2_ER_VWG13_P4521;reboot" 'MHI2_$(x)' "MHI2_ER_VWG13_P4521
x" "$(printf 'MHI2_%080d' 1)"; do
    WLAA_ROOT=$W "$P" "$t" > "$W/out"; [ $? -eq 1 ] && [ "$(grep -c . "$W/out")" = 1 ] && grep -q '^no: ' "$W/out" && ok || { bad "name '$t'"; cat "$W/out"; }
done
WLAA_ROOT=$W/none "$P" MHI2_ER_VWG13_P4512_1 > "$W/out"; [ $? -eq 1 ] && [ "$(grep -c '^no: ' "$W/out")" = 5 ] && ! grep -q TRAIN "$W/out" && ok || { bad "an empty unit"; cat "$W/out"; }
# Delphi's units have a name of their own: asked the same questions, not refused for the name
WLAA_ROOT=$W/none "$P" MHS2_ER_AU_P2035_1 > "$W/out"; [ $? -eq 1 ] && [ "$(grep -c '^no: ' "$W/out")" = 5 ] && ! grep -q TRAIN "$W/out" && ok || { bad "an empty Delphi unit"; cat "$W/out"; }
# files that are no programs, or cut off in the middle: refused, and never a crash
mkdir -p "$W/u/sbin" "$W/u/lib/dll" "$W/u/mnt/app/eso/bin/apps"
python3 -I - "$W/u" <<'PY'
import struct, sys
u = sys.argv[1]
head = b"\x7fELF\x01\x01\x01" + b"\0" * 9 + struct.pack("<HHIIIIIHHHHHH", 2, 40, 1, 0x117be8, 52, 0, 0, 52, 32, 2, 0, 0, 0)
code = struct.pack("<8I", 1, 0, 0x100000, 0, 0xfffffff0, 0xffffffff, 5, 0) + struct.pack("<8I", 2, 0xfffffff0, 0, 0, 0xffffffff, 0, 6, 0)
for f in ("/sbin/io-usb", "/lib/dll/devu-tegra3-ehci-arc.so", "/mnt/app/eso/bin/apps/btstack"):
    open(u + f, "wb").write(head + code + b"\xff" * 300)
PY
WLAA_ROOT=$W/u "$P" MHI2_ER_VWG13_P4512_1 > "$W/out"; [ $? -eq 1 ] && grep -q '^no: btstack not solved' "$W/out" && grep -q '^no: the car.s own USB driver' "$W/out" && ok || { bad "impossible sizes"; cat "$W/out"; }
head -c 60 "$W/u/sbin/io-usb" > "$W/u/mnt/app/eso/bin/apps/btstack"; WLAA_ROOT=$W/u "$P" MHI2_ER_VWG13_P4512_1 > "$W/out"; [ $? -eq 1 ] && grep -q '^no: no btstack' "$W/out" && ok || { bad "a file cut off"; cat "$W/out"; }
if [ -n "${FIRMWARES:-}" ]; then
    for p in wlaa_unit_host wlaa_unit_finder; do
        mkdir -p "$W/$p"; python3 -I tools/make_units.py --tools "$FW_TOOLS" --work "$W/$p" --unit-tool "$PWD/build/$p" "$FIRMWARES" MHI2_ER_VWG13_P4521_MU1367 > "$W/$p.txt" 2>&1 & eval "J_$p=\$!"
    done
    for p in wlaa_unit_host wlaa_unit_finder; do eval "wait \$J_$p" && ok || { bad "$p against the firmwares"; grep -B1 'ON THE UNIT' "$W/$p.txt" | cut -c1-300; }; echo "$p: $(tail -1 "$W/$p.txt")"; done
else echo "unit check: not compared with the firmwares (FIRMWARES not given)"; fi
# with UNIT=<one firmware's files, laid out as on a unit> and UNIT_TRAIN=<its name>: the answer has to be its file in card/units/
if [ -n "${UNIT:-}" ]; then
    WLAA_ROOT=$UNIT "$P" "$UNIT_TRAIN" > "$W/out"; [ $? -eq 0 ] && grep -v '^#' "$W/out" > "$W/said" && grep -v '^#' "card/units/$UNIT_TRAIN.conf" 2>/dev/null | cmp -s - "$W/said" && ok || { bad "$UNIT_TRAIN, laid out as on a unit"; cat "$W/out"; }
fi
echo "unit check: $PASS passed, $FAIL failed"; [ $FAIL = 0 ]
