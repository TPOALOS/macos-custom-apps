<img src="docs/icon.png" width="96" alt="">

# Combo

All the apps of this repository in one: one icon in the menu bar, one window for the settings. Each app can be turned on and off.

| | | |
|---|---|---|
| <img src="../notchplay/docs/icon.png" width="28" alt=""> | [NotchPlay](../notchplay) | the playing song around the notch |
| <img src="../speaktype/docs/icon.png" width="28" alt=""> | [SpeakType](../speaktype) | dictate into any app, ⌃⌥D |
| <img src="../clipshelf/docs/icon.png" width="28" alt=""> | [ClipShelf](../clipshelf) | the last things you copied, ⌃⌥V |
| <img src="../stayup/docs/icon.png" width="28" alt=""> | [StayUp](../stayup) | keep the Mac awake, ⌃⌥S |
| <img src="../grabtext/docs/icon.png" width="28" alt=""> | [GrabText](../grabtext) | copy text from anything on the screen, ⌃⌥G |
| <img src="../huepick/docs/icon.png" width="28" alt=""> | [HuePick](../huepick) | pick a colour and its contrast, ⌃⌥C |
| <img src="../netmeter/docs/icon.png" width="28" alt=""> | [NetMeter](../netmeter) | the network speed in the menu bar |

```bash
scripts/build.sh combo && open combo/Combo.app        # from the top folder
```

The middle of the comb in the menu bar is filled while the Mac is kept awake. NetMeter keeps its own place in the menu bar.

Quit the single apps before you use Combo, or both will answer to the same shortcuts. Combo keeps its own settings, and asks for a permission
when the app that needs it is used. What each app may see and do is in its own README.

MIT licensed.
