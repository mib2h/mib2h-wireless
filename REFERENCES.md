# Reference projects for native wireless (checked 2026-12-26)

## Android Auto (what this branch is for)

**[korhojoa/mib2-extenders](https://github.com/korhojoa/mib2-extenders)** v0.2.0, GPL-3.0. Reports native
wireless Android Auto working on `MHI2_ER_VWG13_P4512_2` (2026-10-30), Bluetooth calls included. The source is in
its component repos:

| Repo | Licence | What we need from it |
|---|---|---|
| [gal-extender](https://github.com/korhojoa/gal-extender) | GPL-3.0 | `crates/gal-btshim`: the Android Auto service inside `btstack` and the whole Wi-Fi handshake. `crates/aawg-creds*`: reads the hotspot's name, key and address from the unit |
| [lsd-extender](https://github.com/korhojoa/lsd-extender) | GPL-3.0 | `bootstrap/native-aa-kit`: the Bluetooth wrapper and its install/remove. `src/wirelessaa`: which phone may connect |
| [qnx650-rpi-drivers](https://github.com/korhojoa/qnx650-rpi-drivers) | Apache-2.0 | `rust/vchiq/vusb`: `devu-vaa`, a virtual USB device that carries the phone's Wi-Fi stream |
| [mib2-shared-crates](https://github.com/korhojoa/mib2-shared-crates), [qnx650-crates](https://github.com/korhojoa/qnx650-crates) | see each crate | libraries the above use |

- **It fits the Golf's Bluetooth program.** Its accepted list has two `btstack` files; the one it calls `K4525`
  (sha256 `dd80ce8f...`) is byte for byte the `P4521` one. It doesn't report a car test on that one.
- **Our step 1 agrees with it:** same service UUID and function addresses, same register, accept and credit values,
  event numbers and packet offsets. Small differences: we wait a fixed 30 s for Bluetooth (it checks that the stack is
  ready), it takes the stack's lock around its calls, and it sets no packet flags (we set 1).
- **The virtual USB device is the key idea:** Android Auto on the unit sees an ordinary cable, so our cluster map hook
  should be able to stay as it is. To be tested.
- **Don't install its package beside ours.** Its Android Auto loader and cluster map would clash with ours, and it is
  installed by hand (shell commands, edits to `lsd.sh` and `smartphone_integrator.json`).

[congobg/MHI2Q_WiFi_CarPlay](https://github.com/congobg/MHI2Q_WiFi_CarPlay) lists wireless Android Auto too, but for
the Qualcomm units (MHI2Q), under PolyForm Noncommercial, which doesn't mix with our GPL-3.0: ideas only, no code.
Its `docs/issue_log.md` is a good list of what goes wrong later (read 2026-12-25): tell the iPhone the running channel, not
one read too early (its finding 27); Android refuses the 64-digit key (B-21, as in our Golf); two phones connecting at once
can crash `btstack` (B-17); a leftover wireless `dio_manager` blocks the next session (B-10); the wireless session needs
its own `mdnsd` start (finding 28); the factory receiver works over Wi-Fi with both its firmwares.

Its successor, [congobg/Audi_WiFi_SmartPhone_AltScreen](https://github.com/congobg/Audi_WiFi_SmartPhone_AltScreen),
covers MHI2 (our kind of unit) as well, with wireless CarPlay **and** Android Auto. Read again 2026-12-25 (v5.8.2, docs and
issues only, packs not opened): the source is **not published**, and `docs/LICENSE` is PolyForm Noncommercial, which doesn't
mix with our GPL-3.0. Ideas only, no code or files from it. Audi only (A3, A4/A5/Q5/Q7, Q2), no VW. What it tells us:

- Android Auto over the car's 2.4 GHz with the cluster map at 1280x720 is used in cars on MHI2 (A3 `P5089`). Its author holds
  the map at 30 frames/s and expects no more from 2.4 GHz; map plus music lags where there is much other Wi-Fi.
- It sets the hotspot to a **20 MHz** channel, and replaces the unit's Wi-Fi driver. Our unit uses 40 MHz; 20 is a choice in our
  menu since 2026-12-25. We keep the factory driver.
- After the first install every phone must forget the car, in Bluetooth **and** in Android Auto, then pair again: phones
  remember the car's old Bluetooth records. A hotspot joined by hand must be forgotten as well.
- Settings worth having for both phones: which phone goes first (default phone only / first / all), cable plugged in during a
  wireless session (move to the cable / stay on Wi-Fi), hide the car's "data service not available" note while only phones
  are on the hotspot, copy logs without private data.
- Still open there: plugging in a cable during wireless Android Auto can end the session (its issue 20). Test ours for it.
- It warns against installing beside other mods (`lsd.sh`, start-up, Wi-Fi driver): never on one unit together with ours.
- Its software Apple identity: not for us. We use the unit's own Apple chip, on units whose CarPlay is already active.

## CarPlay (the next goal after Android Auto)

Owner, 2026-12-24: support wireless CarPlay soon if the Android Auto test works; same features on both where possible.

| Project | Licence | State | Useful for |
|---|---|---|---|
| [tomasz-twardzicki/MHI2-Carplay-Maps](https://github.com/tomasz-twardzicki/MHI2-Carplay-Maps) | GPL-3.0 | wireless releases (v1.6.x, v1.7.0-e) run in a car on `MU1367`, **our firmware** | the closest match. v1.6.x uses closed parts from omonob: check every file's source before using it |
| [chrzanowy/mhi2-wireless-carplay](https://github.com/chrzanowy/mhi2-wireless-carplay) | GPL-3.0 | daily use on `P4512_1` (`MU1161`); its own `MU1367` profile hasn't run in a car, but tomasz-twardzicki's port of the same receiver has (one `K4525` car) | own receiver with full source, one profile folder per firmware. **Our `iap2/` folder is copied from it.** It says `P4521` has the same `btstack` and interface as its `K4525_1` profile. **Chosen for step 2** (why: `PORTING.md`) |
| [devkapa/mib2-wireless-carplay](https://github.com/devkapa/mib2-wireless-carplay) | GPL-3.0 plus an exception for the Helix decoder and the unit's own libraries | runs in one VW, `K4525` (`MU1367`): picture, sound, touch, Siri, wheel keys, song title | a small receiver that hands picture and sound to the **factory** `libairplay.so`; the second choice, and a check on ours |
| [CorsairCat/mhi2-pcm4-carplay-alt-cluster](https://github.com/CorsairCat/mhi2-pcm4-carplay-alt-cluster) | GPL-3.0 | cars on Porsche `K0816`, `P1101`, `P1502`, `P0816`, `K5186_1`; `K5126_1` by cable only | our Porsche trains |
| [elibosley/mib2-carplay-cluster](https://github.com/elibosley/mib2-carplay-cluster) | GPL-3.0 | chrzanowy's receiver ported to `K3342_1` (`MU1427`, 800x480, no AID); reported working in the car 2026-12-20: picture, touch, sound, calls | our `K3342`; which of two iPhones goes first; right-hand drive |
| [emotional-lau/Audi-MHI2-Wireless-CarPlay](https://github.com/emotional-lau/Audi-MHI2-Wireless-CarPlay) | GPL-3.0 | car-tested on Audi `P0916`, 3 h 23 min without a drop | uses the factory CarPlay receiver over the car's hotspot; steps aside for a cable; stays stock when `/dev/ooc/startup` isn't normal |
| [tayler-king/r8-wireless-carplay](https://github.com/tayler-king/r8-wireless-carplay) | GPL-3.0 | runs on Audi R8 `P5099` | hotspot and Bluetooth hand-off |
| [luka-dev/mib2q-carplay-rgi](https://github.com/luka-dev/mib2q-carplay-rgi) | GPL-3.0 | runs on MHI2Q | the protocol stages (other unit type) |
| [chefranov/mhi2-au37x-carplay](https://github.com/chefranov/mhi2-au37x-carplay) | own terms, read first | opt-in beta on Audi A3 and Q2 | ideas for the A3 |
| [omonob/VW-MHI2-Wireless-Carplay-Maps](https://github.com/omonob/VW-MHI2-Wireless-Carplay-Maps) | GPL-3.0 label, no source | public experimental release | its documents only, never its binaries |
| [joeyQuery/MHI2-wirelessCarPlay](https://github.com/joeyQuery/MHI2-wirelessCarPlay) | none | says it doesn't work end to end yet | its notes only: where the factory CarPlay is tied to the cable (`/dev/ipod0`, and `mdnsd` to `carplay0`) |

Which part we take from which project, and in what order: [PARTS.md](PARTS.md).

Read 2026-12-26 (source only, nothing built or run):

- **Firewall: the projects whose rules we read open their own ports.** chrzanowy (TCP 5000, 5001, 6030, 6031, 7001) and devkapa
  (TCP 5100, TCP and UDP 47000-47031) insert pass rules for `uap0` above the factory block line until the next restart;
  luka-dev's profiles do the same on MHI2Q. We change no rule, which is why 43 trains would need a one-port receiver. No project we read has one.
- **chrzanowy's receiver has run in cars on three firmwares:** `P4512_1` (its own), `K4525` (tomasz-twardzicki) and `K3342_1`
  (elibosley, its issue 2). No report on `P4521` itself.
- **devkapa's way fits our trains on paper.** The 19 factory functions we looked for in `libairplay.so` (picture, sound,
  Apple-chip sign-in) are present in the first 49 trains on our card. Present is not the same as working: only `K4525` was tried.
- **Take no code from luka-dev's `wireless/vendor/carplay/sdk/`:** those are Apple's own files under Apple's MFi terms, not GPL
  (its `NOTICE.md` says so). CorsairCat builds on luka-dev, so check each file there too. Software Apple identities: not for us.
- **For tests without a car:** [devkapa/mhi2-emulator](https://github.com/devkapa/mhi2-emulator) (GPL-2.0 or later) runs the unit's
  software from your own firmware with a simulated CarPlay phone. A real iPhone can't connect to it.
- **Outside VW/Audi:** [boa-z/rt-carplay](https://github.com/boa-z/rt-carplay) (GPL-3.0 or later, portable C receiver with a
  simulator) and [aurimelisprojects/nbt-wireless](https://github.com/aurimelisprojects/nbt-wireless) (BMW NBT, own terms, ideas
  only). Useful to compare the protocol; the unit's picture, sound and Bluetooth parts would still have to be ours.
- Problems reported there to test for: Bluetooth trusted list empty after a night (tomasz-twardzicki), hotspot channel moving
  after the start, a tap taken as a long press, about 20 frames/s over Wi-Fi.

What CarPlay shares with Android Auto, so build it once: the Bluetooth wrapper, the hotspot details, the firewall
opening, the list of allowed phones, and the green-menu switches. Only one library can own `btstack`, so both services
go into the same one. What is separate: CarPlay's own Bluetooth handshake with Apple's chip in the unit, and its receiver.

Limits: testing needs someone with an iPhone. Only for units whose own CarPlay is already active: nothing here
unlocks CarPlay.

## Outside VW and Audi (added 2027-01-01)

Read on GitHub only (descriptions, documents, single source files); nothing built or run. "Code" says whether the licence lets us take some,
with credit (rule 11). None of them knows our units; they show how the same problem was solved elsewhere.

**Android Auto**

| Project | Licence, code | What it is | Useful for |
|---|---|---|---|
| [kkrvch/mib-std2-wirelessbridge](https://github.com/kkrvch/mib-std2-wirelessbridge) | MIT, yes | wireless on VW's smaller units (`MST2_`), with the unit's own receiver | the closest relative: the offer over Bluetooth, the cable going first, the original service back when ours stops |
| [CallMeLewis/AA-EntryNav](https://github.com/CallMeLewis/AA-EntryNav) | PolyForm Noncommercial, ideas only | BMW EntryNav2, wireless and cable | next turn in the cluster and head-up display; sound over Wi-Fi with announcements |
| [shihabal3amri/DiAuto](https://github.com/shihabal3amri/DiAuto) | AGPL-3.0, ideas only | receiver for BYD cars | a phone that was connected before the program started; the map coming back after a reconnect |
| [mossyhub/openautolink](https://github.com/mossyhub/openautolink) | GPL-3.0, yes | receiver for GM electric cars, **both systems in one** | ports per car (below), cluster map, which phone goes first, switching phones |
| [nisargjhaveri/WirelessAndroidAutoDongle](https://github.com/nisargjhaveri/WirelessAndroidAutoDongle) | MIT, yes | the well-known Raspberry Pi adapter | the Bluetooth hand-over and its timing with many phones and cars |
| [lachyn/leanlink](https://github.com/lachyn/leanlink) | MIT for its own part | slimmed firmware for cheap adapters | warns that the Android Auto certificate many adapters use ran out on 23 December 2026: ask for the adapter when somebody reports a fault with one |
| [mrmees/open-android-auto](https://github.com/mrmees/open-android-auto) | GPL-3.0, yes | description of the whole protocol, 248 message files | looking up a message before guessing |
| [f1xpl/aasdk](https://github.com/f1xpl/aasdk), [opencardev/crankshaft](https://github.com/opencardev/crankshaft) | GPL-3.0 | the first open receiver, and a Raspberry Pi system with it | how a receiver answers each request |
| [tomasz-grobelny/AACS](https://github.com/tomasz-grobelny/AACS), [mfont-bz17/aa-linux](https://github.com/mfont-bz17/aa-linux) | GPL-3.0 | the **phone's** side on a computer | a test phone without a phone. Keys of others: not for us |
| [xwtk/wireless.projection](https://github.com/xwtk/wireless.projection) | AGPL-3.0, ideas only | switches the factory's own wireless on in Hyundai/Kia Gen5W | how a factory does it |

**CarPlay**

| Project | Licence, code | What it is | Useful for |
|---|---|---|---|
| [f-io/LIVI](https://github.com/f-io/LIVI) | GPL-3.0, yes | receiver for both systems (Linux and others), Rust | the largest of them; the picture's way without copying |
| [OpenMZD/cprxd](https://github.com/OpenMZD/cprxd) | GPL-3.0-or-later, yes | receiver for Mazda units | calls the iPhone itself (`page.rs`) |
| [yuhuan417/wheelplay-go](https://github.com/yuhuan417/wheelplay-go) | GPL-3.0, yes | receiver for Linux, Go | short and easy to read; calls the iPhone itself |
| [NumberOneBot/ChairPlay](https://github.com/NumberOneBot/ChairPlay) | GPL-3.0, yes | receiver for Windows | a receiver to compare with, without a car |
| [NineThree/HeadUnitWireless-CarPlay](https://github.com/NineThree/HeadUnitWireless-CarPlay) | GPL-3.0, yes | receiver for old Android units | weak hardware, like ours |
| [amineross/showcase](https://github.com/amineross/showcase) | GPL-3.0, yes | receiver on a desk | a car screen for demonstrations |
| [niellun/FastCarPlay](https://github.com/niellun/FastCarPlay), [jwinarske/carlinkit-cxx](https://github.com/jwinarske/carlinkit-cxx), [rhysmorgan134/node-CarPlay](https://github.com/rhysmorgan134/node-CarPlay) | GPL-3.0, Apache-2.0, MIT | programs for Carlinkit USB adapters | picture and sound at low cost; the adapter does the sign-in |

Several of them sign in with an Apple certificate the user has to bring, or with one in software. Not for us: we use the unit's own Apple chip (rule 10).

**What they say about two of our faults:**

- **Ports.** Those that name their ports use fixed ones below 49152, each let through the car's firewall. Clashes happen there as well: port 7000 was taken in
  a Cadillac (openautolink #284), and an Android unit says "port in use" (HeadUnitWireless #4). VW/Audi: TCP 5000, 5001, 6000 to 7100 and
  UDP 5001, 6000 to 7071 (chefranov, emotional-lau, the factory's own rules in Porsche and some Audi), TCP 5100 with 47000 to 47031 (devkapa). GM: TCP 5000,
  5001, 6030, 7000, 30515 and UDP 5020, 6000, 6003, 6011 (openautolink, which lets the user choose them because cars differ). Ours was the only one we found with ports
  from 49152 up, which the unit hands out to others: fixed with 7520 to 7527. Some also open UDP 5353 to the unit's own address; two cars found our
  receiver without it, so we don't.
- **Who starts.** An iPhone opens its channel by itself only when it made the Bluetooth connection. Every receiver that comes back without a hand on
  the phone calls it: chrzanowy, CorsairCat, emotional-lau, devkapa, congobg (in the car: called at 41 s, 4 s after the link), cprxd, wheelplay-go, BMW's own. Ours only waited. Now `wcp_call.h`.

### Their faults, and whether we get them (issues read 2027-01-01)

About 1,200 issues in 24 projects, closed ones first; the question and the last answers of some 90. "Ours" was checked in our source, not in a car, unless it says so.

| Fault there | Ours |
|---|---|
| **CarPlay:** doesn't come back after a restart; openautolink counted "asked" as "started" and stopped trying (#258, closed without a proven fix) | had it. Now the car calls, and a try only counts as done when the channel is open |
| **CarPlay:** the iPhone leaves Wi-Fi and comes back, Bluetooth stays: nobody starts it again (LIVI #472) | **had it:** our receiver asked for it, and nothing listened (seen in a `K4525` log). Now it gets a new round. When Bluetooth has gone too it still waits for the phone: dialling it is not built |
| **CarPlay:** comes back although the user ended it (cprxd #1) | limited: one new round a minute, two for each connection. To watch in the test |
| **CarPlay:** the cable plugged in during a wireless session (LIVI #365), or wireless not back after the cable (wirelessbridge #14) | the receiver lets go for the cable and asks for a new round after it; not in a car yet |
| **CarPlay:** drop when the navigation speaks over music: too few UDP ports (openautolink #280) | no: two ports for each of three sounds |
| **CarPlay:** the iPhone picks the car's IPv6 address, which the firewall treats differently (openautolink #284, showcase #28), or the name goes out before the address is there (LIVI #439) | no: we offer only the hotspot's IPv4 address |
| **CarPlay:** iOS 18 ends the session over an entry it didn't ask for (LIVI #484) | we don't send that entry. Ask for the iOS version in every report |
| **CarPlay:** the iPhone has the hotspot's details and doesn't join (openautolink #255, no fix) | can happen. Forget the hotspot on the iPhone once, or join by hand |
| **CarPlay:** short holes in the music: lost packets aren't asked for again (LIVI #467) | **can happen:** our receiver counts and hides them, it never asks. On the list |
| **CarPlay:** stutter at 2.4 GHz while the iPhone's Bluetooth settings are open (cprxd #2, measured) | **likely:** our hotspot is 2.4 GHz too. Leave that page after pairing |
| **CarPlay:** stutter without GPS reception, the iPhone then searches Wi-Fi for its place (cprxd #3) | can happen in garages. The car's own GPS would help: on the list |
| **CarPlay:** music at telephone quality after a short call (LIVI #358) | an iPhone fault, by cable too. Next track cures it |
| **Android Auto:** a second offer during a running session ends it (openautolink #97, LIVI #334) | had it in the Golf, solved 2026-12-24: no offer while it runs |
| **Android Auto:** the phone was on Bluetooth before the service was there, so it never asks (DiAuto #69) | can happen when we start late. In our car logs it came 5 to 20 s after the offer. Bluetooth off and on helps |
| **Android Auto:** the service is gone after the phone was unpaired (DiAuto #77) | no: it stays in `btstack` until the restart |
| **Android Auto:** a VPN on the phone blocks it (WirelessAndroidAutoDongle #28, #300) | **likely:** ask for it in reports; leave Android Auto out of the VPN |
| **Android Auto:** 17.4 closed the way in that apps used (openautolink #66) | no: we use the way of factory units, over Bluetooth |
| **Android Auto:** picture stands still for up to two minutes after a call (openautolink #35) | not seen. Ask when a still picture is reported: was there a call? |
| **Both:** two phones, one takes the other's place (openautolink #256, #259) | the first phone wins; nobody switches by itself |

## Plan for step 2

1. Port the handshake, the hotspot details and the virtual USB device, keeping our cluster map hook.
2. **Install, switch off and remove from the green menu, like step 1** (owner, 2026-12-24): no shell, no editing files
   on a computer. The installer makes the edits itself, checks file system and backup first, and undoes them.
3. Put the wrapper in `/eso/bin/PhoneCustomer/btstack`, as they do, so the factory `btstack` is never replaced.
4. Leave room for CarPlay from the start: one Bluetooth library, one set of switches (Android Auto, CarPlay), each off
   by default.
5. Credit them in the source files and keep GPL-3.0 notices. The hotspot key is never logged.
