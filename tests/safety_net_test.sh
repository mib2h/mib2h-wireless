#!/bin/sh
# scripts/safety_net.sh, its lines in lsd.sh, and "net on / off" of scripts/lsd_jar.sh.
#   safety_net_test.sh states          a start that goes well, breaks off, hangs, is cut short by the car, ...
#   safety_net_test.sh scripts [n]     what the menu program is started with, for every start script (n: every fourth, from n)
# In the unit simulator's container: the unit's own shell, the real paths, and the start scripts of the firmwares when their folder
# is given as /lsds (never in this repository). Anywhere else: short stand-ins for the three kinds, below a temporary folder.
W=$(cd "$(dirname "$0")/.." && pwd)
if [ -f /.dockerenv ] && [ -d /simtools ]; then R=; CMP=/simtools/cmp; X=/tmp/net_test; DIFF=/simtools/diff; mkdir -p $X
else R=$(mktemp -d); CMP=cmp; DIFF=diff; X=$R/x; mkdir -p $X; trap 'rm -rf "$R"' EXIT; fi
PASS=0; FAIL=0
ok() { PASS=$((PASS+1)); }
bad() { FAIL=$((FAIL+1)); echo "FAIL: $*"; }
APP=$R/mnt/app; L=$APP/eso/hmi/lsd/lsd.sh; J=$APP/eso/hmi/lsd/jars; N=$APP/eso/mib2h; M=$R/mnt/ota/mib2h; BIN=$R/bin; ONCE=$R/tmp/mib2h.safety_net
mkdir -p $APP/eso/hmi/lsd $R/mnt/ota $BIN $R/tmp $R/dev/ooc
if [ -n "$R" ]; then PATH=$BIN:$PATH; export PATH; fi
moved() { sed -e "s#/mnt/#$R/mnt/#g" -e "s#/tmp/mib2h#$R/tmp/mib2h#g" -e "s#/dev/ooc#$R/dev/ooc#g" -e "s#/proc/\\\$P#$X/proc/\\\$P#g" "$1" > "$2"
    if [ -n "$R" ]; then sed "s#^PATH=#PATH=$BIN:#" "$2" > "$2.new"; mv "$2.new" "$2"; fi; }        # mount and sync are ours there
moved $W/scripts/safety_net.sh $X/net.sh; moved $W/scripts/lsd_jar.sh $X/lsd_jar.sh
tool() { sh $X/lsd_jar.sh "$@" > $X/tool 2>&1; }
prog() { cat > $BIN/$1.new; chmod 755 $BIN/$1.new; mv $BIN/$1.new $BIN/$1; }
for p in mount sync; do { echo '#!/bin/sh'; echo 'exit 0'; } | prog $p; done
if [ -n "$R" ]; then ln -s $APP/eso $R/eso
    # the unit's shell knows "exec command ..." itself; other shells look for a program of that name
    { echo '#!/bin/sh'; echo 'exec "$@"'; } | prog command; fi

if [ "$1" = states ]; then
# The menu program and the log, as a story in looks (3 seconds each): j9 is there from look $1 until before look $2, "up" is in the log from
# look $3 on, and from look $4 the car switches off. Every "sleep" is the next look. With "zombie" a dead j9 keeps its number, with
# "slow" too, until the list of programs has been asked. "power $1 $2": the unit's power state says off from look $1 until before look $2.
# "ends $1": the unit goes off or restarts at that look, and the watcher with it.
{ echo '#!/bin/sh'; echo "n=\`cat $X/n\`; n=\$((n+1)); echo \$n > $X/n; read a b c d < $X/story"
  echo "if [ \$n -ge \$a ] && { [ \$n -lt \$b ] || [ -f $X/zombie ]; }; then mkdir -p $X/proc/970779; else rm -rf $X/proc/970779; fi"
  echo "if [ -f $X/power ]; then read f u < $X/power; if [ \$n -ge \$f ] && [ \$n -lt \$u ]; then echo MMI_STATE_IOC; else echo MMI_STATE_ON; fi > $R/dev/ooc/pwrstate; fi"
  echo "if [ -f $X/ends ] && [ \$n -ge \`cat $X/ends\` ]; then kill -9 \$PPID; fi"; } | prog sleep
{ echo '#!/bin/sh'; echo "echo x >> $X/lists; n=\`cat $X/n\`; read a b c d < $X/story"
  echo "if [ -f $X/slow ] && [ \$n -ge \$b ]; then rm -rf $X/zombie $X/proc/970779; fi"
  echo "if [ -f $X/nolist ]; then exit 1; fi"; echo 'echo "     pid Arguments"; echo "       1 procnto-smp-instr -v"; echo "    8203 on -p 12 /ifs/jre/bin/j9x"'
  echo 'if [ $n -ge $a ] && [ $n -lt $b ]; then echo "  970779 /ifs/jre/bin/j9 -x -y"; fi'; } | prog pidin
{ echo '#!/bin/sh'; echo "n=\`cat $X/n\`; read a b c d < $X/story"; echo 'echo "Jan 01 00:00:02 5 10000 0 CAPP: entering main"; echo "Jan 01 00:00:04 5 1 0 stream 3 performed 1st swap"'
  echo "if [ \$n -ge \$c ]; then cat $X/upline; fi"
  echo "if [ \$n -ge \$d ]; then cat $X/offline; fi"; } | prog sloginfo
