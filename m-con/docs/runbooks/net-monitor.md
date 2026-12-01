---
title: The net node as the LAN observability node
generated_by: claude-fable-5-1
---

# net-monitor: the `net` node as the LAN observability node

Node `net` is an Arduino Uno with the Seeed Ethernet Shield (W5100) and a Seeed SD Card Shield V3.x. It
serves a read-only status page to the local network, receives one-line heartbeats from the family's hosts,
probes services, keeps a passive inventory of the hosts it hears on the wire, logs to the card and shows
the nexus clock. Decision MC-44; design and limits in `docs/notes/2026-10-28-net-observability-options.md`.

## Hardware: two modifications before the shields stack

Both facts come from the shields' own Eagle schematics (`reference/vendor-boards/seeed-*/CONTEXT.md`).

| Problem | Why | Fix |
|---|---|---|
| Both shields select on D10 | The SD shield's card CS is hard-wired to D10 through a divider; the W5100 is also on D10. | Cut the SD shield's CS trace at the D10 header pin and wire the divider's input to **D4**. The firmware's `PIN_SD_CS` is 4. |
| The W5100 drives MISO even when deselected | WIZnet SPI application note p.3. The Seeed shield has no buffer and ties the chip's SEN pin high. | Either (a) a tri-state buffer (74LVC1G125) in the W5100's MISO path enabled by D10 low, as the Arduino Ethernet Shield rev 3 does, or (b) a wire from a spare Uno pin to the shield's `JP1` SEN pad and `PIN_W5100_SEN` set to that pin: the firmware pulls SEN low while the card or the nexus talks. Without one of these the SD card and the nexus link misread. |

Check the modifications before trusting any SPI result: `just ino-flash pinload /dev/ttyACM1` then
`just net-console`. The sketch sets D2 to D13 to `INPUT_PULLUP` and reads them; a pin that carries one of the
SD shield's dividers (about 5.1 k to ground) reads `LOW (loaded)`, a free pin reads `high`. Expected after the
CS move: D4, D11, D13 loaded and D10 free. Unmodified: D10, D11, D13 loaded and D4 free, and then net-monitor
reports both `sd: none` and `eth: down`, because every W5100 transaction also selects the card
(`lab/2026-10-28-net-sd-shield-stack/`). The sketch also prints D12 idle with every select high: `0` means the
W5100 is holding MISO, so the second modification is still missing. Reflash net-monitor afterwards.

The nexus SPI link on D9 shares the same MISO wire and has the same problem. Its RTL (`net_link.v`) assumed an
open-drain MISO; that only holds once the W5100 is off the line.

Also to check on the bench: the shield's silk says V1.0 or V1.1 (only V1.0 is documented), and whether the
`INT1`/`INT2` solder pads are bridged (bridged `INT1` makes D3 reset the whole board).

Pins: D10 W5100, D9 nexus, D4 SD, D8 alarm LED, D5 buzzer, D11 to D13 SPI, D0/D1 console. D6/D7 stay reserved
for the nexus UART (MC-24). D2, D3 and A0 to A5 are free.

## Firmware

`firmware/arduino/net-monitor/`. Arduino C++ (MC-21) with the Ethernet 2.0.2 library used only for its W5100
driver and the SD 1.3.0 library; sockets are driven directly through `sock.h` because the library's client and
server classes do not fit. Four W5100 sockets, fixed: 0 inventory (MAC-raw), 1 HTTP, 2 heartbeat UDP, 3 transient
(probes, NTP, Wake-on-LAN).

| Recipe | Does |
|---|---|
| `just net-build` | Compiles and prints flash and SRAM use. The default build is about 29.5 KB of 32 KB and 1.5 KB of 2 KB. |
| `just net-flash` | Compiles and flashes the Uno at `NET_PORT`. |
| `just net-console` | The node's console at 115200: boot report, every request, every event. |
| `just net-sd <mount>` | Copies the page files and a sample `CONFIG.TXT` to a mounted card. |
| `just net-heartbeat [ip]` | Sends one heartbeat from this machine. |
| `just net-status [ip]` | Fetches `/status.json` and `/metrics`. |

Feature flags in `config.h` (`FEAT_SD`, `FEAT_HEARTBEAT`, `FEAT_PROBES`, `FEAT_INVENTORY`, `FEAT_NEXUS`,
`FEAT_NTP`, `FEAT_ALARM`, `FEAT_DHCP`, `FEAT_WOL`) can be overridden: `just net-build "-DFEAT_INVENTORY=0"`.
Everything is on by default except `FEAT_DHCP` (does not fit beside everything else; a monitor wants a fixed
address anyway) and `FEAT_WOL` (a control action, see below). The build passes 16-byte serial buffers to free SRAM.

