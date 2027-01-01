#!/bin/sh
# Wireless test: turns one switch over, or sets it (second word 0 or 1). Called by
# aa_switch.sh, cp_switch.sh, boot_switch.sh, skip_switch.sh, call_switch.sh and page_set.sh. The switches are files in /mnt/app/eso/aabt.
. "`dirname "$0"`/lib_app_mount.sh"
trap app_mount_finish EXIT
A=/mnt/app/eso/aabt
case "$1" in
    aa)   F=aa_off;    NAME="Android Auto";    THERE=OFF; GONE=ON ;;
    cp)   F=cp_on;     NAME="CarPlay";         THERE=ON;  GONE=OFF ;;
    boot) F=autostart; NAME="Start by itself"; THERE=ON;  GONE=OFF ;;
    skip) F=skip_off;  NAME="Skip one after 3 short starts"; THERE=OFF; GONE=ON ;;     # read by boot.sh
    direct) F=../lib/mib2h_direct/on; NAME="Direct connection"; THERE=ON; GONE=OFF ;;     # read by wlaa_usb.c at each start of Android Auto
    call) F=call_off;  NAME="Car calls the iPhone"; THERE=OFF; GONE=ON ;;     # read by wcp_call.h before each call
    *) echo "aa, cp, boot, skip, direct or call?"; exit 1 ;;
esac
if [ ! -f $A/unit.conf ]; then echo "Not installed: use Install first."; exit 1; fi
if [ "$1" = direct ] && [ ! -f $A/../lib/mib2h_direct/libwlaa_direct.so ]; then echo "Not on this unit: it needs the cluster map. Install that, then Wireless again."; exit 1; fi
IS=1
if [ -f $A/$F ]; then NOW=$THERE; else NOW=$GONE; fi
if [ "$NOW" = OFF ]; then IS=0; fi
# CarPlay's picture needs its part in the unit's menu software: added when switched on, taken away when switched off.
PART=0
if [ "$1" = cp ] && [ -f $A/cp/menu.sh ]; then PART=1; fi
if [ $PART -eq 1 ] && [ $IS -eq 0 ] && [ "$2" != 0 ] && ! sh $A/cp/menu.sh on; then echo "CarPlay stays off."; exit 1; fi
if [ $PART -eq 1 ] && [ $IS -eq 1 ] && [ "$2" != 1 ] && ! sh $A/cp/menu.sh off; then exit 1; fi
if ! mount -uw "$APP_MOUNT" 2>/dev/null; then echo "Could not change it."; exit 1; fi
APP_WRITABLE=1
if [ "$2" = $IS ]; then :
elif [ -f $A/$F ]; then
    rm -f $A/$F
    if [ -f $A/$F ]; then echo "Could not change it."; exit 1; fi
    NOW=$GONE
else
    if ! : > $A/$F; then echo "Could not change it."; exit 1; fi
    NOW=$THERE
fi
sync
if [ -f $A/page.sh ]; then sh $A/page.sh; fi
if [ "$1" = boot ] || [ "$1" = skip ]; then
    rm -f /mnt/ota/aabt/boots 2>/dev/null
    echo "$NAME: $NOW, from the next restart."
elif [ "$1" = call ]; then
    rm -f /mnt/ota/aabt/calling 2>/dev/null     # calls that ended with btstack don't count any more
    echo "$NAME: $NOW, from the phone's next Bluetooth connection."
elif [ "$1" = direct ]; then
    echo "$NAME: $NOW, from the next connection (OFF = virtual USB phone)."
else
    echo "$NAME: $NOW. Restart the unit, then START."
fi
exit 0
