#!/bin/bash
# CHRZ=<checkout of chrzanowy/mhi2-wireless-carplay at a1b9937> part/build.sh <converted lsd.jar> <output jar>
# Our own code and chrzanowy's menu logic (part/change.py), no firmware class goes in.
# One build for all menus. Take a firmware with the newest phone interface (P5089, P4521): it holds the two older ones, and a call an
# older menu does not know is never made there.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd); W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
: "${CHRZ:?}"
[ "$(git -C "$CHRZ" rev-parse --short=7 HEAD)" = a1b9937 ] || { echo "CHRZ is not at a1b9937"; exit 1; }
python3 -I "$H/change.py" "$CHRZ" "$W/java"
mkdir "$W/out"
javac --release 8 -g:none -nowarn -Xlint:-options -cp "$1" -d "$W/out" $(find "$H/src" "$W/java" -name '*.java')
python3 -I - "$W/out" "$2" <<'P'
import pathlib, struct, sys, zipfile
root, out = pathlib.Path(sys.argv[1]), sys.argv[2]
with zipfile.ZipFile(out, "w") as z:
    for p in sorted(root.rglob("*.class")):
        d = p.read_bytes()
        assert b"StringBuilder" not in d and b"nanoTime" not in d and d[:4] == b"\xca\xfe\xba\xbe", p
        i = zipfile.ZipInfo(p.relative_to(root).as_posix(), (1980, 1, 1, 0, 0, 0)); i.compress_type = zipfile.ZIP_DEFLATED; i.external_attr = 0o100644 << 16
        z.writestr(i, d[:4] + struct.pack(">HH", 0, 46) + d[8:])      # the unit's Java knows class files up to 46
print(out, "%d classes" % len(zipfile.ZipFile(out).namelist()))
P
