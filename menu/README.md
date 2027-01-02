# CarPlay's receiver and its menu part

The picture test of wireless CarPlay uses four pieces of
[chrzanowy/mhi2-wireless-carplay](https://github.com/chrzanowy/mhi2-wireless-carplay) (GPL-3.0-or-later), commit `a1b9937`:
three programs, unchanged but for the cockpit part of `airplayd`, and `hmi/`, the part inside the unit's menu software. None of them is in this repository, because
the menu part contains one patched class of the unit's software, and programs don't belong in git (rule 9).

## Building a card with them

1. Build `airplayd`, `wlcpd` and `wlcp-bonjour` with the scripts of that project, `airplayd` with
   `bash cockpit/build.sh <clone> <new folder> [folder with the three source archives]`. Put them in one folder with a folder `LICENSES`.
   `menu/receiver.sha256` says which builds we use: the other two are byte for byte the ones chrzanowy publishes.
2. The menu part, tested for each train in `menu/trains.json`:
   `CHRZ=... EXT=... ASM_DIR=... bash menu/build.sh <list>` (see the script's first lines). The list names a converted
   `lsd.jar` per train, which you make from your own unit's or firmware's `lsd.jxe`.
3. `RECEIVER=<folder of step 1> bash build.sh` makes `dist/mib2h-wireless-carplay-test.zip`.

## Which trains

`menu/trains.json`: the replaced class (`HsmTarget`) and the 20 classes it relies on, compared in all 17 VW, Skoda and SEAT trains we had then. `K4525`
has the same `lsd.jxe` as P4521, and `P4512` is the firmware chrzanowy wrote it for; its build is the same `eu` one (2026-12-29). `P4708`: all
203 CarPlay and phone classes are the ones of `P4709` (2027-01-01).

| Build | Trains | On the card |
|---|---|---|
| `eu` | P4521, K4525, P4512, P4518, P4526, K4522, P4193, P4517, P4708, P4709, P0841, P1102 | yes |
| `us` | P3659 | yes |
| `old` | P0627, P3301, P3302, K3332, K3333, K3342, K3343 | yes |

Audi and Porsche have another CarPlay class. Their menu part is in [`part/`](../part/README.md) and replaces no class at all.

## What we change (`menu/change.py`)

- Its files are in `/mnt/ota/aabt/menu`, so our uninstall removes them.
- Without a phone it looks for one every 2 seconds instead of every half second.
- The build reads its values from `menu/trains.json`.

On the unit, `card/cp/menu.sh` puts it in when CarPlay is switched on and takes it out when it is switched off. If the class in
the car is not the expected one, the part switches itself off. For the first tests four of its extras stay off (files in
that folder): `BT_DELETE_WATCH_OFF`, `BT_PRIO_OFF` and `SI_SEED_OFF` (it changes no list of phones), and
`HMI_APP_DISABLED` (its own settings screen).

## Tests

- `menu/build.sh` runs chrzanowy's own tests of the part for every train.
- `wcp_receiver_test.sh`: the real `wlcpd` behind our Bluetooth bridge, with our settings and a made-up iPhone. Needs a Linux
  container without network and a copy of that project.
- `card_test.sh carplay`: putting it in, taking it out, and every refusal, in the unit simulator.
