#!/bin/sh
# Card test in the unit simulator image, run by build.sh. btstack is a stand-in script padded to
# the factory size that prints how it was started, so the wrapper is really run too.
# It deletes and replaces system files: only ever inside the simulator container.
if [ ! -f /.dockerenv ] || [ ! -d /simtools ] || [ ! -d /w/dist/aabt-step2b ]; then echo "only in the simulator container"; exit 2; fi
T=/simtools; PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $*"; }
B=/mnt/app/eso/bin/apps/btstack; E=/mnt/app/eso/hmi/engdefs/aabt.esd
mkdir -p /mnt/ota; snap() { find /mnt/app /mnt/ota /mnt/system/etc/pf*.conf* -type f | $T/sort | while read f; do $T/md5sum "$f"; done; ls -l $B /mnt/app/eso/hmi/lsd/lsd.sh /mnt/system/etc/pf*.conf 2>/dev/null | awk '{ print $1, $NF }'; }
unit()
{
    rm -rf /mnt/app/eso /mnt/ota/aabt /mnt/ota/mib2h /tmp/mib2h.safety_net /dev/ooc /tmp/wcp* /tmp/uaputl.cfg /tmp/hs_calls /tmp/sim_hs /tmp/sim_ch /tmp/sim_no* /fs /net/rcc/dev/shmem /tmp/aabt* /tmp/wlaa* /tmp/devu-wlaa.so /tmp/mnt_args /tmp/sim_free
    mkdir -p /mnt/app/eso/bin/apps /mnt/app/eso/hmi/engdefs /net/rcc/dev/shmem ${1:-/fs/sda0}
    CARD=${1:-/fs/sda0}; D=$CARD/aabt
    cp -R /w/dist/aabt-step2b/. $CARD/
    if [ -n "$NOPAGE" ]; then rm -rf $D/settings; fi
    if [ -n "$NOPIC" ]; then rm -rf $D/cp/airplayd $D/cp/wlcpd $D/cp/wlcp-bonjour $D/cp/menu $D/cp/LICENSES; fi
    rm -rf /mnt/system/etc/pf* /mnt/system/etc/eso; mkdir -p /mnt/system/etc /mnt/app/armle/sbin; for x in pf pf.ecm0 pf.mlan0 pf.ppp0; do pfconf $x > /mnt/system/etc/$x.conf; done; rm -f /tmp/sim_pf*; fwload
    mkdir -p /mnt/app/eso/hmi/lsd/jars /ifs; lsdsh > /mnt/app/eso/hmi/lsd/lsd.sh; lsdsize 55840541; if [ -n "$AUDI" ]; then audi "$AUDI"; fi
    { echo '#!/bin/sh'; echo 'echo "factory preload=$LD_PRELOAD on=$AABT_ON args=$*"; exit 0'; } > $B
    n=$((${SIZE:-1846503} - `wc -c < $B`)); head -c $n /dev/zero >> $B; chmod 777 $B /mnt/app/eso/hmi/lsd/lsd.sh      # the factory's modes
    echo "Current train = '${TRAIN_NOW:-MHI2_ER_VWG13_P4521_2}'" > /net/rcc/dev/shmem/version.txt
    snap > /tmp/s0
    cp $D/GEM/aabt.esd $E          # what the update itself copies
    snap > /tmp/s1
}
# the car's firewall files, as short as ports.sh accepts them: our own words, the unit's one line that matters. pfctl is a
# stand-in: -nf refuses a file with "BAD" in it, -s rules shows what was loaded at the last start (fwload)
pfconf()
{
    echo "# $1"; echo 'wlan_if    = "uap0"'; echo '# WLAN to WLAN traffic'
    echo 'block in quick on $wlan_if from any to ($wlan_if)'; echo 'pass out quick on $wlan_if all keep state allow-opts'
}
fwload()
{
    cat /mnt/system/etc/pf.conf | sed 's/\$wlan_if/uap0/g' > /tmp/sim_rules
    { echo '#!/bin/sh'; echo 'if [ "$1" = -nf ]; then [ ! -f /tmp/sim_pfbad ] || ! grep -q mib2h "$2"; exit $?; fi'; echo 'case "$*" in "-s rules"|"-v -s rules") cat /tmp/sim_rules ;; *) echo "$*" >> /tmp/sim_pfcalls ;; esac'; } > /mnt/app/armle/sbin/pfctl
    chmod 755 /mnt/app/armle/sbin/pfctl
}
# the unit's start script of its menu software, as short as lsd_jar.sh accepts it, with someone else's jar in it
lsdsh()
{
    echo '#!/bin/sh'; echo 'BASE_DIR=/eso/hmi'; echo 'export J9="on -p 12 /ifs/jre/bin/j9"'; i=0; while [ $i -lt 110 ]; do echo "# line $i"; i=$((i+1)); done
    echo 'BOOTCLASSPATH="-Xbootclasspath/a:/ifs/lsd.jxe:/ifs/jre/lib/charconv.zip"'
    echo 'BOOTCLASSPATH="$BOOTCLASSPATH -Xbootclasspath/p:$BASE_DIR/lsd/jars/NavActiveIgnore.jar"'
    echo '$J9 $VMOPTIONS $BOOTCLASSPATH -jxe /ifs/lsd.jxe &'
}
# an Audi or Porsche: the unit's own start script and its list of menu parts when they are given (LSDS), else short ones of the same form
audi()
{
    X=/mnt/app/eso/hmi/lsd
    if [ -f /lsds/$1/lsd.sh ] && [ -f /lsds/$1/bundles.properties ]; then cp /lsds/$1/lsd.sh $X/lsd.sh; cp /lsds/$1/bundles.properties $X/; OWNREAL=$((OWNREAL+1)); return; fi
    { echo '#!/bin/sh'; i=0; while [ $i -lt 110 ]; do echo "# line $i"; i=$((i+1)); done
      echo 'export J9="on -p 12 /ifs/jre/bin/j9"'; echo 'for i in `find $BASE_DIR/lsd/jars -name "*.jar"`; do :; done'; echo '	$J9 $VMOPTIONS -Xbootclasspath:$BOOTCLASSPATH -jxe:$LSD_JXE &'; } > $X/lsd.sh
    printf 'Bundle.Startup.Autostart = One,Two\r\nOne=a.b.One\r\nTwo=a.b.Two\r\n' > $X/bundles.properties
}
OWNREAL=0
# our own part is in: its file, one line in lsd.sh, and the factory's list with one name more
ownin()
{
    X=/mnt/app/eso/hmi/lsd; Y=/mnt/app/eso/mib2h/wireless/bundles.properties
    $T/cmp -s $D/cp/menu/own.jar $X/jars/Mib2hPart.jar && [ `grep -c 'our part of the menu$' $X/lsd.sh` -ge 1 ] && [ `grep -c WirelessCarPlay $X/lsd.sh` -eq 0 ] && [ `grep -c '^Mib2hPart=org.mib2h.part.Part$' $Y` -eq 1 ] &&
        sed 's/\r$//; s/,Mib2hPart$//; /^Mib2hPart=/d' $Y > /tmp/own1 && sed 's/\r$//' $X/bundles.properties > /tmp/own2 && sed -i 's/[ \t]*$//' /tmp/own1 /tmp/own2 && $T/cmp -s /tmp/own1 /tmp/own2 && grep -q '^Bundle.Startup.Autostart.*,Mib2hPart$' $Y
}
# the safety net: is it in and watching, and is lsd.sh apart from its lines the file $1?
netin() { [ -f /mnt/app/eso/mib2h/owners/wireless ] && $T/cmp -s $D/safety_net.sh /mnt/app/eso/mib2h/safety_net.sh && [ "`cat /mnt/ota/mib2h/watch`" = 3 ] && [ `grep -c '^# mib2h-safety-net' /mnt/app/eso/hmi/lsd/lsd.sh` -eq 2 ]; }
nonet() { sed '/^# mib2h-safety-net begin/,/^# mib2h-safety-net end/d' /mnt/app/eso/hmi/lsd/lsd.sh > /tmp/lsdb; $T/cmp -s /tmp/lsdb $1; }
lsdsize() { rm -f /ifs/lsd.jxe; head -c 1 /dev/zero | dd of=/ifs/lsd.jxe bs=1 seek=$(($1 - 1)) 2>/dev/null; }
is() { snap > /tmp/now; $T/cmp -s $1 /tmp/now; }
ready() { sh $D/final/menu_ready.sh $CARD HW medium; }
mkdir -p /sbin; head -c 130979 /dev/zero > /sbin/io-usb
for p in mount sync; do rm -f /bin/$p; { echo '#!/bin/sh'; echo 'exit 0'; } > /bin/$p; chmod 755 /bin/$p; done
rm -f /bin/mount; cat > /bin/mount <<'X'
#!/bin/sh
if [ "$1" = -T ]; then echo "$*" >> /tmp/mnt_args; [ -f /tmp/sim_nomount ] && exit 1; echo "10.173.189.1 7501" > /tmp/wlaa.ready; fi
exit 0
X
chmod 755 /bin/mount
rm -f /bin/df; { echo '#!/bin/sh'; echo 'echo "/dev/mnand0t177 1404880 912191 `cat /tmp/sim_free 2>/dev/null || echo 492689` 65% /mnt/app/"'; echo 'echo "/dev/mnand0t179 4730784 153056 4577728 4% /mnt/ota/"'; echo 'echo "/dev/fs0p1 1920 1347 `cat /tmp/sim_free_sys 2>/dev/null || echo 572` 71% /mnt/system"'; } > /bin/df; chmod 755 /bin/df

