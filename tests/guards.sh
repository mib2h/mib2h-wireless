#!/bin/sh
# Checks for the rules in CONTRIBUTING.md that a script can check, and for faults that happened once.
# Runs on a computer, not the unit: sh tests/guards.sh. build.sh and GitHub run it.
cd "$(dirname "$0")/.." || exit 1
FAILS=0
bad() { FAILS=$((FAILS + 1)); echo "FAIL: $*"; }

# rule 8: what status.sh copies carries no phone or hotspot names
grep -q "ifconfig uap0 .*-e '/ssid/d'" card/status.sh && grep -q 'no_names < /mnt/ota/aabt/menu' card/status.sh || bad "status.sh copies names (rule 8)"
grep -rnE 'ifconfig +uap0' card direct/card | grep -v 'card/status.sh' | grep -v ':[0-9]*: *#' | grep -E '>|cat' && bad "a second place writes the hotspot's details (rule 8)"

# rule 4: the unit's shell and its commands
python3 tools/check_scripts.py card && python3 tools/check_scripts.py direct/card || bad "commands (rule 4)"
python3 tools/unit_shell_lint.py card scripts direct/card || bad "unit shell (rule 4)"
! grep -v "\*" wlaa_direct.h | grep -q "msg_controllen = CMSG_SPACE" || bad "wlaa_direct.h: io-pkt wants msg_controllen = CMSG_LEN (Golf, 2026-12-28)"
python3 tools/unit_tool_options.py card || bad "options of the unit's tools (rule 4)"
sh tests/unit_shell_lint_test.sh > /dev/null || bad "the shell linter's own test"
grep -rnE '^[^#]*\bmv [^|;&]*/tmp/' card && bad "rename in /tmp (rule 4)"
# a marker with the time of the last phone is never emptied first (issue 11)
for w in 'write_time(const char' wlaa_usb.c 'put_time(const char' first_phone.h; do
    case "$w" in *'('*) FN=$w; continue ;; esac
    grep -q -F "$FN" "$w" && ! grep -A6 -F "$FN" "$w" | grep -q O_TRUNC || bad "$w: $FN empties the marker before it writes (rule 4)"
done
grep -n 'put_file(\(CP_ACTIVE\|PHONE\)' ./*.c ./*.h | grep -v _test.c && bad "a phone marker goes through put_time or write_time (rule 4)"

# rule 5: no fixed card path. The menu screen has one by convention; install.sh rewrites it.
# card/final/ runs inside the update and looks in both slots itself.
grep -rnE '/fs/(sd[ab]|usb)[0-9]' card --include='*.sh' | grep -vE '^card/final/|:[0-9]+: *#' && bad "fixed card path (rule 5)"
grep -q 'aabt/|\\"$D/|' card/install.sh || bad "install.sh no longer points the menu at the card it ran from (rule 5)"

# rule 6: the command that hangs the hotspot; the firewall is changed by ports.sh alone, in its files, never while it runs
grep -rnE 'sys_cfg_scan_channels' card ./*.c ./*.h | grep -vE '^[^:]*:[0-9]+: *(#|\*|/\*)|[Nn]ever' && bad "sys_cfg_scan_channels (rule 6)"
grep -rnE 'pfctl|\$PF ' card | grep -vE ':[0-9]+: *#|pfctl -v -s rules|ports.sh:[0-9]+:(PF=|parses\(\) \{ \$PF -nf|        \$PF -s rules)' && bad "a firewall command: ask first (rule 6)"
grep -rlE 'pf[^ ]*\.conf' card --include='*.sh' | grep -v '^card/cp/ports\.sh$' && bad "the firewall's files are changed outside card/cp/ports.sh (rule 6)"
[ "$(sed -n 's/^RULE=.*port \([0-9:]*\) .*/\1/p' card/cp/ports.sh)" = 7510:7514 ] || bad "ports.sh opens other ports than start.sh uses (rule 6)"
[ "$(sed -n 's/^RULE_UDP=.*port \([0-9:]*\) .*/\1/p' card/cp/ports.sh)" = 7520:7527 ] || bad "ports.sh opens other UDP ports than start.sh uses (rule 6)"
# the unit hands out 49152 and up to any program: a fixed port of ours there is taken at some starts (#20)
awk '/^[^#]*echo/ { l = $0; while (match(l, /port[a-z_]* = [0-9]+/)) { p = substr(l, RSTART, RLENGTH); sub(/.* /, "", p); if (p + 0 >= 49152) { print; f = 1 } l = substr(l, RSTART + RLENGTH) } } END { exit !f }' card/cp/start.sh && bad "a fixed port of CarPlay at 49152 or above (rule 6)"

