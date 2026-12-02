# NotchPlay

Shows the song that is playing around the MacBook notch. Move the pointer there to see the title, the time and the buttons.

![closed](docs/closed.png)

![open](docs/open.png)

Works with Spotify and Apple Music. On a screen without a notch it sits at the top centre.

```bash
./build.sh && open NotchPlay.app
```

Needs macOS 14 and the Xcode command line tools. Quit it, or have it open at login, from the note in the menu bar.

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

## Tests

```bash
./test.sh
```

MIT licensed.