# the Wi-Fi helper is an ARM program: a stand-in takes its place
helper()
{
    { echo '#!/bin/sh'; echo 'echo "$*" >> /tmp/wlaa_helper'; } > $D/wlaa_wifi
    { echo '#!/bin/sh'; echo 'echo "$*" >> /tmp/hs_calls; case "$1" in on) echo 1 > /tmp/sim_hs; echo "Hotspot: on." ;; off) echo 0 > /tmp/sim_hs; echo "Hotspot: off." ;; state) [ "`cat /tmp/sim_hs 2>/dev/null`" = 1 ] && echo on || echo off ;; new) [ -f /tmp/sim_nonew ] && exit 1; echo "the old ones" > "$2"; echo "New hotspot" ;; old) [ -f "$2" ] || exit 1 ;; channel) if [ -n "$2" ]; then [ -f /tmp/sim_nochan ] && exit 1; echo $2 > /tmp/sim_ch; else cat /tmp/sim_ch 2>/dev/null; fi ;; radio) [ -f /tmp/sim_noradio ] && exit 1 ;; running) echo "6 20" ;; esac; exit 0'; } > $D/wlaa_hotspot
    { echo '#!/bin/sh'; echo '[ -f /tmp/sim_nochip ] && { echo "NO CHIP" > /tmp/wcp.status; exit 1; }'; echo 'echo run >> /tmp/wcp_runs; echo 57342 > /tmp/wcp.ready; echo "Apple chip ok" > /tmp/wcp.status'; } > $D/wcp_bt
}
st() { sh $D/wlaa_start.sh > /tmp/out 2>&1; }
# parts, each in a container of its own: "carplay", "switches", and everything else
if [ "$1" = direct ]; then
# the direct way, installed and removed by the wireless card's own scripts (its own card has direct/card_test.sh)
A=/mnt/app/eso/aabt; J=/mnt/system/etc/eso/production/smartphone_integrator.json; P=/mnt/app/eso/lib/mib2h_direct; LIB=$P/libwlaa_direct.so
MAP=/eso/lib/gal_dualscreen/libgal_hook.so
{ echo '#!/bin/sh'; echo 'for a in "$@"; do if [ -f "/tmp/ro`echo $a | sed s,/,_,g`" ]; then exit 1; fi; done; exit 0'; } > /bin/mount
{ echo '#!/bin/sh'; echo 'echo "/dev/a 1404880 912191 492689 65% /mnt/app/"; echo "/dev/b 4000 3428 572 86% /mnt/system/"'; } > /bin/df
both()    # <preload in the start-up file>
{
    rm -rf /tmp/ro_* /mnt/system; unit; helper; mkdir -p /mnt/system/etc/eso/production
    { echo '{'; echo ' "children": {'; echo "  \"gal\": { \"envs\":[\"LD_PRELOAD=$1\", \"GAL_DUALSCREEN_ENABLE=1\"] }"; echo ' }'; echo '}'; } > $J
    { echo '#!/bin/sh'; echo 'if [ -n "$WLAA_DIRECT_CHECK" ]; then echo "wlaa_direct loaded"; echo "wlaa_direct loaded"; fi'; echo '[ -s "$2" ]'; } > /mnt/app/eso/bin/jsonlint; chmod 755 /mnt/app/eso/bin/jsonlint
    cp $J /tmp/j0; snap > /tmp/s0
}
clean() { rm -f $E; snap | grep -v aabt.esd > /tmp/now; grep -v aabt.esd /tmp/s0 | $T/cmp -s - /tmp/now && ok || bad "$1: the unit is not as before"; $T/cmp -s $J /tmp/j0 && ok || bad "$1: start-up file"; }
both $MAP; ready; grep "AABT_OK" $D/update_result.txt > /dev/null && grep "Direct way: installed and on" $D/update_result.txt > /dev/null && ok || bad "installs: `cat $D/update_result.txt`"
grep "\"LD_PRELOAD=$MAP:$LIB\"" $J > /dev/null && [ -s $LIB ] && [ -f $P/on ] && ok || bad "library, switch and start-up file"
$T/cmp -s $A/devu-wlaa.so $D/devu-wlaa.so && $T/cmp -s $D/devu-wlaa.so $D/direct/devu-wlaa.so && ok || bad "one virtual phone on the card"
[ "`sed -n 's/^DIRECT=//p' /tmp/wlaa.page`" = 1 ] && [ ! -f /mnt/app/eso/hmi/engdefs/direct.esd ] && ok || bad "the page shows it on"
sh $A/page_set.sh DIRECT 0 > /dev/null && [ ! -f $P/on ] && [ "`sed -n 's/^DIRECT=//p' /tmp/wlaa.page`" = 0 ] && sh $D/direct_switch.sh | grep "Direct connection: ON" > /dev/null && [ -f $P/on ] && ok || bad "page and menu row"
sh $D/direct_switch.sh | grep "virtual USB" > /dev/null && ok || bad "back to the virtual phone"
ready; [ ! -f $P/on ] && [ "`grep -c "$LIB" $J`" = 1 ] && ok || bad "installing again keeps the choice, and one entry"
sh $D/direct/log.sh | grep "NOT ACTIVE" > /dev/null && bad "says not active after installing again" || ok
: > $D/UNINSTALL.txt; ready; grep "Test removed" $D/update_result.txt > /dev/null && ok || bad "uninstalls: `cat $D/update_result.txt`"; clean "uninstall"
both $MAP; ready; : > /tmp/ro_mnt_system; sh $D/uninstall.sh > /tmp/out 2>&1 && bad "says removed while the library stays" || ok
grep "STILL THERE" /tmp/out > /dev/null && [ -s $LIB ] && [ ! -d $A ] && ok || bad "library kept, the rest removed"
rm -f /tmp/ro_mnt_system; sh $D/direct/uninstall.sh > /dev/null; $T/cmp -s $J /tmp/j0 && [ ! -d $P ] && ok || bad "then removed"
both /somebody/elses.so; ready; grep "AABT_OK" $D/update_result.txt > /dev/null && grep "Direct way: not installed.*cluster map" $D/update_result.txt > /dev/null && ok || bad "without the cluster map: `cat $D/update_result.txt`"
sh $D/direct_switch.sh | grep "needs the cluster map" > /dev/null && [ ! -d $P ] && $T/cmp -s $J /tmp/j0 && [ -f $A/unit.conf ] && ok || bad "without the cluster map: Wireless alone"
TRAIN_NOW=MHI2_ER_SKG13_P4526; SIZE=`sed -n 's/^BTSTACK_SIZE=//p' /w/card/units/MHI2_ER_SKG13_P4526.conf`; both $MAP; ready
grep "AABT_OK" $D/update_result.txt > /dev/null && [ -f $P/on ] && grep "$LIB" $J > /dev/null && ok || bad "another train: `cat $D/update_result.txt`"
echo "aabt card, direct: $PASS passed, $FAIL failed"
[ $FAIL = 0 ]; exit
fi
if [ "$1" = carplay ]; then
A=/mnt/app/eso/aabt; R=/ramdisk/wlcp; K=/mnt/ota/aabt/pairing
unit; N=`echo \`ls $D/cp\``; if [ -d $D/cp/menu ]; then W="LICENSES airplayd lsd_jar.sh menu menu.sh menu_part.sh ports.sh start.sh wlcp-bonjour wlcpd"; else W="lsd_jar.sh menu.sh menu_part.sh ports.sh start.sh"; fi
[ "$N" = "$W" ] && ok || bad "programs on this card: $N"
if [ -d $D/cp/menu ]; then [ -s $D/cp/menu/eu.jar ] && [ -s $D/cp/menu/us.jar ] && [ -s $D/cp/menu/old.jar ] && [ -s $D/cp/menu/own.jar ] && [ -s $D/cp/LICENSES/SOURCE.txt ] && ok || bad "menu parts and licences"; fi
NOPIC=1; unit; echo 6 > /tmp/sim_ch; helper; sh $D/install.sh > /dev/null 2>&1
[ ! -d $A/cp ] && ok || bad "a card without the programs installs no picture test"
progs()
{
    { echo '#!/bin/sh'; echo 'trap "exit 0" TERM'; echo 'n=`basename $0`; [ "$1" = -n ] && { [ -f /tmp/sim_bad_$n ] && exit 2; exit 0; }'
      echo 'echo "$n" >> /tmp/cp_runs; cp $2 /tmp/seen_$n; ls -l $2 >> /tmp/cp_modes'
      echo '[ "$n" = airplayd ] && [ ! -f /tmp/sim_deaf ] && { if [ -f /tmp/sim_yield ]; then echo state=yielded; else echo state=listening; fi; } > /ramdisk/wlcp/receiver-state'
      echo 'while [ ! -f /tmp/sim_end_$n ]; do sleep 0.1; done'; } > $1/$2
    chmod 755 $1/$2
}
for n in airplayd wlcpd wlcp-bonjour; do progs $D/cp $n; done
mkdir -p $D/cp/menu; echo "a menu part" > $D/cp/menu/eu.jar; echo "another" > $D/cp/menu/us.jar; echo "a third" > $D/cp/menu/old.jar
# the running menu software shows the jars it was started with: what lsd.sh said at the last restart
{ echo '#!/bin/sh'; echo 'if [ "$1" = ar ]; then echo 970779 /ifs/jre/bin/j9 -x `cat /tmp/sim_j9 2>/dev/null`; exit 0; fi'; echo 'echo "1 proc/boot/procnto"; cat /tmp/sim_ps 2>/dev/null'; } > /bin/pidin
L=/mnt/app/eso/hmi/lsd/lsd.sh; JAR=/mnt/app/eso/hmi/lsd/jars/WirelessCarPlay.jar; MP=/mnt/ota/aabt/menu
restart() { sed -n 's|.*BASE_DIR\(/lsd/jars/.*\)"|\1|p' $L > /tmp/sim_j9; }
{ echo '#!/bin/sh'; echo 'echo "$MDNS_DIRECTLINK_IFACE" >> /tmp/md_runs'; } > /tmp/mdnsd_sim; chmod 755 /bin/pidin /tmp/mdnsd_sim
AABT_MDNSD=/tmp/mdnsd_sim; AABT_BT_WAIT=1; AABT_HOTSPOT_WAIT=0; AABT_STEP=0.2; export AABT_STEP AABT_MDNSD AABT_BT_WAIT AABT_HOTSPOT_WAIT
rm -f $A/unit.conf          # as on a unit that never had it
sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ -x $A/cp/start.sh ] && [ -x $A/cp/airplayd ] && [ -x $A/cp/wlcpd ] && [ -x $A/cp/wlcp-bonjour ] && ok || { bad "picture test installed"; cat /tmp/out; }; rm $A/autostart
[ -f $A/cp_on ] && [ ! -f $A/aa_off ] && [ -f $JAR ] && [ `grep -c WirelessCarPlay $L` -eq 1 ] && grep -q '^CarPlay: on' /tmp/out && ok || { bad "a first install: CarPlay on, beside Android Auto"; cat /tmp/out; }
sh $D/cp_switch.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -f $A/cp_on ] && ok || { bad "CarPlay switched off"; cat /tmp/out; }
# our line in the car's firewall: in all four files or in none, backed up, once, and gone again to the byte
E4=/mnt/system/etc; [ "`grep -c '7510:7514.*# mib2h-wireless$' $E4/pf.conf`$( grep -l mib2h $E4/pf*.conf | wc -l | $T/tr -d ' ')" = 14 ] && [ "`grep -c 'proto udp.*7520:7527.*# mib2h-wireless$' $E4/pf.conf`" = 1 ] && [ "`ls $D/backup/firewall.*/ | wc -l | $T/tr -d ' '`" = 4 ] && ok || bad "our lines in four files, four backups"
[ "`awk '/7510:7514/ { getline; getline; print }' $E4/pf.conf`" = 'block in quick on $wlan_if from any to ($wlan_if)' ] && ok || bad "our lines stand before the car's own block"
sh $A/cp/ports.sh live && bad "not loaded before a restart" || ok; fwload; sh $A/cp/ports.sh live && ok || bad "loaded after a restart"
cp $E4/pf.conf /tmp/p1; sh $D/cp/ports.sh open /tmp/pb > /tmp/out; $T/cmp -s /tmp/p1 $E4/pf.conf && grep -q already /tmp/out && ok || bad "opening twice"
# over test5, which had the TCP line alone: the second one joins it, the backup stays the car's own, and it counts from the restart
for q in $E4/pf*.conf; do grep -v 7520 $q > /tmp/p2; cp /tmp/p2 $q; done; fwload; sh $A/cp/ports.sh live && bad "the TCP line alone counts as open" || ok
B5=`echo $D/backup/firewall.*`; $T/md5sum $B5/* > /tmp/b0; sh $D/cp/ports.sh open $B5 > /tmp/out; [ $? -eq 0 ] && $T/cmp -s /tmp/p1 $E4/pf.conf && $T/md5sum $B5/* > /tmp/b1 && $T/cmp -s /tmp/b0 /tmp/b1 && ok || { bad "over test5"; cat /tmp/out; }; fwload
pfsnap() { for q in $E4/pf*; do $T/md5sum $q; done; }
sh $D/cp/ports.sh close > /dev/null; [ $? -eq 0 ] && for q in $D/backup/firewall.*/*; do $T/cmp -s $q $E4/`basename $q` || echo differs; done > /tmp/pd; [ ! -s /tmp/pd ] && ok || bad "closing gives the files back"
pfsnap > /tmp/ps0; : > /tmp/sim_pfbad; sh $D/cp/ports.sh open /tmp/pb > /tmp/out; [ $? -ne 0 ] && pfsnap > /tmp/ps1 && $T/cmp -s /tmp/ps0 /tmp/ps1 && ok || bad "a line the firewall's program refuses: nothing changes"; rm /tmp/sim_pfbad
echo 'block in quick on $wlan_if from any to ($wlan_if)' >> $E4/pf.ppp0.conf; pfsnap > /tmp/ps0; sh $D/cp/ports.sh open /tmp/pb > /tmp/out; [ $? -ne 0 ] && pfsnap > /tmp/ps1 && $T/cmp -s /tmp/ps0 /tmp/ps1 && ok || bad "one unknown file: none is changed"
sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -d $A/cp ] && grep -q 'CarPlay is left out' /tmp/out && ok || { bad "unknown firewall: Android Auto alone"; cat /tmp/out; }
pfconf pf.ppp0 > $E4/pf.ppp0.conf; echo 60 > /tmp/sim_free_sys; pfsnap > /tmp/ps0; sh $D/cp/ports.sh open /tmp/pb > /tmp/out; [ $? -ne 0 ] && pfsnap > /tmp/ps1 && $T/cmp -s /tmp/ps0 /tmp/ps1 && grep -q "60 KB free" /tmp/out && ok || bad "no room for the firewall files: nothing changes"; rm /tmp/sim_free_sys; sh $D/install.sh > /dev/null 2>&1; [ -x $A/cp/ports.sh ] && sh $A/cp/ports.sh live && [ "`grep -l mib2h $E4/pf*.conf | wc -l | $T/tr -d ' '`" = 4 ] && ok || bad "known again: CarPlay is back"
# the menu part: only when CarPlay is switched on, checked first, and gone again
[ ! -f $JAR ] && ! grep -q WirelessCarPlay $L && ok || bad "CarPlay off, installed again: nothing in the menu software"
cp $L /tmp/lsd0; lsdsize 55840542; sh $D/cp_switch.sh > /tmp/out 2>&1; [ $? -ne 0 ] && [ ! -f $A/cp_on ] && [ ! -f $JAR ] && $T/cmp -s $L /tmp/lsd0 && grep -q 'stays off' /tmp/out && ok || { bad "another menu software"; cat /tmp/out; }
lsdsize 55840541; echo 1000 > /tmp/sim_free; sh $D/cp_switch.sh > /tmp/out 2>&1; [ $? -ne 0 ] && [ ! -f $A/cp_on ] && $T/cmp -s $L /tmp/lsd0 && ok || bad "menu part: no room"; rm /tmp/sim_free
sed 's/^\$J9 /J9 /' /tmp/lsd0 > $L; cp $L /tmp/lsd1; sh $D/cp_switch.sh > /tmp/out 2>&1; [ $? -ne 0 ] && [ ! -f $A/cp_on ] && [ ! -f $JAR ] && $T/cmp -s $L /tmp/lsd1 && ok || { bad "menu part: unknown start script"; cat /tmp/out; }
cp /tmp/lsd0 $L; sh $D/cp_switch.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ -f $A/cp_on ] && $T/cmp -s $JAR $D/cp/menu/eu.jar && grep -q 'CarPlay: ON' /tmp/out && ok || { bad "CarPlay on adds the menu part"; cat /tmp/out; }
$T/diff /tmp/lsd0 $L | grep '^[<>]' > /tmp/d; [ "`cat /tmp/d`" = '> BOOTCLASSPATH="$BOOTCLASSPATH -Xbootclasspath/p:$BASE_DIR/lsd/jars/WirelessCarPlay.jar"' ] && ok || { bad "one line in lsd.sh"; cat /tmp/d; }
for f in BT_DELETE_WATCH_OFF BT_PRIO_OFF SI_SEED_OFF HMI_APP_DISABLED; do [ -f $MP/$f ] && ok || bad "menu part: $f"; done
rm -rf $R; sh $A/page.sh; [ -f $R/log-space-ok ] && ok || bad "menu part may log from the start of the unit"
sh $A/page_set.sh CARPLAY 0 > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -f $A/cp_on ] && [ ! -f $JAR ] && $T/cmp -s $L /tmp/lsd0 && [ -f $MP/HMI_DISABLED ] && [ ! -f $L.before_WirelessCarPlay ] && ok || { bad "CarPlay off takes it away"; cat /tmp/out; }
sh $A/page_set.sh CARPLAY 0 > /dev/null 2>&1; [ $? -eq 0 ] && ok || bad "off twice"
sh $A/page_set.sh CARPLAY 1 > /tmp/out 2>&1; sh $A/page_set.sh CARPLAY 1 >> /tmp/out 2>&1; [ $? -eq 0 ] && [ `grep -c WirelessCarPlay $L` -eq 1 ] && [ ! -f $MP/HMI_DISABLED ] && ok || { bad "on twice: one line"; cat /tmp/out; }
echo "a newer part" > $D/cp/menu/eu.jar; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && $T/cmp -s $JAR $D/cp/menu/eu.jar && [ `grep -c WirelessCarPlay $L` -eq 1 ] && ok || { bad "installing again brings the newer part"; cat /tmp/out; }
: > $A/aa_off
new() { : > /tmp/sim_end_airplayd; : > /tmp/sim_end_wlcpd; if [ -f /tmp/cp_runs ]; then : > /tmp/sim_end_wlcp-bonjour; sleep 1; fi; rm -rf /tmp/wlaa* /tmp/wcp* /tmp/sim_end* /tmp/sim_bad* /tmp/sim_ps /tmp/sim_deaf /tmp/cp_runs /tmp/cp_modes /tmp/md_runs /tmp/seen_* $R
    : > /tmp/aabt.started; { echo 'ap_config={'; echo ' SSID="My Car"'; echo ' Channel=0,3'; echo '}'; } > /tmp/uaputl.cfg; echo secret88 > /tmp/wlaa.key; echo "00:1A:7D:DA:71:13" > /tmp/wcp.bt; }
