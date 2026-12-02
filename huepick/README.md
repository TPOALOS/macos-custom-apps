<img src="docs/icon.png" width="96" alt="">

# HuePick

Press ⌃⌥C and click any pixel: its colour is on the clipboard as hex, RGB, HSL or SwiftUI. The menu keeps the last colours and shows the
WCAG contrast of the newest one on white and on black.

```bash
scripts/build.sh huepick && open huepick/HuePick.app        # from the top folder
```

In the settings: the shortcut, how hex is written, how many colours are kept, and the message.

Colours are converted to sRGB; a colour outside of it is cut to the nearest edge. It needs no permission and uses no network.

MIT licensed.
