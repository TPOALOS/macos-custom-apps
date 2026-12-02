<img src="docs/icon.png" width="96" alt="">

# NetMeter

The speed of the network in the menu bar, in a place that never changes its width. The menu shows how much went through since the start.

```bash
scripts/build.sh netmeter && open netmeter/NetMeter.app        # from the top folder
```

In the settings: one line or two, down, up or both, bytes or bits, and how often it is updated.

It reads the counters that macOS keeps for Ethernet and Wi-Fi, so it sees how much is sent but never what. It needs no permission and sends
nothing. A KB is 1000 bytes. Recent versions of macOS round the counters, so very small amounts can show as 0.

MIT licensed.
