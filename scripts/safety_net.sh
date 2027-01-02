#!/bin/sh
# The safety net of the MIB2H projects: when the unit's menu does not come up with the parts that were
# added to it, the next start leaves them out. Nobody has to do anything, and nothing is written to the
# system partition while a unit is in trouble.
#
# A few lines in the unit's start script lsd.sh ("block" below; lsd_jar.sh puts them in and takes them out)
# stand between that script and the menu program. They leave every added part out, whoever added it, when the
# mark "failed" is there or the unit is in its update mode. All the rest happens here, in
# /mnt/app/eso/mib2h/safety_net.sh:
#   start    from lsd.sh, right before the menu starts: counts this start and watches it in the background
#   arm      watch the next three starts: after every install, and when a part is switched on
#   again    green menu: load the added parts again, from the next restart
#   state    in words, for the green menu and the logs
#   block    the lines for lsd.sh
#   version  two projects may bring this file: the newer one stays
# The marks are files in /mnt/ota/mib2h, on a partition the unit itself writes to at every start:
#   watch       good starts still wanted: 3, 2, 1. Without this file nothing is watched.
#   unfinished  starts in a row that ended early, without the car switching the unit off: 2 for each, 1 when its menu was up
#   failed      why the added parts are left out, in words
#   signal      this unit has said "the menu is up" before, so its silence means something
#   last        how the last watched start went
# "The menu is up" is a line in the unit's system log: HMI_READY, or the first picture in the menu's window (16).
# Both were there in all 138 starts we have logs of, after 5 to 23 seconds.
VERSION=1
PATH=/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/usr/bin:$PATH
export PATH
H=/mnt/app/eso/mib2h/safety_net.sh
M=/mnt/ota/mib2h
ONCE=/tmp/mib2h.safety_net
LIMIT=60          # seconds the menu may take; the slowest start we know took 23. Counted without the time the looks take, so a busy
LONG=150          # unit gets more. LONG: a good start lasts this long. A menu that hangs is ended by the unit after 70 to 100 seconds.
num() { V=0; if [ -f $M/$1 ]; then read V < $M/$1; fi; case "$V" in [0-9]) ;; *) V=0 ;; esac; }
fail()    # <reason>
{
    echo "$1" > $M/failed
    echo "$1" > $M/last
    rm -f $M/watch $M/unfinished
}
# Does the menu program still run? Its number (process id) exists as long as it does. That look needs no other program, so it is
# there at once even while the unit is busiest: after the menu program dies the unit waits about 12 seconds, then it restarts itself.
# The list of programs is only asked until the number is known, and every 15 seconds: a dead program can keep its number. On a busy
# unit the list can take so long that the number is gone when it comes: then it needs no second look.
# L: yes, no (not in the list), gone (its number is). Empty: the unit gave no list, so this look counts as nothing.
look()
{
    if [ -n "$P" ]; then
        if [ ! -d /proc/$P ]; then L=gone; return; fi
        if [ $((t % 15)) -ne 0 ]; then L=yes; return; fi
    fi
    L=`pidin ar 2>/dev/null | awk '$1 == 1 { k = 1 } $2 ~ /\/j9$/ { j = $1; n++ } END { if (k) print (n == 1 ? j : (n ? "yes" : "no")) }'`
    case "$L" in
    ""|yes) ;;
    no) if [ -n "$P" ] && [ ! -d /proc/$P ]; then L=gone; fi; P= ;;
    *)  P=$L; L=yes ;;
    esac
}
# [Y], [t]: so these texts never find themselves, should a unit write the command lines of its programs into the log.
is_up() { sloginfo 2>/dev/null | grep -E 'CAPP: HMI_READ[Y]|DisplayManager BENCH_Startup .* window 16 performed 1s[t] swap' > /dev/null; }
# The car itself is switching the unit off: then a missing menu is no fault, and this start counts as nothing. The state and the line
# in the log change in the same second, and the unit still ran up to 9 seconds later (9 logs in which the car changed its mind): long
# enough for a look every 3 seconds.
off_state() { S=; if [ -r /dev/ooc/pwrstate ]; then read S < /dev/ooc/pwrstate; fi; case "$S" in MMI_STATE_IOC*|MMI_STATE_OFF*) return 0 ;; esac; return 1; }
off_log() { sloginfo 2>/dev/null | awk '/IOC shutdown reques[t]:/ { s = $NF } END { exit (s == "SHUTDOWN_REQUEST_SHUTDOWN" ? 0 : 1) }'; }
OFF="the car switched the unit off early, that counts as nothing"
no_verdict()
{
    rm -f $M/failed $M/unfinished
    if [ ! -f $M/watch ]; then echo $W > $M/watch; fi
    echo "$OFF" > $M/last
    sync; exit 0
}
# The mark first, the slow look at the log after it: the unit may restart itself any moment.
verdict()    # <reason>
{
    if off_state; then no_verdict; fi
    fail "$1"; sync
    if off_log; then no_verdict; fi
    exit 0
}
state()
{
    if ! grep -q '^# mib2h-safety-net begin' /mnt/app/eso/hmi/lsd/lsd.sh 2>/dev/null; then
        echo "Safety net: NOT ACTIVE, its lines are gone from the unit's start script. Install again."
    elif [ -f $M/failed ]; then
        echo "SWITCHED OFF by the safety net: `cat $M/failed`."
        echo "The menu runs as the factory made it, without the added parts."
    elif [ -f $M/watch ]; then
        num watch; echo "Safety net: on, it watches the next starts ($V to go)."
    elif [ -f $M/last ]; then
        echo "Safety net: on, the last three starts were good."
    else
        echo "Safety net: NOT WATCHING, it could not write its marks to /mnt/ota. Install again."
    fi
}
case "$1" in
start)
    # Nothing in here may hold the menu up: a few reads, one short write, no waiting.
    if [ ! -f $M/watch ] || [ -f $M/failed ] || [ -f $ONCE ]; then exit 0; fi
    if [ "${RUN_MODE:-normal}" != normal ]; then rm -f $M/unfinished; exit 0; fi     # the start before was cut short for an update
    : > $ONCE
    # The second line, for what the watcher did not see. A start with the menu up counts half: people restart their unit by hand, often
    # several times in a row right after an install, and nothing in the log tells that from a unit that restarts itself.
    num unfinished
    if [ $V -ge 6 ]; then
        fail "several starts in a row ended within about two minutes, and it was not the car that switched the unit off"
        sync < /dev/null > /dev/null 2>&1 &
        exit 0
    fi
    echo $((V+2)) > $M/unfinished
    sh $H watch < /dev/null > /dev/null 2>&1 &
    exit 0 ;;
