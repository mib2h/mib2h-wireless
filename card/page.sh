#!/bin/sh
# Wireless: the values the shared settings page shows, /tmp/wlaa.page. Memory
# only, and for root only: it holds the hotspot's name and password, as the
# unit's own menu shows them. Written again after every change.
A=/mnt/app/eso/aabt
P=/tmp/wlaa.page
if [ ! -f $A/unit.conf ]; then rm -f $P; exit 0; fi
AA=1; CP=0; BOOT=0; SKIP=1; DIR=0; CALL=1; WIFI=paused; HS=0; WIDTH=40
if [ -f $A/aa_off ]; then AA=0; fi
if [ -f $A/cp_on ]; then CP=1; fi
if [ -f $A/autostart ]; then BOOT=1; fi
if [ -f $A/skip_off ]; then SKIP=0; fi
if [ -f $A/call_off ]; then CALL=0; fi
if [ -f $A/../lib/mib2h_direct/on ]; then DIR=1; fi
if [ -f $A/wifi_mode ]; then WIFI=`cat $A/wifi_mode`; fi
STATE=`$A/wlaa_hotspot state < /dev/null 2>/dev/null`
if [ "$STATE" = on ]; then HS=1; fi
if [ -f $A/hotspot_width ]; then WIDTH=20; fi
if [ -f $A/hotspot_channel ]; then CH=`cat $A/hotspot_channel`; else CH=`$A/wlaa_hotspot channel < /dev/null 2>/dev/null`; fi
if [ -f /tmp/wlaa.hotspot_new ]; then
    NAME="changed: restart the unit"; KEY="changed: restart the unit"
else
    NAME=`sed -n 's/^ *SSID="\(.*\)" *$/\1/p' /tmp/uaputl.cfg 2>/dev/null | sed -n 1p`
    KEY=`cat /tmp/wlaa.key 2>/dev/null`
    if [ -z "$NAME" ]; then NAME="not running"; fi
    if [ -z "$KEY" ]; then KEY="known after Start"; fi
fi
if [ $CP -eq 1 ] && [ -f $A/cp/menu.sh ]; then sh $A/cp/menu.sh log; fi
# "Start by itself": how it went when the unit came on, from boot.sh's log, in a few words
if [ $BOOT -eq 0 ]; then
    LAST="switched off"
else
    case "`sed -n 1p /tmp/wlaa.boot 2>/dev/null`" in
        "") LAST="not yet" ;;
        "waiting for"*) LAST="waiting for the unit" ;;
        "started by itself"*) LAST="done"; if grep -q '^Not everything started' /tmp/wlaa.boot; then LAST="only partly"; fi ;;
        "NOT STARTED this time"*) LAST="left out after 3 short starts" ;;
        *) LAST=`sed -n '1s/^not started/left out/p' /tmp/wlaa.boot` ;;
    esac
fi
umask 077
rm -f $P
{
    echo "ANDROID_AUTO=$AA"
    echo "CARPLAY=$CP"
    echo "START_BY_ITSELF=$BOOT"
    echo "LAST_START=$LAST"
    echo "SKIP_SHORT=$SKIP"
    echo "DIRECT=$DIR"
    echo "CALL_IPHONE=$CALL"
    echo "HOTSPOT=$HS"
    echo "HOTSPOT_CHANNEL=$CH"
    echo "HOTSPOT_WIDTH=$WIDTH"
    echo "CAR_WIFI=$WIFI"
    echo "HOTSPOT_NAME=$NAME"
    echo "HOTSPOT_PASSWORD=$KEY"
} > $P
exit 0
