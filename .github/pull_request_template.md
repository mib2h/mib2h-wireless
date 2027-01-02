<!-- Please open it against next, not main: main only gets what has worked in cars.
Already started on it for main? That's fine, leave it there. -->

**What it does, and for which trains:**

**Tested on:** firmware train (`MHI2_...`), phone, what you did in the car, and the log lines that show it (no names, numbers, addresses).

**Checklist** ([rules](../blob/main/CONTRIBUTING.md)):
- [ ] Checks and backup come before any write; uninstalling gives everything back (rule 1)
- [ ] On after a first install, with a switch (CarPlay on Audi and Porsche: off until a car has run it); a later install keeps the choice; after three starts that don't last one is left out (rule 2)
- [ ] Other trains, files of another size, and Delphi units (`MHS2_`): nothing is changed (rule 3)
- [ ] No fixed card path, no firewall change, no Wi-Fi command over its own connection (rules 5, 6)
- [ ] `lsd.sh` is changed by `scripts/lsd_jar.sh` only, a jar only on known trains, and it comes back byte for byte (rule 13)
- [ ] Nothing goes into the menu software without the safety net; it goes in first and out last (rule 15)
- [ ] The car calls a phone only where `btstack` is known, and the phone's own opening wins (rule 16)
- [ ] The settings page only from `page/PINS`; a page from another card stays (rule 14)
- [ ] Android Auto and CarPlay alike; on the settings page and in the green menu; docs in the same change (rule 7)
- [ ] The hotspot's name and password, and phone names, are in no log; every log has a cap (rule 8)
- [ ] No firmware files, unit programs, car logs, or activation of features (rules 9, 10)
- [ ] Borrowed code: licence fits GPL-3.0, credited in the file and in `REFERENCES.md` (rule 11)
- [ ] `bash build.sh` passes, or at least `sh tests/guards.sh`
