# macos-custom-apps

Small macOS apps that the system does not come with. Plain Swift, no dependencies, one folder each.

<img src="combo/docs/icon.png" width="28" align="absmiddle" alt=""> **[combo](combo)** · all of them in one app

<img src="notchplay/docs/icon.png" width="28" align="absmiddle" alt=""> **[notchplay](notchplay)** · the playing song around the notch\
<img src="speaktype/docs/icon.png" width="28" align="absmiddle" alt=""> **[speaktype](speaktype)** · dictate into any app, recognised on this Mac\
<img src="clipshelf/docs/icon.png" width="28" align="absmiddle" alt=""> **[clipshelf](clipshelf)** · the last things you copied\
<img src="stayup/docs/icon.png" width="28" align="absmiddle" alt=""> **[stayup](stayup)** · keep the Mac awake for a while\
<img src="grabtext/docs/icon.png" width="28" align="absmiddle" alt=""> **[grabtext](grabtext)** · copy text from anything on the screen\
<img src="huepick/docs/icon.png" width="28" align="absmiddle" alt=""> **[huepick](huepick)** · pick a colour and its contrast\
<img src="netmeter/docs/icon.png" width="28" align="absmiddle" alt=""> **[netmeter](netmeter)** · the network speed in the menu bar\
<img src="finetune/docs/icon.png" width="28" align="absmiddle" alt=""> **[finetune](finetune)** · settings of macOS that are hard to find

The shortcuts and the rest can be changed in the settings of each app. [common](common) holds what they share.

Needs macOS 14. The apps run with the hardened runtime and only the permissions they need, but they are not notarised by Apple, which
needs a paid developer account. So macOS warns about a downloaded DMG: open the app once, then choose **Open Anyway** in System Settings,
Privacy & Security. Compare the SHA-256 of a download with the one in its release.

Or build it on your own Mac, with the Xcode command line tools: an app that was never downloaded gets no warning.

```bash
scripts/install.sh            # Combo; or scripts/install.sh notchplay, and so on
```

With a developer account, `SIGN_ID` and `NOTARY_PROFILE` make `scripts/build.sh` sign and notarise.