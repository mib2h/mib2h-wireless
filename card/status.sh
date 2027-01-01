#!/bin/sh
# Wireless Android Auto test: what is installed and what happened this boot.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null   # the card is read-only when the green menu starts this
B=/mnt/app/eso/bin/apps/btstack
# The names of phones stay out of the copy: devices=['NAME' svc=1, 'NAME' svc=2] and name='NAME' reason=
no_names()
{
    awk -v q="'" '{
        i = index($0, "devices=[")
        if (i) {
            n = split(substr($0, i + 9), p, q " svc="); o = substr($0, 1, i + 8)
            for (k = 1; k < n; k++) o = o substr(p[k], 1, index(p[k], q)) "-" q " svc="
            $0 = o p[n]
        }
        i = index($0, "name=" q)
        if (i) { r = substr($0, i + 6); j = index(r, q " reason="); $0 = substr($0, 1, i + 5) "-" (j ? substr(r, j) : q) }
        print
    }'
}
echo "btstack: `wc -c < $B 2>/dev/null | sed 's/ //g'` bytes (the wrapper is small)"
if [ -f $B.aabt-factory ]; then echo "test installed"; else echo "test not installed"; fi
if [ -f /mnt/app/eso/aabt/off ]; then echo "switched OFF"; fi
A=/mnt/app/eso/aabt
if [ -f $A/unit.conf ]; then
    . $A/unit.conf
    echo "train: $TRAIN, run in a car before: ${TESTED:-no}"
    echo "Android Auto: `if [ -f $A/aa_off ]; then echo off; else echo on; fi`, CarPlay: `if [ -f $A/cp_on ]; then echo on; else echo off; fi`, start by itself: `if [ -f $A/autostart ]; then echo on; else echo off; fi`, skip one after 3 short starts: `if [ -f $A/skip_off ]; then echo off; else echo on; fi`"
fi
if [ -f /mnt/app/eso/mib2h/safety_net.sh ]; then
    sh /mnt/app/eso/mib2h/safety_net.sh state
    echo "  last watched start: `cat /mnt/ota/mib2h/last 2>/dev/null || echo none yet`"
else echo "Safety net: not on this unit"; fi
if [ -f "$D/wlaa_unit" ]; then      # the check for units we have no firmware of (unit_conf.sh), tried on every unit: it only reads
    "$D/wlaa_unit" "${TRAIN:-none}" < /dev/null > "$D/unit_check.txt" 2>/dev/null
    echo "unit check ($?): `sed -n 1p "$D/unit_check.txt" 2>/dev/null`"
fi
P=/mnt/app/eso/hmi/lsd/mibsettings
S="not on this unit"
if [ -d $P ]; then S="from another card"; fi
if [ -f $P/BY_WIRELESS ]; then S="from this card, made for `cat $P/BY_WIRELESS`"; fi
echo "settings page: $S"
if [ -f /tmp/mib-settings.log ]; then cp /tmp/mib-settings.log "$D/settings_page_tmp.log" 2>/dev/null; fi
if [ -f /tmp/wlaa.boot ]; then echo "at this start: `sed -n 1p /tmp/wlaa.boot`"; cp /tmp/wlaa.boot "$D/wlaa_boot_tmp.log" 2>/dev/null; fi
if [ -f $A/wlaa_hotspot ]; then
    echo "hotspot: chosen channel `cat $A/hotspot_channel 2>/dev/null || echo none`, width `cat $A/hotspot_width 2>/dev/null || echo 40`; running: `$A/wlaa_hotspot running < /dev/null 2>/dev/null` (channel, MHz)"
fi
if [ -f /tmp/wlaa_hotspot.log ]; then
    cp /tmp/wlaa_hotspot.log "$D/wlaa_hotspot_tmp.log" 2>/dev/null
    echo "--- hotspot:"; tail -3 /tmp/wlaa_hotspot.log
