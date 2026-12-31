# daemons-DAEVO: working agreement

DAEVO's home (the user, 2026-12-31): the TV experience of DAEMONS, at home on Apple TV. Said DAY-vo. Sessions are rooted in
DAEMONS, which links this repository as `daevo/`; its `CLAUDE.md` governs.

- **Design first** (C-860): nothing is written here until the user has seen the design.
- **Decided so far** (the user, 2026-12-31, by multiple choice):
  - **Our own player first.** Apple TV lets no app draw over another or read what it plays, so the daemon on screen and the
    readout (bit rate, HDR, resolution, colour space) cover only what DAEVO plays itself. For other apps it may suggest a
    show and hand over.
  - **Split by platform.** This repository is the Apple TV app and carries both doors: DAEVO, and the DAEMICOM's game side.
    daemons-DAEMICOM is the Raspberry Pi 5 and may carry DAEVO.
  - **What both platforms share is not copied.** The hub holds the library, the index, the ratings and the suggestions; the
    design is one document in DAEMONS; shared code is pinned by tag, as the kit and PRAXIS are.
- **To settle in the design**: how a show is rated, and the game's native core. The phone plays the game in a web view,
  which Apple TV does not have, so that page does not come along.
- **DAEVO takes after no other product's name, marks or look.** Its ratings and its pictures are the house's own.
- Public: nothing personal, no key, nothing of Nintendo's. DAEMONS is said DAY-mons; the frightening word is never written.
- Its tickets are the companion's `C-` ids: C-860 the design, C-772 the companion and the game on Apple TV.
