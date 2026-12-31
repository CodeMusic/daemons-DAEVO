# DAEVO

*Said DAY-vo. DAEMONS is said DAY-mons.*

DAEVO is the TV experience of [DAEMONS](https://github.com/CodeMusic/DAEMONS): an Apple TV app where your daemons watch
with you.

**Where it stands (31 December 2026): the start.** Nothing is built yet. The design comes first, and every word here is a
draft that tells the idea ahead of what exists.

## What it is to be

- **Company on the couch.** Your daemons watch with you, and take part in what you watch.
- **A player of its own**, for your own media, kept on your hub.
- **What most apps hide**: bit rate, HDR, resolution and colour space, for whatever DAEVO itself is playing. Apple TV lets
  no app see into another, so the readout stops at DAEVO's own player.
- **An index of TV shows.** You rate them, it suggests what to watch next, and your daemons have a say.
- **Your companion and your save**, in step with your other devices.
- **The DAEMICOM as a door in the same app**: the game, on your TV.

## How it fits the house

Each repository is named for the experience that is at home there, and each can carry the other.

| | The DAEMICOM (the game side) | DAEVO (the TV experience) |
|---|---|---|
| **Apple TV**: this repository | a door in the app | at home here |
| **Raspberry Pi 5**: [daemons-DAEMICOM](https://github.com/CodeMusic/daemons-DAEMICOM) | at home there | may be installed beside it |

What the two share is kept in one place: the hub holds your library, the index, your ratings and the suggestions, so they
follow you from one TV to the other.

## Where the rest is

- **The hub's server and the companion** are in [daemons-companion](https://github.com/CodeMusic/daemons-companion).
- **The Raspberry Pi 5 console** is in [daemons-DAEMICOM](https://github.com/CodeMusic/daemons-DAEMICOM).
- **The game, the design and every ticket** are in [DAEMONS](https://github.com/CodeMusic/DAEMONS).

Nothing of Nintendo's is here. You bring your own copy of the game, and DAEMONS is made from it on your own devices.
