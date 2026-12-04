<img src="docs/icon.png" width="96" alt="">

# Combo

All the apps of this repository in one, and eight more: one icon in the menu bar, one window for the settings. Each app can be turned on and off.

| | | |
|---|---|---|
| <img src="../notchplay/docs/icon.png" width="28" alt=""> | [NotchPlay](../notchplay) | the playing song around the notch |
| <img src="../speaktype/docs/icon.png" width="28" alt=""> | [SpeakType](../speaktype) | dictate into any app, ⌃⌥D |
| <img src="../clipshelf/docs/icon.png" width="28" alt=""> | [ClipShelf](../clipshelf) | the last things you copied, ⌃⌥V |
| <img src="../stayup/docs/icon.png" width="28" alt=""> | [StayUp](../stayup) | keep the Mac awake, ⌃⌥S |
| <img src="../grabtext/docs/icon.png" width="28" alt=""> | [GrabText](../grabtext) | copy text from anything on the screen, ⌃⌥G |
| <img src="../huepick/docs/icon.png" width="28" alt=""> | [HuePick](../huepick) | pick a colour and its contrast, ⌃⌥C |
| <img src="../netmeter/docs/icon.png" width="28" alt=""> | [NetMeter](../netmeter) | the network speed in the menu bar |
| <img src="../finetune/docs/icon.png" width="28" alt=""> | [FineTune](../finetune) | settings of macOS that are hard to find |
| | SnapSide | put windows in their place, ⌃⌥ with the arrows and more |
| | JotPad | a note that is always at hand, ⌃⌥N |
| | BreakTime | reminds of breaks, without a sound; off until you turn it on |
| | Looks | 31 ready-made minimal looks, 18 dark and 13 light, of one or two colours for the whole Mac: wallpaper, dark or light mode, accent, Terminal colours, font, cursor and prompt, folders on the desktop, the widgets and Combo itself, with Undo |
| | Widgets | a clock, a calendar, your lessons, your study rounds, a world clock, a note, a countdown, the day, week and year, the battery and the load of the Mac, on the desktop; on one grid in proportion to the screen, lined up where the look puts them; their letters, cards and colours follow the look |
| | StudyPal | a study timer with a little friend on the screen: Pip the sprout, Mochi the cat or Hana, ⌃⌥P; rounds by subject, days in a row, and a focus mode that hides distracting apps |
| | MathPad | a calculator for maths and physics, with the constants of physics, ⌃⌥M |
| | CardBox | cards to learn, which come back after 1, 3, 7 and 16 days, ⌃⌥F; ready-made physics and maths decks |
| | Timetable | your week as a calendar: click a time and write what you do then; the menu and a widget show what is now and next |

```bash
scripts/build.sh combo && open combo/Combo.app        # from the top folder
```

The menu has one line for each kind of app: Study, Typing and Text, Screen and Windows, This Mac. Everything else, and what each app does, is in the settings. The settings can be searched, and one page lists every shortcut and shows two that are the same. The look, the colour and the icon in the menu bar can be changed. The icon is filled while the Mac is kept awake. NetMeter keeps its own place in the menu bar.

Press ⌃⌥K and type a few letters to find anything Combo can do: what the menus of the apps offer, their settings, turning them on and off.
On the first start a welcome asks in three steps for a look, the widgets and the apps; it can be shown again in the settings. Back Up writes
the settings of every app to one file, and Restore brings them back on this or another Mac.

Quit the single apps before you use Combo, or both will answer to the same shortcuts. Combo keeps its own settings, and asks for a permission
when the app that needs it is used. What each app may see and do is in its own README.

The last eight are only in Combo. SnapSide needs the Accessibility permission to move the windows of other apps. JotPad keeps its note in
the settings of Combo, on this Mac and not encrypted. BreakTime looks only at how long nothing was pressed or moved.
MathPad and CardBox keep their history and cards in the settings of Combo, on this Mac. Looks draws its wallpapers itself, for the size
of each screen, and writes them to ~/Library/Application Support/Combo; it changes only settings that System Settings also changes,
keeps how they were, and Undo puts them back. Dark mode goes through System Events, which macOS asks about once. It does not change
the icons of other apps: that would alter their bundles. StudyPal counts the rounds of the day and makes no sound. None of them uses the network. Combo itself asks GitHub once a day for the list of its releases, sending nothing about the Mac, and shows when a newer one is out; this can be turned off in the settings, and it never installs anything by itself.

MIT licensed.
