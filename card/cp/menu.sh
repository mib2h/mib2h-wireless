#!/bin/sh
# Wireless CarPlay's part inside the unit's own menu software (chrzanowy/mhi2-wireless-carplay, hmi/):
# it shows the picture, passes on touch and asks for the sound. One Java file, loaded by one line in lsd.sh.
#   menu.sh on      check, copy the file, add the line        (CarPlay switched on)
#   menu.sh off     take the line and the file away again     (CarPlay switched off, uninstall)
#   menu.sh loaded  is the line there?
#   menu.sh log     it may write its log: at every start of the unit, and before the receiver starts
#   menu.sh runs    did the menu software start with it? (after a restart)
# lsd_jar.sh edits lsd.sh: a new file, checked, then moved into place. It counts from the next restart.
# Audi and Porsche (CP_MENU=own): another file, which replaces no class of the menu: part/ and menu_part.sh. Same words, same rules.
H=`dirname "$0"`
APP=/mnt/app
A=$APP/eso/aabt
J=$APP/eso/hmi/lsd/jars
L=$APP/eso/hmi/lsd/lsd.sh
N=WirelessCarPlay.jar
OWN=eso/mib2h/wireless/bundles.properties      # its own list of menu parts, named when the menu software starts
M=/mnt/ota/aabt/menu
WRITABLE=0
finish() { if [ $WRITABLE -eq 1 ]; then mount -ur $APP 2>/dev/null; fi; }
trap finish EXIT
no() { echo "$*"; exit 1; }
free()    # KB free on the partition mounted at $1, picked by its mount point; 0 when unknown
{
    df -k 2>/dev/null | awk -v m=$1 '{ p = $NF; sub(/\/$/, "", p) } p == m && $4 ~ /^[0-9]+$/ { k = $4 } END { print k + 0 }'
}
size() { wc -c < "$1" 2>/dev/null | sed 's/ //g'; }
case "$1" in
    loaded)
        case "`sh "$H/menu_part.sh" state 2>/dev/null`" in *": on") exit 0 ;; esac
        sh "$H/lsd_jar.sh" loaded $N > /dev/null 2>&1; exit $? ;;
    runs)
        pidin ar 2>/dev/null | awk -v j="/lsd/jars/$N" -v o="$OWN" '$2 ~ /\/j9$/ && (index($0, j) || index($0, o)) { f = 1 } END { exit f ? 0 : 1 }'
        exit $? ;;
    log)
        # it only logs while this file is there (two files of 24 KB at most, in $M)
        FREE=`free /mnt/ota`
        if [ $FREE -ge 1024 ] && mkdir -p /ramdisk/wlcp 2>/dev/null; then : > /ramdisk/wlcp/log-space-ok; fi
        exit 0 ;;
    on)
        CP_MENU=; LSD_SIZE=
        if [ -f $A/unit.conf ]; then . $A/unit.conf; fi
        if [ -z "$CP_MENU" ] || [ ! -f "$H/menu.jar" ]; then no "CarPlay's menu part is not made for this train."; fi
        SZ=`ls -l /ifs/lsd.jxe 2>/dev/null | awk '{ print $5 }'`
        if [ "$CP_MENU" != own ] && [ "$SZ" != "$LSD_SIZE" ]; then no "The unit's menu software is ${SZ:-?} bytes, not the $LSD_SIZE of this train. Nothing changed."; fi
        # in the start script, and able to write its marks: only then
        if ! sh "$H/lsd_jar.sh" net loaded || ! sh /mnt/app/eso/mib2h/safety_net.sh arm > /dev/null 2>&1; then
            no "Not without the safety net: use Install again. Nothing changed."
        fi
        FREE=`free $APP`
        if [ $FREE -lt 1024 ]; then no "Less than 1 MB free on $APP. Nothing changed."; fi
        # its own switches, so the first tests write as little as possible: no list of phones is touched, its own
        # settings screen stays away (ours has everything)
        if ! mkdir -p $M 2>/dev/null; then no "No place for the menu part's log. Nothing changed."; fi
        for f in BT_DELETE_WATCH_OFF BT_PRIO_OFF SI_SEED_OFF HMI_APP_DISABLED; do : > $M/$f; done
        rm -f $M/HMI_DISABLED
        if [ ! -f $M/BT_PRIO_OFF ]; then no "No place for the menu part's log. Nothing changed."; fi
        if ! mount -uw $APP 2>/dev/null; then no "Could not change it."; fi
        WRITABLE=1
        if [ "$CP_MENU" = own ]; then
            if ! sh "$H/menu_part.sh" on "$H/menu.jar" "$H/lsd_jar.sh" > /tmp/wcp.menu 2>&1 || ! sh "$H/menu.sh" loaded; then
                sh "$H/menu_part.sh" off "$H/lsd_jar.sh" > /dev/null 2>&1
                sed -n '$p' /tmp/wcp.menu; no "The menu part was not added."
            fi
            exit 0
        fi
        mkdir -p $J
        cp "$H/menu.jar" $J/$N.new 2>/dev/null
        if [ "`size "$H/menu.jar"`" != "`size $J/$N.new`" ] || ! mv $J/$N.new $J/$N; then rm -f $J/$N.new; no "Copying the menu part failed. Nothing changed."; fi
        if ! sh "$H/lsd_jar.sh" add $N > /tmp/wcp.menu 2>&1 || ! sh "$H/lsd_jar.sh" loaded $N; then
            mount -uw $APP 2>/dev/null
            rm -f $J/$N $L.jar_new
            sed -n '$p' /tmp/wcp.menu; no "The menu part was not added."
        fi
        exit 0 ;;
    off)
        if [ -d $M ]; then : > $M/HMI_DISABLED; fi       # the running one goes quiet now
        if sh "$H/menu_part.sh" any; then
            if ! sh "$H/menu_part.sh" off "$H/lsd_jar.sh" > /tmp/wcp.menu 2>&1 || sh "$H/menu_part.sh" any; then
                sed -n '$p' /tmp/wcp.menu; no "THE MENU PART COULD NOT BE REMOVED from lsd.sh."
            fi
        fi
        if sh "$H/lsd_jar.sh" loaded $N > /dev/null 2>&1; then
            if ! sh "$H/lsd_jar.sh" remove $N > /tmp/wcp.menu 2>&1 || sh "$H/lsd_jar.sh" loaded $N; then
                sed -n '$p' /tmp/wcp.menu; no "THE MENU PART COULD NOT BE REMOVED from lsd.sh."
            fi
        fi
        if [ -f $J/$N ] || [ -f $L.before_WirelessCarPlay ]; then
            if ! mount -uw $APP 2>/dev/null; then no "Could not remove the menu part's file."; fi
            WRITABLE=1
            rm -f $J/$N $J/$N.new $L.before_WirelessCarPlay
            sync
        fi
        exit 0 ;;
    *) no "on, off, loaded or runs?" ;;
esac
