# The throwaway test (C-860, step 1)

**Nothing here is kept.** It answers what the design marks TO PROVE: which files come through Apple's own player as what,
on a real Apple TV and a real TV. When it has answered, this folder is deleted.

Where it stands (31 December 2026): the app compiles for Apple TV and the rewrap script runs on a small made-up HDR clip.
**It has not run on an Apple TV yet**, and no real film has been through it.

## Running it

On the Mac that holds the test films (it needs ffmpeg):

```sh
./rewrap.sh "/path/to/film.mkv"          # sound made lossless (flac); or add: copy, eac3
./serve.sh                               # serves them on port 4790 until Ctrl-C
```

Then open `DaevoSpike.xcodeproj` in Xcode, choose your team under Signing, pick the Apple TV and press Run. If the Mac
is not called roverbyteseer, change `SERVER` at the top of `DaevoSpike/App.swift`.

## What to look at

For each film: does it play, does the TV switch to the right mode, and does the TV's own info panel agree with the three
lines the app draws (STREAM, PICTURE, SCREEN)? Write down what each film is and what each line said.

## Known to check first

- The rewrap writes a plain playlist. Apple's player may want a master playlist that names the picture's range before it
  will switch the TV to HDR. If SCREEN never switches, that is the first thing to change.
- Picture subtitles are left out for now.
