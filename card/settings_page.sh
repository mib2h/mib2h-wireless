#!/bin/sh
# The settings page of mib2h-settings (a project of its own), carried on this card in settings/<kind>/.
#   settings_page.sh auto   from install.sh: put it on, unless the owner took it off or another card put one there
#   settings_page.sh on     green menu: put it on
#   settings_page.sh off    green menu: take it off, and leave it off when this is installed again
#   settings_page.sh drop   from uninstall.sh
# The page's own installer does the work: it checks the train and lsd.sh, backs up, writes, reads back.
# A marker says this card put it there. A page from another card is never touched.
D=`dirname "$0"`
D=`cd "$D" && pwd`
mount -uw "`dirname "$D"`" 2>/dev/null   # the card is read-only when the green menu starts this
A=/mnt/app/eso/aabt
L=/mnt/app/eso/hmi/lsd
P=$L/mibsettings
MARK=$P/BY_WIRELESS
LOG="$D/install.log"
say() { echo "$*"; echo "$*" >> "$LOG"; }
rw() { mount -uw /mnt/app 2>/dev/null; }
ro() { sync; mount -ur /mnt/app 2>/dev/null; }
TRAIN=
for f in /net/rcc/dev/shmem/version.txt /dev/shmem/version.txt; do
    if [ -f "$f" ]; then
        TRAIN=`grep "Current train" "$f" | sed 's/Current train = //' | sed -e 's|["'"'"']||g' | sed 's/\r//'`
        break
    fi
done
folder()    # the page made for this train
{
    for d in "$D"/settings/*; do
        if [ ! -f "$d/TRAINS" ] || [ ! -f "$d/install.sh" ]; then continue; fi
        while read -r t rest; do
            case "$t" in ''|'#'*) continue ;; esac
            case "$TRAIN" in "$t"|"$t"_[0-9]*) echo "$d"; return 0 ;; esac
        done < "$d/TRAINS"
    done
    return 1
}
# Backup copies an earlier "off" had to leave, because CarPlay's line or the safety net was in lsd.sh then too, or was when they were made.
tidy()
{
    if [ -d $P ] || [ ! -f $L/lsd.sh.before_MibSettings ]; then return 0; fi
    if awk 'FNR == 1 { f++; s = 0 } /^# mib2h-safety-net begin/ { s = 1 } /^# mib2h-safety-net end/ { s = 0; next } s || /jars\/(WirelessCarPlay|Mib2hPart)\.jar"$/ || /# mib2h-wireless: our part of the menu$/ { next }
        f == 1 { a[++n] = $0; next } { if (a[++m] != $0) d = 1 } END { if (d || m != n) exit 1 }' \
        $L/lsd.sh.before_MibSettings $L/lsd.sh && rw; then
        rm -f $L/lsd.sh.before_MibSettings $L/lsd.sh.mset_old; ro
    fi
    return 0
}
put_on()
{
    d=`folder`
    if [ -z "$d" ]; then say "Settings page: not made for this firmware ($TRAIN). Use the green menu > Wireless."; return 1; fi
    if [ -d $P ] && [ ! -f $MARK ]; then say "Settings page: already here, from another card. It stays as it is."; return 0; fi
    # in the start script, and able to write its marks: only then
    if ! sh "$D/cp/lsd_jar.sh" net loaded || ! sh /mnt/app/eso/mib2h/safety_net.sh arm > /dev/null 2>&1; then
        say "Settings page: not without the safety net. Use the green menu > Wireless."; return 1
    fi
    # a train whose firmware we don't have: only when its menu software is as long as the one the page was made for
    PAGE_LSD=
    if [ -f $A/unit.conf ]; then . $A/unit.conf; fi
    if [ -n "$PAGE_LSD" ] && [ "`ls -l /ifs/lsd.jxe 2>/dev/null | awk '{ print $5 }'`" != "$PAGE_LSD" ]; then
        say "Settings page: this unit's menu software is not the one the page was made for. Use the green menu > Wireless."; return 1
    fi
    if ! sh "$d/install.sh" >> "$LOG" 2>&1; then
        say "Settings page: NOT installed: `grep '^FAILED' "$LOG" | tail -1`"
        return 1
    fi
    if ! rw || ! echo "${d##*/}" > $MARK; then ro; say "Settings page: installed, but not marked as ours."; return 1; fi
    ro
    say "Settings page: ON after a restart of the unit."
    return 0
}
take_off()
{
    if [ ! -d $P ]; then tidy; say "Settings page: not on this unit."; return 0; fi
    if [ ! -f $MARK ]; then say "Settings page: it came from another card, so it stays."; return 0; fi
    # someone else's section: the cluster map takes the page over, but only while it is really installed
    for m in $P/apps/*.msd; do
        if [ ! -f "$m" ]; then continue; fi
        case "${m##*/}" in
            mib2h-wireless.msd) ;;
            mib-cluster-map.msd)
                if [ -d /mnt/app/eso/lib/gal_dualscreen ]; then
                    if rw && : > $P/BY_CLUSTERMAP && rm -f $MARK; then ro; else ro; return 1; fi
                    say "Settings page: stays, the cluster map uses it too."; return 0
                fi ;;
            *) say "Settings page: stays, ${m##*/} uses it too."; return 0 ;;
        esac
    done
    d="$D/settings/`cat $MARK`"
    if [ ! -f "$d/uninstall.sh" ]; then say "Settings page: NOT removed, this card has no uninstaller for it. Use the card it came from."; return 1; fi
    if ! sh "$d/uninstall.sh" >> "$LOG" 2>&1 || [ -d $P ]; then say "Settings page: NOT removed. See aabt/install.log."; return 1; fi
    tidy
    say "Settings page: OFF after a restart of the unit."
    return 0
}
case "$1" in
    auto) if [ -f $A/page_off ]; then say "Settings page: you switched it off, so it stays off."; exit 0; fi
          put_on ;;
    on)   if [ ! -d $A ]; then say "Install the wireless test first."; exit 1; fi
          put_on || exit 1
          if rw; then rm -f $A/page_off; ro; fi
          sh "$D/page_section.sh" ;;
    off)  take_off || exit 1
          if [ -d $A ] && rw; then : > $A/page_off; ro; fi ;;
    drop) take_off ;;
    *)    echo "settings_page.sh auto, on, off or drop"; exit 1 ;;
esac