# rule 16: the car opens a channel of the iPhone's only in a btstack where all five places are known, never on a guessed channel, and a call that ends btstack is counted
grep -q 'k < C_COUNT && memcmp' wcp_call.h && grep -q 'if (k >= 2) call_off_for_good = 1' wcp_call.h && grep -q 'if (!call_mark())' wcp_call.h && grep -q 'if (ch >= 1 && ch <= 30) res = 1;' wcp_call.h || bad "wcp_call.h lost one of its stops (rule 16)"
[ "$(grep -c 'C_TABLE\] = { 0x[0-9a-f]*, { 0xe3a09f8d, 0xe7965008, 0xe5d53386,' btcalls_auto.h)" = "$(grep -c '^    { 0x' btcalls_auto.h)" ] || bad "btcalls_auto.h: a table of phones with another layout (rule 16)"

# rule 7: every setting on the page can be set, and has its row in the green menu
N=0
for k in $(sed -n 's/^C \([A-Z_]*\) .*/\1/p' page/mib2h-wireless.idx); do
    N=$((N + 1))
    grep -q "^    $k:" card/page_set.sh || bad "the page's $k is not known to page_set.sh (rule 7)"
    case "$k" in
        ANDROID_AUTO) M=aa_switch.sh ;; CARPLAY) M=cp_switch.sh ;; START_BY_ITSELF) M=boot_switch.sh ;; SKIP_SHORT) M=skip_switch.sh ;; DIRECT) M=direct_switch.sh ;; CALL_IPHONE) M=call_switch.sh ;;
        HOTSPOT) M=hotspot_switch.sh ;; HOTSPOT_CHANNEL) M=ch/11.sh ;; HOTSPOT_WIDTH) M=width_switch.sh ;; CAR_WIFI) M=wifi_next.sh ;;
        *) bad "$k: which green menu row sets it? List it here (rule 7)"; continue ;;
    esac
    grep -q "aabt/$M\"" card/aabt.esd || bad "$k has no row in the green menu ($M, rule 7)"
done
[ "$N" -ge 7 ] || bad "only $N settings found on the page: the check no longer reads it (rule 7)"
for f in $(sed -n 's|.*"/fs/sda0/aabt/\([^"]*\)".*|\1|p' card/aabt.esd); do
    [ -f "card/$f" ] || bad "the green menu names $f, which is not in card/ (rule 7)"
done

# rule 8: every log in /tmp and /ramdisk is known here together with what keeps it small
for L in $(grep -rhoE '/tmp/[A-Za-z0-9_.-]+\.log|WLAA_DIR "/[a-z_]+\.log' card ./*.c ./*.h | sed 's|.*/||' | sort -u); do
    case "$L" in
        wcp.log) grep -q 'st.st_size > LOG_CAP' wcp_bt.c || bad "$L lost its cap" ;;
        wlaa_direct.log) grep -q 'st.st_size < 32768' wlaa_direct.c || bad "$L lost its cap" ;;
        aabt.log|wlaa.log|wlaa_wifi.log|wlaa_hotspot.log|dnsmasq.log) ;;
        carplay_cluster.log) grep -q '> /tmp/carplay_cluster.log' card/cp/start.sh || bad "$L is no longer started over (rule 8)" ;;  # the cluster map's own
        mib2h-part.log) grep -q 'if (new File(LOG).length() > LOG_MOST) return;' part/src/org/mib2h/part/Part.java || bad "$L lost its cap" ;;
        mib-settings.log) ;;      # the settings page's own, capped in its mset.sh; only copied here
        *) bad "$L: how is it kept small? List it here (rule 8)" ;;
    esac
