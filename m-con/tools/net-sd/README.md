---
title: SD card contents for node net
generated_by: claude-fable-5-1
---

# tools/net-sd

The files that go on the `net` node's SD card (FAT16 or FAT32, 8.3 names). Copy them with
`just net-sd /run/media/<user>/<card>`; edit `CONFIG.TXT` for your addresses first.

| File | Purpose |
|---|---|
| `INDEX.HTM` | The status page shell. Served for `/`. Loads `STYLE.CSS` and `APP.JS`. |
| `APP.JS` | Fetches `/status.json` every 10 s, renders the tables, plots a day of `/log/YYYYMMDD.CSV` on a canvas. No external libraries, the page is LAN-only. |
| `STYLE.CSS` | Light and dark styling. |
| `CONFIG.TXT` | Run-time configuration: `key=value` lines, read once at boot. See the comments inside. |

The firmware writes `EVENTS.LOG` (one line per state change) and `YYYYMMDD.CSV` (one row a minute) in the
card's root. `docs/runbooks/net-monitor.md` explains the whole node.

generated_by: claude-fable-5-1
