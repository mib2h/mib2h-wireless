#!/bin/bash
# Builds the wireless Android Auto Bluetooth test (step 2b) into
# dist/aabt-step2b/ (copy its CONTENTS to the card root) and a zip beside it.
# TEST ONLY, trains in card/units/. Never part of a release build.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
mkdir -p build/aabt   # here and not in the container, which would own it on Linux
sh tests/guards.sh
bash cockpit/test.sh | tail -1
bash tests/lsd_jar_test.sh | tail -1
bash tests/safety_net_test.sh | tail -2
cc -Wall -Wextra -o build/aabt_host_test aabt_host_test.c -lpthread
build/aabt_host_test; rm -f /tmp/aabt.log
cc -O2 -Wall -Wextra -DWLAA_TEST -o build/wlaa_unit_host wlaa_unit.c
cc -O2 -Wall -Wextra -DWLAA_TEST -DWLAA_NO_TABLE -o build/wlaa_unit_finder wlaa_unit.c
bash tests/unit_check_test.sh & UNIT=$!       # against every firmware when FIRMWARES names their folder
bash wlaa_test.sh build/wlaa_test & HOST=$!    # beside the cross build
python3 -I wlaa_wifi_test.py & WIFI=$!
need() { docker image inspect "$1" > /dev/null 2>&1 || sh tools/docker_image.sh "$@"; }
need qnx65-armv7-toolchain:8.5              # not built here: see CONTRIBUTING.md
need mib-unit-sim:3 tests/unit_sim
docker run --rm --platform=linux/amd64 -v "$ROOT":/work -w /work qnx65-armv7-toolchain:8.5 bash -c '
  export PATH=/opt/qnx650/host/linux/x86/usr/bin:$PATH QNX_HOST=/opt/qnx650/host/linux/x86 QNX_TARGET=/opt/qnx650/target/qnx6
  P=arm-unknown-nto-qnx6.5.0eabi; set -e; mkdir -p build/aabt
  $P-gcc -O2 -Wall -Wextra -Werror -shared -fPIC aabt_probe.c \
      -Wl,--exclude-libs,ALL -lsocket -o build/aabt/libaabt_probe.so
  E=.
  $P-gcc -std=gnu11 -c $E/wlaa_ddk_check.c -o /dev/null
  $P-gcc -O2 -Wall -Wextra -Werror -shared -fPIC -fvisibility=hidden $E/wlaa_usb.c \
      -Wl,--exclude-libs,ALL -lsocket -o build/aabt/devu-wlaa.so
  $P-gcc -O2 -Wall -Wextra -Werror -shared -fPIC -fvisibility=hidden $E/wlaa_direct.c \
      -Wl,--exclude-libs,ALL -lsocket -o build/aabt/libwlaa_direct.so
  $P-gcc -O2 -Wall -Wextra -Werror $E/wlaa_wifi.c -lsocket -o build/aabt/wlaa_wifi
  $P-gcc -O2 -Wall -Wextra -Werror $E/wlaa_hotspot.c -lsocket -o build/aabt/wlaa_hotspot
  $P-gcc -O2 -Wall -Wextra -Werror $E/wlaa_unit.c -o build/aabt/wlaa_unit
  $P-gcc -O2 -std=gnu99 -Wall -Wextra -Werror -Wno-unused-parameter -I$E/iap2 $E/wcp_bt.c $E/iap2/iap2_link.c $E/iap2/iap2_msg.c \
      $E/iap2/iap2_auth.c $E/iap2/iap2_ident.c $E/iap2/mfi_signer.c $E/iap2/mfi_i2c_qnx.c -lsocket -o build/aabt/wcp_bt
  $P-strip --strip-debug build/aabt/libaabt_probe.so build/aabt/devu-wlaa.so build/aabt/libwlaa_direct.so build/aabt/wlaa_wifi build/aabt/wlaa_hotspot build/aabt/wcp_bt build/aabt/wlaa_unit
  for f in wlaa_wifi wlaa_hotspot wcp_bt wlaa_unit; do echo "$f needs:" `$P-readelf -d build/aabt/$f | sed -n "s/.*NEEDED.*\[\(.*\)\]/\1/p"`; done
  for f in libaabt_probe devu-wlaa libwlaa_direct; do echo "$f needs:" `$P-readelf -d build/aabt/$f.so | sed -n "s/.*NEEDED.*\[\(.*\)\]/\1/p"`; done
  echo "exports:" `$P-nm -D --defined-only build/aabt/devu-wlaa.so | sed "s/.* //"`
  $P-nm -D --undefined-only build/aabt/devu-wlaa.so | sed "s/.* //" > build/aabt/devu-wlaa.undef'
