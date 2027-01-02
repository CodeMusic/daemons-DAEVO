<img src="art/logo.svg" alt="DAEVO's mark: three daemons on a sofa under a screen" width="120" align="right">

# DAEVO

*Said DAY-vo. DAEMONS is said DAY-mons.*

DAEVO is the TV experience of [DAEMONS](https://github.com/CodeMusic/DAEMONS): an Apple TV app where your daemons watch
with you.

**Where it stands (2 January 2027): playing a film is built and unit tested, and has not yet been run on a real Apple TV.**
The app pairs with a hub, shows the daemons on the sofa and who is watching, and lists the library. A film in a format
Apple's player opens as it is (MP4 or MOV with H.264 or HEVC) is to play straight from the machine that holds it, with THE
READOUT in the player's info panel: STREAM from what the player reports, and FILE. It is to start again where it was stopped
on that TV. Any other film says why it cannot be played yet. When the machine that holds a film is busy, DAEVO asks again for a
few seconds; when a film cannot be opened, it says why and offers to try again. Every word on screen is a draft.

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

## Running it in the simulator

You need a Mac with Xcode and a tvOS simulator, and a hub to talk to: the server in
[daemons-companion](https://github.com/CodeMusic/daemons-companion), running on the same Mac.

```sh
swift test --package-path DaevoCore
xcodebuild -project Daevo.xcodeproj -scheme Daevo \
  -destination 'platform=tvOS Simulator,name=Apple TV 4K (4th generation)' \
  -derivedDataPath build/dd build
xcrun simctl install booted build/dd/Build/Products/Debug-appletvsimulator/Daevo.app
xcrun simctl launch booted ca.codemusic.daevo
```

Then, in the app:

1. Show a pairing code on the hub's own screen. The hub gives a code only to the machine it runs on.
2. Type the hub's address (for a hub on the same Mac, `127.0.0.1` and its port) and the six figures, then **Pair this TV**.
3. The sofa opens with nobody on it and nobody named. The companion app has no screen for this yet. Today a daemon is
   brought to a TV, and people are named, through the hub's routes described in `docs/DAEVO.md` in
   [daemons-companion](https://github.com/CodeMusic/daemons-companion).

The build is signed to run locally and needs no developer team. For a real Apple TV or TestFlight, put your team in `Daevo/Local.xcconfig`
(`DEVELOPMENT_TEAM = ...`), which git does not keep. The TV keeps its key in the Keychain, so it pairs once.

To play a film, the machine that holds it must be offering its folder to the hub, and this TV must be able to reach that
machine: the hub hands out a ticket and never carries the video.

**What is not here yet:** MKV and the other formats Apple's player does not open, the readout's SCREEN row, ratings, and the
DAEMICOM's door.

## Where the rest is

- **The app** is `Daevo/` (the screens) and `DaevoCore/` (what they are made of: the hub's client, the readout, the
  screens' state), which is tested without a simulator.
- **The mark** is `art/logo.svg`. The app's icon and Top Shelf picture are drawn from the same shapes by
  `python3 art/make_icon.py` (it needs Pillow), which writes `Daevo/Assets.xcassets`. In the mark the name is written
  DaeVo; in prose it is DAEVO.
- **The hub's server and the companion** are in [daemons-companion](https://github.com/CodeMusic/daemons-companion).
- **The Raspberry Pi 5 console** is in [daemons-DAEMICOM](https://github.com/CodeMusic/daemons-DAEMICOM).
- **The game, the design and every ticket** are in [DAEMONS](https://github.com/CodeMusic/DAEMONS).

Nothing of Nintendo's is here. You bring your own copy of the game, and DAEMONS is made from it on your own devices.