done
# the hotspot's password: only these scripts may read it, and none may print it
for f in $(grep -rlE 'wlaa\.key' card); do
    case "$f" in card/page.sh|card/cp/start.sh|card/status.sh|card/hotspot_*.sh|card/wlaa_st*.sh) ;; *) bad "$f reads the hotspot's password (rule 8)" ;; esac
done
grep -rnE '(cp|cat) [^|;]*wlaa\.key[^|;]*(\$D|/fs/)' card && bad "the password goes to the card (rule 8)"
grep -q 'umask 077' card/cp/start.sh || bad "CarPlay's settings hold the password: root only (rule 8)"

# privacy and what stays out (rules 8, 9)
if git rev-parse --git-dir > /dev/null 2>&1; then
    git ls-files | grep -E '\.(jar|class|jxe|so|mcf|zip|log|img|pcapng?)$|(^|/)(build|dist|unit_dump|firmware|logs)/' && bad "build output, firmware or a log in git (rule 9)"
    # Telegram: our public channel and chat are fine, any other link may be the private group's invite
    P='/(Users|Volumes)/[A-Za-z]|t\.me/|BEGIN [A-Z ]*PRIVATE KEY|(^|[^A-Za-z0-9])WVW[A-Z0-9]{14}([^A-Za-z0-9]|$)'
    git grep -nIE "$P" -- . ':!tests' ':!tools/exe_check.py' | sed -E 's#t\.me/(mib2h|MIB2Htalk)([^A-Za-z0-9_+/]|$)#\2#g' | grep -E "$P" && bad "a private path, link, key or VIN in git (rule 8)"
fi

# rule 3: a train is offered only with a complete file. No car has run it unless the file says so.
for f in card/units/*.conf; do
    t=$(sed -n 's/^TRAIN=//p' "$f")
    [ "card/units/$t.conf" = "$f" ] || bad "$f names another train (rule 3)"
    case "$(sed -n 's/^AP_PORT=//p' "$f")" in 7501|49152) ;; *) bad "$f: a port the factory firewall may not open (rule 3)" ;; esac
    grep -qE '^TESTED=(yes|no)$' "$f" && grep -qE '^BTSTACK_SIZE=[0-9]{7}$' "$f" && grep -qE '^IOUSB_SIZE=[0-9]{6}$' "$f" &&
        grep -q '^USB_NODE=/dev/io-usb/io-usb$' "$f" && grep -q '^AP_IF=uap0$' "$f" || bad "$f is not complete (rule 3)"
done
# P4521 the owner's Golf, since 2026-12-24; K4525 tulio150, 2026-12-28 (both); K3342 frekbou, 2026-12-28 (Android Auto); AU57X_K3663 ignasdd, 2026-12-30 (Android Auto)
[ "$(grep -l '^TESTED=yes' card/units/*.conf | sed 's|.*_||' | tr '\n' ' ')" = "K3663.conf K3342.conf K4525.conf P4521.conf " ] || bad "a train says it ran in a car: add it here with who and when (rule 3)"
# Delphi (MHS2_): compared on a computer. Nobody knows how to install there, or how to get a unit back: the card refuses before it writes (issue 15)
N1=$(grep -n '^if \[ -n "$NO_INSTALL" \]; then .*exit 1; fi$' card/install.sh | sed 's/:.*//'); N2=$(grep -nE '^mkdir -p "\$D/backup"' card/install.sh | sed 's/:.*//')
grep -q '^case "$T" in MHS2_\*) NO_INSTALL=' card/unit_conf.sh && [ "${N1:-0}" -gt 0 ] && [ "$N1" -lt "${N2:-0}" ] || bad "install.sh no longer refuses a Delphi unit first (rule 3)"
grep -l '^TESTED=yes' card/units/MHS2_*.conf && bad "a Delphi unit that ran it: then the refusal goes, not only this line (rule 3)"
# any other unit is compared by wlaa_unit, which only reads, and by nothing else
grep -nE 'O_(WRONLY|RDWR|CREAT|TRUNC|APPEND)|fopen|unlink|rename|system *\(|popen|exec[lv]|mkdir|chmod|devctl' wlaa_unit.c && bad "wlaa_unit.c only reads (rule 3)"
grep -q 'if ! unit_ask; then' card/install.sh && grep -q '#include "btstacks.h"' wlaa_unit.c && grep -q 'Written by tools/make_units.py' unit_known.h || bad "a unit without a file in units/ is compared before anything else (rule 3)"
# menu software we have without the rest of the firmware: P4512, built and tested with menu/build.sh and the page's own build, 2026-12-29
[ "$(ls card/units/*.menu)" = card/units/MHI2_ER_VWG13_P4512.menu ] && [ ! -f card/units/MHI2_ER_VWG13_P4512.conf ] && [ "$(sed -n 's/^PAGE_LSD=//p' card/units/*.menu)" = "$(sed -n 's/^LSD_SIZE=//p' card/units/*.menu)" ] && [ "$(sed -n '$s/=.*//p' card/units/*.menu)" = CP_MENU ] || bad "a .menu file: list it here, with both sizes and CP_MENU last (rule 3)"
[ "$(grep -l 'Checked on the unit itself' card/units/*.conf | wc -l | sed 's/ //g')" = 0 ] || bad "an answer of a unit in card/units/: those files come from firmware (rule 3)"