READY='Jan 01 00:00:12    5 10000     0 00:00:12.100: CAPP: HMI_READY'
SWAP='Jan 01 00:00:11    5 10000     0 00:00:11.100 DisplayManager BENCH_Startup 2 -1 window 16 performed 1st swap'
OFF='Jan 01 00:00:40    4 10002     0 00:00:40.100 IOC shutdown request: SHUTDOWN_REQUEST_NONE -> SHUTDOWN_REQUEST_SHUTDOWN'
BACK='Jan 01 00:00:41    4 10002     0 00:00:41.100 IOC shutdown request: SHUTDOWN_REQUEST_SHUTDOWN -> SHUTDOWN_REQUEST_RESTART'
never=99999
fresh() { rm -rf $M $ONCE $X/nolist $X/zombie $X/slow $X/power $X/ends $X/proc $N; mkdir -p $N; cp $X/net.sh $N/safety_net.sh; echo MMI_STATE_ON > $R/dev/ooc/pwrstate; echo "$READY" > $X/upline; echo "$OFF" > $X/offline; story 1 $never $never $never; }
story() { echo 0 > $X/n; echo "$1 $2 $3 $4" > $X/story; }
# one start of the unit, with the watcher in the foreground so that the test need not wait: "start" would run it in the background
boot() { rm -f $ONCE; echo 0 > $X/n; MODE=${1:-normal}
    sed "s|^    sh \$H watch .*&\$|    echo watched > $X/watched|" $X/net.sh > $X/net_start.sh; rm -f $X/watched
    RUN_MODE=$MODE sh $X/net_start.sh start; if [ -f $X/watched ]; then : > $X/lists; ( sh $N/safety_net.sh watch; : ) 2> $X/err; grep -v Killed $X/err; fi; }
