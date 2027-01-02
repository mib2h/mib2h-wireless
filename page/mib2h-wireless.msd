# Wireless Android Auto and CarPlay in the shared settings page (mib-settings).
# The values are in memory only, written by page.sh; every change goes through page_set.sh.
app mib2h-wireless
    title    "Wireless"
    version  "test"
    store    kv "/tmp/wlaa.page"

group "Android Auto and CarPlay"

action start
    label    "Start now"
    run      "/mnt/app/eso/aabt/wlaa_start.sh"

action stop
    label    "Stop"
    run      "/mnt/app/eso/aabt/wlaa_stop.sh"

switch ANDROID_AUTO
    label    "Wireless Android Auto"
    on       1
    off      0
    apply    reboot
    writer   "/mnt/app/eso/aabt/page_set.sh"

switch CARPLAY
    label    "Wireless CarPlay (test)"
    on       1
    off      0
    apply    reboot
    writer   "/mnt/app/eso/aabt/page_set.sh"

switch START_BY_ITSELF
    label    "Start by itself"
    on       1
    off      0
    apply    reboot
    writer   "/mnt/app/eso/aabt/page_set.sh"

info LAST_START
    label    "Last start by itself"
    help     "Left out: use Start now. The next start of the unit tries again."

switch SKIP_SHORT
    label    "Skip one after 3 short starts"
    on       1
    off      0
    apply    reboot
    writer   "/mnt/app/eso/aabt/page_set.sh"
    help     "Keeps a unit usable that restarts again and again. Off: it always starts by itself, even then."

switch DIRECT
    label    "Android Auto: direct connection"
    on       1
    off      0
    apply    connect
    writer   "/mnt/app/eso/aabt/page_set.sh"
    help     "Less work for the unit. Off: the virtual USB phone, as before. It needs the cluster map."

switch CALL_IPHONE
    label    "CarPlay: car calls the iPhone"
    on       1
    off      0
    apply    connect
    writer   "/mnt/app/eso/aabt/page_set.sh"
    help     "An iPhone waits for the car after a restart. Off: CarPlay then has to be started on the phone."

group "Hotspot and Wi-Fi"

switch HOTSPOT
    label    "Hotspot"
    on       1
    off      0
    apply    live
    writer   "/mnt/app/eso/aabt/page_set.sh"

choice HOTSPOT_CHANNEL
    label    "Hotspot channel"
    values   0 1 6 11
    names    "Automatic" "1" "6" "11"
    apply    live
    writer   "/mnt/app/eso/aabt/page_set.sh"
    help     "Phones drop out for a moment. It only holds while the car's own Wi-Fi has not joined a network. Other channels: green menu."

choice HOTSPOT_WIDTH
    label    "Hotspot width"
    values   40 20
    names    "40 MHz (as the car has it)" "20 MHz (less interference)"
    apply    live
    writer   "/mnt/app/eso/aabt/page_set.sh"
    help     "Phones drop out for a moment. Set again at every start of the unit."

info HOTSPOT_NAME
    label    "Name"

info HOTSPOT_PASSWORD
    label    "Password"

action hotspot_new
    label    "New name and password"
    run      "/mnt/app/eso/aabt/hotspot_new.sh"
    confirm  "Other devices on this hotspot must join again."

action hotspot_old
    label    "Old name and password back"
    run      "/mnt/app/eso/aabt/hotspot_old.sh"

choice CAR_WIFI
    label    "Car's own Wi-Fi"
    values   normal paused off
    names    "Normal" "Paused while a phone is on" "Always off"
    apply    live
    writer   "/mnt/app/eso/aabt/page_set.sh"