## Endpoints

| Path | Returns |
|---|---|
| `/` | `INDEX.HTM` from the card; a one-line page with links when there is no card. |
| `/status.json` | Board metrics, addressing, nexus RTC, heartbeats, probes, inventory counters and hosts. |
| `/metrics` | Prometheus text format: `mcon_net_*`, per-host heartbeat age, per-target probe state and RTT. |
| `/events` | `EVENTS.LOG`: one line per state change with a UTC timestamp (or `+Ns` before NTP). |
| `/log/YYYYMMDD.CSV` | One row a minute: unix, utc, free_ram, vcc_mv, temp_c, hb_down, probe_down, inv_hosts, inv_frames. |
| `/<FILE>` | Any 8.3 file in the card's root (`CONFIG.TXT`, `APP.JS`, ...). |
| `POST /wol?mac=<12 hex>&t=<token>` | Wake-on-LAN magic packet. Only with `FEAT_WOL=1` and a non-empty `wol=` token in `CONFIG.TXT`. |

The page (`tools/net-sd/INDEX.HTM`, `APP.JS`, `STYLE.CSS`) polls `/status.json` every 10 s and plots the day's
CSV on a canvas. No external resources: the node is LAN-only.

## The card

FAT16 or FAT32, 8.3 names. `CONFIG.TXT` is read once at boot: `ip`, `gw`, `mask`, `dns`, `ntp`, `hbport`,
`stale`, `alarm`, `tempcal` (raw ADC at 0 C, default 324), `wol`, and up to four `probe=<name> <ip> <port>` lines (`0.0.0.0` means the gateway). Without
a card the node uses `DEFAULT_IP` from `config.h` and probes nothing. The firmware writes `EVENTS.LOG` and
`YYYYMMDD.CSV` in the root.

## Heartbeats

`tools/mcon-heartbeat.sh` sends one UDP line a minute: `host=<name> up=<d>d ld=<load> m=<mem %> d=<disk %> [g=<gpu %>]
[ol=ok|down]`, short because the node keeps 35 characters after the name. `tools/mcon-heartbeat/` has a systemd service and timer and a NixOS module for m-sys. The
node keeps the last line per host and marks a host down after `stale` seconds (default 180), with an event, a
page banner, the LED on D8 and a beep on D5. Four hosts fit; `HB_MAX` in `config.h`.

## What the node can and cannot see

A switch port receives broadcasts, multicasts and its own frames, nothing else. The inventory therefore sees
every host that ARPs, joins by DHCP (with its hostname) or announces over mDNS, and nothing about traffic between
other machines. Link state is not readable on a W5100 (no PHY register). The chip temperature is the ATmega328P's
internal sensor, ±10 °C uncalibrated (datasheet 28.8); the 1.1 V reference needs about 25 ms to settle through the
Uno's AREF capacitor before the reading means anything. The Uno R3's bootloader clears MCUSR, so the reset cause
reads "unknown" there; a newer optiboot passes it.

## Nexus link (net_link v2)

Register map in `fpga/rtl/net_link.v`: the Uno writes its flags, IP and request count (0x01 to 0x07) once a
minute, reads the nexus RTC fields (0x10 to 0x17) for the page, and after each NTP sync writes the time into
0x20 to 0x25 with a strobe at 0x26; `ds3231_rw.v` then loads the DS3231. Simulated (`just fpga-sim net_link`,
`fram_demo`), not yet on silicon: the live top needs rebuilding and the bus problem above fixing first.

## Bring-up order

1. Flash with no shields: `just net-flash`, `just net-console` shows `eth: down`, `sd: none`. Done 2026-10-28.
2. Ethernet shield alone: `eth: static 192.168.1.250`, `curl http://192.168.1.250/status.json`.
3. SD shield with the CS moved to D4 and the MISO fix in place: `sd: ok`, `CONFIG.TXT` honoured, `/events` grows.
4. Heartbeats from one host, then every host; probes from `CONFIG.TXT`; watch `/metrics` from m-flow.
5. Nexus: rebuild `fram_demo` (or the live top) with net_link v2, confirm the RTC line on the page.

## Security

Read-only, no authentication, no TLS, LAN only. Do not port-forward to it. Wake-on-LAN stays compiled out
until the owner decides otherwise (candidate decision in the options note).

generated_by: claude-fable-5-1
