# mib2h-wireless: wireless Android Auto and CarPlay for MIB2 High

> **⚠️ TEST BUILD. Read this first.**
> - Wireless Android Auto has run in **four cars**: three VWs, `P4521` (a Golf), `K4525` and `K3342`, and an Audi A6, `AU57x_K3663`. Wireless CarPlay has run in two of them, the `K4525` and the `K3342`. Everything else was only checked on a computer.
> - It changes the unit's Bluetooth start, and by default adds a settings page to its menu software. If the menu software doesn't come up afterwards,
>   the unit's own menus can't undo it. **Have working SSH access to the unit before you install.** Without SSH, wait for a release that has been in more cars.
>   A [safety net](#if-the-menu-does-not-come-up) for this is built in, but it has only been tried on four emulated units, not in a car.
> - Everything can be undone with the same card. **Keep the card**, it holds the backup.
> - Test while parked. You do this at your own risk.

**For MIB2 High / MIB2.5 High only (Harman).** The firmware name must start with `MHI2_`. Not for
MIB1, MIB2 Standard, MIB3 or `MHI2Q_`. It activates nothing: Android Auto or CarPlay must already
work with a cable.

**News and test builds:** [Telegram channel](https://t.me/mib2h) · **Talk:** [Telegram chat](https://t.me/MIB2Htalk) ·
**Faults:** [issues](https://github.com/mib2h/mib2h-wireless/issues), so they don't get lost

No dongle: it uses the car's own Bluetooth and hotspot. It works beside
[mib2h-cluster-map](https://github.com/mib2h/mib2h-cluster-map) or without it, and adds a section to the shared page of
[mib2h-settings](https://github.com/mib2h/mib2h-settings).

[Where it stands](#where-it-stands) · [Which cars](#which-cars) · [Install and first start](#install-and-first-start) ·
[Known problems](#known-problems) · [Settings](#settings) · [The hotspot](#the-hotspot) · [How it works](#how-it-works) ·
[If the menu does not come up](#if-the-menu-does-not-come-up) · [Reading the log](#reading-the-log) · [Undo](#undo)

## Where it stands

State 2026-12-29. "Golf" is `MHI2_ER_VWG13_P4521`.

| | State |
|---|---|
| Wireless Android Auto, with the cluster map | **works in the Golf**: several long drives over the last days without a drop (the car's own Wi-Fi off) |
| Android Auto reading the phone's Wi-Fi itself, without the virtual USB phone in between | **works in the Golf** (2026-12-28, parked and one drive), less work for the unit. The wireless card installs it on every train when the cluster map is there. It also works in an Audi A6 `K3663` (2026-12-30, one drive); elsewhere **no car yet**. If one of its checks says no, or the handover is refused, Android Auto uses the virtual USB phone. Install the cluster map first: installing it again later switches the direct way off, until you install Wireless again |
| Faster start | Golf, 2026-12-28: Android Auto 40 s after the unit starts (45 to 52 s before). The phone takes 4 to 12 s of that to join |
| Hotspot switched on and its password found by itself | works in the Golf |
| Start by itself | **works in the Golf** (2026-12-27): car stopped, switched off and on again, Android Auto came back. Not always in a plug-in hybrid: charging wakes the unit, and every wake counted as a failed start ([issue 12](https://github.com/mib2h/mib2h-wireless/issues/12)). Fixed in test5, no car yet |
| Coming back after a drop while the unit stays on | not reliable. New: the car asks the phone again by itself (2026-12-30, not in a car yet). See [Known problems](#known-problems) |
| The factory menu forgetting a phone after one failed start, or staying on "connecting" (cable and wireless) | a separate test, [reconnect](reconnect/README.txt), only for `ER_VWG13_P4521` with `MU1367`, not on the wireless card. Tested on a computer, **no car yet** |
| Pausing the car's own Wi-Fi | works in the Golf (2026-12-28): the phone no longer drops out at the start. Up to test2 it could come back on during a session (found in a Passat, [issue 11](https://github.com/mib2h/mib2h-wireless/issues/11)); fixed, and it held for a two-hour drive in the same car |
| New hotspot name and password, channel and width | built, not proven in a car |
| VW `K3342` | **works in a Passat** (frekbou, 2026-12-28): Android Auto with picture, sound, touch, calls and the cockpit map; it starts by itself, also after standing for hours. On a two-hour drive the phone reconnected twice, within 5 and 10 seconds, most likely when the engine was switched off and on; YouTube stuttered a little |
| VW `K4525` | **works** (tulio150, 2026-12-28): Android Auto and CarPlay. Everything used here is the same as in the Golf's firmware |
| Audi A6/A7 `AU57x_K3663` | **works in an A6** (ignasdd, 2026-12-30): Android Auto with Waze and Google Maps, the cockpit map and [mib2h-cluster-map](https://github.com/mib2h/mib2h-cluster-map)'s arrows on the HUD; two short drives without a drop, one direct and one over the virtual USB phone. It starts by itself, also after the car was locked. After one failed start it had to be activated by hand again |
| 51 other trains | prepared from their firmware, no car yet |
| Any other `MHI2_` firmware | new in test5: before it changes anything, the card compares the unit's own programs with the ones we know. The same: it installs Android Auto. Not the same: it changes nothing and says what differs. It gives the right answer for all 69 firmwares we have here, **no car yet** |
| VW `P4512` | new in test5: the card asks the unit like that too, and then it gets CarPlay with the cockpit map and the settings page as well, because we have its menu software (thanks to EskelPL). **No car yet** with this card; chrzanowy's CarPlay was written in a `P4512` |
| Delphi units (`MHS2_`) | one firmware, `MHS2_ER_AU_P2035`, compared on a computer: the same programs. **No car yet, and the card refuses to install there:** how to do that, and how to get a unit back that doesn't start, is not known. `CHECK.txt` works |
| Settings page | on 50 of the 56 trains. Seen working in a Golf, an Audi A3, an A4, an A6/A7 and (with fixes that are now in) a Passat K3342, with other cards |
| Wireless CarPlay: picture, sound, touch | built for 19 trains from [chrzanowy's project](https://github.com/chrzanowy/mhi2-wireless-carplay). **Works in a VW `K4525`** (tulio150) and a `K3342` (djfanatix) |
| Wireless CarPlay: the map in the cockpit | **works in a VW `K4525`** (tulio150, 2026-12-28), with [mib2h-cluster-map](https://github.com/mib2h/mib2h-cluster-map). Still open there: after using the iPhone with a cable the map stayed away and CarPlay then stopped connecting ([issue 7](https://github.com/mib2h/mib2h-wireless/issues/7)); no track info or map zoom yet |
| Wireless CarPlay on the other 37 trains (Audi, Porsche) | **new, no car yet.** They have a menu part of our own now ([part/README.md](part/README.md)). On a computer, the menu of an Audi A3 `P5089` and an A6/A7 `K3663` asks about the iPhone and opens its CarPlay screen; a real iPhone's picture, sound and knob have not been tried |

## Which cars

56 trains are on the card. **Three VWs and an Audi have run it: `P4521`, `K3342` and `AU57x_K3663` (Android Auto), and `K4525` (both).** The others
were compared with the Golf's firmware file by file (`tools/make_units.py`). After a first install Android
Auto and "Start by itself" are on, on every train, and CarPlay on the 19 VW, Skoda and SEAT trains that can show its picture; the first phone wins. On the 37 Audi and Porsche trains CarPlay is **off** until you switch it on, because no car has run it there yet. A train is the firmware name without the last `_1` or `_2`.

| Make | Trains (`MHI2_...`) |
|---|---|
| VW | `ER_VWG13_P4521` (**tested**), `ER_VWG13_K4525` (**tested**), `ER_VWG11_K3342` (**tested**), `ER_VWG11_` K3332, P3301, `US_VWG13_P3659`, `CN_VW48x_` P0627, P0841, P1102. Asked on the unit first: `ER_VWG13_P4512` |
| Skoda | `ER_SKG13_` P4518, P4526, `ER_SKG11_` K3333, K3343 |
| SEAT | `ER_SEG11_` K4522, P3302, P4193, P4517, P4708, P4709 |
| Audi (Europe) | `AU37x_` P4203, P5089, `AU276_P5088`, `AU43x_P5098`, `AU57x_` K3663 (**tested**), K2570, K2589, P3634, `AU62x_` K3331, P5099, `AUG22_` K3344, K3346, P3241 |
| Audi (USA) | `AU276_P5083`, `AU37x_` K5512, P4219, P5107, `AU43x_` P5124, P5180, `AU57x_` K3324, K3341, `AU62x_` K2569, K2588, P5125, P5181, `AUG22_` K3345, K3347 |
| Audi (China) | `AU57x_K1006`, `AUG22_K0730` |
| Porsche | `ER_POG11_` K4185, K5126, `ER_POG24_` K4196, K4224, K5137, `US_POG11_K5186`, `US_POG24_K5136`, `CN_POG11_K0816` |

The 56th file is Delphi's `MHS2_ER_AU_P2035` (Audi, MU0235), for the check only: the card installs nothing on a Delphi unit.

**Not listed?** The card finds out on the unit itself: it installs only when the unit's programs are the ones we know. Then you get Android Auto; CarPlay
needs that firmware's menu software first (we have it for `P4512`). Some older trains can't work: [PORTING.md](PORTING.md) says which, and how to add one.

**Only want to know?** Move `CHECK.txt` out of the folder "to only check your unit" into `aabt`, and let the update run. Nothing is installed.
`aabt/update_result.txt` then says YES or NO. If your train isn't listed, please post that file in an
[issue](https://github.com/mib2h/mib2h-wireless/issues): it holds sizes and addresses inside the unit's programs, nothing about you or your car.

## Install and first start

Test cards are under [Releases](https://github.com/mib2h/mib2h-wireless/releases) when there is one; developers build one with `bash build.sh`
([CONTRIBUTING.md](CONTRIBUTING.md)). For CarPlay, see [Testing CarPlay](#testing-carplay) after step 2.

1. **Card.** Copy everything in the zip to the root of a FAT32 card that has no other package's `metainfo2.txt`.
   Put it in the car: the update starts by itself (`aabt/update_result.txt` ends with "AABT_OK").
   **Keep the card**: it holds the backup.
2. **Restart the unit** (hold the volume knob; on an Audi A6/A7 C7.5 that only switches the screen off: hold MENU, the main knob and the upper right button together).
3. **Nothing to switch on.** Wireless Android Auto, CarPlay (on the trains of [Testing CarPlay](#testing-carplay)) and "Start by itself" are on after a first install; all are on the settings page
   (Wireless) and in the green menu (Wireless > WirelessSettings). Coming from an earlier test card? Your switches stay as they were.
4. **Phone.** If it has known this car before, forget the car everywhere first: in Bluetooth, in Android Auto
   ("Previously connected cars") and the saved hotspot in Wi-Fi. Then pair it again. Without this the first connection
   is hard to get. The phone's own mobile hotspot must be off, also in its routines. Then: cable out, phone unlocked, Bluetooth and Wi-Fi on, "Wireless Android Auto" on in Android Auto's settings.
5. **Start:** it starts by itself, up to a minute after the unit. If not: green menu > Wireless > "2. Start" (or "Start now" on the settings page). The settings page says why under "Last start by itself"; no card needed for that.
6. **The first time only:** open the App (phone) menu on the unit **before the phone connects**, and pick "Android Auto wireless" by hand as soon as it
   appears: a phone may give up after 10 seconds. The unit never starts a phone it doesn't know. After three failed tries, restart the unit.
7. Afterwards: green menu > Wireless > "1. Status and log to card".

After every restart of the unit press Start again, unless you switched on "Start by itself".

## Testing CarPlay

**It has run in two cars, a VW `K4525` (with its map in the cockpit too) and a `K3342`.** Test only while parked, and keep the card: it can undo everything.

You need an iPhone, CarPlay that already works with a cable, and one of these trains: VW `P4521`, `K4525`, `P4512`, `K3332`, `K3342`, `P3301`,
`P3659` (USA), `P0627`, `P0841`, `P1102` (China); Skoda `P4518`, `P4526`, `K3333`, `K3343`; SEAT `K4522`, `P3302`, `P4193`, `P4517`, `P4708`, `P4709`. No other wireless CarPlay may be installed.

**Audi and Porsche: for testers who can reach their unit over SSH only.** No car has run this yet. Steps and report are the same. Please also tell us:
does the picture fill its place, does it go away when you press MENU and come back, and do turning, pressing and BACK work. In a right-hand drive
Porsche `K4196`, `K4224`, `K5137` or `K5136` the picture will be on the wrong side: the card doesn't know yet which side you sit on.

1. Do steps 1 and 2 above.
2. VW, Skoda, SEAT: nothing to switch on after a first install. Audi and Porsche: switch "3. CarPlay (test)" on, green menu > Wireless > WirelessSettings. Coming from an earlier test card: green menu > Wireless > WirelessSettings,
   "2. Android Auto" and "3. CarPlay (test)" both **on**. CarPlay's row also adds its part to the unit's menu software.
3. Keep Android phones that know this car away for the first try (Bluetooth off): the first phone wins.
4. Restart the unit (as in step 2 above).
5. iPhone: unplug the cable. Settings > General > CarPlay: forget this car. Settings > Bluetooth: forget the car. Then pair it again.
   Bluetooth and Wi-Fi on, phone unlocked.
6. Green menu > Wireless > "2. Start". It should end with "The receiver listens, waiting for an iPhone".
7. Say yes to questions about CarPlay on the iPhone and on the unit. Then leave the iPhone's Bluetooth settings: while that page is open it searches all the
   time, and sound and picture can stutter. Wait two minutes.
8. Whatever happens: green menu > Wireless > "1. Status and log to card".
9. **When it has worked once, the restart test:** phone in the car, unlocked once, then left alone. Restart the unit and don't touch the phone for two minutes.
   Does CarPlay come back, and after how many seconds? Then "1. Status and log to card" **before** the next restart: the log is in memory only.
   It shows when Bluetooth connected, who opened the channel, and how far it got.

**The map in the cockpit** comes by itself when [mib2h-cluster-map](https://github.com/mib2h/mib2h-cluster-map) is installed with its CarPlay map on.
Its settings for the cable (size, view, card position) count here too. Without it, CarPlay has only its picture in the middle.

Please report: train, iPhone model and iOS version, and for each of these yes or no: picture, map in the cockpit, touch, music, navigation voice, Siri, a call,
and does it come back after a restart. Send the files `aabt/*.log` and `aabt/install.log`. They hold no password. They may hold
addresses of your phone or car, so send them privately, not in a public post. Never send the folder `backup`.

If the unit's screen is odd after step 4: switch "3. CarPlay (test)" off and restart. If its menus don't come up at all, tell us before you
try anything else: then it has to be undone over SSH. Its author reports using this part daily, on another
firmware.

## Known problems

- **Black screen, or it doesn't come back after a drop.** Give it a minute, then pick "Android Auto wireless" in the App menu
  again: a session that ended badly makes the unit stop starting that phone. Seen in the Golf after the hotspot
  was switched off and on during a session. A quicker unplug is built, not proven in a car.
- **The phone doesn't come back, and Stop and Start don't help either.** After a drop some phones keep their Bluetooth channel to
  the car open and wait, and the car waited too ([issue 7](https://github.com/mib2h/mib2h-wireless/issues/7)). Now the car asks again
  after 15 seconds, then about every 45, five times, and at once when you press Start. If nothing helps, switch the phone's Bluetooth off and on.
- **CarPlay doesn't come back after a restart.** An iPhone that the car has connected waits for the car to start CarPlay, and until test5 the car
  waited too. Now the car calls it about 3 seconds after Bluetooth has connected. New, not proven in a car. Row 12 switches it off. Status says how the last call went.
- **The phone is connected by Bluetooth and nothing follows.** Switch off a VPN on the phone, or leave Android Auto out of it. If the phone has saved the car's
  hotspot with an old password, forget that network once.
- **CarPlay after Stop** needs a restart of the unit. Android Auto doesn't.
- **After a restart with the volume knob** the Golf had forgotten the phone: pick it by hand once.
- **"Connected" on the unit's screen** only means that the virtual phone is plugged in. Status says whether Android Auto runs.
- **Stutters, or a drop while driving: the car's own Wi-Fi.** It shares one radio with the hotspot. While it searches for
  networks, sound stutters; when it joins one, the hotspot restarts and the phone drops out. Leave "Car's own Wi-Fi" on paused, or set it to off.
- **Stutters where there is much other Wi-Fi:** try another [channel or 20 MHz](#channel-and-width). The hotspot is 2.4 GHz only.
- **Android Auto over the cable may stop working**, also afterwards ("Please check whether the mobile device supports AA"):
  the phone seems to remember the car as wireless. To fix it: "9. Everything here: off / on", restart the unit, turn Wireless Android
  Auto off on the phone, forget the car in Android Auto and in Bluetooth, then plug in the cable.
- **MirrorLink over the hotspot** may not work while the test is on.
- **Anything else odd:** restart the unit. Nothing runs again until Start, unless "Start by itself" is on.

## Settings

**The settings page** (rocket or last row "Add-on settings") is put on by the install, on the trains it was made for:

| Car | Where |
|---|---|
| VW, Skoda, SEAT | MENU, then the tile **Add-on settings** |
| Audi A3, A4, A5, Q2, Q5, Q7, TT, R8 | MENU > Settings > MMI settings > **Add-on settings** |
| Audi A6/A7 | Setup MMI > **Add-on settings** |
| Porsche `K5137`, `K5136` | System settings > **Add-on settings** |

The other six Porsche trains have the green menu only. Don't want the page? Green menu > Wireless > "6. Settings page: on / off", then restart the unit; it stays off when
you install again. A page from another card (mib2h-cluster-map) is left as it is and only gets our section. Uninstalling removes the page, unless the cluster map uses it too.

Everything is on that page in "Wireless", and in the green menu (Wireless > WirelessSettings). Each menu row changes one thing and says the new state.

| Green menu row | After installing | Counts |
|---|---|---|
| 1. Start by itself | **on** | after a restart |
| 2. Android Auto | **on** | after a restart |
| 3. CarPlay (test) | **on** where it has a picture, else off | after a restart |
| 4. Car's own Wi-Fi: normal / paused / off | paused while a phone is connected | at once |
| 5. Hotspot | as it was; Start switches it on | at once |
| 6. / 7. Hotspot: new name and password / old ones back | as it was | after a restart |
| WirelessChannel: Automatic, 1 to 11 | as it was | at once |
| 8. Hotspot width: 20 / 40 MHz | 40 MHz | at once |
| 9. Everything here: off / on | on | after a restart |
| 10. Android Auto: direct / virtual USB phone | direct, when the cluster map is there | at the next connection |
| 11. Skip one after 3 short starts | on | after a restart |
| 12. CarPlay: car calls the iPhone | on | at the next Bluetooth connection |

- **Start by itself** starts as soon as the car's Bluetooth and hotspot are up. A start counts as good when no phone has come 10 seconds after it (a plug-in hybrid
  that charges wakes the unit with nobody in the car), when Android Auto or CarPlay has run for 10 seconds, or the unit for 90. After three
  starts in a row that were not (a unit that restarts), it leaves one out and tries again at the next; "Start now" works meanwhile. The settings page then says "left out after 3 short starts". Row 11 switches this stop off: then it always starts, also in a unit that restarts again and again. It does nothing while the unit is in update mode.
- **Car's own Wi-Fi**, paused: quiet from the start of the car, so your phone goes first; without a phone it is on after 90 seconds. The search goes on 30 seconds after the phone has left. The hotspot is never touched. If the car is already on a network when you choose paused, it stays on it. If you switch
  the car's Wi-Fi off yourself during a pause, it is switched on again afterwards.
- **CarPlay** needs an iPhone and a unit whose own CarPlay is active. The car offers itself, proves itself with the unit's
  Apple chip and gives the iPhone the hotspot. On the trains of [Testing CarPlay](#testing-carplay) the picture follows, if the
  card has the receiver on it. Elsewhere nothing opens after that yet. Switching it on adds one line to the unit's `lsd.sh` (the start of its
  menu software) and one file; switching it off, or uninstalling, takes both away again.

- **Both on:** the first phone wins. Android Auto and CarPlay both wait; when one has a phone, the other steps aside, and it waits
  again about half a minute after that phone has left. If the second phone does nothing then, switch its Bluetooth off and on.
  A phone that connects over Bluetooth but doesn't start gives up its turn after 45 seconds. Don't want one of the two? Switch it off (row 2 or 3).

## The hotspot

It is the car's own hotspot; the unit's Wi-Fi driver has room for exactly one.

- **Password:** nobody has to type it. Start switches the hotspot on if needed (it stays on) and finds the password in the unit's own settings.
  It is used only when it fits the running hotspot, passed to the phone over Bluetooth, and never logged. The settings page
  shows it, as the unit's own menu does. Change it in the car's menu and it is found again within seconds.
- **Never set up?** The unit has made one itself, with a random 12-character password. Start finds that one too.
- **"New name and password"** makes one up (`MIB-` and four characters, password of 12) and writes it into the unit's own setting, so the
  unit's Wi-Fi menu shows it too. The old ones are kept. For a name of your own, use the unit's Wi-Fi menu.
- Uninstalling leaves the name and password as they are then.

### Channel and width

For Android Auto and CarPlay alike. Phones drop out for a few seconds at each change, and join again.

- **Channel:** goes into the unit's own setting. Until you choose, nothing is changed (the unit uses 11). 1, 6 and 11 don't
  overlap each other, so the settings page offers these and Automatic; the green menu has all of 1 to 11. Uninstalling puts the old one back.
- **Width:** 40 MHz as the car has it, or 20 MHz: less interference, but it carries less at best. The unit has no setting for 20, so our
  program sets it again after each start, also without "Start by itself". "Everything here: off" stops that.
- When the car's own Wi-Fi joins a network, the hotspot moves to that network's channel. Keep it paused or off to hold yours.
- If the hotspot doesn't come back, restart the unit.

## How it works

It adds an "Android Auto Wireless" service to the car's own Bluetooth, which gives the phone the hotspot's details. When the phone then
connects over Wi-Fi, a virtual phone is plugged into the unit's USB system, and the unit starts its own Android Auto as if a cable were
there. Calls and music over Bluetooth should be unchanged.

What keeps it safe:
- The factory Bluetooth program (`btstack`) is backed up to the card and kept beside our wrapper; uninstalling puts it back.
- Only its first start of each boot gets our library. Any later one, after a crash or a Bluetooth reset, runs the factory program untouched.
- The library checks every address it uses, and does nothing on any other `btstack`.
- After three starts without Android Auto it stops until the next restart. Stop only unplugs the virtual phone; the driver is never unloaded from the running unit.
- Android Auto changes no firewall rule. It listens on a port the firewall already allows from the hotspot: 7501 on 11 of the VW, Skoda and
  SEAT trains, 49152 on the other 44 (`AP_PORT` in `card/units/`).
- **CarPlay needs ports of its own: TCP 7510 to 7514 and UDP 7520 to 7527.** On its trains the install adds two lines for them to each of the
  car's four firewall files, the way the unit's own features have theirs. Only devices on the car's own hotspot get through. The lines stay until
  you uninstall, which takes out just those two; the files are backed up to the card first. It counts after a restart.
- The hotspot's name and password are never logged.

## If the menu does not come up

The card adds parts to the unit's menu software. If the menu doesn't come up with them, the next start leaves them out and the menu is back:

1. The screen stays black, or on the logo. **Wait two minutes.**
2. Hold the power button until the unit restarts (about 10 seconds). Left alone, it restarts by itself after five to six minutes.
3. The menu comes up as the factory made it, and Bluetooth runs the factory program.
4. Green menu > Wireless > "Status" says why. Row 7, "After a safety stop: parts on again", switches the parts on again; "5. Uninstall" removes them.

- It watches three starts after each install, and after a part is switched on. Only starts of more than two and a half minutes count. After that it no longer watches.
- A unit that restarts itself soon after it came up gets the same help: at once when the net saw the menu end, otherwise after three to six short starts in a row. A short drive is no fault, the net sees that the car switches the unit off. Restarting by hand a few times is fine too, but give the unit three minutes now and then.
- It leaves out **every** added part, also those of mib2h-cluster-map and other projects, because it can't tell which one is at fault.
- While the unit shows its update screen, added parts are always left out.
- The install puts it into the unit's `lsd.sh` before anything else. Where it doesn't fit, nothing is added to the menu. It fits the start scripts of all 56 firmwares we could check.
- **It does not catch** a menu that comes up but misbehaves, or a fault that only shows once a phone is connected.
- **State:** checked with those 56 start scripts, and on emulated units with the firmware of four cars: `K3342`, Audi A3 `P5089`, Golf `P4521` and A6/A7 `K3663`. On each we broke a part in three ways (the menu never starts, ends later, or hangs), then made three good starts and uninstalled. Not in a car yet.

## Reading the log

Bluetooth half, `aabt.log`:

| Line | Meaning |
|---|---|
| `btstack not known` | nothing done (another train) |
| `waiting for the USB half` | press START |
| `SDP record added` | phones can see the service |
| `the phone says it joined the car's hotspot` | password and hotspot are right |
| `did not find the hotspot` | it is switched off |
| `refused the hotspot's details at once` | the password is wrong |
| `CarPlay: services offered` | iPhones can see the car |

Hotspot, `wlaa_hotspot_tmp.log`: switch on or off, where the password came from, and channel
and width before and after (`hotspot up again: channel 6, 20 MHz`).

CarPlay with picture: `cp_airplayd.log` (receiver), `cp_wlcpd.log` (Bluetooth), `cp_wlcp-bonjour.log`, `cp_menu_hmi.log` (menu part), on Audi and Porsche also `cp_menu_part.log`.
Without: `wcp_tmp.log`: `the Apple chip answers`, `the iPhone accepts who we are`,
`the iPhone accepts the Apple chip`, `STEP 1 WORKS`. A start by itself: `wlaa_boot_tmp.log`.

The car's own Wi-Fi, `wlaa_wifi_tmp.log`: when it was paused and put back.

USB half, `wlaa_tmp.log`:

| Line | Meaning |
|---|---|
| `listening on the hotspot` | ready for the phone |
| `phone connected over the hotspot`, `virtual phone plugged in` | the phone is here |
| `the unit asks: ...` | the unit looks at the virtual phone |
| `10 s: N bytes to the phone, M from it` | Android Auto is running |
| `virtual phone unplugged: the phone went silent` | the phone left the hotspot; it starts again by itself when it is back |
| `virtual phone unplugged: the phone left the hotspot` | nobody is on the hotspot any more (or it was switched off) |
| `virtual phone unplugged: the unit stopped reading` | the unit's Android Auto ended first |
| `the phone was sent here but did not come` | the phone joined the hotspot but never connected; the port is opened anew |
| `RESULT: the unit and the phone talked Android Auto` | **step 2b works** |
| `the unit did not start Android Auto` | the unit saw no phone it wanted |

## Undo

Green menu > Wireless > "5. Uninstall" with the card in, then restart the unit. To keep it installed but unused: WirelessSettings >
"9. Everything here: off / on", then restart.

Without the menu (made for that, but not tried in a car yet): move `UNINSTALL.txt` from its folder up into `aabt/`, rename
`_Swdlautorun.txt` back to `Swdlautorun.txt` and put the card in.

## For developers

[CONTRIBUTING.md](CONTRIBUTING.md): build, tests and rules. [PORTING.md](PORTING.md): other trains, what the Golf taught us, CarPlay.
[BTSTACK_MAP.md](BTSTACK_MAP.md): the Bluetooth program. [REFERENCES.md](REFERENCES.md): other projects and their licences.

Split from mib2h-cluster-map on 2026-12-25. GPL-3.0.