net() { sh $N/safety_net.sh "$@"; }
has() { [ "`cat $M/$1 2>/dev/null`" = "$2" ]; }
quiet() { [ ! -f $M/failed ] && [ ! -f $M/unfinished ]; }
grep -q '^    sh \$H watch .*&$' $X/net.sh && ok || bad "the test no longer finds how the watcher is started"
fresh; net arm; [ $? -eq 0 ] && has watch 3 && [ ! -f $M/signal ] && quiet && ok || bad "arm"
story 1 $never 4 $never; boot; quiet && has watch 2 && [ -f $M/signal ] && has last "the menu was up after about 12 seconds" && ok || bad "a good start: `ls $M; cat $M/last`"
[ `cat $X/n` -eq 50 ] && [ `grep -c x $X/lists` -eq 11 ] && ok || bad "a good start takes 50 looks and 11 lists, not `cat $X/n` and `grep -c x $X/lists`"
echo "$SWAP" > $X/upline; boot; quiet && has watch 1 && ok || bad "a good start by its first picture"
boot; quiet && [ ! -f $M/watch ] && ok || bad "the third good start is the last one watched"
boot; quiet && [ `cat $X/n` -eq 0 ] && [ ! -f $ONCE ] && ok || bad "after that nothing looks any more"
echo "$READY" > $X/upline; net arm; [ -f $M/signal ] && has watch 3 && ok || bad "armed again"
story 1 1 $never $never; boot; has failed "the menu program ended by itself, about 6 seconds after it was started" && [ ! -f $M/watch ] && [ `cat $X/n` -eq 2 ] && ok || bad "the menu program is not there: `cat $M/failed`"
boot; [ `cat $X/n` -eq 0 ] && [ -f $M/failed ] && ok || bad "a unit without the parts is not watched"
fresh; net arm; story 1 9 5 $never; boot; has failed "the menu program ended by itself, about 27 seconds after it was started" && ok || bad "up, and then it ends: `cat $M/failed`"
fresh; net arm; story 1 9 5 $never; : > $X/zombie; boot; has failed "the menu program ended by itself, about 33 seconds after it was started" && ok || bad "the same, but it keeps its number: `cat $M/failed`"
fresh; net arm; story 1 9 5 $never; : > $X/zombie; : > $X/slow; boot; has failed "the menu program ended by itself, about 30 seconds after it was started" && ok || bad "the number is gone when the slow list comes: `cat $M/failed`"
fresh; net arm; story 3 $never 5 $never; boot; has failed "the menu program ended by itself, about 6 seconds after it was started" && ok || bad "not there at two looks: `cat $M/failed`"
fresh; net arm; story 2 $never 5 $never; boot; quiet && has watch 2 && ok || bad "not there at the first look only"
fresh; net arm; story 1 9 $never 8; boot; quiet && has watch 3 && ok || bad "the car switches off: no verdict"
fresh; net arm; story 1 9 $never $never; echo MMI_STATE_IOC > $R/dev/ooc/pwrstate; boot; quiet && has watch 3 && ok || bad "the car switches off, by its state"
fresh; net arm; story 1 9 $never 8; echo "$BACK" >> $X/offline; boot; [ -f $M/failed ] && ok || bad "switching off was called off, then the menu ends"
# A unit that writes the command lines of its programs into the log: what we look for must not be found in our own command lines
T1=`sed -n "s/^is_up().*grep -E '\\(.*\\)' > .*/\\1/p" $X/net.sh`; T2=`sed -n "s/.*awk '\\(.IOC .*\\)'.*/\\1/p" $X/net.sh`
[ -n "$T1" ] && [ -n "$T2" ] && ok || bad "the test no longer finds what the watcher looks for"
fresh; net arm; : > $M/signal; cat > $X/upline <<END
ST: I new Process "grep" "-E" "$T1"
END
story 1 $never 1 $never; boot; grep -q 'new Process.*window 16' $X/upline && has failed "the menu was not up 60 seconds after it was started" && ok || bad "it found its own command line: `ls $M; cat $M/last`"
fresh; net arm; story 1 9 $never 8; cat >> $X/offline <<END
ST: I new Process "awk" "$T2"
END
boot; grep -q 'new Process.*IOC' $X/offline && quiet && has watch 3 && ok || bad "its own command line hides that the car switches off: `cat $M/failed`"
fresh; net arm; : > $M/signal; boot; has failed "the menu was not up 60 seconds after it was started" && [ `cat $X/n` -eq 20 ] && ok || bad "it hangs: `cat $M/failed` `cat $X/n`"
fresh; net arm; : > $M/signal; story 1 $never $never 19; boot; quiet && has watch 3 && ok || bad "it hangs while the car switches off"
fresh; net arm; : > $M/signal; story 1 $never 18 $never; boot; quiet && has watch 2 && ok || bad "very late, but up"
fresh; net arm; boot; quiet && has watch 2 && [ `cat $X/n` -eq 110 ] && grep -q 'does not say' $M/last && ok || bad "a unit that never writes the line, up for 330 seconds: `cat $X/n` looks"
fresh; net arm; echo "33 $never" > $X/power; echo 37 > $X/ends; boot; quiet && has watch 3 && ok || bad "the same, and the car switches off"
fresh; net arm; story 1 40 $never $never; boot; [ -f $M/failed ] && ok || bad "the same, and the menu ends"
fresh; net arm; : > $X/nolist; story 1 $never 0 $never; boot; quiet && has watch 2 && ok || bad "no list of programs: no verdict from it"
# The unit restarts itself, and the watcher was too slow to say why. A start counts two, or one when its menu was up: people restart their
# unit by hand, often several times in a row right after an install. At six the parts stay out. Not when the car switches the unit off.
SOON="several starts in a row ended within about two minutes, and it was not the car that switched the unit off"; OFFTEXT="the car switched the unit off early, that counts as nothing"
fresh; net arm; story 1 $never 4 $never; echo 20 > $X/ends; boot; has unfinished 1 && has watch 3 && ok || bad "up, then the unit restarts itself: `ls $M`"
for i in 2 3 4 5 6; do boot; has unfinished $i && [ ! -f $M/failed ] && has watch 3 && ok || bad "restarted $i times with the menu up: `ls $M; cat $M/unfinished`"; done
boot; has failed "$SOON" && [ ! -f $M/watch ] && [ ! -f $M/unfinished ] && ok || bad "the seventh goes without the parts: `ls $M`"
fresh; net arm; story 1 $never 4 $never; echo 20 > $X/ends; for i in 1 2 3 4 5; do boot; done; rm -f $X/ends; boot; quiet && has watch 2 && ok || bad "restarted by hand five times, then left alone: `ls $M`"
fresh; net arm; story 1 $never 4 $never; echo "10 $never" > $X/power; echo 13 > $X/ends; for i in 1 2 3 4; do boot; done; quiet && has watch 3 && has last "$OFFTEXT" && ok || bad "four short drives: `ls $M; cat $M/last`"
fresh; net arm; story 1 $never $never $never; : > $M/signal; echo "2 $never" > $X/power; echo 5 > $X/ends; for i in 1 2 3 4; do boot; done; quiet && has watch 3 && ok || bad "off before the menu was up, four times: `ls $M`"
fresh; net arm; story 1 $never 4 $never; echo "10 13" > $X/power; boot; quiet && has watch 2 && has last "the menu was up after about 12 seconds" && ok || bad "off, on again, and it goes on: `ls $M; cat $M/last`"
fresh; net arm; story 1 $never 4 $never; echo "10 13" > $X/power; echo 30 > $X/ends; boot; has unfinished 1 && ok || bad "off, on again, then it restarts itself: `ls $M`"; boot; has unfinished 2 && ok || bad "off, on again, then it restarts itself: `ls $M`"
fresh; net arm; story 1 $never 4 $never; rm -f $R/dev/ooc/pwrstate; echo 20 > $X/ends; boot; quiet && has watch 3 && ok || bad "a unit without that state: a short start counts as nothing once the menu was up"
fresh; net arm; story 1 $never 4 $never; echo 7 > $R/dev/ooc/pwrstate; echo 20 > $X/ends; boot; quiet && has watch 3 && ok || bad "and one that says it in other words"
rm -f $X/ends; fresh; net arm; story 1 $never 4 $never; echo "49 $never" > $X/power; boot; quiet && has watch 2 && ok || bad "off when it had lasted long enough"
# the unit goes off or restarts before the menu is up: the watcher is gone with it
cut() { rm -f $ONCE; RUN_MODE=normal sh $X/net_start.sh start; }
fresh; net arm; boot > /dev/null; net arm; cut; has unfinished 2 && ok || bad "counted"; cut; cut; has unfinished 6 && [ ! -f $M/failed ] && ok || bad "three broken starts: the fourth decides"
rm -f $X/watched; cut; has failed "$SOON" && [ ! -f $M/unfinished ] && [ ! -f $X/watched ] && ok || bad "the fourth goes without the parts"
fresh; net arm; cut; cut; story 1 $never 4 $never; boot; quiet && has watch 2 && ok || bad "a good start clears the count"
fresh; net arm; cut; cut; story 1 $never 4 $never; echo 20 > $X/ends; boot; has unfinished 5 && ok || bad "and one after it"; boot; boot; has failed "$SOON" && ok || bad "two broken off before the menu was up and two after it: `ls $M`"; rm -f $X/ends
fresh; net arm; echo rubbish > $M/unfinished; cut; has unfinished 2 && ok || bad "a damaged count is no count"
fresh; net arm; cut; cut; boot swdl; [ ! -f $M/unfinished ] && has watch 3 && ok || bad "an update cut the start before it short: that counts as nothing"
fresh; net arm; boot swdl; [ ! -f $M/unfinished ] && [ `cat $X/n` -eq 0 ] && ok || bad "an update is not watched"
fresh; net arm; rm -f $ONCE; RUN_MODE=normal sh $X/net_start.sh start; RUN_MODE=normal sh $X/net_start.sh start; has unfinished 2 && ok || bad "the menu started twice in one start of the unit counts once"
( unset RUN_MODE; rm -f $ONCE; sh $X/net_start.sh start ); has unfinished 4 && ok || bad "without a mode it is a normal start"
fresh; rm -f $X/watched; cut; [ ! -d $M ] && [ ! -f $X/watched ] && ok || bad "never armed: nothing written"
# what it says
mkdir -p $APP/eso/hmi/lsd; echo '#!/bin/sh' > $L; net state | grep -q 'NOT ACTIVE' && ok || bad "state: its lines are gone"
net block >> $L; net state | grep -q 'NOT WATCHING' && ok || bad "state: it never could write anything"
mkdir -p $M; echo up > $M/last; net state | grep -q 'last three starts were good' && ok || bad "state: on"
net arm; net state | grep -q '(3 to go)' && ok || bad "state: watching"
echo "a reason" > $M/failed; net state | grep -q 'SWITCHED OFF by the safety net: a reason\.' && ok || bad "state: off"
net again | grep -q 'switched on again, from the next restart' && [ ! -f $M/failed ] && has watch 3 && ok || bad "again"
net again | grep -q '(3 to go)' && ok || bad "again, with nothing to do"
rm -rf $M; echo x > $M; net arm > $X/out 2>/dev/null; [ $? -ne 0 ] && grep -q 'cannot write' $X/out && ok || bad "arm without a place for the marks"; rm -f $M
net nonsense > /dev/null 2>&1; [ $? -eq 2 ] && [ "`net version`" = 1 ] && ok || bad "usage and version"
echo "safety net, states: $PASS passed, $FAIL failed"; [ $FAIL -eq 0 ]; exit
fi

