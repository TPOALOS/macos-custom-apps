<img src="docs/icon.png" width="96" alt="">

# SpeakType

Press ⌃⌥D, speak, press it again: the text appears where the cursor is.

```bash
scripts/build.sh speaktype && open speaktype/SpeakType.app        # from the top folder
```

The menu lists the languages this Mac can recognise by itself. More can be added in System Settings, Keyboard, Dictation.

## Permissions

Microphone and speech recognition, asked the first time. Accessibility, so that it can paste; without it the text is copied and you press ⌘V.

## Privacy

Speech is recognised on the Mac and never sent to a server; a language that needs a server is not offered. Sound is not written to disk, and
texts are not kept. The text goes through the clipboard, which gets its old content back. Nothing is typed while a password field is active.

## Limits

- A dictation ends after five minutes.
- The recogniser is the one built into macOS, so punctuation and names are as good as it is.
- First version: not yet tried with many microphones, languages and apps.

MIT licensed.
