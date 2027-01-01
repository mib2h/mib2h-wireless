#!/bin/sh
# Wireless CarPlay, step 2 (TEST ONLY): the picture. Starts three programs of
# chrzanowy/mhi2-wireless-carplay (GPL-3.0-or-later) with settings of our own:
#   wlcpd         the talk over Bluetooth (in place of our wcp_bt of step 1)
#   airplayd      the receiver: pairing, picture, sound, microphone, touch
#   wlcp-bonjour  says on the hotspot where the receiver is
# Ports, the same on every train: TCP 7510 to 7514 and UDP 7520 to 7527 (our lines in the car's firewall, ports.sh),
# all below 49152, where the unit takes the numbers it hands out itself. Android Auto and CarPlay both wait and the first phone wins: first_phone.h.
# With the cluster map (mib2h-cluster-map) installed and its CarPlay map on, the iPhone also sends the cockpit's
# map. The receiver hands it over as CarPlay over the cable does, so the cluster map's settings count for both.
# One program ends: all are stopped, and no iPhone is taken until a restart.
# Memory: /ramdisk/wlcp (settings, logs). Kept: /mnt/ota/aabt/pairing and menu.
# start.sh        start and say how it went
# start.sh watch  the watcher, started by the first
PATH=$PATH:/proc/boot:/bin:/usr/bin:/usr/sbin:/sbin:/mnt/app/armle/bin:/mnt/app/armle/usr/bin
LD_LIBRARY_PATH=/mnt/app/root/lib-target:/eso/lib:/mnt/app/usr/lib:/mnt/app/armle/lib:/mnt/app/armle/lib/dll:/mnt/app/armle/usr/lib
export PATH LD_LIBRARY_PATH
unset LD_PRELOAD
A=/mnt/app/eso/aabt
C=$A/cp
R=/ramdisk/wlcp
K=/mnt/ota/aabt/pairing
MD=${AABT_MDNSD:-/mnt/app/armle/usr/sbin/mdnsd}
STEP=${AABT_STEP:-1}
umask 077
result() { echo "$*" > /tmp/wcp.status; echo "$*"; }
no() { echo 0 > /tmp/wcp.ready; rm -f $R/receiver-ready $R/*.conf; result "$*"; exit 1; }
alive() { P=`cat $R/$1.run 2>/dev/null`; if [ -n "$P" ] && kill -0 $P 2>/dev/null; then return 0; fi; return 1; }
end_all()
{
    echo 0 > /tmp/wcp.ready
    rm -f $R/receiver-ready
    for e in wlcp-bonjour wlcpd airplayd; do if alive $e; then kill $P 2>/dev/null; fi; done
    rm -f $R/*.conf $R/hmi/session          # no phone any more: Android Auto may have one
}

if [ "$1" = watch ]; then
    # The iPhone is only called to the car while the receiver really listens.
    while [ ! -f /tmp/wcp.stop ]; do
        for n in airplayd wlcpd wlcp-bonjour; do
            if ! alive $n; then end_all; echo "CarPlay stopped: $n ended. Restart the unit to try again." > /tmp/wcp.status; exit 1; fi
        done
        if grep -q '^state=listening' $R/receiver-state 2>/dev/null; then
            if [ ! -f $R/receiver-ready ]; then : > $R/receiver-ready; fi
        else rm -f $R/receiver-ready; fi
        sleep $STEP
    done
    end_all
    echo "CarPlay stopped. Restart the unit to start it again." > /tmp/wcp.status
    exit 0
fi

if [ -d /mnt/app/wlcp ] || [ -d /mnt/persist/wlcp ]; then no "Another wireless CarPlay is installed. Ours is not started."; fi
. $A/unit.conf
if [ -z "$CP_WIDTH" ]; then no "CarPlay's picture is not prepared for this train."; fi
if ! sh $C/ports.sh live; then no "CarPlay's ports are not open yet: restart the unit once. If this comes back, install again."; fi
for n in airplayd wlcpd wlcp-bonjour; do if [ ! -f $C/$n ]; then no "Program $n is missing: install again."; fi; done
if ! sh $C/menu.sh runs; then
    if sh $C/menu.sh loaded; then no "CarPlay's menu part is new: restart the unit first."; fi
    no "CarPlay's menu part is missing: switch CarPlay off and on, then restart the unit."
fi
pidin -f an > /tmp/wcp.ps 2>/dev/null
if ! grep -q '[a-z]' /tmp/wcp.ps; then no "The list of running programs is not readable."; fi
if grep -q dio_manager /tmp/wcp.ps; then no "CarPlay over the cable is running: unplug the phone, wait a minute, start again."; fi
SSID=`sed -n 's/^[ 	]*SSID="\(.*\)"[^"]*$/\1/p' /tmp/uaputl.cfg 2>/dev/null | sed -n 1p`
KEY=`cat /tmp/wlaa.key 2>/dev/null`
if [ -z "$SSID" ] || [ -z "$KEY" ]; then no "The hotspot's name or password is not known. Is the hotspot on?"; fi
CH=`$A/wlaa_hotspot running < /dev/null 2>/dev/null | sed -n 's/^\([0-9][0-9]*\) .*/\1/p'`
if [ -z "$CH" ]; then no "The hotspot is not running."; fi
if ! mkdir -p $R/hmi $K 2>/dev/null || ! : > $K/.try 2>/dev/null; then no "No place for the pairing."; fi
rm -f $K/.try $R/*.run $R/receiver-ready $R/receiver-state /tmp/wcp.stop

# The Bluetooth half gives the car's address once it sees this file. Never shown.
echo 57342 > /tmp/wcp.ready
n=0
while [ ! -s /tmp/wcp.bt ] && [ $n -lt ${AABT_BT_WAIT:-60} ]; do sleep 1; n=$((n+1)); done
# device id: made from the address, always the same for this car, but not the address
ID=`awk 'function x(c, t) { return substr(t, index("0123456789ABCDEF", c), 1) }
    /^[0-9A-F][0-9A-F](:[0-9A-F][0-9A-F]){5}$/ || /^[0-9A-F:]+$/ && length($0) == 17 {
        s = substr($0, 1, 1) x(substr($0, 2, 1), "22226666AAAAEEEE")
        for (i = 4; i < 17; i += 3) s = s ":" x(substr($0, i, 1), "54761032DCFE98BA") x(substr($0, i + 1, 1), "AB89EFCD23016745")
        print s; exit }' /tmp/wcp.bt 2>/dev/null`
if [ -z "$ID" ]; then no "The car's Bluetooth address is not known. Restart the unit and try again."; fi
BT=`cat /tmp/wcp.bt`

sh $C/menu.sh log

# Audi and Porsche: their menu shows the phone's window (59) itself and hides it again, so nobody else switches the screen. All of them
# have a knob; only Porsche's screen takes touch. CP_X, CP_Y: where in the screen the picture is.
SHOW=yes; KNOB=no; TOUCH=yes; INPUT=1; FEATURES=8
if [ "$CP_MENU" = own ]; then
    SHOW=no; KNOB=yes; INPUT=3
    if [ "$CP_TOUCH" = yes ]; then FEATURES=10; else FEATURES=2; TOUCH=no; fi
fi

# The cockpit's map: the size, the free area and the view the cluster map's installer has written for the cable.
CM=/mnt/app/eso/lib/gal_dualscreen/carplay_cluster.sh
MAPS=/mnt/app/root/mibr-carplay111
cable() { sed -n 's/.*"ALTSCREEN111_'$1'=\([0-9][0-9]*\)".*/\1/p' /mnt/system/etc/eso/production/smartphone_integrator.json 2>/dev/null | sed -n 1p; }
nav() { sed -n '1s/^\([a-z]*\).*/\1/p' $MAPS-nav.$1 2>/dev/null; }
MAP_W=`cable WIDTH`; MAP_H=`cable HEIGHT`; COCKPIT=no
if [ -f $CM ] && [ -n "$MAP_W" ] && [ -n "$MAP_H" ] && [ $MAP_W -ge 64 ] && [ $MAP_H -ge 64 ]; then COCKPIT=yes; fi
cockpit()
{
    MM_W=`cable WIDTH_MM`; MM_H=`cable HEIGHT_MM`
    if [ -z "$MM_W" ] || [ -z "$MM_H" ]; then MM_W=200; MM_H=$((200 * MAP_H / MAP_W)); fi
    URL=maps:/car/instrumentcluster
    case "`nav surface`" in map) URL=$URL/map ;; instructioncard) URL=$URL/instructioncard ;; esac
    if [ -f $MAPS-nav-query.enabled ] && [ "`nav surface`" != instructioncard ]; then
        S=`nav showSpeedLimit`; O=`nav showCompass`; E=`nav showETA`; M=
        case "`nav maneuverLayout`" in left) M=leftAligned ;; right) M=rightAligned ;; top) M=topAligned ;; esac
        URL="$URL?showSpeedLimit=${S:-user}&showCompass=${O:-user}&showETA=${E:-yes}"
        if [ -n "$M" ]; then URL="$URL&maneuverLayout=$M"; fi
    fi
    echo "alt_enable = yes"; echo "alt_url = $URL"; echo "alt_width = $MAP_W"; echo "alt_height = $MAP_H"
    echo "alt_width_mm = $MM_W"; echo "alt_height_mm = $MM_H"; echo "alt_fps = 30"
    if [ -f $MAPS-safearea.conf ]; then sed -n 's/^\([xywh]\)=\([0-9][0-9]*\)$/alt_safe_\1 = \2/p' $MAPS-safearea.conf; fi
    echo "cluster_src_dir = $R"; echo "cluster_idr_path = $R/not-used"; echo "cluster_ring_path = /tmp/mibr-carplay111.state"
    echo "cluster_owner_idle_ms = 600000"      # a map that stands still sends nothing: keep the picture
}