# refused: nothing runs, no iPhone is taken, and it may be tried again
refuse() { st; RC=$?; [ $RC -ne 0 ] && [ ! -f /tmp/cp_runs ] && [ ! -f /tmp/wcp.started ] && [ ! -f $R/receiver-ready ] && [ "`cat /tmp/wcp.ready 2>/dev/null || echo 0`" = 0 ] && ! ls $R/*.conf > /dev/null 2>&1 && grep -q "$1" /tmp/out && ok || { bad "refused: $1"; cat /tmp/out; }; }
new; : > /tmp/sim_j9; refuse 'restart the unit first'
sh $A/cp/menu.sh off; new; refuse 'menu part is missing'; sh $A/cp/menu.sh on; restart
new; echo "99 mnt/app/eso/bin/apps/dio_manager" > /tmp/sim_ps; refuse 'over the cable is running'
rm /tmp/sim_ps; st; [ $? -eq 0 ] && ok || { bad "tried again after the cable"; cat /tmp/out; }
new; mkdir -p /mnt/app/wlcp; refuse 'Another wireless CarPlay'; rmdir /mnt/app/wlcp
new; rm /tmp/wlaa.key; refuse 'name or password is not known'
new; rm /tmp/wcp.bt; refuse 'Bluetooth address is not known'
new; echo "not an address" > /tmp/wcp.bt; refuse 'Bluetooth address is not known'
for n in airplayd wlcpd wlcp-bonjour; do new; : > /tmp/sim_bad_$n; refuse "$n refuses its settings"; done
new; sed 's/^CP_WIDTH=.*//' $A/unit.conf > /tmp/u; cp $A/unit.conf /tmp/u0; cp /tmp/u $A/unit.conf; refuse 'not prepared for this train'; cp /tmp/u0 $A/unit.conf
new; grep -v 7510 /tmp/sim_rules > /tmp/u; cp /tmp/sim_rules /tmp/u1; cp /tmp/u /tmp/sim_rules; refuse 'ports are not open yet'; cp /tmp/u1 /tmp/sim_rules
# it runs
new; st; [ $? -eq 0 ] && grep -q 'waiting for an iPhone' /tmp/out && [ -f $R/receiver-ready ] && [ "`cat /tmp/wcp.ready`" = 57342 ] && ok || { bad "receiver starts"; cat /tmp/out; }
[ "`echo \`cat /tmp/cp_runs\``" = "airplayd wlcpd wlcp-bonjour" ] && [ "`cat /tmp/md_runs`" = uap0 ] && ok || bad "three programs and the name service"
[ `grep -c '^-rw------- ' /tmp/cp_modes` -eq 3 ] && [ ! -f $R/wlcpd.conf ] && ok || bad "settings for root only, the password's file gone"
for f in seen_airplayd seen_wlcp-bonjour; do grep -q '^device_id = 02:40:27:80:2B:49$' /tmp/$f && ok || { bad "device id in $f"; grep device_id /tmp/$f; }; done
grep -q '^start_device_id = 02:40:27:80:2B:49$' /tmp/seen_wlcpd && grep -q '^wifi_ssid = "My Car"$' /tmp/seen_wlcpd && grep -q '^wifi_channel = 6$' /tmp/seen_wlcpd && ok || bad "settings of the Bluetooth part"
grep -q '^audio_sink = nvaudio$' /tmp/seen_airplayd && grep -q '^mic_source = nvaudio$' /tmp/seen_airplayd && [ -f $R/log-space-ok ] && ok || bad "sound is on"
grep -q secret88 /tmp/out $R/* /tmp/wcp.status 2>/dev/null && bad "password seen" || ok
grep -q secret88 /tmp/seen_airplayd /tmp/seen_wlcp-bonjour && bad "password where it is not needed" || ok
# only ports the car's firewall lets through
P=`sed -n 's/^\(listen_port\|event_port\|screen_port\) = //p' /tmp/seen_airplayd`; [ "`echo $P`" = "7510 7511 7512" ] && ok || bad "TCP ports: $P"
for v in `sed -n 's/^\(keepalive_port\|timing_port\|audio_port_base\) = //p' /tmp/seen_airplayd`; do [ $v -ge 7520 ] && [ $v -le 7522 ] && ok || bad "UDP port $v"; done
for v in `sed -n 's/^\([a-z_]*_port\|port\|start_port\) = //p' /tmp/seen_airplayd /tmp/seen_wlcpd /tmp/seen_wlcp-bonjour`; do case $v in 751[0-4]|752[01]) ok ;; *) bad "port $v is not one of ours" ;; esac; done
[ ! -f /tmp/sim_pfcalls ] && ok || { bad "a firewall command that changes something"; cat /tmp/sim_pfcalls; }
# the cockpit's map: only with the cluster map installed and its CarPlay map on, with that one's own numbers
grep -q '^cluster_enable = no$' /tmp/seen_airplayd && ! grep -q '^alt_enable' /tmp/seen_airplayd && [ ! -f /tmp/cm_runs ] && ok || bad "no cluster map: no cockpit part"
CMD=/mnt/app/eso/lib/gal_dualscreen; SI=/mnt/system/etc/eso/production; MB=/mnt/app/root/mibr-carplay111; mkdir -p $CMD $SI /mnt/app/root
{ echo 'echo "$1" >> /tmp/cm_runs; while kill -0 $1 2>/dev/null; do sleep 0.1; done; echo end >> /tmp/cm_runs'; } > $CMD/carplay_cluster.sh; cp /bin/unit-ksh /bin/ksh 2>/dev/null
new; st; grep -q '^cluster_enable = no$' /tmp/seen_airplayd && [ ! -f /tmp/cm_runs ] && ok || bad "cluster map without its CarPlay map: no cockpit part"
echo '  "envs":["LD_PRELOAD=/mnt/app/x.so", "ALTSCREEN111_WIDTH=1010", "ALTSCREEN111_HEIGHT=376", "IPL=1"],' > $SI/smartphone_integrator.json
new; st; [ $? -eq 0 ] && grep -q '^cluster_enable = yes$' /tmp/seen_airplayd && [ "`sed -n 's/^alt_\(url\|width\|height\|width_mm\|height_mm\) = //p' /tmp/seen_airplayd | $T/tr '\n' ' '`" = "maps:/car/instrumentcluster 1010 376 200 74 " ] && ok || { bad "cockpit's size"; grep alt_ /tmp/seen_airplayd; }
sleep 0.5; [ "`cat /tmp/cm_runs`" = "`cat $R/airplayd.run`" ] && ok || bad "the cluster map's player runs with the receiver"
echo '  "envs":["ALTSCREEN111_WIDTH=800", "ALTSCREEN111_HEIGHT=480", "ALTSCREEN111_WIDTH_MM=250", "ALTSCREEN111_HEIGHT_MM=150"],' > $SI/smartphone_integrator.json
{ echo x=10; echo y=20; echo w=700; echo h=400; } > $MB-safearea.conf; echo map > $MB-nav.surface; echo no > $MB-nav.showETA; echo top > $MB-nav.maneuverLayout; : > $MB-nav-query.enabled
new; sleep 0.3; [ "`sed -n '$p' /tmp/cm_runs`" = end ] && ok || bad "the player's program ends with the receiver"; rm -f /tmp/cm_runs; st
grep -qF 'alt_url = maps:/car/instrumentcluster/map?showSpeedLimit=user&showCompass=user&showETA=no&maneuverLayout=topAligned' /tmp/seen_airplayd && grep -q '^alt_width_mm = 250$' /tmp/seen_airplayd && grep -q '^alt_safe_w = 700$' /tmp/seen_airplayd && [ `grep -c '^alt_safe_' /tmp/seen_airplayd` -eq 4 ] && ok || { bad "the cluster map's CarPlay settings"; grep alt_ /tmp/seen_airplayd; }
echo instructioncard > $MB-nav.surface; new; st; grep -q '^alt_url = maps:/car/instrumentcluster/instructioncard$' /tmp/seen_airplayd && ok || bad "card only: no options"
rm -rf $CMD $SI /mnt/app/root/mibr-carplay111* /tmp/cm_runs; new; st
st; [ $? -eq 0 ] && [ `wc -l < /tmp/cp_runs` -eq 3 ] && ok || bad "started once only"
# the first phone wins: it starts beside Android Auto, also while that one has a phone; both programs look at our flag
for f in seen_airplayd seen_wlcpd; do [ "`grep '^wired_ipod_dev' /tmp/$f`" = 'wired_ipod_dev = /tmp/wcp.hold' ] && ok || bad "$f: steps aside for Android Auto"; done
new; : > /tmp/wlaa.loaded; : > /tmp/sim_yield; st; [ $? -eq 0 ] && grep -q 'another phone has the car' /tmp/out && [ ! -f /tmp/wcp.stop ] && [ ! -f $R/receiver-ready ] && [ "`cat /tmp/wcp.ready`" = 57342 ] && ok || { bad "started while Android Auto has a phone"; cat /tmp/out; }
st; [ $? -eq 0 ] && [ "`sed -n '$p' /tmp/out`" = "Running: phone unplugged and unlocked, Bluetooth and Wi-Fi on." ] && ok || { bad "Start pressed while an Android phone has the car is no failure"; cat /tmp/out; }
rm -f /tmp/sim_yield; echo state=listening > $R/receiver-state; sleep 1; [ -f $R/receiver-ready ] && ok || bad "that phone has left: CarPlay waits for an iPhone again"
echo state=session > $R/receiver-state; sleep 1; st; [ $? -eq 0 ] && [ ! -f $R/receiver-ready ] && ok || { bad "Start pressed with an iPhone connected is no failure"; cat /tmp/out; }
new; st
rm $R/receiver-state; sleep 1; [ ! -f $R/receiver-ready ] && ok || bad "receiver yields: no iPhone is called"
echo state=listening > $R/receiver-state; sleep 1; [ -f $R/receiver-ready ] && ok || bad "receiver back"
echo "a line" > $MP/hmi.log; echo "5 | btrc reconnect indicator: 2 devices=['Ann's phone' svc=0x10000, 'Bobphone' svc=0x2] validity=1" >> $MP/hmi.log; echo "6 | btrc disconnect info: 24:55:..:19 name='Cat phone' reason=2 (by the phone)" >> $MP/hmi.log; mkdir -p $R/hmi; echo state=NONE > $R/hmi/state
sh $D/status.sh > /tmp/out 2>&1; grep -q 'menu part: running; it says: NONE' /tmp/out && [ -f $D/cp_menu_hmi.log ] && ok || { bad "status of the menu part"; cat /tmp/out; }
! grep -rqE 'Ann|Bob|Cat' $D/cp_menu_hmi.log && grep -q "devices=\['-' svc=0x10000, '-' svc=0x2\] validity=1" $D/cp_menu_hmi.log && grep -q "name='-' reason=2" $D/cp_menu_hmi.log && grep -q '^a line' $D/cp_menu_hmi.log && ok || { bad "names of phones stay out of the copied log"; cat $D/cp_menu_hmi.log; }
grep -q 'CarPlay picture test' /tmp/out && ! grep -rq secret88 $D/*.log && ok || bad "status without the password"
sh $D/wlaa_stop.sh > /dev/null; sleep 1; [ ! -f $R/receiver-ready ] && [ "`cat /tmp/wcp.ready`" = 0 ] && ! ls $R/*.conf > /dev/null 2>&1 && grep -q 'CarPlay stopped' /tmp/wcp.status && ok || bad "stop"
for n in airplayd wlcpd wlcp-bonjour; do kill -0 `cat $R/$n.run` 2>/dev/null && bad "$n still runs after stop" || ok; done
# Start after Stop: Android Auto is back; CarPlay needs the restart, which is not a failed start (tulio150: ten of these in one evening)
st; [ $? -ne 0 ] && grep -q 'CarPlay stopped' /tmp/out && grep -q '^Not everything started' /tmp/out && ok || { bad "start after stop, CarPlay alone"; cat /tmp/out; }
rm -f $A/aa_off; : > /tmp/wlaa.loaded; : > /tmp/wlaa.off; st; [ $? -eq 0 ] && [ -f /tmp/wlaa.ask ] && [ ! -f /tmp/wlaa.off ] && [ "`sed -n '$p' /tmp/out`" = "Android Auto is on again. CarPlay: after the unit's next restart." ] && ok || { bad "start after stop, both on"; cat /tmp/out; }; : > $A/aa_off
for n in airplayd wlcpd wlcp-bonjour; do new; st; : > /tmp/sim_end_$n; w=0; while ! grep -q ended /tmp/wcp.status && [ $w -lt 25 ]; do sleep 0.2; w=$((w+1)); done; grep -q "$n ended" /tmp/wcp.status && [ ! -f $R/receiver-ready ] && [ "`cat /tmp/wcp.ready`" = 0 ] && ok || { bad "$n ends: all stop"; cat /tmp/wcp.status /tmp/wcp.ready; ls $R; }; done
new; : > /tmp/sim_deaf; st; [ $? -ne 0 ] && grep -q 'does not listen' /tmp/out && ok || bad "a receiver that never listens"
new; st; sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -d $A ] && [ ! -d $K ] && [ ! -d $R ] && is /tmp/s0 && ok || { bad "uninstall removes the picture test, its menu part and the pairing"; cat /tmp/out; $T/diff /tmp/s0 /tmp/now; }
# it can't be taken out: nothing of ours goes, so that the line never names a missing file
unit; helper; for n in airplayd wlcpd wlcp-bonjour; do progs $D/cp $n; done; mkdir -p $D/cp/menu; echo x > $D/cp/menu/eu.jar; sh $D/install.sh > /dev/null 2>&1
grep -v '^\$J9 ' $L > /tmp/l; cp /tmp/l $L; sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -ne 0 ] && [ -f $JAR ] && [ -d $A/cp ] && grep -q 'still there' /tmp/out && ok || { bad "menu part that can't be removed"; cat /tmp/out; }
# a card without the programs put in later takes the picture test away again
lsdsh > $L; : > $A/cp_on; sh $A/cp/menu.sh on > /tmp/out 2>&1; [ $? -ne 0 ] && grep -q 'Not without the safety net' /tmp/out && ! grep -q WirelessCarPlay $L && ok || { bad "no menu part without the safety net"; cat /tmp/out; }
sh $A/cp/lsd_jar.sh net on wireless $D/safety_net.sh > /dev/null; sh $A/cp/menu.sh on; grep -q WirelessCarPlay $L && ok || bad "with the net it goes in"; rm -rf $D/cp/airplayd; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -d $A/cp ] && [ ! -f $JAR ] && ! grep -q WirelessCarPlay $L && ok || { bad "back to a card without the picture"; cat /tmp/out; }
for n in airplayd wlcpd wlcp-bonjour; do : > /tmp/sim_end_$n; done; : > /tmp/wcp.stop; sleep 1      # nothing is left running
echo "aabt card, CarPlay picture: $PASS passed, $FAIL failed"
[ $FAIL = 0 ]; exit
fi
# The settings page, on every train the card has one for. With LSDS=<folder of <TRAIN>/lsd.sh> given to build.sh each train's own
# start script is used (firmware, never in this repository); without it a stand-in with the lines the page's installer looks for.
if [ "$1" = page ]; then
if [ ! -d /w/dist/aabt-step2b/aabt/settings ]; then echo "aabt card, settings page: not on this card"; exit 0; fi
A=/mnt/app/eso/aabt; L=/mnt/app/eso/hmi/lsd; P=$L/mibsettings; NOPIC=1; N=0; REAL=0
fill() { i=0; while [ $i -lt 60 ]; do echo "# line $i"; i=$((i+1)); done; }
kindlsd()
{
    case "$1" in
        vw) lsdsh ;;
        audi-old) { echo '#!/bin/sh'; fill; echo 'BOOTCLASSPATH="$BOOTCLASSPATH:$LSD_DIR/lsd.jxe"'; echo 'on -p 12 /ifs/jre/bin/j9 -Xbootclasspath:$BOOTCLASSPATH -jxe:$LSD_DIR/lsd.jxe &'; } ;;
        *) { echo '#!/bin/sh'; fill; echo 'export J9="on -p 12 /ifs/jre/bin/j9"'; echo 'for i in `find $BASE_DIR/lsd/jars -name "*.jar"`; do :; done'; echo '    $J9 -jxe /ifs/lsd.jxe &'; } ;;
    esac
}
I=0
for f in /w/card/units/*.conf; do
    I=$((I+1)); if [ -n "$2" ] && [ $((I % 3 + 1)) -ne "$2" ]; then continue; fi
    t=`sed -n 's/^TRAIN=//p' $f`; SIZE=`sed -n 's/^BTSTACK_SIZE=//p' $f`; K=; T1=
    case "$t" in MHS2_*) continue ;; esac      # never installed: "trains" tries that
    for k in vw audi audi-old porsche; do
        x=`awk -v t=$t '!/^#/ && toupper($1) == t { print $1; exit }' /w/dist/aabt-step2b/aabt/settings/$k/TRAINS`
        if [ -n "$x" ]; then K=$k; T1=$x; fi
    done
    TRAIN_NOW=${T1:-$t}_1; unit
    if [ -f /lsds/$t/lsd.sh ]; then cp /lsds/$t/lsd.sh $L/lsd.sh; REAL=$((REAL+1)); else kindlsd "$K" > $L/lsd.sh; fi
    snap > /tmp/s0; helper; cp $L/lsd.sh /tmp/lsd0
    sh $D/install.sh > /tmp/out 2>&1; RC=$?
    if [ -z "$K" ]; then
        [ $RC -eq 0 ] && [ ! -d $P ] && grep -q 'not made for this firmware' /tmp/out && nonet /tmp/lsd0 && ok || { bad "$t: no page, nothing of it"; cat /tmp/out; }
    else
        N=$((N+1)); J=`awk -v t=$T1 '$1 == t { print $2; exit }' $D/settings/$K/TRAINS`; J=$D/settings/$K/${J:-MibSettings.jar}
        [ $RC -eq 0 ] && [ "`cat $P/BY_WIRELESS`" = $K ] && $T/cmp -s $J $L/jars/MibSettings.jar && [ -f $P/apps/mib2h-wireless.msd ] && [ -x $P/mset.sh ] && [ ! -f $P/apps/mib-cluster-map.msd ] && ok || { bad "$t: page on"; cat /tmp/out $D/install.log; }
        case $K in vw|audi-old) [ `grep -c 'mib-settings' $L/lsd.sh` -eq 1 ] ;; *) nonet /tmp/lsd0 ;; esac && ok || bad "$t: lsd.sh"
    fi
    netin && grep -q '^Safety net: on' /tmp/out && ok || { bad "$t: the safety net"; cat /tmp/out; }
    [ ! -f $A/aa_off ] && [ ! -f $A/cp_on ] && [ -f $A/autostart ] && ok || bad "$t: Android Auto and start by itself are on, CarPlay is off"
    sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && $T/cmp -s $L/lsd.sh /tmp/lsd0 && snap > /tmp/now && rm -f /tmp/s2 && grep -v 'engdefs/aabt.esd' /tmp/s0 > /tmp/s2; $T/cmp -s /tmp/s2 /tmp/now && ok || { bad "$t: uninstall gives everything back"; cat /tmp/out; $T/diff /tmp/s2 /tmp/now; }
done
M=`awk '!/^#/ && NF { print toupper($1) }' /w/dist/aabt-step2b/aabt/settings/*/TRAINS > /tmp/pt; for f in /w/card/units/*.conf; do t=\`sed -n 's/^TRAIN=//p' $f\`; grep -c "^$t\$" /tmp/pt; done | grep -vc '^0'`
[ $M -ge 49 ] && ok || bad "only $M trains have a page"
if [ "${2:-1}" = 1 ]; then
# the choices, on the Golf
SIZE=; NOPIC=1; TRAIN_NOW=MHI2_ER_VWG13_P4521_2; fresh() { unit; helper; cp $L/lsd.sh /tmp/lsd0; grep -v 'engdefs/aabt.esd' /tmp/s0 > /tmp/s2; }
back() { sh $D/uninstall.sh > /tmp/out 2>&1; RC=$?; is /tmp/s2; }
fresh; sh $D/install.sh > /dev/null 2>&1; sh $D/install.sh > /tmp/out 2>&1; [ `grep -c 'mib-settings' $L/lsd.sh` -eq 1 ] && [ -f $P/BY_WIRELESS ] && ok || { bad "installing twice"; cat /tmp/out; }
sh $D/page_switch.sh > /tmp/out 2>&1; [ ! -d $P ] && [ -f $A/page_off ] && nonet /tmp/lsd0 && [ ! -f $L/lsd.sh.before_MibSettings ] && grep -q 'OFF after a restart' /tmp/out && ok || { bad "switched off"; cat /tmp/out; }
sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -d $P ] && grep -q 'stays off' /tmp/out && ok || { bad "off stays off"; cat /tmp/out; }
sh $D/page_switch.sh > /tmp/out 2>&1; [ -f $P/apps/mib2h-wireless.idx ] && [ ! -f $A/page_off ] && ok || { bad "switched on again"; cat /tmp/out; }
back && [ $RC -eq 0 ] && ok || { bad "uninstall after the switches"; $T/diff /tmp/s2 /tmp/now; }
# a page from another card is never touched
fresh; mkdir -p $P/apps; echo theirs > $P/apps/mib-cluster-map.msd; : > $P/BY_CLUSTERMAP; snap > /tmp/s2; sed -i '/engdefs.aabt.esd/d' /tmp/s2
sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -f $P/BY_WIRELESS ] && [ -f $P/apps/mib2h-wireless.msd ] && nonet /tmp/lsd0 && grep -q 'from another card' /tmp/out && ok || { bad "another card's page"; cat /tmp/out; }
sh $D/settings_page.sh off > /tmp/out; [ -d $P ] && grep -q 'it stays' /tmp/out && ok || { bad "another card's page: off"; cat /tmp/out; }
back && [ $RC -eq 0 ] && ok || { bad "another card's page after uninstall"; $T/diff /tmp/s2 /tmp/now; }
# our page, and the cluster map on it: it takes the page over only while it is installed
fresh; sh $D/install.sh > /dev/null 2>&1; echo x > $P/apps/mib-cluster-map.msd; mkdir -p /mnt/app/eso/lib/gal_dualscreen; sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ -f $P/BY_CLUSTERMAP ] && [ ! -f $P/BY_WIRELESS ] && [ ! -f $P/apps/mib2h-wireless.msd ] && [ -f $L/jars/MibSettings.jar ] && ok || { bad "cluster map keeps the page"; cat /tmp/out; }
fresh; sh $D/install.sh > /dev/null 2>&1; echo x > $P/apps/mib-cluster-map.msd; back && [ $RC -eq 0 ] && ok || { bad "a left-over cluster map section does not keep the page"; cat /tmp/out; }
# the page's installer refuses: wireless is installed all the same
fresh; echo "# pmcp-ui.jar" >> $L/lsd.sh; cp $L/lsd.sh /tmp/lsd0; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -d $P ] && [ -f $A/unit.conf ] && nonet /tmp/lsd0 && grep -q 'NOT installed: FAILED: lsd.sh loads pmcp-ui.jar' /tmp/out && ok || { bad "page refused"; cat /tmp/out; }
# a card without the page can't remove it, and says so
fresh; sh $D/install.sh > /dev/null 2>&1; mv $D/settings $D/away; sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -ne 0 ] && [ -d $P ] && [ ! -d $A ] && grep -q 'STILL THERE' /tmp/out && ok || { bad "no uninstaller on the card"; cat /tmp/out; }
[ -f /mnt/app/eso/mib2h/safety_net.sh ] && ok || bad "the net stays as long as the page"
mv $D/away $D/settings; sh $D/uninstall.sh > /tmp/out 2>&1; is /tmp/s2 && ok || { bad "removed with the right card"; $T/diff /tmp/s2 /tmp/now; }
# K4525, whose firmware we don't have: other menu software, no page, and wireless is installed all the same
TRAIN_NOW=MHI2_ER_VWG13_K4525_1; fresh; lsdsize 55840540; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -d $P ] && grep -q "not the one the page was made for" /tmp/out && nonet /tmp/lsd0 && ok || { bad "K4525: other menu software"; cat /tmp/out; }; TRAIN_NOW=MHI2_ER_VWG13_P4521_2
# together with CarPlay's menu part: both lines in lsd.sh, in every order out again
if [ -d /w/dist/aabt-step2b/aabt/cp/menu ]; then
    NOPIC=
    # over an install from before the safety net (test5): it goes in, watches, and everything comes out again
    fresh; sh $D/install.sh > /dev/null 2>&1; for f in $L/lsd.sh $L/lsd.sh.before_MibSettings; do sed '/^# mib2h-safety-net begin/,/^# mib2h-safety-net end/d' $f > /tmp/l; cp /tmp/l $f; done; rm -r /mnt/app/eso/mib2h /mnt/ota/mib2h $L/lsd.sh.before_net
    cp $L/lsd.sh /tmp/lsd5; [ `grep -c 'WirelessCarPlay.jar"$\|mib-settings' /tmp/lsd5` -eq 2 ] && ok || bad "test5: the two lines"
    sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && netin && nonet /tmp/lsd5 && ok || { bad "over test5: the net goes in"; cat /tmp/out; }
    back && [ $RC -eq 0 ] && ok || { bad "over test5: all out again"; cat /tmp/out; $T/diff /tmp/s2 /tmp/now; }
    # a start script the net doesn't know: Android Auto is installed, nothing goes into the menu, and it says so
    fresh; sed 's/^export J9="on -p 12 /export J9="nice /' $L/lsd.sh > /tmp/lsd0; cp /tmp/lsd0 $L/lsd.sh; snap | grep -v 'engdefs/aabt.esd' > /tmp/s2; sh $D/install.sh > /tmp/out 2>&1
    [ $? -eq 0 ] && grep -q '^SAFETY NET NOT ON: This unit starts its menu in a way' /tmp/out && grep -q 'Settings page: not without the safety net' /tmp/out && grep -q 'CarPlay stays off: Not without the safety net' /tmp/out && [ ! -d $P ] && [ ! -f $A/cp_on ] && [ ! -d /mnt/app/eso/mib2h ] && $T/cmp -s $L/lsd.sh /tmp/lsd0 && [ -f $A/autostart ] && ok || { bad "the net does not fit"; cat /tmp/out; }
    back && [ $RC -eq 0 ] && ok || { bad "the net does not fit: uninstall"; cat /tmp/out; $T/diff /tmp/s2 /tmp/now; }
    # it fits, but has no place for its marks: the same
    fresh; : > /mnt/ota/mib2h; sh $D/install.sh > /tmp/out 2>&1
    [ $? -eq 0 ] && grep -q '^SAFETY NET NOT ON: The safety net cannot write its marks' /tmp/out && grep -q 'Settings page: not without the safety net' /tmp/out && grep -q 'CarPlay stays off: Not without the safety net' /tmp/out && [ ! -d $P ] && [ ! -f $A/cp_on ] && nonet /tmp/lsd0 && [ -f $A/autostart ] && ok || { bad "the net cannot write"; cat /tmp/out; }
    sh $D/status.sh 2>/dev/null | grep -q 'Safety net: NOT WATCHING' && ok || { bad "the net cannot write: status"; sh $D/status.sh; }
    back && [ $RC -eq 0 ] && $T/cmp -s $L/lsd.sh /tmp/lsd0 && ok || { bad "the net cannot write: uninstall"; cat /tmp/out; $T/diff /tmp/s2 /tmp/now; }
    for o in cp-page page-cp; do
        fresh; sh $D/install.sh > /tmp/out 2>&1
        [ -f $A/cp_on ] && [ `grep -c 'WirelessCarPlay.jar"$' $L/lsd.sh` -eq 1 ] && [ `grep -c 'mib-settings' $L/lsd.sh` -eq 1 ] && ok || { bad "$o: page and CarPlay part"; cat /tmp/out; }
        if [ $o = page-cp ]; then sh $D/page_switch.sh > /tmp/out 2>&1; [ ! -d $P ] && [ `grep -c 'WirelessCarPlay.jar"$' $L/lsd.sh` -eq 1 ] && ok || { bad "$o: page off keeps CarPlay"; cat /tmp/out; }
        else sh $D/cp_switch.sh > /tmp/out 2>&1; [ -d $P ] && ! grep -q WirelessCarPlay $L/lsd.sh && ok || { bad "$o: CarPlay off keeps the page"; cat /tmp/out; }; fi
        back && [ $RC -eq 0 ] && $T/cmp -s $L/lsd.sh /tmp/lsd0 && ok || { bad "$o: all out again"; $T/diff /tmp/s2 /tmp/now; }
    done
fi
fi
echo "aabt card, settings page ${2:-}: $PASS passed, $FAIL failed ($N trains with a page, $REAL with their own lsd.sh)"; [ $FAIL = 0 ]; exit
fi
if [ "$1" = own ]; then
# Audi and Porsche: CarPlay's menu part is ours (part/), in by its own list. An A3 and an A6, every step, and back to the factory's files
A=/mnt/app/eso/aabt; R=/ramdisk/wlcp; X=/mnt/app/eso/hmi/lsd; Y=/mnt/app/eso/mib2h/wireless; MP=/mnt/ota/aabt/menu
{ echo '#!/bin/sh'; echo 'if [ "$1" = ar ]; then echo 970779 /ifs/jre/bin/j9 -x `cat /tmp/sim_j9 2>/dev/null`; exit 0; fi'; echo 'echo "1 proc/boot/procnto"; cat /tmp/sim_ps 2>/dev/null'; } > /bin/pidin
{ echo '#!/bin/sh'; echo 'exit 0'; } > /tmp/mdnsd_sim; chmod 755 /bin/pidin /tmp/mdnsd_sim
AABT_MDNSD=/tmp/mdnsd_sim; AABT_BT_WAIT=1; AABT_HOTSPOT_WAIT=0; AABT_STEP=0.2; export AABT_STEP AABT_MDNSD AABT_BT_WAIT AABT_HOTSPOT_WAIT
progs()
{
    for n in airplayd wlcpd wlcp-bonjour; do
        { echo '#!/bin/sh'; echo 'trap "exit 0" TERM'; echo 'n=`basename $0`; if [ "$1" = -n ]; then exit 0; fi'; echo 'cp $2 /tmp/seen_$n; if [ "$n" = airplayd ]; then echo state=listening > /ramdisk/wlcp/receiver-state; fi'
          echo 'while [ ! -f /tmp/sim_end ]; do sleep 0.1; done'; } > $D/cp/$n; chmod 755 $D/cp/$n
    done
    mkdir -p $D/cp/menu; echo "our part" > $D/cp/menu/own.jar; cp $D/cp/menu/own.jar $D/cp/menu/eu.jar
}
gone() { [ ! -d $Y ] && [ ! -f $X/jars/Mib2hPart.jar ] && [ ! -d $X/jars_off ] && [ ! -f $X/lsd.sh.before_Mib2hPart ] && ! grep -q Mib2hPart $X/lsd.sh; }
for AUDI in MHI2_ER_AU37X_P5089 MHI2_ER_AU57X_K3663 MHI2_ER_POG24_K5137; do
    case "${2:-0}:$AUDI" in 1:*_AU57X_*|1:*_POG24_*|2:*_AU37X_*|2:*_POG24_*|3:*_AU*) continue ;; esac
    TRAIN_NOW=`echo $AUDI | sed 's/_AU\([0-9]*\)X_/_AU\1x_/'`_1; SIZE=`sed -n 's/^BTSTACK_SIZE=//p' /w/card/units/$AUDI.conf`
    NOPAGE=1; unit; progs; helper; echo 6 > /tmp/sim_ch; cp $X/lsd.sh /tmp/lsd0; cp $X/bundles.properties /tmp/list0
    # what says no: nothing in the menu software then, the rest is installed
    rm $X/bundles.properties; sh $D/install.sh > /tmp/out 2>&1; RC=$?; sh $D/cp_switch.sh > /tmp/out 2>&1; [ $? -ne 0 ] && [ $RC -eq 0 ] && grep -q 'This unit has no list' /tmp/out && nonet /tmp/lsd0 && gone && [ ! -f $A/cp_on ] && ok || { bad "$AUDI: no list, no part"; cat /tmp/out; }
    echo "Something = else" > $X/bundles.properties; sh $D/cp_switch.sh > /tmp/out 2>&1; [ $? -ne 0 ] && grep -q 'another form' /tmp/out && nonet /tmp/lsd0 && gone && ok || { bad "$AUDI: a list of another form"; cat /tmp/out; }
    cp /tmp/list0 $X/bundles.properties; echo 1000 > /tmp/sim_free; sh $D/cp_switch.sh > /tmp/out 2>&1; [ $? -ne 0 ] && gone && ok || bad "$AUDI: no room"; rm /tmp/sim_free
    sed 's/j9/jx/; s/^\([ 	]*\)\$J9 /\1$JX /' $X/lsd.sh > /tmp/l; cp $X/lsd.sh /tmp/l0; cp /tmp/l $X/lsd.sh; sh $D/cp_switch.sh > /tmp/out 2>&1; [ $? -ne 0 ] && gone && $T/cmp -s $X/lsd.sh /tmp/l && ok || { bad "$AUDI: an unknown start of the menu"; cat /tmp/out; }; cp /tmp/l0 $X/lsd.sh
    # a first install leaves it off (no Audi or Porsche has run it yet) and says so; on and off by the page; a newer one comes with the next install
    sh $D/uninstall.sh > /tmp/out 2>&1; is /tmp/s0; rm -rf $A; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -f $A/cp_on ] && grep -q '^CarPlay: off. No Audi or Porsche has run it yet' /tmp/out && gone && netin && ok || { bad "$AUDI: a first install has CarPlay off"; cat /tmp/out; }
    sh $D/install.sh > /tmp/out 2>&1; [ ! -f $A/cp_on ] && gone && ok || bad "$AUDI: a second install leaves it off"
    sh $A/page_set.sh CARPLAY 1 > /tmp/out 2>&1; [ $? -eq 0 ] && [ -f $A/cp_on ] && ownin && ok || { bad "$AUDI: switched on"; cat /tmp/out; }
    $T/cmp -s $X/bundles.properties /tmp/list0 && ok || bad "$AUDI: the factory's list is as it was"
    sh $A/page_set.sh CARPLAY 1 > /tmp/out 2>&1; sh $A/cp/menu.sh on >> /tmp/out 2>&1; [ `grep -c 'our part of the menu$' $X/lsd.sh` -eq `grep -c '^[ 	]*\$J9 \|^[ 	]*on .*/j9 ' /tmp/lsd0` ] && ownin && ok || { bad "$AUDI: on twice, one line for each start"; cat /tmp/out; }
    sh $A/page_set.sh CARPLAY 0 > /tmp/out 2>&1; [ $? -eq 0 ] && gone && nonet /tmp/lsd0 && [ -f $MP/HMI_DISABLED ] && [ ! -f $A/cp_on ] && ok || { bad "$AUDI: off takes it away"; cat /tmp/out; }
    sh $A/page_set.sh CARPLAY 1 > /tmp/out 2>&1; echo "a newer part" > $D/cp/menu/own.jar; sh $D/install.sh > /tmp/out 2>&1; ownin && [ ! -f $MP/HMI_DISABLED ] && ok || { bad "$AUDI: the newer part"; cat /tmp/out; }
    # start: only when the menu software runs with it, and with this screen's settings
    st2() { rm -rf /tmp/wlaa* /tmp/wcp* /tmp/seen_* /tmp/sim_end $R; : > /tmp/aabt.started; { echo 'ap_config={'; echo ' SSID="My Car"'; echo ' Channel=0,3'; echo '}'; } > /tmp/uaputl.cfg; echo secret88 > /tmp/wlaa.key; echo "00:1A:7D:DA:71:13" > /tmp/wcp.bt; fwload; st; }
    : > $A/aa_off; : > /tmp/sim_j9; st2; [ $? -ne 0 ] && grep -q 'restart the unit first' /tmp/out && ok || { bad "$AUDI: new, restart first"; cat /tmp/out; }
    echo "-Dlsd.bundles=$Y/bundles.properties" > /tmp/sim_j9; st2; [ $? -eq 0 ] && grep -q 'The receiver listens' /tmp/out && ok || { bad "$AUDI: starts"; cat /tmp/out; }
    case $AUDI in *P5089) W="800 480 0 0 no 2 no 3" ;; *K3663) W="780 468 20 5 no 2 no 3" ;; *) W="800 480 134 55 no 10 yes 3" ;; esac
    V=; for k in main_width main_height video_rect_x video_rect_y video_dmdt main_features hid_touch main_primary_input; do V="$V `sed -n "s/^$k = //p" /tmp/seen_airplayd`"; done; [ "$V" = " $W" ] && grep -q '^hid_knob = yes' /tmp/seen_airplayd && ok || bad "$AUDI: the receiver's settings are$V"
    echo "12 started" > /tmp/mib2h-part.log; sh $D/status.sh > /tmp/out 2>&1; grep -q "menu part: running" /tmp/out && [ "`cat $D/cp_menu_part.log`" = "12 started" ] && ok || { bad "$AUDI: status and the part's log"; cat /tmp/out; }; rm -f /tmp/mib2h-part.log
    : > /tmp/sim_end; sleep 1
    # a later card without the programs takes it out; a card's uninstall too, even when our folder on the unit is gone
    mv $D/cp/airplayd /tmp/airplayd; sh $D/install.sh > /tmp/out 2>&1; gone && [ ! -d $A/cp ] && nonet /tmp/lsd0 && ok || { bad "$AUDI: a card without the receiver"; cat /tmp/out; }; mv /tmp/airplayd $D/cp/
    rm -rf $A; sh $D/install.sh > /dev/null 2>&1; sh $D/cp_switch.sh > /dev/null 2>&1; ownin && ok || bad "$AUDI: in again"; rm -rf $A
    sh $D/uninstall.sh > /tmp/out 2>&1; RC=$?; rm -f $E; snap > /tmp/now; $T/cmp -s /tmp/s0 /tmp/now && [ $RC -eq 0 ] && gone && $T/cmp -s $X/lsd.sh /tmp/lsd0 && ok || { bad "$AUDI: uninstall gives back every file"; cat /tmp/out; $T/diff /tmp/s0 /tmp/now; }
    # together with the settings page: each one goes and comes without the other, and the uninstall leaves nothing in either order
    NOPAGE=; Q=$X/mibsettings
    for o in page part; do
        unit; progs; helper; sh $D/install.sh > /tmp/out 2>&1; if [ ! -d $Q ]; then bad "$AUDI: no settings page here"; cat /tmp/out; break; fi
        sh $D/cp_switch.sh > /tmp/out 2>&1; ownin && [ -f $A/cp_on ] && ok || { bad "$AUDI: page and part"; cat /tmp/out; }
        if [ $o = page ]; then sh $D/page_switch.sh > /tmp/out 2>&1; [ ! -d $Q ] && ownin && ok || { bad "$AUDI: page off keeps the part"; cat /tmp/out; }
        else sh $D/cp_switch.sh > /tmp/out 2>&1; [ -d $Q ] && gone && ok || { bad "$AUDI: part off keeps the page"; cat /tmp/out; }; sh $D/cp_switch.sh > /tmp/out 2>&1; [ -d $Q ] && ownin && ok || { bad "$AUDI: part on again beside the page"; cat /tmp/out; }; fi
        sh $D/uninstall.sh > /tmp/out 2>&1; RC=$?; rm -f $E; snap > /tmp/now; $T/cmp -s /tmp/s0 /tmp/now && [ $RC -eq 0 ] && ok || { bad "$AUDI: page and part out again ($o)"; cat /tmp/out; $T/diff /tmp/s0 /tmp/now; }
    done