# rule 12: the shared tools are the same file in every project (checked when the others are beside this one)
for r in ../mib-settings ../mib-cluster-map ../mibtoolbox/release/repo; do
    for f in unit_shell_lint.py check_scripts.py; do
        if [ -f "$r/tools/$f" ] && ! cmp -s "$r/tools/$f" "tools/$f"; then echo "NOTE: tools/$f differs from $r"; fi
    done
done

# rule 13: one script changes the start of the unit's menu software, on trains with both facts only
grep -rlE 'lsd\.sh' card --include='*.sh' | grep -vE '^card/cp/(menu|start)\.sh$|^card/(un)?install\.sh$|^card/switch\.sh$|^card/settings_page\.sh$' && bad "another script names lsd.sh (rule 13)"
grep -rnE '(>|mv|cp|sed -i)[^|;#]*lsd\.sh( |"|$)' card --include='*.sh' && bad "lsd.sh is changed outside scripts/lsd_jar.sh (rule 13)"
for f in card/units/*.conf; do
    M=$(sed -n 's/^CP_MENU=//p' "$f"); Z=$(sed -n 's/^LSD_SIZE=//p' "$f")
    case "$M:$Z" in :|own:) ;; eu:[45][0-9][0-9][0-9][0-9][0-9][0-9][0-9]|us:5[0-9][0-9][0-9][0-9][0-9][0-9][0-9]|old:[45][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) ;; *) bad "$f: CP_MENU and LSD_SIZE go together (rule 13)" ;; esac
done
[ "$(grep '^CP_MENU=[euo]' card/units/*.conf | grep -vc '=own')" = 19 ] && [ "$(grep -l '^CP_MENU=own' card/units/*.conf | wc -l | sed 's/ //g')" = 37 ] || bad "19 trains have VW's menu part and 37 ours: change menu/README.md and the README too (rule 13)"
# our own part: Audi and Porsche only, with the place of the picture; their menu switches the screen, we never do
for f in $(grep -l '^CP_MENU=own' card/units/*.conf); do case "$f" in *_AU*|*_POG*) ;; *) bad "$f: our own part is for Audi and Porsche so far (rule 13)" ;; esac; [ "$(grep -cE '^CP_(WIDTH|HEIGHT|WIDTH_MM|HEIGHT_MM|X|Y)=[0-9]+$' "$f")" = 6 ] || bad "$f: size and place of the picture (rule 13)"; done
grep -q '^    SHOW=no; KNOB=yes; INPUT=3$' card/cp/start.sh && grep -q 'echo "video_dmdt = $SHOW"' card/cp/start.sh || bad "on Audi and Porsche the menu shows the picture's window, not the receiver (rule 13)"
for f in scripts/lsd_jar.sh tests/lsd_jar_test.sh; do
    r=../mibtoolbox/release/repo; if [ -f "$r/$f" ] && ! cmp -s "$r/$f" "$f"; then echo "NOTE: $f differs from $r"; fi
done

[ "$(grep -l '^PAGE_LSD=[0-9]*$' card/units/*.conf)" = card/units/MHI2_ER_VWG13_K4525.conf ] || bad "PAGE_LSD: a train the page's own list doesn't have, with the size it is installed beside (rule 3)"
# rule 14: the settings page goes in by its own installer, in the builds page/PINS names, and a page of another card stays
[ "$(grep -cE '^[0-9a-f]{64}  (vw|audi|audi-old|porsche)/MibSettings[a-z0-9-]*\.jar$' page/PINS)" = "$(grep -vc '^#' page/PINS)" ] || bad "page/PINS (rule 14)"
grep -q 'if \[ -d $P \] && \[ ! -f $MARK \]' card/settings_page.sh && grep -q 'page/PINS' build.sh || bad "the page's checks are gone (rule 14)"
# rule 15: nothing goes into the menu software before the safety net, nor without it, and it goes out last. Its lines in lsd.sh
# hold none of the texts by which lsd_jar.sh and the settings page's installers tell the start scripts apart
at() { grep -n -F "$2" "$1" | sed -n '1s/:.*//p'; }
A1=$(at card/install.sh 'net on wireless'); A2=$(at card/install.sh 'switch.sh" cp 1'); A3=$(at card/install.sh 'settings_page.sh" auto')
[ "${A1:-0}" -gt 0 ] && [ "$A1" -lt "${A2:-0}" ] && [ "$A1" -lt "${A3:-0}" ] || bad "install.sh: the safety net comes first (rule 15)"
A1=$(at card/uninstall.sh 'net off wireless'); A2=$(at card/uninstall.sh 'cp/menu.sh" off'); A3=$(at card/uninstall.sh 'settings_page.sh" drop')
[ "${A2:-0}" -gt 0 ] && [ "${A3:-0}" -gt 0 ] && [ "${A1:-0}" -gt "$A2" ] && [ "$A1" -gt "$A3" ] || bad "uninstall.sh: the safety net goes last (rule 15)"
grep -q 'lsd_jar.sh" net loaded || ! sh .*/safety_net.sh arm' card/cp/menu.sh && grep -q 'lsd_jar.sh" net loaded || ! sh .*/safety_net.sh arm' card/settings_page.sh || bad "a part goes into the menu without asking for the safety net (rule 15)"
sh scripts/safety_net.sh block | grep -E '^\$J9 |-Xbootclasspath/p:|find \$BASE_DIR/lsd/jars|Xbootclasspath:\$BOOTCLASSPATH|mib-settings' && bad "the safety net's lines would be taken for something else (rule 15)"
sh scripts/safety_net.sh block | sh -n || bad "the safety net's lines (rule 15)"
grep -q '"/mnt/app/eso/aabt/net_again.sh"' card/aabt.esd && grep -q '^for f in devu-wlaa.so .* net_again.sh ' card/install.sh ||
    bad "\"parts on again\" has to work without the card: install.sh puts it on the unit, the green menu runs it from there (rule 15)"
