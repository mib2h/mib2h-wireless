# Which unit is this? Sourced by install.sh and uninstall.sh (D is the card's folder): sets TRAIN, as the unit writes it,
# and CONF, the file with its facts, or nothing.
# A train with a file in units/ was compared with its firmware on a computer. For any other one unit_ask compares the
# unit's own programs, with the same questions (wlaa_unit.c). It changes nothing on the unit.
TRAIN=
for f in /net/rcc/dev/shmem/version.txt /dev/shmem/version.txt; do
    if [ -f "$f" ]; then
        TRAIN=`grep "Current train" "$f" | sed 's/Current train = //' | sed -e 's|["'"'"']||g' | sed 's/\r//'`
        break
    fi
done
CONF=
T=`echo "$TRAIN" | awk '{ print toupper($0) }'`      # AU37x here, AU37X there
for f in "$D"/units/*.conf; do
    N=`sed -n 's/^TRAIN=//p' "$f"`
    if [ -n "$N" ]; then case "$T" in "$N"|"$N"_*) CONF=$f ;; esac; fi
done
# Delphi's units have the same programs, so the check may say yes. How to install on one, and how to get one back that doesn't
# start, nobody knows yet: whoever installs asks this first.
NO_INSTALL=
case "$T" in MHS2_*) NO_INSTALL="a Delphi unit. How to install on one, and how to get it back when it doesn't start, is not known yet" ;; esac
# The answer stays on the card: in unit_check.txt, and with a yes as this train's file in units/, unless there is one from a firmware.
unit_ask()
{
    CONF=; CHECK="$D/unit_check.txt"
    "$D/wlaa_unit" "$TRAIN" < /dev/null > "$CHECK" 2>/dev/null; RC=$?
    if ! grep -E '^(TRAIN=|no: )' "$CHECK" > /dev/null 2>&1; then      # a unit that starts no programs from the card: from memory
        cp "$D/wlaa_unit" /tmp/wlaa_unit 2>/dev/null; chmod 755 /tmp/wlaa_unit 2>/dev/null
        /tmp/wlaa_unit "$TRAIN" < /dev/null > "$CHECK" 2>/dev/null; RC=$?
        rm -f /tmp/wlaa_unit
    fi
    if grep '^no: ' "$CHECK" > /dev/null 2>&1; then return 1; fi
    N=`sed -n 's/^TRAIN=//p' "$CHECK" 2>/dev/null`
    if [ $RC -ne 0 ] || [ -z "$N" ]; then echo "no: the check did not run on this unit ($RC)" > "$CHECK"; return 1; fi
    if [ -f "$D/units/$N.conf" ] && ! grep "Checked on the unit itself" "$D/units/$N.conf" > /dev/null; then CONF="$D/units/$N.conf"; return 0; fi
    # a train whose menu software we know: CarPlay's and the page's facts. CP_MENU is the last line: without it there is no CarPlay
    if [ -f "$D/units/$N.menu" ]; then cat "$D/units/$N.menu" >> "$CHECK"; fi
    cp "$CHECK" "$D/units/$N.conf" 2>/dev/null
    if [ "`wc -c < "$D/units/$N.conf" 2>/dev/null`" != "`wc -c < "$CHECK"`" ]; then
        rm -f "$D/units/$N.conf"; echo "no: the card could not be written" > "$CHECK"; return 1
    fi
    CONF="$D/units/$N.conf"
    return 0
}