python3 -I tools/exe_check.py build/aabt/libaabt_probe.so build/aabt/devu-wlaa.so build/aabt/libwlaa_direct.so build/aabt/wlaa_wifi build/aabt/wlaa_hotspot build/aabt/wcp_bt build/aabt/wlaa_unit
wait $HOST; wait $WIFI; wait $UNIT      # the driver test is about timing: the next ones start after it
python3 -I wlaa_hotspot_test.py & HOT=$!
bash wcp_test.sh build/wcp_test & WCP=$!
OUT=dist/aabt-step2b; rm -rf "$OUT"; mkdir -p "$OUT/aabt"
mkdir -p "$OUT/aabt/GEM"
cp -R card/. "$OUT/aabt/"; mv "$OUT/aabt/aabt.esd" "$OUT/aabt/GEM/aabt.esd"
cp "$OUT/aabt/GEM/aabt.esd" scripts/lib_app_mount.sh build/aabt/libaabt_probe.so build/aabt/devu-wlaa.so build/aabt/wlaa_wifi build/aabt/wlaa_hotspot build/aabt/wcp_bt build/aabt/wlaa_unit "$OUT/aabt/"
cp page/mib2h-wireless.* "$OUT/aabt/"
# The direct way: the scripts of its own test card, without that card's update part.
X="$OUT/aabt/direct"; cp -R direct/card "$X"; rm -r "$X/final" "$X/GEM" "$X/switch.sh"
cp build/aabt/libwlaa_direct.so build/aabt/devu-wlaa.so scripts/lib_app_mount.sh "$X/"
printf 'LIB_SIZE=%d\nDRV_SIZE=%d\n' "$(wc -c < "$X/libwlaa_direct.so")" "$(wc -c < "$X/devu-wlaa.so")" > "$X/SIZES"
cp scripts/lsd_jar.sh scripts/menu_part.sh "$OUT/aabt/cp/"; cp scripts/safety_net.sh "$OUT/aabt/"
# CarPlay's receiver (menu/README.md): only when its folder is given. None of these files is in this repository.
ZIP=aabt-step2b
if [ -n "${RECEIVER:-}" ]; then
    (cd "$RECEIVER" && shasum -a 256 -c "$ROOT/menu/receiver.sha256")
    cp "$RECEIVER/airplayd" "$RECEIVER/wlcpd" "$RECEIVER/wlcp-bonjour" "$OUT/aabt/cp/"
    mkdir -p "$OUT/aabt/cp/menu"; cp build/menu/eu.jar build/menu/us.jar build/menu/old.jar build/menu/own.jar "$OUT/aabt/cp/menu/"
    cp -R "$RECEIVER/LICENSES" "$OUT/aabt/cp/LICENSES"; cp menu/SOURCE.txt "$OUT/aabt/cp/LICENSES/"
    ZIP=mib2h-wireless-carplay-test