watch)
    exec 3>&- 4>&- 5>&- 6>&- 7>&- 8>&- 9>&-
    sync                                  # the count has to be on the disk before anything can go wrong
    num unfinished; U=$V; num watch; W=$V; t=0; up=0; off=0; gone=0; P=
    while :; do
        sleep 3; t=$((t+3)); look
        case "$L" in yes) gone=0 ;; no) gone=$((gone+1)) ;; gone) gone=2 ;; esac
        if [ $gone -ge 2 ]; then verdict "the menu program ended by itself, about $t seconds after it was started"; fi
        # "unfinished" stays until the start has lasted, so a fault this watcher is too slow for is caught after three to six times, and
        # so is a unit that restarts itself for another reason. Only when the car switches the unit off may a start be short.
        if off_state; then
            if [ $off -eq 0 ]; then off=1; rm -f $M/unfinished; echo "$OFF" > $M/last; sync; fi
        elif [ $off -eq 1 ]; then off=0; echo $U > $M/unfinished; sync      # the car changed its mind
        fi
        if [ $up -eq 0 ] && [ $((t % 6)) -eq 0 ] && is_up; then
            up=$t; U=$((U-1)); : > $M/signal
            echo "the menu was up after about $up seconds" > $M/last
            case "$S" in
            MMI_STATE_*) if [ $off -eq 0 ]; then echo $U > $M/unfinished; fi ;;
            *) rm -f $M/unfinished ;;                                    # a unit that does not say when the car switches it off
            esac
            sync
        fi
        if [ $up -gt 0 ]; then
            if [ $t -ge $LONG ]; then break; fi
        elif [ -f $M/signal ]; then
            if [ $t -ge $LIMIT ]; then verdict "the menu was not up $LIMIT seconds after it was started"; fi
        elif [ $t -ge 330 ]; then break   # a unit that never wrote that line: after 300 s without a menu it restarts itself
        fi
    done
    if [ $up -gt 0 ]; then echo "the menu was up after about $up seconds" > $M/last
    else echo "the menu program ran for $t seconds, this unit does not say when its menu is up" > $M/last; fi
    rm -f $M/unfinished
    num watch; V=$((V-1))
    if [ $V -le 0 ]; then rm -f $M/watch; else echo $V > $M/watch; fi
    sync
    exit 0 ;;
