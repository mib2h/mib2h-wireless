# CarPlay: the best part from each project

Read 2026-12-26. Built at the desk the same day: chrzanowy's three programs (see Order, 1). Nothing has been in a car. Projects and licences: `REFERENCES.md`.
The copies we read are kept locally in `mibtoolbox/research/wireless-refs/`, never in this repo.

**How to combine them:** one base, with better parts put into it. The projects can't be installed side by side: each
wants to own the Bluetooth program, the hotspot and the picture. Base: chrzanowy's receiver, because it is the only one
of these with full source that others have already moved to a second and third firmware, and that ran in cars there.

| Part | Take from | Why | Trains |
|---|---|---|---|
| Bluetooth service | **ours** (`wcp_bt.c`, `btstacks_auto.h`) | the addresses are already found for all our trains; the others cover one to three firmwares each | 54 |
| Bluetooth talk, Apple chip, Wi-Fi hand-over | chrzanowy `wlcpd` (we have its core in `iap2/`) | checks that the phone joined, sends the start again, waits for a stable channel | 54 |
| Finding the car on Wi-Fi | chrzanowy `wlcp-bonjour` | small, uses the unit's own service | 54 |
| Pairing, encrypted control, session | chrzanowy `airplayd` | most complete: recovery after a drop, cable goes first, refuses reused keys | 54 |
| Picture | chrzanowy `video_nvss.c`; second output after devkapa `media.c` | first talks to the video chip directly, second goes through the factory CarPlay library. `video_sink.h` is made for swapping them | 49 by name |
| Sound, Siri, calls | chrzanowy `audio/`; devkapa's factory sound output as the spare; its `cushion.h` against gaps | same choice as for the picture | 49 by name |
| Prompts over music | chrzanowy (soft ducking) | tried in a car with Waze and Apple Maps | 54 |
| Menu, VW group | chrzanowy `hmi/` | its hook class and both sets of method names cover all our VW, Skoda and SEAT trains | 17 |
| Menu, Audi and Porsche | luka-dev / CorsairCat (`smartphone_integrator` adapter); emotional-lau to compare | chrzanowy's hook class isn't in those trains. Largest open job | 32 |
| Two iPhones | elibosley `port/hmi.py` | the phone in use, or the one with the hands-free link, goes first | 17 |
| Tap taken as a long press; Bluetooth links dropped during a session | tomasz-twardzicki v1.7.1-e as the idea | the receiver source for the tap guard isn't in its public repo: write our own | 54 |
| Turn arrows without a digital cockpit | elibosley | runs on `K3342` | later |
| Cluster map | our own cluster map project; the receiver hands it the picture (`cockpit/`) | already ours | built, no car yet |
| Hotspot channel and 20 MHz | **ours** | already in the menu; devkapa's extra transmit power isn't measured | 54 |
| Install, undo, settings page, checks | **ours** | already there for Android Auto; CarPlay is an equal row | 54 |
| Test phone | chrzanowy `phone_sim.py`, devkapa's simulated phone and emulator | two independent phones catch more than one | desk |

"49 by name": every factory function the part calls is named in that train's factory CarPlay library. That it behaves the
same is only known where a car ran it: `P4512_1`, `K4525`, `K3342_1` for chrzanowy's, `K4525` for devkapa's.

## Factory first

Decided 2026-12-28 (owner): use what the unit already has, and write our own only where it has nothing. Read from 60 firmwares with CarPlay,
nothing here has run in a car. "On all" means the name is there, not yet that it behaves the same.

| Job | What the unit has | Now | Plan |
|---|---|---|---|
| Android Auto | its own program, with an exported `Transport` class on all | used, through a virtual USB phone | feed the stream straight into it; the virtual phone stays as the spare |
| CarPlay receiver | `dio_manager` + `libairplay.so` 210.81 on all, 18 builds; it knows a Wi-Fi interface | our own `airplayd` | compare on all trains, then redirect it if one way fits |
| Start, stop, watchdog, retries | `smartphone_integrator`; its settings file names each program, its folder and its environment | our own supervisor for CarPlay | let it start the wireless one too |
| Telling the menus a phone is there | the interface has `CONNECTIONTYPE_WLAN`; a `FakeConnectDevice` job on all | a hook class, 18 trains | find out whether they work without an address per train |
| Song, calls, position | the iAP2 driver `mm-ipod`; its transports are USB only | our own `wlcpd` | later: an adapter |
| Hotspot, addresses, Bonjour, firewall, Bluetooth, Apple chip, picture, sound | all there | used | keep |
| AAC and Opus sound, ChaCha20, Wi-Fi pairing | no decoder found by name; OpenSSL 1.0.2 (Golf) is too old | our own | keep |

## Left out