done
echo "aabt card, our own menu part (Audi, Porsche) ${2:-}: $PASS passed, $FAIL failed"; [ $FAIL = 0 ]; exit
fi
if [ "$1" = trains ]; then
A=/mnt/app/eso/aabt; C=/w/dist/aabt-step2b/aabt/units
val() { sed -n "s/^$1=//p" $2; }
# Delphi's units: known, and nothing is ever installed on one, from the menu or by the update
delphi()
{
    for w in menu update; do
        unit; if [ $w = menu ]; then sh $D/install.sh > /tmp/out 2>&1; [ $? -ne 0 ]; else ready; cp $D/update_result.txt /tmp/out; grep -q "^NOT INSTALLED" /tmp/out; fi &&
            is /tmp/s1 && grep -q "^Not installed: $TRAIN_NOW is a Delphi unit" /tmp/out && ! grep -q "AABT_OK\|^Installed" /tmp/out && [ ! -d $D/backup ] && ok || { bad "$1: installs nothing ($w)"; cat /tmp/out; }
    done
}
# every train on the card: installs under its own name, Android Auto and start by itself on, and comes out again without a trace
N=0; OWN=0
for f in $C/*.conf; do
    N=$((N+1)); if [ -n "$2" ] && [ $((N % 3 + 1)) -ne "$2" ]; then continue; fi
    t=`val TRAIN $f`; SIZE=`val BTSTACK_SIZE $f`
    # which trains may say that they ran in a car: the one list is in tests/guards.sh
    case "`val TESTED $f`" in yes) SAYS=0 ;; *) SAYS=1 ;; esac
    TRAIN_NOW=`echo $t | sed 's/_AU\([0-9]*\)X_/_AU\1x_/; s/_VW\([0-9]*\)X_/_VW\1x_/'`_1
    case "$t" in MHS2_*) delphi "$t"; continue ;; esac
    AUDI=; if [ "`val CP_MENU $f`" = own ]; then AUDI=$t; OWN=$((OWN+1)); fi
    unit; Z=`val LSD_SIZE $f`; if [ -n "$Z" ]; then lsdsize $Z; fi; sh $D/install.sh > /tmp/out 2>&1
    [ $? -eq 0 ] && $T/cmp -s $f $A/unit.conf && [ ! -f $A/aa_off ] && [ -f $A/autostart ] && [ -f $D/backup/btstack.$t ] && [ `grep -c "NOT TESTED" /tmp/out` -eq $SAYS ] && [ ! -f $D/unit_check.txt ] && ok || { bad "$TRAIN_NOW installs, Android Auto on"; cat /tmp/out; }
    if [ -d $D/cp/menu ]; then P="`val CP_MENU $f`"; case "$P" in eu|us) PORT=7501 ;; *) PORT=49152 ;; esac; [ "`val AP_PORT $f`" = $PORT ] && ok || bad "$t: Android Auto's port"
        N1=`grep -l '# mib2h-wireless$' /mnt/system/etc/pf*.conf | wc -l`; [ -n "$P" ] && N2=4 || N2=0; [ $N1 -eq $N2 ] && ok || bad "$t: $N1 firewall files have our line, not $N2"
        if [ -n "$P" ]; then $T/cmp -s $D/cp/menu/$P.jar $A/cp/menu.jar && ok || bad "$t: its menu part"; if [ "$P" = own ]; then [ ! -f $A/cp_on ] && ok || bad "$t: CarPlay is off until a car has run it"; sh $D/cp_switch.sh >> /tmp/out 2>&1; fi; [ -f $A/cp_on ] && if [ "$P" = own ]; then ownin; else grep -q WirelessCarPlay /mnt/app/eso/hmi/lsd/lsd.sh; fi && ok || { bad "$t: CarPlay on"; cat /tmp/out; }
        else [ ! -d $A/cp ] && [ ! -f $A/cp_on ] && ok || bad "$t: no picture there"; fi; fi
    sh $D/uninstall.sh > /tmp/out 2>&1; is /tmp/s0 && ok || bad "$t: uninstall gives back the unit"; $T/cmp -s $B $D/backup/btstack.$t && [ ! -d $A ] && [ ! -f $B.aabt-factory ] && ok || { bad "$TRAIN_NOW uninstalls"; cat /tmp/out; }
done
AUDI=; [ $N -ge 56 ] && ok || bad "only $N trains on the card"
echo "our own menu part: $OWN trains, $OWNREAL with their own lsd.sh and list"
if [ "${2:-1}" = 1 ]; then
# an Audi A3 in full: switched on by hand, listens on the port its firewall opens
TRAIN_NOW=MHI2_ER_AU37x_P5089_1; SIZE=1846756; unit; helper; sh $D/install.sh > /dev/null 2>&1
: > /tmp/aabt.started; sh $D/aa_switch.sh > /dev/null 2>&1; st; [ $? -ne 0 ] && grep -q "both switched off" /tmp/out && [ ! -f /tmp/mnt_args ] && ok || bad "off until switched on"
sh $D/aa_switch.sh > /tmp/out 2>&1; [ ! -f $A/aa_off ] && ok || bad "switched on"
st; grep -q "apport=49152" /tmp/mnt_args && grep -q "/dev/io-usb/io-usb" /tmp/mnt_args && ok || { bad "port of this train"; cat /tmp/out /tmp/mnt_args; }
sh $D/install.sh > /tmp/out 2>&1; [ ! -f $A/aa_off ] && ok || bad "a second install keeps the choice"
sh $D/status.sh > /tmp/out 2>&1; grep -q "MHI2_ER_AU37X_P5089, run in a car before: no" /tmp/out && ok || { bad "status names the train"; cat /tmp/out; }
# the same card in a second car: each keeps its own backup, and gets its own back when the unit lost its copy
CARDS=/tmp/cards; mkdir -p $CARDS; cp -R $D/backup $CARDS/; TRAIN_NOW=MHI2_ER_VWG13_P4521_2; SIZE=1846503; unit; cp -R $CARDS/backup $D/
sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ `ls -d $D/backup/btstack.* | wc -l` -eq 2 ] && [ ! -f $A/aa_off ] && [ -f $A/autostart ] && ok || { bad "second car, same card"; cat /tmp/out; }
rm -f $B.aabt-factory; sh $D/uninstall.sh > /tmp/out 2>&1; [ `wc -c < $B` -eq 1846503 ] && ok || { bad "the right car's backup"; cat /tmp/out; }
# refused, and nothing touched
refused() { unit; snap > /tmp/s2; sh $D/install.sh > /tmp/out 2>&1; [ $? -ne 0 ] && is /tmp/s2 && ok || { bad "$1"; cat /tmp/out; }; }
TRAIN_NOW=MHI2_ER_VWG11_K2158_1; SIZE=1762919; refused "a train that is not on the card"
TRAIN_NOW=MHI2_ER_AU37x_P50891_1; SIZE=1846756; refused "a longer number is another train"
TRAIN_NOW=MHI2_ER_AU37x_P5089_1; SIZE=1846757; refused "another build of a known train"; [ ! -f $D/unit_check.txt ] && ok || bad "a train we know is never asked for"
# a train nobody here has the firmware of (unit_conf.sh). The check is an ARM program: it can't run here, then stand-ins that answer
TRAIN_NOW=MHI2_ER_SEG11_P4705_1; SIZE=1846500; Y=/tmp/unit_yes; X=MHI2_ER_SEG11_P4705
{ echo "# Checked on the unit itself (wlaa_unit): the same programs as the test."; sed -n '/^TRAIN=/,/^STA_IF=/p' $C/MHI2_ER_VWG13_P4521.conf | sed "s/MHI2_ER_VWG13_P4521/$X/; s/=1846503/=1846500/; s/^TESTED=.*/TESTED=no/"; } > $Y
says() { { echo '#!/bin/sh'; echo 'echo "$0 $*" >> /tmp/unit_asked'; cat; } > $D/wlaa_unit; chmod 755 $D/wlaa_unit; rm -f /tmp/unit_asked; }
refused "the check does not run"; grep -q "did not run on this unit" /tmp/out && grep -q "Not supported yet: $TRAIN_NOW" /tmp/out && [ ! -f $D/units/$X.conf ] && ok || { bad "says why"; cat /tmp/out; }
unit; echo "echo 'no: other hotspot'; echo 'no: no open port'; exit 1" | says; snap > /tmp/s2; sh $D/install.sh > /tmp/out 2>&1; [ $? -ne 0 ] && is /tmp/s2 && grep -q '^no: no open port' /tmp/out && [ "`cat /tmp/unit_asked`" = "$D/wlaa_unit $TRAIN_NOW" ] && [ ! -f $D/units/$X.conf ] && ok || { bad "another unit: refused, and says what differs"; cat /tmp/out; }
for w in card memory; do
    unit; helper; if [ $w = memory ]; then echo "case \"\$0\" in /tmp/*) cat $Y ;; *) exit 126 ;; esac"; else echo "cat $Y"; fi | says
    sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && $T/cmp -s $Y $A/unit.conf && $T/cmp -s $Y $D/units/$X.conf && [ -f $D/backup/btstack.$X ] && [ ! -d $A/cp ] && [ ! -f $A/aa_off ] && [ -f $A/autostart ] && [ ! -f /tmp/wlaa_unit ] && grep -q "NOT TESTED" /tmp/out && ok || { bad "the known programs: installs ($w)"; cat /tmp/out; }
    : > /tmp/aabt.started; st; grep -q "apport=7501" /tmp/mnt_args && ok || { bad "and starts ($w)"; cat /tmp/out; }
    sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ `grep -c . /tmp/unit_asked` -ge 2 ] && ok || { bad "asks again at the next install ($w)"; cat /tmp/out; }
    sh $D/uninstall.sh > /tmp/out 2>&1; is /tmp/s0 && [ ! -d $A ] && ok || { bad "uninstall gives back the unit ($w)"; cat /tmp/out; }
