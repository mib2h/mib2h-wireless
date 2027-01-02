#!/bin/sh
# Wireless Android Auto test: install. Trains with a file in units/, and units whose own programs are the known ones (unit_conf.sh).
#   by the card's software update, green menu > Wireless > 4, or sh <card>/aabt/install.sh
# Checks first, backs up, then changes: the factory btstack becomes
# btstack.aabt-factory and a wrapper takes its place; the test library and
# the green-menu screen Wireless are added. Undo: uninstall.sh.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null   # the card is read-only when the green menu starts this
. "$D/lib_app_mount.sh"
B=/mnt/app/eso/bin/apps/btstack
FAC=$B.aabt-factory
A=/mnt/app/eso/aabt
E=/mnt/app/eso/hmi/engdefs/aabt.esd
LOG="$D/install.log"
say() { echo "$*"; echo "$*" >> "$LOG"; }
NEW_FAC=0; NEW_PORTS=0
finish() { app_mount_finish; }
# A failed first install takes its own files away again: the factory btstack was never moved.
undo()
{
    rm -f "$B.aabt-new"
    if [ $NEW_PORTS -eq 1 ]; then sh "$D/cp/ports.sh" close; fi
    if [ "$NEW_FAC" -eq 1 ]; then rm -f "$FAC"; rm -rf "$A"; rm -f /mnt/app/eso/hmi/lsd/mibsettings/apps/mib2h-wireless.*; fi
    sync
}
trap finish EXIT
say "=== aabt install"
# chrzanowy's project has its own program in btstack's place: say so when we refuse for that
other() { if [ -d /mnt/app/wlcp ]; then say "Another wireless CarPlay is installed here (/mnt/app/wlcp). Remove it with its own card first."; fi; }

. "$D/unit_conf.sh"
if [ -z "$CONF" ] || grep "Checked on the unit itself" "$CONF" > /dev/null; then      # nobody here has its firmware
    if ! unit_ask; then
        say "Not supported yet: $TRAIN. Nothing changed."
        say "What is different here (also in aabt/unit_check.txt on the card, nothing private in it):"
        say "`cat "$D/unit_check.txt" 2>/dev/null`"
        other
        exit 1
    fi
    say "We don't have this firmware. Its own programs were compared instead: they are the ones we know."
fi
if [ -n "$NO_INSTALL" ]; then say "Not installed: $TRAIN is $NO_INSTALL. Nothing changed."; exit 1; fi
say "Unit: $TRAIN"
FIRST=1
if [ -f "$A/unit.conf" ]; then FIRST=0; fi
TESTED=no; CP_MENU=
. "$CONF"
BAK="$D/backup/btstack.$TRAIN"      # one card may visit several cars
for f in unit_conf.sh wlaa_unit libaabt_probe.so devu-wlaa.so wlaa_wifi wlaa_hotspot wcp_bt wlaa_start.sh boot.sh btstack_wrapper.sh aabt.esd lib_app_mount.sh \
    wlaa_stop.sh switch.sh wifi_mode.sh page.sh page_set.sh hotspot_switch.sh hotspot_radio.sh hotspot_new.sh hotspot_old.sh mib2h-wireless.msd mib2h-wireless.idx \
    settings_page.sh page_section.sh page_switch.sh cp/menu.sh cp/menu_part.sh cp/lsd_jar.sh cp/ports.sh safety_net.sh net_again.sh; do
    if [ ! -f "$D/$f" ]; then say "Missing $D/$f. Nothing changed."; exit 1; fi
done

# Which file is the factory program right now.
if [ -f "$FAC" ]; then
    SRC=$FAC; say "Already installed once: updating the test files."
else
    SRC=$B
fi
SZ=`wc -c < "$SRC" 2>/dev/null | sed 's/ //g'`
if [ "$SZ" != "$BTSTACK_SIZE" ]; then
    say "btstack is $SZ bytes, not the $BTSTACK_SIZE of this train's factory program. Nothing changed."
    other
    exit 1
fi

# Backup on the card first (rule 14), checked.
mkdir -p "$D/backup"
if [ ! -f "$BAK" ]; then
    cp "$SRC" "$BAK" 2>/dev/null
fi
BSZ=`wc -c < "$BAK" 2>/dev/null | sed 's/ //g'`
if [ "$BSZ" != "$BTSTACK_SIZE" ]; then
    say "Could not back up btstack to the card ($BSZ bytes). Nothing changed."
    rm -f "$BAK"
    exit 1
