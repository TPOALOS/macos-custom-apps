<img src="docs/icon.png" width="96" alt="">

# StayUp

Keeps the Mac awake for 30 minutes, an hour, two hours or until you turn it off. Lives in the menu bar.

```bash
scripts/build.sh stayup && open stayup/StayUp.app        # from the top folder
```

It stops by itself when the battery falls below 20 %, so it cannot empty it. Closing the lid still puts the Mac to sleep. It needs no
permission and uses no network.

MIT licensed.
