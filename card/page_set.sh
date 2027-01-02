#!/bin/sh
# Wireless: a change made on the shared settings page (KEY VALUE). It uses the
# same scripts as the menu; page.sh then writes down what is really set.
H=`dirname "$0"`
case "$1:$2" in
    ANDROID_AUTO:0|ANDROID_AUTO:1) sh "$H/switch.sh" aa $2 ;;
    CARPLAY:0|CARPLAY:1) sh "$H/switch.sh" cp $2 ;;
    START_BY_ITSELF:0|START_BY_ITSELF:1) sh "$H/switch.sh" boot $2 ;;
    SKIP_SHORT:0|SKIP_SHORT:1) sh "$H/switch.sh" skip $2 ;;
    DIRECT:0|DIRECT:1) sh "$H/switch.sh" direct $2 ;;
    CALL_IPHONE:0|CALL_IPHONE:1) sh "$H/switch.sh" call $2 ;;
    HOTSPOT:0) sh "$H/hotspot_switch.sh" off ;;
    HOTSPOT:1) sh "$H/hotspot_switch.sh" on ;;
    HOTSPOT_CHANNEL:?|HOTSPOT_CHANNEL:1[01]) sh "$H/hotspot_radio.sh" channel $2 ;;
    HOTSPOT_WIDTH:20|HOTSPOT_WIDTH:40) sh "$H/hotspot_radio.sh" width $2 ;;
    CAR_WIFI:normal|CAR_WIFI:paused|CAR_WIFI:off) sh "$H/wifi_mode.sh" $2 ;;
    *) echo "Not a setting of this app."; exit 1 ;;
esac
