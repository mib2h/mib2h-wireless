# Wireless on other trains, and CarPlay

What is common, what differs per train, and how to add one. State 2026-12-30: runs in four cars, `MHI2_ER_VWG13_P4521` (the Golf),
`MHI2_ER_VWG13_K4525`, `MHI2_ER_VWG11_K3342` and `MHI2_ER_AU57x_K3663` (an Audi A6).

## The parts

| Part | File | Per train? |
|---|---|---|
| Bluetooth service, hand-over of the hotspot details | `aabt_probe.c` | no; only the addresses in `btstacks.h` and `btstacks_auto.h` |
| Virtual USB phone | `wlaa_usb.c`, `wlaa_ddk.h` | no; network name and port come as mount options |
| Direct way: the unit's Android Auto reads the phone itself (on the wireless card for every train since 2026-12-28; works in the Golf, no other car yet) | `wlaa_direct.c`, `wlaa_direct.h` | no; the names and the table it uses are the same on all 60 trains with Android Auto |
| Facts of a train | `card/units/<train>.conf` | **yes**, one small file |
| A train without a file there | `wlaa_unit.c`, `card/unit_conf.sh`, `unit_known.h` | no: it asks the unit itself, see below |
| Install, start, stop, status, uninstall | `card/*.sh` | no; they read the unit's `.conf` |
| The car's own Wi-Fi paused or off | `wlaa_wifi.c` | no; its network name is `STA_IF` in the `.conf` |
| Hotspot switched on, password found and checked | `wlaa_hotspot.c` | no; the unit's own settings, see below |
| Section in the shared settings page | `page/mib2h-wireless.msd`, `card/page.sh`, `card/page_set.sh` | no; values in memory only |
| CarPlay's Bluetooth services, and the way to the helper | `wcp_bridge.h` (in the same library) | no; needs `own` in `btstacks.h` |
| CarPlay's talk with the iPhone, with the Apple chip | `wcp_bt.c`, `iap2/` | chip at `/dev/i2c8`, address 0x11 on P4521 |
| Start by itself, with its guard | `card/boot.sh` | no |

Why a virtual USB phone: the unit's own Android Auto and our cluster map hook
see a cable, so nothing in them should need changing for any train.

## Adding a train

1. Unpack its firmware package (outside this repository, never committed).
2. `python3 -I tools/make_units.py --tools <mib-cluster-map>/tools --work <empty folder> --write <unpacked> <P4521 folder>`
   checks every firmware and writes `card/units/<train>.conf` (`TESTED=no`) and `btstacks_auto.h`. It says why a train
   is left out. Don't write these by hand.
3. A first car: read-only look at that unit (Status in the menu), then the test. It starts switched off.
4. After a good car test: `TESTED=yes` in the `.conf`, and the train in `tests/guards.sh` with who and when.

**Without its firmware** the unit is asked instead (`wlaa_unit.c`, since 2026-12-29): the same questions as `make_units.py`, about the unit's own files, before
anything is changed. It reads only. A yes gives the same file as in `card/units/` (Android Auto only: CarPlay's part needs the firmware). A no gives the reasons,
and when only the places in `btstack` are new, the line `place:` has all that `btstacks_auto.h` needs: the train can be added from that line.
`tests/unit_check_test.sh` with `FIRMWARES` lays every firmware we have out as on a unit: `wlaa_unit` has to say what `make_units.py` says, with
the table and without it, where it finds the places by itself. 69 of 69, twice.
When we have a train's `lsd.jxe` and nothing else, `card/units/<train>.menu` adds what CarPlay and the settings page need to a yes: so far `P4512` (MU1161,
2026-12-29; `_1` and `_2` have the same file). Both builds pass their own tests against it and come out as the files already on the card. Both compare the size of the unit's `lsd.jxe` first.

What makes it safe on a unit nobody has tried: the install compares the train and the size of `btstack`, the start
compares the size of `io-usb`, and the library compares the code at all six addresses before it does anything.

## How far it goes (70 MHI2 firmwares)

**55 of 70 pass every check, 15 don't** (2026-12-29; `P4708` joined 2027-01-01, with `K4525`, whose `btstack`, `io-usb` and `lsd.jxe` are the Golf's byte for byte). The card names 56 trains: `K3344` is
`K3346` under another name, every file of the two update packages is the same.