fi
if [ -f $A/cp/menu.sh ]; then
    echo "CarPlay's menu part: `if sh $A/cp/menu.sh runs; then echo running; elif sh $A/cp/menu.sh loaded; then echo "added, restart the unit"; else echo "not added"; fi`; it says: `sed -n 's/^state=//p' /ramdisk/wlcp/hmi/state 2>/dev/null`"
    for f in hmi.log hmi.log.1; do if [ -f /mnt/ota/aabt/menu/$f ]; then no_names < /mnt/ota/aabt/menu/$f > "$D/cp_menu_$f" 2>/dev/null; fi; done
    if [ -f /tmp/mib2h-part.log ]; then no_names < /tmp/mib2h-part.log > "$D/cp_menu_part.log" 2>/dev/null; fi
fi
if [ -d /ramdisk/wlcp ]; then            # CarPlay's picture; the settings are never copied
    echo "--- CarPlay picture test: `cat /tmp/wcp.status 2>/dev/null`"
    for n in airplayd wlcpd wlcp-bonjour airplayd-stats; do
        if [ -f /ramdisk/wlcp/$n.log ]; then cp /ramdisk/wlcp/$n.log "$D/cp_$n.log" 2>/dev/null; fi
        if [ -f /ramdisk/wlcp/$n.check ]; then cp /ramdisk/wlcp/$n.check "$D/cp_$n.check.log" 2>/dev/null; fi
    done
fi
if [ -f $A/cp_on ]; then
    echo "car calls the iPhone: `if [ -f $A/call_off ]; then echo off; else echo on; fi`; last: `cat /tmp/wcp.call 2>/dev/null || echo no call yet`"
    if [ -f /mnt/ota/aabt/calling ]; then echo "  calls that ended with Bluetooth's end: `cat /mnt/ota/aabt/calling`"; fi
fi
if [ -f /tmp/wcp.log ]; then
    cp /tmp/wcp.log "$D/wcp_tmp.log" 2>/dev/null
    echo "--- CarPlay: `cat /tmp/wcp.status 2>/dev/null`"; tail -6 /tmp/wcp.log
fi
if [ -f /tmp/aabt.started ]; then echo "this boot: btstack was started with the test library"; fi
if [ -f /tmp/wlaa.off ]; then echo "wireless: stopped"
elif [ -f /tmp/wlaa.ready ]; then echo "wireless: switched on; `cat /tmp/wlaa.state 2>/dev/null`"
elif [ -f /tmp/wlaa.loaded ]; then echo "wireless: started, but not listening"
else echo "wireless: not started since the restart"; fi
echo "the car's own Wi-Fi: `cat /tmp/wlaa.wifi_mode 2>/dev/null || echo normal, not started`"
if [ -f /tmp/wlaa.wifi_paused ]; then echo "  stopped right now"; fi
if [ -f /tmp/wlaa_wifi.log ]; then
    cp /tmp/wlaa_wifi.log "$D/wlaa_wifi_tmp.log" 2>/dev/null
    tail -4 /tmp/wlaa_wifi.log
fi
if [ -f /mnt/app/eso/lib/mib2h_direct/libwlaa_direct.so ] && [ -f "$D/direct/log.sh" ]; then echo "--- direct way:"; sh "$D/direct/log.sh"; fi
if [ -f /tmp/wlaa.log ]; then
    cp /tmp/wlaa.log "$D/wlaa_tmp.log" 2>/dev/null
    echo "--- USB half:"; tail -8 /tmp/wlaa.log
fi
{
    netstat -an 2>/dev/null | grep "[.:]${AP_PORT:-7501} "
    ifconfig uap0 2>/dev/null | sed -e 's/bssid .* chan/chan/' -e '/ssid/d' -e '/address/d' -e '/inet6/d'      # its name and hardware address stay out (rule 8)
    echo "addresses given to devices on the hotspot: `grep -c 'DHCPACK(uap0)' /tmp/dnsmasq.log 2>/dev/null`"
    /mnt/app/armle/sbin/pfctl -v -s rules 2>/dev/null | awk '/7500:7501/ || /7510:7514/ || /7520:7527/ || /49152/ { n = 3 } n > 0 { print; n-- }'
} > "$D/network_tmp.log" 2>&1
if [ -f /tmp/aabt.status ]; then echo "service: `cat /tmp/aabt.status`"; else echo "service: not registered (yet)"; fi
if [ -f /tmp/aabt.log ]; then
    cp /tmp/aabt.log "$D/aabt_tmp.log" 2>/dev/null
    echo "--- last lines (whole log copied to the card):"; tail -12 /tmp/aabt.log
fi
