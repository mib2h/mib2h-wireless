#!/bin/sh
# Our own part of the unit's menu program: on | off | state
#   menu_part.sh on <Mib2hPart.jar> <lsd_jar.sh>     menu_part.sh off <lsd_jar.sh>     menu_part.sh any: is anything of it here?
# The menu starts its parts from a list, bundles.properties. The factory's list is never changed: a copy with one more name lies in our
# folder, and one line of ours in lsd.sh, before the start of the menu, names it. Without the copy or the jar that line does nothing.
# The jar goes in and out with lsd_jar.sh, so the safety net knows it.
PATH=/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/sbin:/mnt/app/armle/usr/bin:/mnt/app/armle/usr/sbin:$PATH
export PATH
set -eu
APP=${LSD_JAR_TEST_APP:-/mnt/app}
LSD=$APP/eso/hmi/lsd/lsd.sh
NEW=$LSD.part_new
DIR=$APP/eso/mib2h/wireless
LIST=$DIR/bundles.properties
NAME=Mib2hPart
CLASS=org.mib2h.part.Part
TAG='# mib2h-wireless: our part of the menu'
RW=0
rw() { if [ -z "${LSD_JAR_TEST_APP:-}" ]; then mount -uw $APP; fi; RW=1; }
finish() { if [ $RW -eq 1 ]; then rm -f "$NEW" "$LIST.new"; if [ -z "${LSD_JAR_TEST_APP:-}" ]; then mount -ur $APP 2>/dev/null || true; fi; fi; }
trap finish 0 1 2 15
refuse() { echo "$1 Nothing changed in the start of the menu." >&2; exit 1; }
without() { awk -v t="$TAG" 'substr($0, length($0) - length(t) + 1) != t' "$LSD"; }
put_lsd()    # $NEW is the wanted lsd.sh: in only when it is readable for the shell and nothing but our lines differ
{
    if ! sh -n "$NEW" 2>/dev/null || ! grep -q jxe "$NEW" || [ "`wc -l < "$NEW"`" -lt 50 ]; then refuse "The new lsd.sh is not right."; fi
    chmod 777 "$NEW" 2>/dev/null || true      # as the factory has it
    mv "$NEW" "$LSD"
}
case "${1:-}" in
on)
    JAR=$2; TOOL=$3
    if [ -r $APP/eso/hmi/lsd/config/bundles.properties ]; then FACTORY=$APP/eso/hmi/lsd/config/bundles.properties; OPTION=bundles.properties
    elif [ -r $APP/eso/hmi/lsd/bundles.properties ]; then FACTORY=$APP/eso/hmi/lsd/bundles.properties; OPTION=lsd.bundles
    else refuse "This unit has no list of menu parts."; fi
    [ -r "$JAR" ] || refuse "$JAR is missing."
    rw; mkdir -p "$DIR"
    # Last in the list: every factory part is started before ours. VW counts its parts (0 to 99): the highest free number is ours.
    awk -v n=$NAME -v c=$CLASS '
        { l = $0; sub(/\r$/, ""); a[NR] = $0 }
        /^Bundle\.Name\.[0-9]+/ { split($0, p, /[. \t=]+/); used[p[3] + 0] = 1 }
        /^Bundle\.Startup\.Lateload[ \t]*=/ { late = NR }
        /^Bundle\.Startup\.Autostart[ \t]*=/ { auto = NR }
        END {
            if (late) { for (i = 99; i > 0 && (i in used); i--); if (!i) exit 1; at = late; name = i } else { at = auto; name = n }
            if (!at || a[at] !~ /[A-Za-z0-9][ \t]*$/) exit 1
            sub(/[ \t]*$/, "," name, a[at])
            for (i = 1; i <= NR; i++) print a[i]
            if (late) { print "Bundle.Name." name " = " n; print "Bundle.Activator." name " = " c } else print n "=" c
        }' "$FACTORY" > "$LIST.new" || refuse "The list of menu parts has another form."
    [ "`grep -c "$CLASS" "$LIST.new"`" = 1 ] || refuse "The copy of the list is not right."
    mv "$LIST.new" "$LIST"
    sh "$TOOL" add $NAME.jar "$JAR" always
    rw
    LINE="if [ -r $LIST ] && [ -r $APP/eso/hmi/lsd/jars/$NAME.jar ]; then VMOPTIONS=\"\$VMOPTIONS -D$OPTION=$LIST\"; fi $TAG"
    without | awk -v l="$LINE" '
        /^[ \t]*\$J9[ \t]/ || /^[ \t]*on[ \t].*\/j9[ \t]/ { print l; n++ } { print } END { exit n ? 0 : 1 }' > "$NEW" || refuse "The start of the menu was not found in lsd.sh."
    put_lsd; sync
    echo "Our part of the menu: on, from the next restart." ;;
off)
    TOOL=$2
    rw
    without > "$NEW"; put_lsd
    sh "$TOOL" remove $NAME.jar
    rw
    rm -rf "$DIR" $APP/eso/hmi/lsd/jars/$NAME.jar $APP/eso/hmi/lsd/jars_off/$NAME.jar "$LSD.before_$NAME"
    # lsd_jar.sh made this folder on the units that load every jar they find: away when nobody else has anything in it
    LEFT=0; for f in $APP/eso/hmi/lsd/jars_off/*; do if [ -e "$f" ]; then LEFT=1; fi; done
    if [ $LEFT -eq 0 ]; then rm -rf $APP/eso/hmi/lsd/jars_off; fi
    sync
    echo "Our part of the menu: taken out." ;;
any)
    if grep -q "$TAG" "$LSD" 2>/dev/null; then exit 0; fi
    for f in "$DIR" $APP/eso/hmi/lsd/jars/$NAME.jar $APP/eso/hmi/lsd/jars_off/$NAME.jar "$LSD.before_$NAME"; do if [ -e "$f" ]; then exit 0; fi; done
    exit 1 ;;
state)
    if [ "`grep -c "$TAG" "$LSD"`" -gt 0 ] && [ -r "$LIST" ] && [ -r $APP/eso/hmi/lsd/jars/$NAME.jar ]; then echo "Our part of the menu: on"; else echo "Our part of the menu: off"; fi ;;
*)  echo "on, off or state?" >&2; exit 2 ;;
esac