# /tmp/wcp.hold stands in for the cable's /dev/ipod0: the Bluetooth half keeps it while an iPhone is on the cable OR
# Android Auto has a phone. The programs then step aside ("a wired iPhone" in their logs) and come back by themselves.
who() { echo "name = MIB2H Wireless"; }
{   who; echo "model = MIB2H"; echo "manufacturer = mib2h-wireless"
    echo "serial = WL`echo $BT | sed 's/://g'`"; echo "firmware = 1.0"; echo "hardware = MIB2H"; echo "language = en"
    echo "bt_addr = $BT"; echo "start_device_id = $ID"
    echo "wifi_source = config"; echo "wifi_ssid = \"$SSID\""; echo "wifi_passphrase = \"$KEY\""
    echo "wifi_security = wpa2"; echo "wifi_channel = $CH"
    echo "wired_ipod_dev = /tmp/wcp.hold"; echo "send_start_session = yes"; echo "start_ip = auto"; echo "start_ip_interface = $AP_IF"; echo "start_port = 7510"
    echo "start_public_key_file = $K/pk.hex"; echo "start_source_version = 950.7.1"; echo "ident_dup_params = no"
    echo "app_persist_dir = $K"; echo "app_ram_dir ="; echo "log_path = $R/wlcpd.log"
} > $R/wlcpd.conf
{   who; echo "model = MIB2H"; echo "manufacturer = mib2h-wireless"; echo "device_id = $ID"; echo "bt_id = $BT"
    echo "source_version = 950.7.1"; echo "listen_if = $AP_IF"; echo "wired_ipod_dev = /tmp/wcp.hold"
    echo "listen_port = 7510"; echo "event_port = 7511"; echo "screen_port = 7512"; echo "alt_screen_port = 7513"; echo "data_port = 7514"
    echo "keepalive_port = 7520"; echo "timing_port = 7521"; echo "audio_port_base = 7522"      # sound: 7522 to 7527
    echo "main_width = $CP_WIDTH"; echo "main_height = $CP_HEIGHT"; echo "main_width_mm = $CP_WIDTH_MM"; echo "main_height_mm = $CP_HEIGHT_MM"
    echo "main_primary_input = $INPUT"; echo "main_features = $FEATURES"; echo "hid_knob = $KNOB"; echo "hid_touch = $TOUCH"; echo "keyframe_min_ms = 100"
    echo "video_backend = nvss"; echo "video_dmdt = $SHOW"; echo "video_rect_x = ${CP_X:-0}"; echo "video_rect_y = ${CP_Y:-0}"; echo "request_ui_on_record = yes"
    echo "main_fps = 30"; echo "feature_view_areas = yes"
    echo "audio_sink = nvaudio"; echo "mic_source = nvaudio"; echo "cluster_enable = $COCKPIT"
    if [ $COCKPIT = yes ]; then cockpit; fi
    echo "prio_main = 13"; echo "prio_video = 0"; echo "prio_audio_writer = 0"; echo "prio_audio_reader = 0"; echo "second_screen_path ="
    echo "tune_path ="; echo "stats_log_path = $R/airplayd-stats.log"; echo "log_path = $R/airplayd.log"
    echo "pi_file = $K/pi"; echo "pk_file = $K/pk.hex"; echo "ltsk_file = $K/ltsk"; echo "peers_file = $K/peers"
    echo "phones_path ="; echo "forget_pending_path ="; echo "policy_path ="
} > $R/airplayd.conf
{   who; echo "device_id = $ID"; echo "interface = $AP_IF"; echo "port = 7510"
    echo "txt.features = 0x44540380,0x61"; echo "txt.srcvers = 950.7.1"
    echo "pi_file = $K/pi"; echo "pk_file = $K/pk.hex"; echo "log_path = $R/wlcp-bonjour.log"
} > $R/wlcp-bonjour.conf
KEY=; SSID=
for n in airplayd wlcpd wlcp-bonjour; do
    if ! $C/$n -n -c $R/$n.conf < /dev/null > $R/$n.check 2>&1; then no "$n refuses its settings: see the saved log."; fi
