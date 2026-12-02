<img src="docs/icon.png" width="96" alt="">

# GrabText

Press ⌃⌥G and draw a rectangle: the text in it is on the clipboard. For pictures, videos, slides and everything else that cannot be selected.

```bash
scripts/build.sh grabtext && open grabtext/GrabText.app        # from the top folder
```

**Keep Line Breaks** in the menu can be turned off to get one paragraph. In the settings: the shortcut, the language, and fast recognition. Columns next to each other are read across, so grab one at a time.

## Privacy

Needs the Screen Recording permission, and uses it only while you draw the rectangle. The picture is deleted as soon as it has been read, the
text is recognised on this Mac, and nothing is kept. It uses no network.

MIT licensed.