fi
say "Backup on the card: $BAK ($BSZ bytes)"

PICTURE=0
if [ -n "$CP_MENU" ] && [ -f "$D/cp/airplayd" ] && [ -f "$D/cp/wlcpd" ] && [ -f "$D/cp/wlcp-bonjour" ] && [ -f "$D/cp/menu/$CP_MENU.jar" ]; then PICTURE=1; fi
FREE=`free_kb $APP_MOUNT`
if [ -z "$FREE" ] || [ "$FREE" -lt 6144 ]; then
    say "Only ${FREE:-?} KB free on $APP_MOUNT (6144 needed). Nothing changed."
    exit 1
fi
if ! mount -uw "$APP_MOUNT" 2>/dev/null; then say "Cannot remount $APP_MOUNT read-write. Nothing changed."; exit 1; fi
APP_WRITABLE=1
if ! can_write /mnt/app/eso/bin/apps; then say "$APP_MOUNT is not writable. Nothing changed."; exit 1; fi

# 1. The factory program beside the wrapper (copy, check, then rename).
if [ ! -f "$FAC" ]; then
    cp -p "$B" "$FAC.new" 2>/dev/null
    S2=`wc -c < "$FAC.new" 2>/dev/null | sed 's/ //g'`
    if [ "$S2" != "$BTSTACK_SIZE" ]; then rm -f "$FAC.new"; say "Copy of btstack failed. Nothing changed."; exit 1; fi
    mv "$FAC.new" "$FAC" || { rm -f "$FAC.new"; say "Rename failed. Nothing changed."; exit 1; }
    NEW_FAC=1
fi
chmod 755 "$FAC"
# CarPlay's ports in the car's firewall, checked and backed up first. Without them there is no CarPlay part.
if [ $PICTURE -eq 1 ]; then
    if sh "$D/cp/ports.sh" open "$D/backup/firewall.$TRAIN" > /tmp/wcp.ports 2>&1; then
        if ! grep already /tmp/wcp.ports > /dev/null; then NEW_PORTS=1; fi
    else PICTURE=0; fi
    say "`cat /tmp/wcp.ports`"
    if [ $PICTURE -eq 0 ]; then say "So CarPlay is left out; Android Auto is installed."; fi
fi
# 2. Test files.
mkdir -p "$A"
put()    # <file on the card> <name on the unit>
{
    cp "$1" "$A/$2.new" 2>/dev/null
    L1=`wc -c < "$1" | sed 's/ //g'`
    L2=`wc -c < "$A/$2.new" 2>/dev/null | sed 's/ //g'`
    if [ "$L1" != "$L2" ] || ! chmod 755 "$A/$2.new" || ! mv "$A/$2.new" "$A/$2"; then rm -f "$A/$2.new"; return 1; fi
    return 0
}
PUT=1
if ! put "$CONF" unit.conf; then PUT=0; fi
for f in devu-wlaa.so wlaa_wifi wlaa_hotspot wcp_bt wlaa_start.sh boot.sh net_again.sh lib_app_mount.sh wlaa_stop.sh switch.sh wifi_mode.sh page.sh page_set.sh hotspot_switch.sh hotspot_radio.sh hotspot_new.sh hotspot_old.sh libaabt_probe.so; do
    if [ $PUT -eq 1 ] && ! put "$D/$f" $f; then PUT=0; fi
done
# CarPlay's picture (step 2): only when its programs are on this card, on trains they were made for.
if [ $PUT -eq 1 ] && [ $PICTURE -eq 1 ]; then
    mkdir -p "$A/cp"
    for f in airplayd wlcpd wlcp-bonjour start.sh menu.sh menu_part.sh lsd_jar.sh ports.sh; do
        if [ $PUT -eq 1 ] && ! put "$D/cp/$f" cp/$f; then PUT=0; fi
    done
    if [ $PUT -eq 1 ] && ! put "$D/cp/menu/$CP_MENU.jar" cp/menu.jar; then PUT=0; fi
elif [ $PUT -eq 1 ] && [ -d "$A/cp" ]; then
    if sh "$D/cp/menu.sh" off && mount -uw "$APP_MOUNT" 2>/dev/null; then rm -rf "$A/cp"
    else say "CarPlay's menu part could not be taken away: uninstall, then install again."; fi