fi
# The settings page (page/PINS): only when its folder is given, and only the builds named there. None of them is in this repository.
if [ -n "${PAGES:-}" ]; then
    (cd "$PAGES" && grep -v '^#' "$ROOT/page/PINS" | shasum -a 256 -c - > /dev/null)
    mkdir -p "$OUT/aabt/settings"
    for k in vw audi audi-old porsche; do
        mkdir -p "$OUT/aabt/settings/$k/apps"
        for f in "$PAGES/$k"/*.jar install.sh uninstall.sh status.sh mset.sh TRAINS; do
            case "$f" in /*) cp "$f" "$OUT/aabt/settings/$k/" ;; *) cp "$PAGES/$k/$f" "$OUT/aabt/settings/$k/" ;; esac
        done
        if [ -d "$PAGES/$k/icons" ]; then cp -R "$PAGES/$k/icons" "$OUT/aabt/settings/$k/icons"; fi
        if [ -f "$PAGES/$k/carousel.sh" ]; then cp "$PAGES/$k"/carousel* "$OUT/aabt/settings/$k/"; fi      # A6/A7: its installer asks for them
        cp page/mib2h-wireless.* "$OUT/aabt/settings/$k/apps/"      # our section only, not the cluster map's
        # some units write their train in capitals (AU37X for AU37x)
        awk '{ print } !/^#/ && NF { u = toupper($1); if (u != $1) { $1 = u; print } }' "$PAGES/$k/TRAINS" > "$OUT/aabt/settings/$k/TRAINS"
    done
    # a train the page's own list does not have yet
    echo MHI2_ER_VWG13_P4512 >> "$OUT/aabt/settings/vw/TRAINS"      # PAGE_LSD in its card/units/*.menu file is checked first
    n=$(find "$OUT/aabt/settings" -name '*.jar' | wc -l | tr -d ' ')
    [ "$n" = "$(grep -vc '^#' page/PINS)" ] || { echo "REJECTED: $n page jars, not those of page/PINS"; exit 1; }
    cp page/SOURCE.txt "$OUT/aabt/settings/"
    ZIP=$ZIP-page
fi
if [ -n "${RECEIVER:-}" ] && [ -n "${PAGES:-}" ]; then ZIP=mib2h-wireless-test; fi
# the page's index is made by mib-settings' own tool: the one in page/ must be what it makes now
MSET=${MSET_REPO:-$ROOT/../mib-settings}
if [ -f "$MSET/tools/msd.py" ]; then
    python3 -I "$MSET/tools/msd.py" page/mib2h-wireless.msd build/aabt/page
    cmp build/aabt/page/mib2h-wireless.idx page/mib2h-wireless.idx
fi
cp README.md "$OUT/aabt/README.md"
M="$OUT/aabt/to uninstall, move this file up one folder"; mkdir -p "$M"
printf 'While UNINSTALL.txt is in the aabt folder, the update from this card\r\nREMOVES the wireless test. Move it back here afterwards.\r\n' > "$M/UNINSTALL.txt"
M="$OUT/aabt/to only check your unit, move this file up one folder"; mkdir -p "$M"
printf 'While CHECK.txt is in the aabt folder, the update from this card installs\r\nNOTHING. It only compares the programs on your unit with the ones we know and\r\nwrites the answer to aabt/update_result.txt. Move it back here to install.\r\n' > "$M/CHECK.txt"
: > "$OUT/Swdlautorun.txt"
python3 tools/check_scripts.py "$OUT/aabt"
python3 tools/unit_shell_lint.py "$OUT/aabt"
python3 tools/unit_tool_options.py "$OUT/aabt"
cp iap2/LICENSE "$OUT/aabt/LICENSE-GPL3.txt"
python3 make_metainfo.py "$OUT" "$(date +%y%m%d%H%M)"
# every part in a container of its own, four at a time (JOBS); each one reports, then any failure stops the build
BAD=0; export ROOT LSDS=${LSDS:-$ROOT/tests}
{ printf 'card_test.sh %s\n' "trains 1" "trains 2" "trains 3" "page 1" "page 2" "page 3" main switches direct carplay "own 1" "own 2" "own 3"
  printf 'tests/safety_net_test.sh %s\n' "scripts 1" "scripts 2" "scripts 3" "scripts 4" states; } | xargs -P "${JOBS:-4}" -I{} \
    bash -c 'docker run --rm --init --platform linux/amd64 -v "$ROOT":/w:ro -v "$LSDS":/lsds:ro mib-unit-sim:3 sh /w/$1 < /dev/null' _ {} || BAD=1
[ $BAD -eq 0 ] || { echo "REJECTED: a card test failed"; exit 1; }
wait $HOT; wait $WCP
(cd "$OUT" && rm -f "../$ZIP.zip" && zip -qr -X "../$ZIP.zip" . -x '*.DS_Store')
ls -l "$OUT/aabt" "dist/$ZIP.zip"