if [ "$1" != scripts ]; then sh "$0" states; A=$?; sh "$0" scripts; B=$?; [ $A$B = 00 ]; exit; fi
# --- what the menu program is started with ---------------------------------------------------------------------------------------
# The unit's program "on" writes down what it was asked to start. lsd.sh runs as in the unit: read in by runHMI.sh, from /mnt/app/eso.
{ echo '#!/bin/sh'; echo "{ for a in \"\$@\"; do echo \"\$a\"; done; echo \"env \$LD_LIBRARY_PATH \$LD_PRELOAD \$BASE_DIR\"; } >> $X/seen"; } | prog on
if [ -z "$R" ]; then
    ln -s /mnt/app/eso /eso 2>/dev/null; mkdir -p /ifs /ramdisk; : > /ifs/lsd.jxe
    # the unit's cp: -c makes the folders that are missing, "-l 0" takes the files of one level only
    cp /bin/cp /simtools/cp
    { echo '#!/bin/sh'; echo 'c=0; l=; o='; echo 'while :; do case "$1" in -c) c=1; shift ;; -l) l=1; shift; shift ;; -*) o="$o $1"; shift ;; *) break ;; esac; done'
      echo 'if [ $c = 0 ]; then exec /simtools/cp $o "$@"; fi'; echo 'for t; do :; done; mkdir -p "$t"'
      echo 'for f; do if [ "$f" = "$t" ]; then break; fi; if [ -n "$l" ]; then if [ -f "$f" ]; then /simtools/cp "$f" "$t/" || exit 1; fi; else /simtools/cp -R "$f/." "$t/" || exit 1; fi; done'; } | prog cp