| | Found | |
|---|---|---|
| `btstack` | 15 sets of addresses serve the 54 trains. All eight VW, Skoda and SEAT ones from MU1146 to MU1447 share the Golf's, and so does `P4512` (MU1161) by [chrzanowy's](https://github.com/chrzanowy/mhi2-wireless-carplay) tables; `P3662` (MU1418) has `P3659`'s | the car's own address is read through the exported name `bt`: K5512 and K5186 have the same code with `bt` in different places |
| `io-usb` | 12 files, but 6 versions; the files differ in the load address the image builder writes | version 1537 (the Golf's code): 32 trains, 953: 18, 1257: 4 |
| USB driver | build 881 of April 2015 runs in all 54, the Golf's. In 4 it is loaded from `/mnt/app/armle/lib/dll`, with the same code and data; the older `devu-ehci-arc.so` (393, March 2014) in their boot image isn't started | it sits beside ours, and both talk to `io-usb`. So the records `wlaa_ddk.h` describes (done 4, status 8, bytes 0x34, callback 0x58) are the same |
| hotspot | `start-ap.sh` is one file, `uap0` and `mlan0` everywhere | one hotspot only, on all |
| firewall | TCP 49152 and UDP 49153-49162 are open on all 69; TCP 7500-7501 only on 11 of the 54 (VW, Skoda, SEAT) | Android Auto's `AP_PORT` is 7501 there, 49152 on the other 43. CarPlay has its own thirteen on every train: `card/cp/ports.sh` |

- The factory rules are what counts: a unit with SSH added differs only by port 22 (Golf).
- The 18 were read again on 2026-12-27, straight from their images and against the firmware index. **11 have Android Auto and CarPlay, 7 have neither.**
- **Not possible: the 7** (K1074, K1075, K1083, K0538, K0539, K0261, P0040): no `gal`, no `dio_manager`, no `libairplay.so`, and no program
  in `/eso/bin/apps` that names either.
- **Added 2026-12-27: 4 of the 11** (K2570, K2589: Audi A6/A7; K2569, K2588: Audi R8, USA). Same `io-usb` as 14 of the first 49. `RF_SendData` and
  `RF_FrameSize` looked different, but take the same steps with the same fields of the channel and the packet; only the row size of
  `btstack`'s own table differs (0x2050, not 0xaf8). `tools/btstack_find.py` knows both shapes now.
- **Next: the other 7 of the 11** (K2129, K2153, K2156, K2158, K2161, K2162, P2104). `btstack` is solved there too, `start-ap.sh` is the Golf's, and they
  do run the older USB driver (393, March 2014: the same exported interface without 7 functions for power and test modes), beside an `io-usb` with other code. Missing: `/eso/bin/apps/pc`, which `wlaa_hotspot.c` uses to read and set the unit's stored
  values. They need another way to the hotspot's password.
- **The car calls the iPhone** (`wcp_call.h`) needs five more places in `btstack`. New firmware: put its `btstack` in a folder with the others and run
  `tools/make_calls.py KNOWN FOLDER`. Only an entry with all five, each found exactly once, is written. No entry: everything else works as before.
- MHI2Q: other hardware, not planned.
- **Unknown until a car runs it:** the hotspot setting's number (1062713629) and where the Apple chip is. The
  helpers read first and change nothing they don't recognise.
- Port 49152 on `K3342`: the factory's `dev-upnp` listens there on every address. Ours, on the hotspot's own address, works beside it (frekbou, issue 11).

## Delphi (`MHS2_`)

The other maker of the MIB2 High. One firmware was compared, `MHS2_ER_AU_P2035` (MU0235), on a computer, 2026-12-29. **Nothing has run in a car.**

- **All questions of `wlaa_unit` are a yes.** The USB driver has the Golf's code and data, `start-ap.sh` is the same file, `io-usb` has the
  Golf's size and version (1537), the port is 49152. `btstack` has all six functions, in places no Harman train has: its own entry in `btstacks.h`,
  written from the `place:` line. It is not in `btstacks_auto.h`, because `make_units.py` reads Harman's packages only.
- Android Auto's `Transport` table has the shape the direct way needs: 5 entries in the base class, 2 to 4 empty there and filled by `gal`, whose own table has 12.
- `connectionmanager` uses the same two settings (0x01b800e1 and 1062713629). `jsonlint`, `pfctl`, `uaputl` and `pc` are where the scripts look for them.
- To check it again: lay the unit's files out in a folder, then `UNIT=<folder> UNIT_TRAIN=MHS2_ER_AU_P2035 bash tests/unit_check_test.sh`.
- **The card installs nothing there**, whatever the check says (`NO_INSTALL` in `card/unit_conf.sh`). That goes when somebody with such a unit has SSH and a
  way to get it back.
- **Not known:** how to install on a Delphi unit, how to get one back when it doesn't start, and CarPlay's menu part.

## Learned in the Golf

- **Handing over a connection (2026-12-28).** `io-pkt` answers `EINVAL` unless `msg_controllen` equals `cmsg_len`: use
  `CMSG_LEN`, never `CMSG_SPACE`. The unit aligns to 8 (20 against 24 bytes); the SDK's own `io-pkt` aligns to 4. Read it in the
  unit's own `io-pkt-v6-hc`.
- **When the Bluetooth stack is ready:** once its own address is known (6 s after its start). Its lists are set up before
  that; registering earlier would crash it. The same signal serves Android Auto and CarPlay.
  Checked by comparing the code (2026-12-28): the start-up routine that sets up both lists, and the place that stores the
  address, are the same in all 49 `btstack` programs the card covers. Seen running only in the Golf.
- Soon after the start the unit does not answer for the hotspot's current password; the stored one is there at 17 to 21 s.
- The car's own Wi-Fi joining a network restarts the hotspot: the phone was gone for 10 to 20 s, 60 to 80 s after the start.
- The phone wants the hotspot's password. The unit's file has only the 64-digit key (status -11 in 0.1 s).
- With the hotspot off, `uap0` still has its address and the file still exists; the phone searches 36 s, then -11.
  The Bluetooth half then says "SWITCH ON THE HOTSPOT". The network driver's flag can't say it earlier: it only
  tells whether somebody has joined (status 1 with the hotspot on and empty, 3 with the phone).
- Switching the hotspot on dropped the car's own connection to another Wi-Fi; both can run together afterwards.
- The stock menu never starts a phone it doesn't know: it has to be picked by hand once, then it is remembered by
  the serial number (keep `WLAA0001` the same). So the virtual phone stays plugged in while the phone calls again.
- **Starting by itself is the stock menu's own work, and it needs a clean unplug.** The unit's Android Auto gives up
  after 5 unanswered pings (`PING_TIMEOUT_OCCURRED`, about 5 s). If the virtual phone is still plugged in then, the unit
  tries again, ends in `FAILED_NO_GAL_DEVICE`, and the menu puts the phone on a saved blacklist: no more starting by
  itself until it is picked by hand. Unplugged before that it is `DISCONNECTED`, as with a cable, and started by itself
  within a second of coming back (run 7, 2026-12-24). So the driver unplugs after 4 s of silence; the longest silence a
  session survived was 3.0 s. No Java needed. The new limit itself is not car-tested yet.
- Golf, 2026-12-26: the hotspot switched off by hand during a session, on again 170 s later. The driver unplugged after
  4 s of silence, the phone came back, and the unit had not started Android Auto 45 s later (black screen). Earlier starts
  took 20 to 71 s, so slow or never is not known. Now the driver also asks the network driver whether anybody is still
  on the hotspot (every 0.2 s) and unplugs after 1 s without anybody and without data. Not car-tested.
- "Connected" on the unit's screen only means that the virtual phone is plugged in. Status says whether Android Auto runs.
- One radio for the hotspot and the car's own client: 53 sound gaps in 33 min with the client searching, 6 in 55 min
  without. When the client joined a network the hotspot restarted. `wlaa_wifi` stops the search during a session.
- The unit's USB system can drop an answer when its 2 s read timer has already run out, and cancels the read
  afterwards. The driver puts those bytes back; before, the stream was damaged.
- After a restart with the volume knob the unit had forgotten the phone each time, so it had to be picked again.
  A normal switch-off isn't tested yet.
- Ask for the 128 KB receive buffer: before it the owner called the picture very laggy, with it okay. The car being on
  another Wi-Fi at the same time made no difference.
- During a session the phone may open the Bluetooth channel again: offer it nothing, or it drops the working connection.
- 2.4 GHz is accepted by Android Auto. The phone joins by itself once it has the details.
- The unit's MirrorLink also connects to port 7501: only other devices on the hotspot count as the phone.
- The phone may remember the car as wireless, and then refuse the cable (README).

## The hotspot without typing (Golf, 2026-12-25: switching on and the password work)

- The unit's settings store, entries of `0x01b800e1`, as its engineering screen `mqb-wlan.esd` shows them: **41** the
  hotspot switch (whole number, 0 or 1), **39** the current password (text). `connectionmanager` watches 41 and calls its own
  `activateAP`, so writing 1 switches the hotspot on at once; it writes both itself when they change.
- Read and written with the unit's own `/eso/bin/apps/pc i:28836065:41 [1]` and `pc s:28836065:39`; it prints just the value.
- Second source: the stored hotspot itself, `pc s:1062713629:2` (as emotional-lau reads it from the database).
- Every candidate is checked against the running key (PBKDF2), so another train with other entries gives "not found",
  never a wrong password.
- **A new name and password** (`wlaa_hotspot new`): the stored hotspot, entry 2 of `1062713629` (0x3F57B91D), is a JSON text;
  its `WLANAP` has `SSID`, `KeyNumber` and `Key0`-`Key3`. It is stored as text: `pc s:1062713629:2 <text>` writes the whole of it (as a blob, `b:`, the unit gives nothing; Golf, 2026-12-25). We change those two
  values only, after checking them against the running hotspot, and read the block back. `connectionmanager` reads it at
  its start, so a restart is needed. Not car-tested: does it write its old one over ours at switch-off?
  At once, without a restart, would be `DSIWLAN.setProfile` from Java, as the VW menu does.
- **Channel** (read in the Golf's `connectionmanager`, `P4521`, 2026-12-25; not tried in a car): entry **3** of `1062713629`
  (0x3F57B91D), a whole number: 0 = automatic, 1-11 (the unit allows up to 13 in most countries). The engineering screen
  "WLAN Adaptation" has a slider for it. `connectionmanager` watches it: a new value rewrites `/tmp/uaputl.cfg` and restarts the
  hotspot at once, so a connected phone drops and must come back. No unit restart. Nothing stored = 11.
  - The hotspot is always **40 MHz wide**, about half of the 2.4 GHz band or more: channels 1-6 take the one 4 above as well, 7-13 the
    one 4 below (`Channel=11,4` in the Golf). Automatic picks from 1, 6 and 11. No stored entry for 20 MHz, so `wlaa_hotspot radio` sets it:
    `bss_stop`, `sys_cfg_channel N 0`, `bss_start`, the order of the unit's own start. `connectionmanager` writes 40 MHz again at
    its next hotspot start, so `watch` looks for a new `/tmp/uaputl.cfg` and sets it again. Not car-tested.
  - Which wins at the start of the unit, entry 3 or the `Channel` in the stored hotspot (entry 2), isn't known: so the choice is kept
    in `/mnt/app/eso/aabt/hotspot_channel` too, and the running channel is compared with it.
  - The tool `/mnt/app/armle/sbin/uaputl` comes in 10 builds over our trains; all answer `sys_cfg_channel` with the same texts.
  - `/eso/telephone/start-ap.sh`, the same file on all 64 trains, sets more: `ed_mac_ctrl.conf` (listen before talk, entry 5 of the
    same setting), deep sleep off, `coex.cfg` (radio time: Bluetooth 40, Wi-Fi 60 in its `acl_config`), and `aggrpriotbl` (no
    packet bundling for the video class of traffic). We change none of them.
  - One radio: when the car's own Wi-Fi joins a network, the hotspot has to follow that network's channel. A chosen channel
    is only sure to hold with the car's Wi-Fi paused or off.
  - Entry 4 is the transmit power in dBm (9 in the Golf). Leave it alone.
- **First connection:** if the phone knew the car before, forget the car in Bluetooth, in Android Auto and the saved hotspot,
  then pair again. The owner needed it on the Golf; congobg's guide asks for it from everybody.
- **Nothing stored:** `connectionmanager` makes a hotspot itself: WPA2, name visible, channel 11, 12 random characters.
- Never write entry **38** ("Set simple password"): it sets one password that is the same in every car.
- **Open (Golf, 2026-12-25):** hotspot switched on by us 26 s after power-up, driver loaded in the same second: the phone
  joined eleven times, no connection reached the port. Now Start waits 6 s after switching on and the port is opened anew.
- One hotspot only: `/etc/boot/startup.sh` loads the Wi-Fi driver with `drv_mode=3,max_uap_bss=1`.

## CarPlay

Only for units whose own CarPlay is already active. Nothing here unlocks it.

| Can be used as it is | Needs its own work |
|---|---|
| the wrapper, `btstacks.h` and the finder | CarPlay's Bluetooth service and hand-shake (iAP2), with the unit's own Apple chip |
| hotspot details, password, the "hotspot is off" check | how the picture and sound arrive: CarPlay comes over the network by itself (AirPlay), so **the virtual USB phone is not used** |
| per-train `.conf`, install/start/stop/uninstall, tests | which receiver: the factory one (as emotional-lau does) or an own one (as chrzanowy does) |
| the rule that only a phone just handed over may connect | which ports the firewall lets through |

- Only one library can be loaded into `btstack`, so CarPlay's service goes into `aabt_probe.c`'s library as a second
  service with its own switch, never a second wrapper.
- More `btstack` functions will be needed; add them to `btstacks.h` and to the finder together.
- **Step 1 is built** (services, link, identification, Apple chip, hotspot details), tested only against a made-up iPhone.
- **Step 2, the picture: chrzanowy's own receiver** (`airplayd`, `wlcpd`, `wlcp-bonjour`, GPL-3.0). Decided 2026-12-25:
  emotional-lau's route patches three factory programs at fixed places for Audi `P0916`, and none of its checksums match the
  Golf's files. chrzanowy's `MU1367` profile has the very same `btstack` as the Golf, though it hasn't run in a car.
- `card/cp/start.sh` starts the three programs and is tested in the simulator with stand-ins. **The programs aren't
  in this repo or on the card yet.** Without them the install leaves `cp/` out and CarPlay stays at step 1.
- Ports: the same on every train, TCP 7510-7514 and UDP 7520-7527 (`PARTS.md`, "Ports"). `card/cp/ports.sh` opens them in the car's
  firewall files at the install; they count from the next restart and stay until the uninstall. A new train needs nothing here:
  the script checks that each file has the one known place, and otherwise leaves all of them alone and CarPlay out.
- **The map in the cockpit** (`cockpit/README.md`): the receiver takes the iPhone's second screen and hands it to the cluster map's player,
  exactly as CarPlay over the cable does. Size, free area and view come from what the cluster map's installer wrote.
- **The first phone wins** (`first_phone.h`, 2026-12-28, not yet car-tested): both want the unit's one screen and sound, so the library in
  btstack, which makes both offers, lets one through at a time. Nothing in it depends on the train. CarPlay refuses while the cable's CarPlay runs or another wireless CarPlay is installed.
- **Which trains:** the 19 VW, Skoda and SEAT ones with a menu part (`CP_MENU`: `eu`, `us` or `old`). The other 37, Audi and Porsche, have another
  CarPlay class in their menu software. They get our own part (`CP_MENU=own`, `part/README.md`), which replaces none. Ports, receiver and the cockpit's map are the same.
- First test: picture only. No sound, no touch. A train needs `CP_WIDTH`, `CP_HEIGHT` and the same in mm in its `.conf`.
- **Picture size** (2026-12-26): 19 VW, Skoda and SEAT trains have it, read from the menu software (`make_units.py`, `PICTURE`): what it
  hands to the factory CarPlay in `ASLHandler.sendStartService`. 1264x640 is 206 x 104 mm, 800x480 is 174 x 104 or 105 mm. The US
  `P3659` takes 16 pixels off the 1280 of its layout. A 6.5" screen would be 141 x 84 mm: not told apart yet. Audi and Porsche: read from each menu, with the place on the screen (`CP_X`, `CP_Y`): `OWN` in `tools/make_units.py`.
- What must stay with the programs: "Based on LIVI by Lasse Heitgres", UxPlay's `timing.c` (LGPL-2.1), libsodium (ISC),
  opus (BSD), FAAD2 (GPL-2 or later).
- Projects to read, with licences: `REFERENCES.md`. Testing needs an iPhone.

## Before it can leave the test stage

- Switches in the green menu and the settings page, Android Auto and CarPlay as equals, both off by default.
- Start by itself up to a running Android Auto, in a car (Golf, 2026-12-25: it started and the password was found, but no connection reached the port).
- Cable and wireless in turn, a phone that isn't the usual one, and Bluetooth calls during Android Auto.