arm)
    mkdir -p $M 2>/dev/null
    echo 3 > $M/watch 2>/dev/null
    rm -f $M/failed $M/unfinished
    num watch
    if [ $V -ne 3 ] || [ -f $M/failed ]; then echo "The safety net cannot write its marks to /mnt/ota, so it does not watch."; exit 1; fi
    if is_up; then : > $M/signal; fi
    sync
    exit 0 ;;
again)
    if [ ! -f $M/failed ]; then state; exit 0; fi
    sh $H arm || exit 1
    echo "The added parts are switched on again, from the next restart of the unit. The safety net watches the next three starts."
    exit 0 ;;
state)
    state; exit 0 ;;
version)
    echo $VERSION; exit 0 ;;
block)
    # Goes in after the first line of lsd.sh. All 53 start scripts we have start the menu with the unit's program "on",
    # so one function of that name sees the launch, with every part on it. "command" is what calls the real program:
    # without it this shell calls the function again, for ever. The names are the factory's own files in lsd/jars, in all
    # 69 firmwares we have and in those 53 scripts. No factory script puts anything in front of its own classes ("/p").
    cat <<'END'
# mib2h-safety-net begin: when the menu did not come up, it starts without the added parts (github.com/mib2h). The uninstall takes these lines out.
on()
{
    case "$* " in *"/j9 "*) ;; *) command on "$@"; return ;; esac
    if [ -f /mnt/ota/mib2h/watch ] && [ -f /mnt/app/eso/mib2h/safety_net.sh ]; then
        sh /mnt/app/eso/mib2h/safety_net.sh start < /dev/null > /dev/null 2>&1
    fi
    if [ -f /mnt/ota/mib2h/failed ] || [ "${RUN_MODE:-normal}" != normal ]; then
        n=$#
        while [ $n -gt 0 ]; do
            a=$1; shift; n=$((n-1))
            case "$a" in
            -Xbootclasspath/[p]:*) continue ;;
            -D*=/mnt/app/eso/mib2h/*) continue ;;      # our own list of menu parts: the factory's again
            -Xbootclasspath:*|-Xbootclasspath/[a]:*)
                r=${a#*:}; k=${a%%:*}; d=0
                while [ -n "$r" ]; do
                    e=${r%%:*}
                    case "$r" in *:*) r=${r#*:} ;; *) r= ;; esac
                    case "$e" in
                    */lsd/jars/*)
                        case "${e##*/}" in
                        ""|GEM.jar|nullservice.jar|diag.jar|locale.zip|lang_data.zip|ext_logs.zip|mockcar.jar) ;;
                        AppDevelopment.jar|ReedSolomon.jar|RemoteHMI-Libs-Ext.jar|xTcpLog.jar|xTcpKeyPanel.jar) ;;
                        DevelopmentStubEvo.jar|DevelopmentStubHigh.jar|DevelopmentStubPorsche.jar) ;;
                        xEventRecorder.jar|xEventRecorderEvo.jar|xEventRecorderPorsche.jar|xEventRecorderPGen2.jar) ;;
                        lib-util.zip|service.*.zip) ;;
                        *) d=1; continue ;;
                        esac ;;
                    esac
                    k="$k:$e"
                done
                if [ $d -eq 1 ]; then a=$k; fi ;;
            esac
            set -- "$@" "$a"
        done
    fi
    exec command on "$@"
}
# mib2h-safety-net end
END
    exit 0 ;;
*)  echo "start, arm, again, state, version or block?"; exit 2 ;;
esac
