# Our own part of the unit's menu (Audi, Porsche)

Wireless CarPlay needs somebody inside the unit's menu software who says "an iPhone is here", opens the CarPlay screen, and passes on the knob and the
requests for sound. On VW, Skoda and SEAT that is chrzanowy's part (`menu/`), which replaces a class of the menu. Here nothing is replaced: the menu
starts its own parts from a list, and ours is one name more on a copy of that list.

| File | What it does |
|---|---|
| `src/org/mib2h/part/Part.java` | started by the menu, last of all; looks every 2 seconds |
| `src/com/wlcp/hmi/MenuSi.java` | the phone list: stands in front of the unit's own, adds our iPhone, passes everything else on |
| `src/com/wlcp/hmi/MenuCp.java` | the CarPlay service the menu talks to while our iPhone is the one connected |
| `change.py` | takes the logic of [chrzanowy/mhi2-wireless-carplay](https://github.com/chrzanowy/mhi2-wireless-carplay) (`hmi/`, GPL-3.0-or-later, commit `a1b9937`): sessions, screen, sound, keys. Each change is checked |
| `build.sh` | one build for all menus; no class of the firmware goes in, and the result is never in git. Put it at `build/menu/own.jar` for a card |
| `../scripts/menu_part.sh` | puts it in and takes it out (`card/cp/menu.sh` calls it when `CP_MENU=own`) |

What a unit's own menu does, read from its software:

- The phone's picture is window 59. It is in the menu's own phone screen on all of them, so the receiver only draws (`video_dmdt = no`), and the menu shows and hides it.
- Size and place: `OWN` in `tools/make_units.py`. The A6/A7 menu also says its size when CarPlay starts, the A3 says 0.
- Four older menus (`K2569`, `K2570`, `K2588`, `K2589`) have no size in that message: `change.py` catches that.
- Every call the part makes was looked up in the menu software of 36 of the 37 trains (`K3344` is the same firmware as `K3346`). The only ones missing in older
  menus are two about App-Connect, which those menus never ask for themselves.

Tried in an emulated A3 `P5089` and A6/A7 `K3663` with a made-up iPhone: the question, the CarPlay screen, BACK, MENU. On the A3 also the phone leaving and coming
back. **Not tried: a real iPhone, its picture, sound, calls and Siri, and any car.**

Logs: `/tmp/mib2h-part.log` (this part, 32 KB at most), `/mnt/ota/aabt/menu/hmi.log` (chrzanowy's logic).