done
# the unit lost our folder: by this card's own file, and with a new card by asking again
for w in file ask; do
    unit; helper; echo "cat $Y" | says; sh $D/install.sh > /dev/null 2>&1; rm -r $A; if [ $w = ask ]; then rm $D/units/$X.conf; fi; rm -f /tmp/unit_asked
    sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ `wc -c < $B` -eq 1846500 ] && [ ! -f $B.aabt-factory ] && ok || { bad "uninstall without our folder ($w)"; cat /tmp/out; }
    if [ $w = ask ]; then [ -f /tmp/unit_asked ]; else [ ! -f /tmp/unit_asked ]; fi && ok || bad "asked only without the file ($w)"
done
# a second car with the same train and another build: the first one's file on the card is not believed
unit; helper; sed 's/=1846500/=1846400/' $Y > $D/units/$X.conf; echo "cat $Y" | says; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && $T/cmp -s $Y $A/unit.conf && ok || { bad "an older answer on the card"; cat /tmp/out; }
unit; echo "sed 's/=1846500/=1846400/' $Y" | says; snap > /tmp/s2; sh $D/install.sh > /tmp/out 2>&1; [ $? -ne 0 ] && is /tmp/s2 && ok || { bad "a wrong size: nothing changed"; cat /tmp/out; }
# CHECK.txt: says yes or no and installs nothing, on a train we know and on one we don't
check() { snap | grep -v aabt.esd > /tmp/s2; cp "$D/to only check your unit, move this file up one folder/CHECK.txt" $D/; ready; snap > /tmp/now; $T/cmp -s /tmp/s2 /tmp/now && grep -q "$1" $D/update_result.txt && grep -q "Nothing was installed" $D/update_result.txt && ! grep -q "AABT_OK\|NOT INSTALLED" $D/update_result.txt && ok || { bad "check only: $1"; cat $D/update_result.txt; $T/diff /tmp/s2 /tmp/now; }; }
unit; echo "cat $Y" | says; check "CHECK: YES"; grep -q "^Unit: $TRAIN_NOW" $D/update_result.txt && grep -q "^Safety net: it fits" $D/update_result.txt && grep -q "please send us" $D/update_result.txt && ok || bad "asks for the answer of a new train"
unit; echo "echo 'no: other hotspot'; exit 1" | says; check "CHECK: NO"; grep -q "^no: other hotspot" $D/update_result.txt && ok || bad "what differs"
TRAIN_NOW=MHI2_ER_VWG13_P4521_2; SIZE=1846503; unit; sed 's/MHI2_ER_SEG11_P4705/MHI2_ER_VWG13_P4521/; s/=1846500/=1846503/' $Y > /tmp/unit_yes1; echo "cat /tmp/unit_yes1" | says; check "CHECK: YES"; ! grep -q "please send us" $D/update_result.txt && $T/cmp -s $C/MHI2_ER_VWG13_P4521.conf $D/units/MHI2_ER_VWG13_P4521.conf && ok || bad "a train we know keeps its own file"
rm "$D/CHECK.txt"; ready; grep -q AABT_OK $D/update_result.txt && ok || bad "without CHECK.txt it installs"; sh $D/uninstall.sh > /dev/null 2>&1
# a Delphi train we have no firmware of: the check may say yes, nothing is installed all the same, and CHECK.txt doesn't promise it
TRAIN_NOW=MHS2_ER_AU_P9999_1; SIZE=1846500; sed 's/MHI2_ER_SEG11_P4705/MHS2_ER_AU_P9999/' $Y > /tmp/unit_yes2
unit; echo "cat /tmp/unit_yes2" | says; snap > /tmp/s2; sh $D/install.sh > /tmp/out 2>&1; [ $? -ne 0 ] && is /tmp/s2 && [ -f /tmp/unit_asked ] && grep -q "^Not installed: $TRAIN_NOW is a Delphi unit" /tmp/out && ok || { bad "an unknown Delphi train: asked, never installed"; cat /tmp/out; }
unit; echo "cat /tmp/unit_yes2" | says; check "CHECK: YES"; grep -q "does not install on it" $D/update_result.txt && ! grep -q "can be used here\|To install, move" $D/update_result.txt && ok || { bad "check only, Delphi: no promise"; cat $D/update_result.txt; }
TRAIN_NOW=MHI2_ER_SEG11_P4705_1; SIZE=1846500
unit; helper; echo "cat $Y" | says; sh $D/status.sh > /tmp/out 2>&1; grep -q "^unit check (0): # Checked on the unit itself" /tmp/out && [ -f $D/unit_check.txt ] && ok || { bad "status shows the check"; cat /tmp/out; }
# P4512: its menu software was read (units/*.menu), its programs are asked for on the unit. A yes gives it everything
if [ -d $D/cp/menu ] && [ -d $D/settings ]; then
TRAIN_NOW=MHI2_ER_VWG13_P4512_2; X=MHI2_ER_VWG13_P4512; M=$C/$X.menu; L=/mnt/app/eso/hmi/lsd; sed "s/MHI2_ER_SEG11_P4705/$X/" $Y > /tmp/unit_yes2; cat /tmp/unit_yes2 $M > /tmp/unit_all
own() { unit; lsdsize $1; helper; cp $L/lsd.sh /tmp/lsd0; echo "cat /tmp/unit_yes2" | says; }
own `val LSD_SIZE $M`; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && $T/cmp -s /tmp/unit_all $A/unit.conf && [ -f $A/cp_on ] && [ ! -f $A/aa_off ] && [ -f $A/autostart ] && $T/cmp -s $D/cp/menu/eu.jar $A/cp/menu.jar && grep -q WirelessCarPlay $L/lsd.sh && ok || { bad "P4512: CarPlay on"; cat /tmp/out; }
[ "`cat $L/mibsettings/BY_WIRELESS`" = vw ] && $T/cmp -s $D/settings/vw/MibSettings.jar $L/jars/MibSettings.jar && [ `grep -l '# mib2h-wireless$' /mnt/system/etc/pf*.conf | wc -l` -eq 4 ] && ok || { bad "P4512: the page, and CarPlay's ports"; cat /tmp/out $D/install.log; }
sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && $T/cmp -s /tmp/unit_all $A/unit.conf && [ -f $A/cp_on ] && ok || { bad "P4512: a second install"; cat /tmp/out; }
sh $D/uninstall.sh > /tmp/out 2>&1; is /tmp/s0 && [ ! -d $A ] && ok || { bad "P4512: uninstall gives back the unit"; cat /tmp/out; $T/diff /tmp/s0 /tmp/now; }
own 55830308; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -f $A/cp_on ] && [ ! -d $L/mibsettings ] && nonet /tmp/lsd0 && [ ! -f $A/aa_off ] && ok || { bad "P4512 with other menu software: Android Auto only"; cat /tmp/out; }
own `val LSD_SIZE $M`; echo "echo 'no: other hotspot'; exit 1" | says; snap > /tmp/s2; sh $D/install.sh > /tmp/out 2>&1; [ $? -ne 0 ] && is /tmp/s2 && [ ! -f $D/units/$X.conf ] && ok || { bad "P4512 that differs: nothing changed"; cat /tmp/out; }
! grep -q "Another wireless CarPlay" /tmp/out && ok || bad "no other CarPlay there"; mkdir -p /mnt/app/wlcp; for t in $TRAIN_NOW MHI2_ER_VWG13_P4521_2; do TRAIN_NOW=$t; SIZE=9000; own `val LSD_SIZE $M`; echo "echo 'no: no btstack'; exit 1" | says; snap > /tmp/s2; sh $D/install.sh > /tmp/out 2>&1; [ $? -ne 0 ] && is /tmp/s2 && grep -q "Another wireless CarPlay is installed here" /tmp/out && ok || { bad "$t with another wireless CarPlay"; cat /tmp/out; }; done; rm -r /mnt/app/wlcp
fi
fi
echo "aabt card, trains ${2:-}: $PASS passed, $FAIL failed"; [ $FAIL = 0 ]; exit
fi
if [ "$1" = switches ]; then
A=/mnt/app/eso/aabt; NOPIC=1; NOPAGE=1; unit; echo 11 > /tmp/sim_ch; helper; sh $D/install.sh > /dev/null 2>&1
# the shared settings page: our section, through its own setter
P=/tmp/wlaa.page; M=$A/page_set.sh; v() { sed -n "s/^$1=//p" $P; }
[ "`v ANDROID_AUTO``v CARPLAY``v START_BY_ITSELF``v SKIP_SHORT``v CAR_WIFI`" = 1011paused ] && ls -l $P | grep -q '^-rw------- ' && ok || { bad "page values after install"; cat $P; }
[ ! -d /mnt/app/eso/hmi/lsd/mibsettings ] && ok || bad "no page on the unit: no folder made"
mkdir -p /mnt/app/eso/hmi/lsd/mibsettings/apps; sh $D/install.sh > /tmp/out 2>&1; grep -q 'section Wireless added' /tmp/out && $T/cmp -s $D/mib2h-wireless.idx /mnt/app/eso/hmi/lsd/mibsettings/apps/mib2h-wireless.idx && [ -f /mnt/app/eso/hmi/lsd/mibsettings/apps/mib2h-wireless.msd ] && ok || bad "page section"
for f in `sed -n 's/^[AW] [^ ]* //p' $D/mib2h-wireless.idx`; do [ -f $f ] && ok || bad "page names $f"; done
for k in "ANDROID_AUTO 0" "ANDROID_AUTO 0" "ANDROID_AUTO 1" "CARPLAY 1" "CARPLAY 0" "START_BY_ITSELF 1" "START_BY_ITSELF 0" "SKIP_SHORT 0" "SKIP_SHORT 1" "CALL_IPHONE 0" "CALL_IPHONE 1" "HOTSPOT 1" "HOTSPOT 0" "HOTSPOT 1" "CAR_WIFI off" "CAR_WIFI normal" "CAR_WIFI paused"; do
    set -- $k; sh $M $1 $2 > /tmp/out 2>&1; [ $? -eq 0 ] && [ "`v $1`" = $2 ] && ok || { bad "page sets $k"; cat /tmp/out; }; done
