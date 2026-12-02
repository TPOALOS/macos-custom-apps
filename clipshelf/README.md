<img src="docs/icon.png" width="96" alt="">

# ClipShelf

The last 30 texts you copied, in the menu bar or with ⌃⌥V. Choose one and it is on the clipboard again.

```bash
scripts/build.sh clipshelf && open clipshelf/ClipShelf.app        # from the top folder
```

Hold ⌥ to pin a text and ⇧ to remove it. In the settings: the shortcut, how many texts, how long the lines are, and whether a chosen text is
also pasted, which needs the Accessibility permission.

## Privacy

Kept in memory only: quitting forgets everything. What password managers mark as secret or temporary is not kept, and what was copied before
the start is not read. There is a pause switch. It uses no network. An app that copies a password without marking it looks like any other
text, so pause or clear when in doubt.

MIT licensed.
