#!/bin/sh
# Run by final/finalScript.sh after the update:
#   menu_ready.sh <card path> <HW> <medium>
# Installs the test (install.sh), or, with a file named UNINSTALL in aabt/, removes it. Result: aabt/update_result.txt.
PATH=/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/sbin:/mnt/app/armle/usr/bin:/mnt/app/armle/usr/sbin:$PATH
export PATH
CARD=$1
D=$CARD/aabt
E=/mnt/app/eso/hmi/engdefs/aabt.esd
# Switched off, so the update doesn't start again at the restart.
if [ -f "$CARD/Swdlautorun.txt" ]; then mv "$CARD/Swdlautorun.txt" "$CARD/_Swdlautorun.txt"; fi
UN=; CHECK=
for f in "$D"/*; do
    case "${f##*/}" in
        *.sh) ;;
        [Uu][Nn][Ii][Nn][Ss][Tt][Aa][Ll][Ll]|[Uu][Nn][Ii][Nn][Ss][Tt][Aa][Ll][Ll].*) UN=1 ;;
        CHECK|CHECK.*|[Cc]heck|[Cc]heck.*) CHECK=1 ;;
    esac
done
{
    echo "AA Bluetooth test, card update (card=$CARD)"
    if [ -n "$UN" ]; then
        sh "$D/uninstall.sh"
    elif [ -n "$CHECK" ]; then
        # Only: could this card be used here? Nothing is installed. The menu screen the update copied goes again.
        . "$D/unit_conf.sh"
        KNOWN=$CONF
        unit_ask; YES=$?
        echo "Unit: $TRAIN"
        if [ $YES -eq 0 ] && [ -n "$NO_INSTALL" ]; then echo "CHECK: YES. Its own programs are the ones we know. But this card does not install on it: $TRAIN is $NO_INSTALL."
        elif [ $YES -eq 0 ]; then echo "CHECK: YES. Its own programs are the ones we know: this card can be used here."
        else echo "CHECK: NO. This card would change nothing here. What is different:"; fi
        cat "$D/unit_check.txt"
        if sh "$D/cp/lsd_jar.sh" net fits 2>/dev/null; then echo "Safety net: it fits this unit's start script."
        else echo "Safety net: it does NOT fit this unit's start script. Nothing would be added to the menu."; fi
        if [ -z "$KNOWN" ]; then echo "We don't have this firmware: please send us this file, nothing private is in it."; fi
        if [ ! -f /mnt/app/eso/aabt/unit.conf ] && [ -f "$E" ] && mount -uw /mnt/app 2>/dev/null; then rm -f "$E"; sync; mount -ur /mnt/app 2>/dev/null; fi
        if [ -n "$NO_INSTALL" ]; then echo "Nothing was installed."
        else echo "Nothing was installed. To install, move CHECK.txt back into its folder and update again."; fi
    else
        # The same install as in the menu, with all its checks. It also writes the menu
        # screen, so it does not matter whether the update copied that.
        if sh "$D/install.sh" && grep "\"$D/install.sh\"" "$E" >/dev/null 2>&1; then
            echo "AABT_OK"
            echo "Installed. After the restart: settings page > Wireless, or green menu > Wireless."
        else
            echo "NOT INSTALLED. See above."
        fi
    fi
} > "$D/update_result.txt" 2>&1
exit 0