# hotspot channel and width
[ "`v HOTSPOT_CHANNEL`:`v HOTSPOT_WIDTH`" = 11:40 ] && [ ! -f $A/hotspot_channel ] && ok || bad "page shows the unit's own channel"
: > /tmp/sim_nochan; sh $M HOTSPOT_CHANNEL 3 > /dev/null 2>&1; [ $? -ne 0 ] && [ ! -f $A/hotspot_channel ] && ok || bad "channel not taken: not kept"; rm -f /tmp/sim_nochan $A/channel_before
mv /tmp/sim_ch /tmp/sim_ch1; sh $M HOTSPOT_CHANNEL 3 > /dev/null 2>&1; [ $? -ne 0 ] && [ ! -f $A/channel_before ] && ok || bad "channel unknown: nothing changed"; mv /tmp/sim_ch1 /tmp/sim_ch
for k in 0 1 2 3 4 5 6 7 8 9 10 11; do sh $M HOTSPOT_CHANNEL $k > /tmp/out 2>&1; [ $? -eq 0 ] && [ "`v HOTSPOT_CHANNEL`" = $k ] && [ "`cat /tmp/sim_ch`" = $k ] && [ "`cat $A/hotspot_channel`" = $k ] && ok || { bad "page sets channel $k"; cat /tmp/out; }; done
[ "`cat $A/channel_before`" = 11 ] && ok || bad "the first channel is kept"
for k in 0 1 2 3 4 5 6 7 8 9 10 11; do sh $D/ch/$k.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ "`cat /tmp/sim_ch`" = $k ] && grep -q '^Channel: ' /tmp/out && ok || { bad "menu sets channel $k"; cat /tmp/out; }; done
sh $M HOTSPOT_WIDTH 20 > /tmp/out 2>&1; [ $? -eq 0 ] && [ "`v HOTSPOT_WIDTH`" = 20 ] && grep -q 'Running: channel 6, 20 MHz' /tmp/out && ok || { bad "width 20"; cat /tmp/out; }
sh $D/width_switch.sh > /tmp/out 2>&1; [ "`v HOTSPOT_WIDTH`" = 40 ] && [ ! -f $A/hotspot_width ] && grep -q '^radio 40' /tmp/hs_calls && ok || bad "width back"
sh $D/width_switch.sh > /tmp/out 2>&1; [ "`cat $A/hotspot_width`" = 20 ] && ok || bad "width turned over"
: > /tmp/sim_noradio; sh $M HOTSPOT_WIDTH 20 > /tmp/out 2>&1; [ $? -ne 0 ] && grep -q 'restart the unit' /tmp/out && ok || bad "width not taken now"; rm -f /tmp/sim_noradio
echo 0 > /tmp/sim_hs; : > /tmp/hs_calls; sh $M HOTSPOT_CHANNEL 5 > /tmp/out 2>&1; [ $? -eq 0 ] && grep -q 'when the hotspot is on' /tmp/out && ! grep -q '^radio' /tmp/hs_calls && ok || bad "channel with the hotspot off"; echo 1 > /tmp/sim_hs
for k in "SKIP_SHORT 2" "CALL_IPHONE 2" "HOTSPOT_CHANNEL 12" "HOTSPOT_CHANNEL x" "HOTSPOT_CHANNEL -1" "HOTSPOT_CHANNEL" "HOTSPOT_WIDTH 80" "HOTSPOT_WIDTH"; do sh $M $k > /dev/null 2>&1; [ $? -ne 0 ] && ok || bad "page refuses $k"; done
[ "`cat /tmp/sim_ch`" = 5 ] && ok || bad "refused ones change nothing"
[ `grep -c '^watch' /tmp/hs_calls` -le 1 ] && ok || bad "one watcher"
sh $D/status.sh > /tmp/out 2>&1; grep -q 'chosen channel 5, width 20; running: 6 20' /tmp/out && ok || bad "status channel"
mkdir -p /tmp/ifc; { echo '#!/bin/sh'; echo 'echo "uap0: flags=8843<UP> mtu 1500"; echo "	ssid \"MyCar chan 5\""; echo "	bssid 44:e4:ee:01:02:03 chan 6"; echo "	address: 44:e4:ee:01:02:03"; echo "	inet 10.173.189.1 netmask 0xffffff00"; echo "	inet6 fe80::46e4:eeff:fe01:203%uap0"'; } > /tmp/ifc/ifconfig; chmod 755 /tmp/ifc/ifconfig
PATH=/tmp/ifc:$PATH sh $D/status.sh > /tmp/out 2>&1; grep -q 'chan 6' $D/network_tmp.log && grep -q 'inet 10.173' $D/network_tmp.log && ! grep -qiE 'MyCar|44:e4|46e4' $D/network_tmp.log && ok || { bad "the hotspot's name and address stay out of the log"; cat $D/network_tmp.log; }
[ ! -f $A/aa_off ] && [ ! -f $A/cp_on ] && [ ! -f $A/autostart ] && ok || bad "page leaves the switches as set"
for k in "CAR_WIFI 1" "HOTSPOT 2" "NAME x" "ANDROID_AUTO"; do sh $M $k > /dev/null 2>&1; [ $? -ne 0 ] && ok || bad "page refuses $k"; done
{ echo 'ap_config={'; echo ' SSID="My Car"'; echo '}'; } > /tmp/uaputl.cfg; echo secret88 > /tmp/wlaa.key; sh $A/page.sh; [ "`v HOTSPOT_NAME`" = "My Car" ] && [ "`v HOTSPOT_PASSWORD`" = secret88 ] && ok || bad "page shows the hotspot"
: > /tmp/sim_nonew; sh $A/hotspot_new.sh > /tmp/out 2>&1; [ $? -ne 0 ] && [ ! -f /tmp/wlaa.hotspot_new ] && ok || bad "new hotspot refused"; rm -f /tmp/sim_nonew
sh $A/hotspot_new.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ -f $A/hotspot_before ] && v HOTSPOT_NAME | grep -q restart && ! grep -q secret88 /tmp/out && ok || bad "new hotspot"
sh $D/hotspot_old.sh > /dev/null 2>&1; [ $? -ne 0 ] && ok || bad "a second change waits for the restart"
rm -f /tmp/wlaa.hotspot_new; sh $D/hotspot_old.sh > /dev/null 2>&1; [ $? -eq 0 ] && [ -f /tmp/wlaa.hotspot_new ] && ok || bad "old hotspot back"
sh $D/hotspot_switch.sh > /tmp/out; grep -q 'off' /tmp/out && [ "`v HOTSPOT`" = 0 ] && sh $D/hotspot_switch.sh > /tmp/out && [ "`v HOTSPOT`" = 1 ] && ok || bad "hotspot row"
# hotspot, CarPlay switch, start by itself
fresh() { rm -rf /tmp/wlaa* /tmp/wcp* /tmp/devu-wlaa.so /tmp/mnt_args /tmp/hs_calls /tmp/sim_nochip; : > /tmp/aabt.started; }
fresh; st; st; sleep 1; [ "`grep -v state /tmp/hs_calls | sed -n 1p`" = on ] && [ `grep -c watch /tmp/hs_calls` -eq 1 ] && ok || { bad "hotspot on, one watcher"; cat /tmp/hs_calls; }
fresh; sh $D/cp_switch.sh > /tmp/out 2>&1; grep -q 'CarPlay: ON' /tmp/out && [ -f $A/cp_on ] && ok || bad "CarPlay on"
st; [ $? -eq 0 ] && grep -q 'CarPlay (step 1, no picture yet): Apple chip ok' /tmp/out && grep -q '^Android Auto: started' /tmp/out && ok || { bad "both start"; cat /tmp/out; }
st; [ `wc -l < /tmp/wcp_runs` -eq 1 ] && ok || bad "CarPlay helper starts once"
sh $D/wlaa_stop.sh > /dev/null; [ "`cat /tmp/wcp.ready`" = 0 ] && ok || bad "stop closes CarPlay"
st; [ "`cat /tmp/wcp.ready`" = 57342 ] && ok || bad "CarPlay after stop"
sh $D/status.sh > /tmp/out 2>&1; grep -q 'CarPlay: on, start by itself: off' /tmp/out && ok || { bad "status switches"; cat /tmp/out; }
fresh; : > /tmp/sim_nochip; st; [ $? -ne 0 ] && grep -q 'NO CHIP' /tmp/out && grep -q '^Android Auto: started' /tmp/out && ok || bad "no chip: Android Auto still starts"
fresh; sh $D/aa_switch.sh > /tmp/out 2>&1; grep -q 'Android Auto: OFF' /tmp/out; st; [ $? -eq 0 ] && [ ! -f /tmp/mnt_args ] && [ -f /tmp/wcp.ready ] && ok || bad "CarPlay alone"
fresh; sh $D/cp_switch.sh > /dev/null; st; [ $? -ne 0 ] && grep -q 'both switched off' /tmp/out && ! grep -qE '^(on|watch)' /tmp/hs_calls && ok || bad "both off"
sh $D/aa_switch.sh > /dev/null; [ ! -f $A/aa_off ] && [ ! -f $A/cp_on ] && ok || bad "switches back"
AABT_HOTSPOT_WAIT=0; export AABT_HOTSPOT_WAIT; AABT_SETTLE=0; AABT_PROVEN=0; export AABT_SETTLE AABT_PROVEN; : > /tmp/uaputl.cfg; mkdir -p /dev/io-usb; : > /dev/io-usb/io-usb
boot() { fresh; rm -f /tmp/aabt.started; $B > /dev/null 2>&1; sleep ${1:-2}; }
boot; sleep 1; [ ! -f /tmp/mnt_args ] && grep -q '^only the hotspot' /tmp/wlaa.boot && grep -q 'running on: 6 20' /tmp/wlaa.boot && [ `grep -c '^radio' /tmp/hs_calls` -eq 1 ] && [ `grep -c '^watch' /tmp/hs_calls` -eq 1 ] && ok || { bad "boot: the chosen channel and width, nothing else"; cat /tmp/wlaa.boot /tmp/hs_calls; }
mkdir -p /tmp/keep; mv $A/hotspot_channel $A/hotspot_width /tmp/keep/
boot; [ ! -f /tmp/mnt_args ] && [ ! -f /tmp/wlaa.boot ] && ok || bad "boot: nothing by itself unless switched on"
mv /tmp/keep/hotspot_* $A/
sh $D/boot_switch.sh > /tmp/out 2>&1; grep -q 'Start by itself: ON' /tmp/out && ok || bad "start by itself on"
boot; [ -f /tmp/mnt_args ] && grep -q '^started by itself' /tmp/wlaa.boot && [ "`cat /mnt/ota/aabt/boots`" = 0 ] && ok || { bad "boot start"; cat /tmp/wlaa.boot; }
last() { sed -n 's/^LAST_START=//p' /tmp/wlaa.page; }
[ "`last`" = done ] && ok || bad "the page says that it started by itself: `last`"
[ `grep -c '^radio' /tmp/hs_calls` -eq 1 ] && [ `grep -c '^find' /tmp/hs_calls` -eq 1 ] && ok || { bad "boot start: password first, channel looked at once"; cat /tmp/hs_calls; }
$B > /tmp/o1 2>&1; sleep 1; [ `wc -l < /tmp/mnt_args` -eq 1 ] && ok || bad "second btstack start in a boot starts nothing"
mkdir -p /dev/ooc; echo swdl > /dev/ooc/startup; boot; [ ! -f /tmp/mnt_args ] && grep -q 'mode swdl' /tmp/wlaa.boot && ok || bad "boot in update mode"
[ "`last`" = "left out: the unit is in mode swdl" ] && ok || bad "the page says that the unit was updating: `last`"
echo normal > /dev/ooc/startup; AABT_PROVEN=20; AABT_QUIET=99; export AABT_QUIET
boot; boot; boot; [ -f /tmp/mnt_args ] && [ "`cat /mnt/ota/aabt/boots`" = 3 ] && ok || bad "three short starts counted"
boot; [ ! -f /tmp/mnt_args ] && grep -q 'NOT STARTED this time' /tmp/wlaa.boot && [ "`cat /mnt/ota/aabt/boots`" = 2 ] && ok || { bad "guard after three"; cat /tmp/wlaa.boot; }
[ "`last`" = "left out after 3 short starts" ] && ok || bad "the page says why it was left out: `last`"
boot; [ -f /tmp/mnt_args ] && [ "`cat /mnt/ota/aabt/boots`" = 3 ] && ok || { bad "the start after that tries again"; cat /tmp/wlaa.boot; }
boot; [ ! -f /tmp/mnt_args ] && ok || bad "a unit that keeps crashing: every other start is left out"
sleep 20     # the earlier rounds put the count back to 0, as a unit that keeps running does
AABT_PROVEN=60; AABT_RUNS=0; export AABT_RUNS; echo 2 > /mnt/ota/aabt/boots; boot; [ "`cat /mnt/ota/aabt/boots`" = 3 ] && ok || bad "counted before it runs"
: > /tmp/wlaa.active; sleep 6; [ "`cat /mnt/ota/aabt/boots`" = 0 ] && ok || bad "Android Auto runs: a good start, also on a short trip"
echo 2 > /mnt/ota/aabt/boots; boot; mkdir -p /ramdisk/wlcp/hmi; echo state=up > /ramdisk/wlcp/hmi/session; sleep 6; [ "`cat /mnt/ota/aabt/boots`" = 0 ] && ok || bad "CarPlay runs: a good start too"; rm -f /ramdisk/wlcp/hmi/session
# a hybrid that charges wakes the unit with nobody in the car (issue 12): no phone, no failed start
AABT_PROVEN=40; AABT_QUIET=5; echo 2 > /mnt/ota/aabt/boots; boot; [ "`cat /mnt/ota/aabt/boots`" = 3 ] && ok || bad "parked: counted before it runs"
sleep 5; [ "`cat /mnt/ota/aabt/boots`" = 0 ] && ok || bad "parked: a wake without a phone is not a failed start"
: > /tmp/wlaa.phone; sleep 6; [ "`cat /mnt/ota/aabt/boots`" = 3 ] && ok || bad "a phone came: counted until Android Auto runs"
: > /tmp/wlaa.active; sleep 6; [ "`cat /mnt/ota/aabt/boots`" = 0 ] && ok || bad "a phone came and Android Auto runs"; rm -f /tmp/wlaa.phone /tmp/wlaa.active
echo 2 > /mnt/ota/aabt/boots; boot; : > /tmp/wcp.active; sleep 6; [ "`cat /mnt/ota/aabt/boots`" = 3 ] && ok || bad "an iPhone came: still counted"; rm -f /tmp/wcp.active; sleep 5
AABT_QUIET=99; AABT_PROVEN=0; echo 3 > /mnt/ota/aabt/boots; sh $D/boot_switch.sh > /dev/null; sh $D/boot_switch.sh > /dev/null; boot; [ -f /tmp/mnt_args ] && ok || bad "off and on tries again"
# the stop switched off (issue 12): none is left out, with or without a count; in update mode still nothing starts
AABT_PROVEN=20; echo 3 > /mnt/ota/aabt/boots; sh $D/skip_switch.sh > /tmp/out 2>&1; [ $? -eq 0 ] && grep -q '^Skip one after 3 short starts: OFF' /tmp/out && [ -f $A/skip_off ] && grep -q '^SKIP_SHORT=0' /tmp/wlaa.page && ok || { bad "the stop switched off"; cat /tmp/out; }
W=0; for i in 1 2 3 4 5; do boot; if [ -f /tmp/mnt_args ] && grep -q '^started by itself' /tmp/wlaa.boot; then W=$((W+1)); fi; done; [ $W = 5 ] && ok || bad "stop off: five short starts, none left out ($W)"
sh $D/status.sh > /tmp/out 2>&1; grep -q 'skip one after 3 short starts: off' /tmp/out && ok || bad "status says that the stop is off"
echo swdl > /dev/ooc/startup; boot; [ ! -f /tmp/mnt_args ] && ok || bad "stop off: still nothing in update mode"; echo normal > /dev/ooc/startup
rm -rf /mnt/ota/aabt; : > /mnt/ota/aabt; boot; [ -f /tmp/mnt_args ] && ok || bad "stop off: no count needed"; rm -f /mnt/ota/aabt
sleep 20     # the rounds above end
sh $D/skip_switch.sh > /tmp/out 2>&1; grep -q '^Skip one after 3 short starts: ON' /tmp/out && [ ! -f $A/skip_off ] && ok || bad "the stop back on"
echo 2 > /mnt/ota/aabt/calling; sh $D/status.sh > /tmp/out 2>&1; if [ -f $A/cp_on ]; then grep -q 'car calls the iPhone: on; last: no call yet' /tmp/out && grep -q "Bluetooth's end: 2" /tmp/out; else ! grep -q 'car calls' /tmp/out; fi && ok || bad "status: car calls the iPhone"
sh $D/call_switch.sh > /tmp/out 2>&1; grep -q '^Car calls the iPhone: OFF' /tmp/out && [ -f $A/call_off ] && [ ! -f /mnt/ota/aabt/calling ] && grep -q '^CALL_IPHONE=0' /tmp/wlaa.page && ok || bad "car calls the iPhone: off"
sh $D/call_switch.sh > /tmp/out 2>&1; grep -q '^Car calls the iPhone: ON' /tmp/out && [ ! -f $A/call_off ] && ok || bad "car calls the iPhone: back on"
boot; boot; boot; [ "`cat /mnt/ota/aabt/boots`" = 3 ] && boot && [ ! -f /tmp/mnt_args ] && ok || bad "stop back on: counts from the beginning, then leaves one out"
sleep 20; rm -f /mnt/ota/aabt/boots; AABT_PROVEN=0
: > $A/off; boot; [ ! -f /tmp/mnt_args ] && ok || bad "boot with the test off"; rm -f $A/off
rm -rf /mnt/ota/aabt; : > /mnt/ota/aabt; boot; [ ! -f /tmp/mnt_args ] && grep -q 'cannot keep count' /tmp/wlaa.boot && ok || bad "no count, no start"; rm -f /mnt/ota/aabt
boot; [ -f /mnt/ota/aabt/boots ] && ok || bad "count folder"
fresh
sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && is /tmp/s0 && [ ! -f $P ] && [ "`cat /tmp/sim_ch`" = 11 ] && grep -q 'channel back to 11' /tmp/out && ok || { bad "uninstall after use gives back the unit as it was"; cat /tmp/out; }
echo "aabt card, switches: $PASS passed, $FAIL failed"
[ $FAIL = 0 ]; exit
fi
unit; rm $E; ready
grep -q AABT_OK $D/update_result.txt && $T/cmp -s $B $D/btstack_wrapper.sh && $T/cmp -s $E $D/aabt.esd && ok || { bad "update installs it all, menu screen too"; cat $D/update_result.txt; }
[ -f $CARD/_Swdlautorun.txt ] && [ ! -f $CARD/Swdlautorun.txt ] && ok || bad "autorun off"
for f in `sed -n 's|.*"/fs/sda0/\(aabt/[^"]*\)".*|\1|p' $E`; do [ -f $CARD/$f ] && ok || bad "menu names $f"; done
f=`sed -n 's|.*"\(/mnt/[^"]*\)".*|\1|p' $E`; [ "$f" = /mnt/app/eso/aabt/net_again.sh ] && [ -f "$f" ] && ok || bad "row 7 has to run from the unit, not: $f"
helper; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && grep -q '^Installed' /tmp/out && [ ! -f /mnt/app/eso/aabt/aa_off ] && [ -f /mnt/app/eso/aabt/autostart ] && ok || { bad install; cat /tmp/out; }; rm /mnt/app/eso/aabt/autostart
$T/cmp -s $B $D/btstack_wrapper.sh && $T/cmp -s /mnt/app/eso/aabt/libaabt_probe.so $D/libaabt_probe.so && ok || bad "wrapper and library in place"
$T/cmp -s $B.aabt-factory $D/backup/btstack.MHI2_ER_VWG13_P4521 && ok || bad "factory copy and card backup"
$B -x 1 > /tmp/o1 2>/dev/null; $B -x 1 > /tmp/o2 2>/dev/null
grep -q 'libaabt_probe.so on=1 args=-x 1' /tmp/o1 && grep -q 'preload= on= args=-x 1' /tmp/o2 && ok || { bad "library on the first start only"; cat /tmp/o1 /tmp/o2; }
rm -f /tmp/aabt.started; sh $D/all_switch.sh > /dev/null; $B > /tmp/o1 2>/dev/null; grep -q 'preload= ' /tmp/o1 && ok || bad "off"
sh $D/all_switch.sh > /dev/null; $B > /tmp/o1 2>/dev/null; grep -q 'on=1' /tmp/o1 && ok || bad "on"
sh $D/status.sh > /tmp/out 2>&1; grep -q 'test installed' /tmp/out && grep -q 'not started since' /tmp/out && ok || bad status
# the safety net: watching after an install; after a failed start everything of ours is left out, says why, and comes back when asked to
netin && grep -q '^Safety net: on, it watches the next starts (3 to go)' /tmp/out && grep -q 'last watched start: none yet' /tmp/out && ok || { bad "the net is in and watches"; cat /tmp/out; }
Q=/mnt/ota/mib2h; echo "the menu was not up" > $Q/failed; rm -f /tmp/aabt.started; $B > /tmp/o1 2>/dev/null; grep -q 'preload= on= ' /tmp/o1 && [ ! -f /tmp/aabt.started ] && ok || { bad "stopped by the net: the factory's Bluetooth program"; cat /tmp/o1; }
sh $D/wlaa_start.sh > /tmp/out 2>&1; [ $? -ne 0 ] && grep -q 'SWITCHED OFF by the safety net: the menu was not up' /tmp/out && ok || { bad "stopped by the net: Start says so"; cat /tmp/out; }
sh $D/status.sh > /tmp/out 2>&1; grep -q '^SWITCHED OFF by the safety net: the menu was not up' /tmp/out && ok || bad "stopped by the net: status"
sh $D/net_again.sh > /tmp/out 2>&1; [ ! -f $Q/failed ] && netin && grep -q 'from the next restart' /tmp/out && $B > /tmp/o1 2>/dev/null; grep -q 'on=1' /tmp/o1 && ok || { bad "switched on again"; cat /tmp/out /tmp/o1; }
echo "a reason" > $Q/failed; sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && [ ! -f $Q/failed ] && netin && ok || { bad "a new install starts over"; cat /tmp/out; }; rm -f /mnt/app/eso/aabt/autostart
# start and stop: refusals first, and nothing on the unit changes
A=/mnt/app/eso/aabt; snap > /tmp/s2
st() { sh $D/wlaa_start.sh > /tmp/out 2>&1; }
sh $D/cp_switch.sh > /dev/null 2>&1; snap > /tmp/s2     # Android Auto alone here: both together is the carplay part
rm -f /tmp/aabt.started; st; [ $? -ne 0 ] && [ ! -f /tmp/mnt_args ] && grep -q 'restart the unit first' /tmp/out && ok || bad "start before the restart"
: > /tmp/aabt.started; echo >> /sbin/io-usb; st; [ $? -ne 0 ] && [ ! -f /tmp/mnt_args ] && ok || bad "start on another USB program"
head -c 130979 /dev/zero > /sbin/io-usb; : > /tmp/sim_nomount; st; [ $? -ne 0 ] && [ ! -f /tmp/wlaa.loaded ] && ok || bad "driver refused"
rm -f /tmp/sim_nomount /tmp/mnt_args; st; [ $? -eq 0 ] && grep -q '^Android Auto: started' /tmp/out && grep -q '^Hotspot: on' /tmp/out && ! grep -q CarPlay /tmp/out && ok || { bad start; cat /tmp/out; }
grep -q -- '-T io-usb -o ioport=0,irq=0,apif=uap0,apport=7501 /tmp/devu-wlaa.so /dev/io-usb/io-usb' /tmp/mnt_args && ok || { bad "mount options"; cat /tmp/mnt_args; }
[ ! -f /tmp/wlaa.ask ] && ok || bad "the first start asks nobody twice"
st; grep -q 'already running' /tmp/out && [ -f /tmp/wlaa.ask ] && [ `wc -l < /tmp/mnt_args` -eq 1 ] && ok || bad "start twice loads once, and has the phone asked again"
echo "a phone is connected, but Android Auto has NOT started yet" > /tmp/wlaa.state
sh $D/status.sh > /tmp/out 2>&1; grep -q 'wireless: switched on; a phone is connected, but Android Auto has NOT started yet' /tmp/out && ok || bad "status says what really runs"
sh $D/wlaa_stop.sh > /dev/null; [ -f /tmp/wlaa.off ] && ok || bad stop
sh $D/status.sh > /tmp/out 2>&1; grep -q 'wireless: stopped' /tmp/out && ok || bad "status stopped"
st; grep -q 'on again' /tmp/out && [ ! -f /tmp/wlaa.off ] && [ `wc -l < /tmp/mnt_args` -eq 1 ] && ok || bad "start after stop"
echo "RESULT: stopped until the next restart" > /tmp/wlaa.log; st; [ $? -ne 0 ] && ok || bad "start after three failures"
is /tmp/s2 && ok || bad "start and stop leave the unit's files alone"
sleep 1; [ "`cat /tmp/wlaa_helper`" = mlan0 ] && [ "`cat /tmp/wlaa.wifi_mode`" = paused ] && ok || bad "Wi-Fi helper started once, paused"
sh $D/wifi_next.sh > /tmp/out 2>&1; [ $? -eq 0 ] && grep -q 'from now on' /tmp/out && [ "`cat /tmp/wlaa.wifi_mode`" = off ] && [ "`cat $A/wifi_mode`" = off ] && ok || bad "Wi-Fi mode at once"
rm -f /tmp/wlaa* /tmp/devu-wlaa.so; sh $D/wifi_next.sh > /tmp/out 2>&1; grep -q 'next START' /tmp/out && [ ! -f /tmp/wlaa.wifi_mode ] && ok || bad "Wi-Fi mode before the start"
st; [ "`cat /tmp/wlaa.wifi_mode`" = normal ] && ok || bad "Wi-Fi mode kept"
sh $D/wifi_next.sh > /dev/null; [ "`cat $A/wifi_mode`" = paused ] && ok || bad "Wi-Fi mode round"; sh $D/wifi_mode.sh normal > /dev/null
sh $D/wifi_mode.sh nonsense > /dev/null 2>&1; [ $? -ne 0 ] && [ "`cat $A/wifi_mode`" = normal ] && ok || bad "Wi-Fi mode refused"
sh $D/status.sh > /tmp/out 2>&1; grep -q 'own Wi-Fi: normal' /tmp/out && ok || bad "status Wi-Fi"
rm -rf /tmp/wlaa* /tmp/wcp* /tmp/devu-wlaa.so
sh $D/install.sh > /tmp/out 2>&1; [ $? -eq 0 ] && $T/cmp -s $B.aabt-factory $D/backup/btstack.MHI2_ER_VWG13_P4521 && ok || bad "install twice"
sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && is /tmp/s0 && ok || { bad "uninstall gives back the unit as it was"; cat /tmp/out; }
sh $D/uninstall.sh > /tmp/out 2>&1; [ $? -eq 0 ] && is /tmp/s0 && ok || bad "uninstall twice"
# the factory copy on the unit lost: the card's is used
unit; sh $D/install.sh > /dev/null 2>&1; rm $B.aabt-factory; sh $D/uninstall.sh > /dev/null 2>&1; is /tmp/s0 && ok || bad "uninstall from the card backup"
# both lost: nothing is touched
unit; sh $D/install.sh > /dev/null 2>&1; rm -r $B.aabt-factory $D/backup; snap > /tmp/s2; sh $D/uninstall.sh > /dev/null 2>&1; [ $? -ne 0 ] && is /tmp/s2 && ok || bad "no factory copy anywhere"
# UNINSTALL marker, no menu needed
unit; echo x >> $B; snap > /tmp/s1; ready; grep -q "NOT INSTALLED" $D/update_result.txt && is /tmp/s1 && ok || bad "update on another btstack changes nothing"
unit; sh $D/install.sh > /dev/null 2>&1; : > $D/UNINSTALL.txt; ready; is /tmp/s0 && ok || { bad "marker uninstall"; cat $D/update_result.txt; }
# slot 2
unit /fs/sdb0; ready; grep -q '"/fs/sdb0/aabt/install.sh"' $E && ! grep -q sda0/ $E && ok || bad "slot 2 menu"
sh $D/install.sh > /dev/null 2>&1; grep -q '"/fs/sdb0/aabt/status.sh"' $E && ! grep -q sda0/ $E && ok || bad "slot 2 install"
# refusals and failures: the unit stays as it was
no() { sh $D/install.sh > /tmp/out 2>&1; [ $? -ne 0 ] && ! grep -q '^Installed' /tmp/out && is /tmp/s1 && ok || { bad "$1"; cat /tmp/out; }; }
unit; echo "Current train = 'MHI2_ER_VWG11_K3342'" > /net/rcc/dev/shmem/version.txt; no "other train"
unit; echo x >> $B; snap > /tmp/s1; no "other btstack"
unit; rm $D/libaabt_probe.so; no "missing library"
unit; rm $D/devu-wlaa.so; no "missing driver"
unit; rm $D/wlaa_wifi; no "missing Wi-Fi helper"
unit; rm $D/wcp_bt; no "missing CarPlay helper"
unit; rm $D/boot.sh; no "missing boot script"
unit; rm $D/wlaa_unit; no "missing unit check"
unit; rm $D/cp/menu.sh; no "missing menu part script"
unit; rm $D/hotspot_radio.sh; no "missing channel script"
unit; rm $D/safety_net.sh; no "missing safety net"
unit; rm $D/mib2h-wireless.msd; no "missing page section"
unit; echo 1000 > /tmp/sim_free; no "no room"
mv /bin/cp /bin/cp.sim
fakecp() { { echo '#!/bin/sh'; echo 'for a; do l=$a; done'; echo "case \"\$l\" in $1) echo x > \"\$l\"; exit 1 ;; esac"; echo 'exec /bin/cp.sim "$@"'; } > /bin/cp; chmod 755 /bin/cp; }
for c in '*/backup/btstack.*' '*.aabt-factory.new' '*/unit.conf.new' '*/devu-wlaa.so.new' '*/wlaa_wifi.new' '*/wlaa_hotspot.new' '*/wcp_bt.new' '*/boot.sh.new' '*/page_set.sh.new' '*/hotspot_radio.sh.new' '*/lib_app_mount.sh.new' '*/libaabt_probe.so.new' '*.aabt-new'; do
    /bin/cp.sim /bin/cp.sim /bin/cp; unit; fakecp "$c"; no "copy fails: $c"; done
echo "aabt card: $PASS passed, $FAIL failed"
[ $FAIL = 0 ]