fi
FACTORY="GEM.jar nullservice.jar diag.jar locale.zip lang_data.zip ext_logs.zip mockcar.jar AppDevelopment.jar ReedSolomon.jar RemoteHMI-Libs-Ext.jar xTcpLog.jar xTcpKeyPanel.jar
 DevelopmentStubEvo.jar DevelopmentStubHigh.jar DevelopmentStubPorsche.jar xEventRecorder.jar xEventRecorderEvo.jar xEventRecorderPorsche.jar xEventRecorderPGen2.jar"
start()    # <mode> <what it was started with goes here>
{
    rm -f $X/seen; rm -rf /ramdisk/* 2>/dev/null
    ( RUN_MODE=$1; export RUN_MODE; unset BASE_DIR BOOTCLASSPATH VMOPTIONS MOUNT_DIR LD_PRELOAD LD_LIBRARY_PATH J9; info() { :; }; cd $APP/eso; . $L; wait ) > $X/out 2>&1 < /dev/null
    mv $X/seen $2 2>/dev/null || { echo "nothing was started"; cat $X/out; } > $2
}
same() { $CMP -s $1 $2 && ok || { bad "$t: $3"; $DIFF $1 $2 | head -6; }; }
# lsd.sh after the bootstrap was in and out again: lsd_jar.sh leaves out a blank at the end of the line it had edited, as it always has
line_ends() { sed 's/[ 	]*$//' $1 > $X/e1; sed 's/[ 	]*$//' $2 > $X/e2; same $X/e1 $X/e2 "$3"; }
short_vw()
{
    echo '#!/bin/sh'; echo "export BASE_DIR=$R/eso/hmi"; echo 'export J9="on -p 12 /ifs/jre/bin/j9"'
    i=0; while [ $i -lt 110 ]; do echo "VMOPTIONS=\"\$VMOPTIONS -Dfiller$i=1\""; i=$((i+1)); done
    echo 'BOOTCLASSPATH=-Xbootclasspath/a:/ifs/lsd.jxe:$BASE_DIR/lsd/jars/lib-util.zip:$BASE_DIR/lsd/jars/:$BASE_DIR/lsd/jars/service.http.zip:$BASE_DIR/lsd/jars/GEM.jar'
    echo '$J9 $VMOPTIONS $BOOTCLASSPATH -jxe /ifs/lsd.jxe &'
}
short_audi()
{
    echo '#!/bin/sh'; echo "export BASE_DIR=$APP/eso/hmi"; echo 'LSD_JXE=/ifs/lsd.jxe'; echo 'export J9="on -p 12 /ifs/jre/bin/j9"'
    i=0; while [ $i -lt 110 ]; do echo "VMOPTIONS=\"\$VMOPTIONS -Dfiller$i=1\""; i=$((i+1)); done
    echo "JARS=\$(find \$BASE_DIR/lsd/jars/ -name '*.zip' -or -name '*.jar')"; echo 'for jar in $JARS; do BOOTCLASSPATH="$BOOTCLASSPATH:$jar"; done'
    echo 'if [ -f /nowhere ]; then'; echo '	$J9 $VMOPTIONS -Xbootclasspath:$BOOTCLASSPATH de.dreisoft.lsd.LSD &'; echo 'else'
    echo '	$J9 $VMOPTIONS -Xbootclasspath:$BOOTCLASSPATH -jxe:$LSD_JXE &'; echo 'fi'
}
short_a6()
{
    echo '#!/bin/sh'; echo 'export LSD_DIR=/ifs'; i=0; while [ $i -lt 110 ]; do echo "VMOPTIONS=\"\$VMOPTIONS -Dfiller$i=1\""; i=$((i+1)); done
    echo 'BOOTCLASSPATH="$BOOTCLASSPATH:$LSD_DIR/lsd.jxe"'; echo 'BOOTCLASSPATH="$BOOTCLASSPATH:/eso/hmi/lsd/jars/lang_data.zip:/eso/hmi/lsd/jars/ext_logs.zip"'
    echo 'on -p 12 /ifs/jre/bin/j9 $VMOPTIONS -Xbootclasspath:$BOOTCLASSPATH -jxe:$LSD_DIR/lsd.jxe &'
}
mode() { case "`ls -l $L`" in -rwxrwxrwx*) ok ;; *) bad "$t: $1: lsd.sh has another mode than before: `ls -l $L`" ;; esac; }
mkdir -p $X/lsds
REAL=0; if [ -z "$R" ]; then for f in /lsds/*/lsd.sh; do if [ -f "$f" ]; then REAL=1; fi; break; done; fi
if [ $REAL -eq 1 ]; then for f in /lsds/*/lsd.sh; do d=${f%/lsd.sh}; echo "${d##*/} $f"; done > $X/list
else for k in vw audi a6; do short_$k > $X/lsds/$k.sh; echo "$k $X/lsds/$k.sh"; done > $X/list; fi
echo "a part" > $X/Part.jar; echo "the settings page" > $X/Page.jar; I=0; DONE=0
while read -r t f; do
    I=$((I+1)); if [ $REAL -eq 1 ] && [ -n "$2" ] && [ $((I % 4 + 1)) -ne $2 ]; then continue; fi
    DONE=$((DONE+1))
    rm -rf $APP/eso/hmi $N $M $ONCE; mkdir -p $J; for d in config hmi lib res Resources; do mkdir -p $APP/eso/hmi/lsd/$d; echo x > $APP/eso/hmi/lsd/$d/x; done
    for j in $FACTORY; do echo "$j" > $J/$j; done
    cp $f $L; chmod 777 $L; cp $L $X/factory.sh
    start normal $X/n0; start swdl $X/u0
    grep -q 'jxe' $X/n0 && grep -q 'jxe' $X/u0 && [ `grep -c '/j9$' $X/n0` -eq 1 ] && ok || { bad "$t: the start script itself does not run here"; cat $X/n0 | head -5; continue; }
    # the net alone
    tool net fits && ok || bad "$t: the net does not fit"
    tool net on wireless $X/net.sh && tool net loaded && [ "`sed -n 1p $L`" = '#!/bin/sh' ] && [ -f $N/owners/wireless ] && ok || { bad "$t: net on"; cat $X/tool; }
    cp $L $X/net_only.sh; tool net on wireless $X/net.sh; same $X/net_only.sh $L "a second time changes nothing"
    start normal $X/n; same $X/n0 $X/n "the net alone changes nothing in a normal start"
    start swdl $X/n; same $X/u0 $X/n "nor in an update"
    tool net off wireless; same $X/factory.sh $L "net off gives the file back"; mode "net off"; [ ! -d $N ] && [ ! -d $M ] && [ ! -f $L.before_net ] && ok || bad "$t: net off leaves something"
    # parts, the way each project adds them
    tool net on wireless $X/net.sh
    PARTS="WirelessCarPlay.jar NavActiveIgnore.jar"
    if grep -q 'find \$BASE_DIR/lsd/jars' $L; then PARTS="$PARTS A3JavaBootstrap.jar VCViewSwitch.jar"; fi
    for p in $PARTS; do tool add $p $X/Part.jar || { bad "$t: add $p"; cat $X/tool; }; done
    grep -q '^3' $M/watch 2>/dev/null && ok || bad "$t: adding a part makes it watch"
    cp $X/Page.jar $J/MibSettings.jar
    if grep -q '^\$J9 ' $L; then      # the settings page's line, and a project that joins its file to an existing line
        awk '/^[$]J9 / { print "if [ -f \"$BASE_DIR/lsd/jars/MibSettings.jar\" ]; then BOOTCLASSPATH=\"$BOOTCLASSPATH -Xbootclasspath/p:$BASE_DIR/lsd/jars/MibSettings.jar\"; fi # mib-settings" } { print }' $L |
            sed 's|/NavActiveIgnore.jar"|/NavActiveIgnore.jar:$BASE_DIR/lsd/jars/Somebody.jar"|' > $X/l; cp $X/l $L; W1=4
    elif grep -q '^BOOTCLASSPATH="$BOOTCLASSPATH:$LSD_DIR/lsd.jxe"$' $L; then
        awk '$0 == "BOOTCLASSPATH=\"$BOOTCLASSPATH:$LSD_DIR/lsd.jxe\"" { print "BOOTCLASSPATH=\"$BOOTCLASSPATH:/eso/hmi/lsd/jars/MibSettings.jar\" # mib-settings" } { print }' $L > $X/l; cp $X/l $L; W1=3
    else W1=6; fi       # this kind loads every file in the folder, and the bootstrap a second time in front
    cp $L $X/all_in.sh
    start normal $X/n; awk '/^# mib2h-safety-net begin/ { s = 1 } !s { print } /^# mib2h-safety-net end/ { s = 0 }' $L > $X/l; cp $X/l $L; start normal $X/n1; cp $X/all_in.sh $L
    same $X/n1 $X/n "with the parts it starts as without the net"
    G=`awk '{ k = split($0, p, ":"); for (i = 1; i <= k; i++) print p[i] }' $X/n | grep -c 'jars/*\(WirelessCarPlay\|NavActiveIgnore\|A3JavaBootstrap\|VCViewSwitch\|MibSettings\|Somebody\)\.jar$'`; [ $G -eq $W1 ] && ok || bad "$t: $G parts are loaded, not $W1"
    start swdl $X/n; same $X/u0 $X/n "an update runs without the parts"
    echo "a reason" > $M/failed; start normal $X/n; same $X/n0 $X/n "after a failed start: exactly what the factory starts"
    start swdl $X/n; same $X/u0 $X/n "and in an update"
    rm -f $M/failed; start normal $X/n; same $X/n1 $X/n "switched on again"
    # our own list of menu parts (scripts/menu_part.sh): named in a normal start, the factory's again after a failed one and in an update
    awk -v o="-Dlsd.bundles=$N/wireless/bundles.properties" '/^[ \t]*\$J9[ \t]/ || /^[ \t]*on[ \t].*\/j9[ \t]/ { print "VMOPTIONS=\"$VMOPTIONS " o "\"" } { print }' $L > $X/l; cp $X/l $L
    start normal $X/n; grep -q "^-Dlsd.bundles=$N/wireless/bundles.properties\$" $X/n && ok || bad "$t: our list is not named"
    echo "a reason" > $M/failed; start normal $X/n; same $X/n0 $X/n "after a failed start the factory's list of menu parts"
    rm -f $M/failed; start swdl $X/n; same $X/u0 $X/n "and in an update its own"; cp $X/all_in.sh $L
    # out again, in the order of the uninstallers: the parts, then the net
    grep -v '# mib-settings$' $L | sed 's|:$BASE_DIR/lsd/jars/Somebody.jar"|"|' > $X/l; cp $X/l $L; rm $J/MibSettings.jar
    for p in $PARTS; do tool remove $p || { bad "$t: remove $p"; cat $X/tool; }; done
    line_ends $X/net_only.sh $L "the parts are out, the net is still in"
    : > $N/owners/cluster-map; tool net off wireless; [ -f $N/safety_net.sh ] && grep -q 'cluster-map uses it' $X/tool && line_ends $X/net_only.sh $L "it stays while another project uses it"
    tool net off cluster-map; line_ends $X/factory.sh $L "all out: the factory's file"; mode "all out"; [ ! -d $N ] && [ ! -d $M ] && [ ! -f $L.before_net ] && [ ! -f $L.jar_new ] && ok || bad "$t: something is left"
