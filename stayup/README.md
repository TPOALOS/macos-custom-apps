<img src="docs/icon.png" width="96" alt="">

# StayUp

Keeps the Mac awake for a while or until you turn it off, from the menu bar or with ⌃⌥S.

```bash
scripts/build.sh stayup && open stayup/StayUp.app        # from the top folder
```

In the settings: the times in the menu, the icon, the time that is left, and a click that turns it on and off.

It stops by itself when the battery falls below 20 %, or another limit, so it cannot empty it. Closing the lid still puts the Mac to sleep. It needs no
permission and uses no network.

MIT licensed.