done

# The unit's own name service: normally only started for the cable.
if ! grep -q mdnsd /tmp/wcp.ps; then
    mkdir -p /var/run/mdnsd 2>/dev/null
    chmod a+w /var/run/mdnsd 2>/dev/null
    ( MDNS_DIRECTLINK_IFACE=$AP_IF; mDNSPlatformDefaultProbeCountForTypeUnique=0
      export MDNS_DIRECTLINK_IFACE mDNSPlatformDefaultProbeCountForTypeUnique
      exec $MD < /dev/null > /dev/null 2>&1 ) &
    sleep $STEP
fi
for n in airplayd wlcpd wlcp-bonjour; do
    $C/$n -c $R/$n.conf < /dev/null > /dev/null 2>&1 &
    echo $! > $R/$n.run
    sleep $STEP
done
sh $C/start.sh watch < /dev/null > /dev/null 2>&1 &
# the cluster map's own program for CarPlay: its player runs while there is a picture, and it ends with the receiver
if [ $COCKPIT = yes ]; then
    P=`cat $R/airplayd.run`
    echo "started by wireless CarPlay" > /tmp/carplay_cluster.log
    IPL_CONFIG_DIR=/etc/eso/production ksh $CM $P < /dev/null >> /tmp/carplay_cluster.log 2>&1 &
fi
n=0
waits() { grep -q '^state=yielded' $R/receiver-state 2>/dev/null; }      # Android Auto was first
while [ ! -f $R/receiver-ready ] && ! waits && [ $n -lt 15 ]; do sleep $STEP; n=$((n+1)); done
rm -f $R/wlcpd.conf          # it held the password; the program has read it
if [ -f $R/receiver-ready ]; then result "The receiver listens, waiting for an iPhone"; exit 0; fi
if waits; then result "The receiver is ready, another phone has the car: CarPlay waits until it has left"; exit 0; fi
: > /tmp/wcp.stop
result "The receiver does not listen: see the saved log."
exit 1
