<img src="docs/icon.png" width="96" alt="">

# SpeakType

Press ⌃⌥D, speak, press it again: the text appears where the cursor is. Or hold it down while you speak.

```bash
scripts/build.sh speaktype && open speaktype/SpeakType.app        # from the top folder
```

The menu lists the languages this Mac can recognise by itself. More can be added in System Settings, Keyboard, Dictation. In the settings: the
shortcut, typing or only copying, punctuation, the first letter, a space at the end, and where the words are shown.

## Permissions

Microphone and speech recognition, asked the first time. Accessibility, so that it can paste; without it the text is copied and you press ⌘V.

## Privacy

Speech is recognised on the Mac and never sent to a server; a language that needs a server is not offered. Sound is not written to disk, and
texts are not kept. The text goes through the clipboard, which gets its old content back. Nothing is typed while a password field is active.

## Limits

- A dictation ends by itself, after five minutes unless you choose another time, and when the microphone changes.
- The recogniser is the one built into macOS, so punctuation and names are as good as it is.
- Not yet tried with many microphones, languages and apps.

MIT licensed.
