<img src="docs/icon.png" width="96" alt="">

# NotchPlay

Shows the song that is playing around the MacBook notch. Move the pointer there to see the title, the time and the buttons.

![closed](docs/closed.png)

![open](docs/open.png)

Works with Spotify and Apple Music. On a screen without a notch it sits at the top centre.

## Install

Download the DMG from the [releases](https://github.com/TPOALOS/macos-custom-apps/releases), open it and drag NotchPlay to Applications.
Needs macOS 14 and Apple silicon.

The app is not notarised by Apple, so macOS blocks it the first time. Open it once, then choose **Open Anyway** in System Settings,
Privacy & Security. Or build it yourself with the Xcode command line tools:

```bash
scripts/build.sh notchplay && open notchplay/NotchPlay.app        # from the top folder
```

The settings are in the note in the menu bar: size, colour, opening by pointer or click, what happens while paused, which screen and which players.
If the note is hidden, open NotchPlay again.

## Permission

The first time a player runs, macOS asks whether NotchPlay may control it. That is for the cover, the position and the buttons; title and
artist appear without it. It can be changed in System Settings, Privacy & Security, Automation.

## Privacy

NotchPlay listens to the notifications that Spotify and Music send on this Mac and asks them with AppleScript. Spotify covers are loaded from
Spotify's image servers. Nothing else uses the network, and nothing is stored.

## Limits

- Only Spotify and Music. macOS has no public way to see what browsers and other apps play.
- The app is signed for this Mac only (ad hoc), so macOS may ask for the permission again after a rebuild.
- The bars move while music plays; they do not follow the sound.

MIT licensed.