fi
if [ $PICTURE -eq 0 ]; then sh "$D/cp/ports.sh" close; fi
# A first install switches Android Auto, CarPlay (where it has a picture) and "Start by itself" on: who installs
# this wants it (owner, 2026-12-28). The first phone wins. A later install keeps the choices made.
# Not CarPlay on Audi and Porsche, until a car has run it there (owner, 2027-01-02).
if [ $PUT -eq 1 ] && [ $FIRST -eq 1 ]; then : > "$A/autostart" || PUT=0; fi
if [ $PUT -eq 0 ]; then
    undo; say "Copying the test files failed. The Bluetooth program was not changed."; exit 1
fi
rm -f "$A/off"
rm -f /mnt/ota/aabt/boots /mnt/ota/aabt/calling 2>/dev/null      # earlier short starts don't count against this card
# 3. Green-menu screen, pointing at this card. What it runs from the unit (row 7) stays as it is.
mkdir -p /mnt/app/eso/hmi/engdefs
sed "s|\"/fs/[^\"]*/aabt/|\"$D/|" "$D/aabt.esd" > "$E.new" && mv "$E.new" "$E" || say "Green-menu screen not added."
# 4. The wrapper last: written beside, checked, then put in place.
cp "$D/btstack_wrapper.sh" "$B.aabt-new" && chmod 755 "$B.aabt-new" &&
    grep -q "aabt" "$B.aabt-new" && mv "$B.aabt-new" "$B" || {
    undo; say "Wrapper not installed: the factory btstack stays in place."; exit 1; }
sync
# The safety net, before anything goes into the menu software: should the menu not come up, the next start leaves the added
# parts out. Where it doesn't fit, nothing is added there (menu.sh and settings_page.sh ask for it). Every install makes it watch.
if sh "$D/cp/lsd_jar.sh" net on wireless "$D/safety_net.sh" > /tmp/wcp.net 2>&1 && sh /mnt/app/eso/mib2h/safety_net.sh arm >> /tmp/wcp.net 2>&1; then
    say "Safety net: on, it watches the next three starts."
else say "SAFETY NET NOT ON: `sed -n '$p' /tmp/wcp.net`"; say "So nothing new is added to the unit's menu."; fi
rm -f /tmp/wcp.net
mount -uw "$APP_MOUNT" 2>/dev/null
# CarPlay's menu part. On from a first install; and again when CarPlay was on already: it may be a newer one.
if [ $PICTURE -eq 1 ] && [ $FIRST -eq 1 ] && [ "$CP_MENU" = own ]; then
    say "CarPlay: off. No Audi or Porsche has run it yet. To try it: settings page, or green menu > Wireless > WirelessSettings > 3."
elif [ $PICTURE -eq 1 ] && [ $FIRST -eq 1 ]; then
    if sh "$A/switch.sh" cp 1 > /tmp/wcp.first 2>&1; then say "CarPlay: on."; else say "CarPlay stays off: `sed -n 1p /tmp/wcp.first`"; fi
    rm -f /tmp/wcp.first
elif [ $PICTURE -eq 1 ] && [ -f "$A/cp_on" ]; then
    if ! sh "$A/cp/menu.sh" on; then say "CarPlay's menu part was not added: switch CarPlay off and on."; fi
fi
# 5. The settings page (on by default), then our section on it. Without it the green menu does the same.
sh "$D/settings_page.sh" auto
sh "$D/page_section.sh" | while read -r l; do say "$l"; done
sh "$A/page.sh"
# 6. The direct way, on every train. It has its own checks and needs the cluster map; when one says no,
# nothing is changed and Android Auto goes through the virtual USB phone.
if [ -f "$D/direct/install.sh" ]; then
    if sh "$D/direct/install.sh" > /tmp/wlaa.direct_out 2>&1; then say "Direct way: `if [ -f /mnt/app/eso/lib/mib2h_direct/on ]; then echo "installed and on"; else echo "installed, switched off"; fi`."
    else say "Direct way: not installed, the virtual USB phone is used. `sed -n '$p' /tmp/wlaa.direct_out`"; fi
    rm -f /tmp/wlaa.direct_out
    sh "$A/page.sh"
fi
say "Installed. Restart the unit (hold the volume knob; Audi A6/A7: MENU, main knob and upper right button together)."
if [ "$TESTED" != yes ]; then
    say "NOT TESTED in a car with this firmware: it was only compared with the tested one."
fi
if [ -f "$A/aa_off" ] && [ ! -f "$A/cp_on" ]; then
    say "Android Auto and CarPlay are off. Switch one or both on (settings page or green menu > Wireless), restart the unit, then Start."
fi
say "Then: settings page > Wireless, or green menu > Wireless."
exit 0