grep -q 'exec command on "\$@"' scripts/safety_net.sh || bad "the safety net calls itself for ever without \"command\" (rule 15)"
# rule 2: Android Auto, CarPlay and start by itself on after a first install; one place decides which phone was first
grep -q '^if \[ $PUT -eq 1 \] && \[ $FIRST -eq 1 \]; then : > "$A/autostart"' card/install.sh || bad "a first install switches start by itself on, a later one keeps the choice (rule 2)"
grep -q '> "$A/aa_off"' card/install.sh && bad "a first install leaves Android Auto on (rule 2)"
grep -q 'switch.sh" cp 1' card/install.sh || bad "a first install switches CarPlay on, by its own switch and checks (rule 2)"
grep -q '^if \[ $PICTURE -eq 1 \] && \[ $FIRST -eq 1 \] && \[ "$CP_MENU" = own \]; then$' card/install.sh || bad "CarPlay stays off after a first install on Audi and Porsche until a car has run it (rule 2)"
[ "$(grep -c 'wired_ipod_dev = /tmp/wcp.hold' card/cp/start.sh)" = 2 ] && grep -q 'carplay_busy()) {' wlaa_usb.c && grep -q 'if (cp_busy())' aabt_probe.c && grep -q 'if (aa_busy())' wcp_bridge.h || bad "the first phone wins: both sides ask first_phone.h (rule 2)"

python3 -I tests/exe_check_test.py || bad "the program check's own test"
echo "guards: $FAILS failed"
[ "$FAILS" -eq 0 ]