done < $X/list
[ $DONE -gt 0 ] && ok || bad "no start scripts"
# --- what "net on" refuses, on the last one ---------------------------------------------------------------------------------------
t=refuses; short_vw > $L; cp $L $X/l0
refuse() { cp $L $X/l; tool "$@"; [ $? -ne 0 ] && ok || bad "should refuse: $WHY"; same $X/l $L "$WHY: lsd.sh is as before"; [ ! -d $N ] && ok || { bad "$WHY: something is left"; rm -rf $N; }; }
WHY="no file"; refuse net on wireless $X/nothing.sh
WHY="a damaged file"; echo 'case x in' > $X/broken.sh; refuse net on wireless $X/broken.sh
WHY="a menu that is not started by on"; sed 's/J9="on -p 12 /J9="nice /' $X/l0 > $L; refuse net on wireless $X/net.sh
WHY="started in the foreground"; sed 's/ &$//' $X/l0 > $L; refuse net on wireless $X/net.sh; refuse net fits
WHY="somebody else has a function on"; { cat $X/l0; echo 'on() { :; }'; } > $L; refuse net on wireless $X/net.sh
WHY="no launch"; grep -v '^\$J9' $X/l0 > $L; refuse net on wireless $X/net.sh
WHY="half a block"; { cat $X/l0; echo '# mib2h-safety-net begin'; } > $L; refuse net on wireless $X/net.sh; refuse net off wireless; refuse net loaded
WHY="usage"; cp $X/l0 $L; refuse net on; refuse net on 'a/b' $X/net.sh; refuse net off; refuse net nonsense
# a newer net stays, an older one is replaced
tool net on wireless $X/net.sh; sed 's/^VERSION=1$/VERSION=2/; s/^# mib2h-safety-net end$/# newer\n&/' $X/net.sh > $X/net2.sh
tool net on cluster-map $X/net2.sh; [ "`sh $N/safety_net.sh version`" = 2 ] && [ `grep -c '^# newer$' $L` -eq 1 ] && [ `grep -c 'mib2h-safety-net begin' $L` -eq 1 ] && ok || { bad "a newer net replaces the old one"; cat $X/tool; }
tool net on wireless $X/net.sh; [ "`sh $N/safety_net.sh version`" = 2 ] && [ `grep -c '^# newer$' $L` -eq 1 ] && ok || bad "an older one does not"
$CMP -s $L.before_net $X/l0 && ok || bad "the copy beside it is from before the net"
tool net off wireless; tool net off cluster-map; same $X/l0 $L "out again"
# Another project's folder beside the net is not the net's to delete.
mkdir -p $N/ssh; echo way-in > $N/ssh/it
tool net off wireless; grep -q 'not on this unit' $X/tool && [ -f $N/ssh/it ] && ok || bad "net off without a net touches another folder"
tool net on wireless $X/net.sh; tool net off wireless; same $X/l0 $L "out again beside another"
[ "`cat $N/ssh/it 2>/dev/null`" = way-in ] && [ ! -f $N/safety_net.sh ] && [ ! -d $N/owners ] && [ ! -d $M ] && ok || bad "net off takes another project's folder with it"
rm -rf $N
# another program that lsd.sh starts with "on" is started as always, and the script goes on
{ sed 1q $X/l0; sh $X/net.sh block; echo 'on -p 10 /bin/other -x "a b"; echo "came back $?" >> '$X/came; sed 1d $X/l0; } > $L; rm -f $X/came; mkdir -p $M; echo reason > $M/failed
start normal $X/n; [ "`sed -n 5p $X/n`" = "a b" ] && [ "`cat $X/came`" = "came back 0" ] && [ `grep -c '/j9$' $X/n` -eq 1 ] && ok || { bad "another program started with on"; head -8 $X/n; }
echo "safety net, scripts ${2:-}: $PASS passed, $FAIL failed ($DONE start scripts)"; [ $FAIL -eq 0 ]