- luka-dev's `wireless/vendor/carplay/sdk/` (Apple's files, MFi terms), any software Apple identity, omonob's binaries.
- chefranov (own terms, no derived versions), congobg and nbt-wireless (PolyForm Noncommercial): ideas only.
- Replacing the Wi-Fi driver or patching `btstack` on disk.

## Ports

**Decided 2026-12-28 (owner): the ports are opened by the install and stay open until the uninstall, without a switch.** CarPlay needs
them, so who doesn't want them doesn't install it.

chrzanowy's receiver wants 5 TCP and 8 UDP ports. One set on every train: TCP 7510 control, 7511 events, 7512 picture, 7513 the cockpit's map, 7514 data (song, route);
UDP 7520 keep-alive, 7521 timing, 7522 to 7527 sound. Until test5 the UDP ones were 49153 to 49162, which every car leaves open. But the
unit also hands out numbers from 49152 up to any program: on a `K3342` one of them was taken at most starts, and CarPlay stayed without a
picture (`errno 248`; found and solved by djfanatix, #20).
`card/cp/ports.sh` puts two lines into each of the car's firewall files (`/mnt/system/etc/pf*.conf`). That is how the unit's own features do it,
and they are the same lines everywhere: all 67 firmwares have the same four files and the same single place for it. Nothing uses those numbers.
Android Auto keeps its port. Not done: all connections over one port (new code in the most delicate place).

Sound also needs the menu part: the unit keeps a sound connection silent until its menu software has granted it (`airplayd/IPC.md`,
"Audio source"). So does touch. mDNS uses its own port; a phone found the VW `K4525` that way.

## The car calls the iPhone

`wcp_call.h`, since 2027-01-01, not in a car yet. After a restart the car makes the Bluetooth connection, and then the iPhone waits for the car to
open the iAP2 channel (REFERENCES.md, "Who starts"). In three saved starts with CarPlay our side only offered its services; the iPhone came by itself in one.

- Taken from chrzanowy `bthook/` ("Client open", GPL-3.0-or-later): the question for the iPhone's service, reading the answer, the layouts, what each status means.
- Ours: no phone is stored, each connected one is asked in turn; Android Auto's phone is left alone; the crash mark outlives the start and is a count.
- Five places in `btstack`, found by shape (`tools/make_calls.py`, `btcalls_auto.h`): in 49 of 63 `btstack` files, among them all 19 trains
  with a picture. For `P3659` they are the very addresses chrzanowy found in another firmware of that kind. A `btstack` without an entry works as before: the iPhone starts.
- The receiver's request `/ramdisk/wlcp/bt-reopen` (session ended, or back from the cable) is answered: a new round for a phone that is still connected, with chrzanowy's
  limits (one in 60 s, two for each connection). Not taken: dialling a phone whose Bluetooth has gone ("page"), which is off by default there and has no car behind it.
- Measured by `aabt.log`: when each phone's link came up, who opened the channel and when, and when the iPhone was on Wi-Fi.

## Order

1. **Built 2026-12-26** from a1b9937, unchanged, without network: `airplayd`, `wlcpd`, `wlcp-bonjour` are byte for byte the ones
   chrzanowy publishes. All three accept the settings our `card/cp/start.sh` writes, `airplayd` also with sound switched on.
   Its tests at the desk (Linux container, no network): `wlcpd` 3199 checks, pairing 512, shared code 77, `wlcp-bonjour` 97, the
   Bluetooth library: 0 failed. `airplayd`: 15 suites passed, 2 skipped (they need harbour-sailplay); sound relay 7266 checks passed;
   cluster producer 45 of 46. The two that fail, `test_media` and `test_cluster`, stop at one remark of the strict checker:
   `pairing/src/screen.c:53` copies 0 bytes from an empty pointer. Harmless in practice; worth telling chrzanowy. His unit scripts: 810 checks passed, 70 failed. Part of that is our container (a helper not
   built, no git); the rest is not explained. We use our own scripts, so run his tests on a Mac before taking any script from him.
2. **Done 2026-12-26:** our ports and `.conf` files, `card/cp/start.sh`, and the real `wlcpd` behind our Bluetooth bridge with a made-up
   iPhone (`wcp_receiver_test.sh`): identification, sign-in, hotspot, waits for the receiver, start message; twice in a row.
   The menu part is built and tested for 17 trains and on the card for 10 ([menu/README.md](menu/README.md)). Sound and microphone are on.
3. Add the factory-library output for picture and sound as a second choice, one switch, off.
4. First car: `P4521` with an iPhone. Any of the 10 trains with room for the picture will do.
5. Tap guard, two iPhones, 20 MHz comparison.
6. Audi and Porsche menu part, then their first cars.
