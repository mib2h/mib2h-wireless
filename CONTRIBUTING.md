# Rules

Work in your own fork and open the pull request **against `next`**. GitHub suggests `main`, so please change that.
Already working on something for `main`? That's fine, send it there. Everything new is tested on `next`, and the
test builds come from it. It goes to `main` once it has worked in three cars.
Larger changes get a second check before they go in: mortefer checks Craig's,
and Craig checks mortefer's.

## Build and test
`bash build.sh` makes `dist/aabt-step2b.zip` and runs every test (host, address and thread checkers, card tests in
the unit simulator). It needs Docker with two images:
- `mib-unit-sim:3`: built from `tests/unit_sim` when missing.
- `qnx65-armv7-toolchain:8.5`: a QNX 6.5 cross compiler. Not in this repository; it is loaded from
  `$MIB_IMAGE_CACHE` (default `../docker-images`).

`RECEIVER=<folder> bash build.sh` puts CarPlay's receiver on the card too: [menu/README.md](menu/README.md).

With mib-settings beside this folder (or `MSET_REPO` set), the page's index is checked too.

## On the unit
1. Check first, back up, then change. A failed install leaves the unit as it was; uninstalling gives everything back.
2. On after a first install, on every train: Android Auto, CarPlay (on trains with a picture; off on Audi and Porsche until a car has run it, owner 2027-01-02), start by itself, the direct connection and the settings page; who installs this wants it (owner, 2026-12-28). Both wait and the first phone wins: only `first_phone.h` decides that. A later install keeps the choices made. Every feature has a switch, and after three starts that don't last one is left out.
3. One file per train in `card/units/`, from its firmware (`tools/make_units.py`). Any other train only when the unit's own programs pass `wlaa_unit`: the same questions, it only reads, and it is compared with `make_units.py` over every firmware we have (`FIRMWARES=<folder> FW_TOOLS=<folder> bash build.sh`). Any other answer, or a file of another size: change nothing.
   Delphi's units (`MHS2_`) are checked and never installed on, until it is known how to install there and how to get a unit back.
4. The unit's shell is pdksh 5.2.14: `tools/unit_shell_lint.py` and `tools/check_scripts.py` must pass. No
   `printf cmp diff find sort cut stat tr` there. `/tmp` is memory: no folders, no renames.
   A marker others read (`wlaa.phone`, `wcp.active`) is written over in place at a fixed length, never emptied first: an empty one reads as "no phone".
   Never `kill` a shell script that has no `trap ... TERM`: this shell passes the signal to everything that started it
   (measured). Stop scripts with a flag file; compiled programs are fine.
5. Never a fixed card path in a script: the slot differs.
6. Never `uaputl sys_cfg_scan_channels`. No Wi-Fi command over a connection that runs over that Wi-Fi.
   The firewall is changed only by `card/cp/ports.sh`: two marked lines per file, from install to uninstall, never in the running unit.
   A fixed port of ours lies below 49152: from there up the unit hands numbers out itself.
7. Android Auto and CarPlay are equals: a setting works for both where both can do it. Every setting is on the
   settings page and in the green menu, with the docs in the same change.


## Privacy and what stays out
8. The hotspot's name and password are never logged, and shown only on the unit's own screen. No VIN, phone name,
   MAC or serial number in the repository, issues or logs. `status.sh` takes phone names and the hotspot's name and address out of what it copies.
   The only Telegram links in here are the public channel and chat.
9. No firmware files, unit programs or logs from cars. Addresses and sizes as facts are fine.
10. No activation of Android Auto or CarPlay, no activation codes, no software Apple identity.
11. Code only from projects with a licence that fits GPL-3.0, credited in the file and in `REFERENCES.md`.

## Checks
12. `sh tests/guards.sh` (rules, three script linters, their own tests) and `tools/exe_check.py` (every compiled
    program: right processor and loader, only libraries and names the units have, no stray exports, no private path)
    run in every build; GitHub runs the guards and the host tests on each pull request. `tools/unit_shell_lint.py`
    and `tools/check_scripts.py` are the same file in mib-cluster-map, mib-settings and here: change all three.
    `scripts/lsd_jar.sh`, `scripts/safety_net.sh` and their tests are the same file in mib-cluster-map and here.
13. `lsd.sh` starts the unit's screen. Only `scripts/lsd_jar.sh` may change it. The safety net goes in wherever it fits (rule 15);
    a jar (`card/cp/menu.sh`) only on trains whose `card/units/` file has `CP_MENU` and `LSD_SIZE`. Taking either out must give
    the file back byte for byte. `scripts/menu_part.sh` (`CP_MENU=own`, Audi and Porsche) adds one marked line for each start of the menu and nothing
    else. The factory's list of menu parts is never changed: ours is a copy with one name more, and without it that line does nothing.
    What runs in the menu software looks for a phone at most every 2 seconds.
14. The settings page comes from mib2h-settings: only the builds in `page/PINS` go on a card (`PAGES=<folder> bash build.sh`), none of them in this repository. Its own
    installer checks and writes. A page from another card is never changed or removed, and ours stays while another mod uses it.
15. Nothing goes into the menu software without the safety net (`scripts/safety_net.sh`): in `install.sh` it comes before the first
    part, in `uninstall.sh` it goes after the last one, and where it doesn't fit or can't write its marks nothing is added. When
    the menu does not come up, or the unit restarts itself soon after, the next start leaves out every added part, whoever added
    it. What the car does by itself (switching off early, an update) is no failed start, and a restart by hand with the menu up counts half: a false alarm is a fault too. Installing or
    switching on a part makes it watch the next three starts. Switching the parts on again has to work without the card. The words it looks for in the
    unit's log, its times and its lines in `lsd.sh` come from firmware and car logs: change one only with
    `tests/safety_net_test.sh` run over the real start scripts. It is the same file in mib-cluster-map and here.
16. The car opens a channel on a phone only where all five places in `btstack` are known (`btcalls_auto.h`, written by `tools/make_calls.py`), only the
    channel the phone names, one try at a time, at most three for a connection, and never while another link is being set up. The phone's own opening wins. Two calls in a row that end with `btstack` stop it.

Every new rule or guard goes in here as well, and in the pull request template.
