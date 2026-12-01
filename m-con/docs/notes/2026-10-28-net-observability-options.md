---
title: net as the LAN observability node: options
status: proposal for discussion, 2026-10-28 (America/New_York)
generated_by: claude-fable-5-1
---

# `net` as the LAN observability node: options

The owner wants the Uno with the Seeed Ethernet Shield V1.1 to host a page on the local network that shows
the state of every system and as much network information as the board can see, with a Seeed SD Card
Shield V3.1 stacked on for storage. This note sets out what the board can and cannot do, a menu of things
to build, and a recommended order. Nothing here is decided; the candidate decisions are listed at the end.

## What exists today

| Piece | State | Where |
|---|---|---|
| `net-gateway` sketch | DHCP, a small status page on port 80 (IP, uptime, request count), status pushed to the Mojo nexus over SPI on D9. Verified on hardware 2026-09-27 (MC-21); the D9 nexus link is in the uncommitted working tree. | `firmware/arduino/net-gateway/net-gateway.ino` |
| Ethernet shield | WIZnet W5100 on SPI, chip select D10, D11 to D13 the bus (MC-17). No SD slot, so D4 is free. | `docs/decisions.md` MC-17, `reference/vendor-boards/arduino-uno/CONTEXT.md` |
| Build and flash | `just ino-build <sketch>` and `just ino-flash <sketch> [port]` with arduino-cli and avrdude. | `justfile` |
| Host-side control | `actl` gives a host full control of an Uno over USB (MC-43). Useful for bench tests of the shields, not for the deployed node. | `firmware/arduino/actl/` |
| Reference | ATmega328P datasheet and Uno schematic are in `reference/`. The W5100 datasheet and the Seeed shield pages are indexed as "to fetch" and are not there yet. The SD Card Shield V3.1 is not indexed at all. | `reference/README.md` |

## Hard limits to design around

| Limit | Value | Consequence |
|---|---|---|
| ATmega328P memory | 32 KB flash, 2 KB SRAM, 1 KB EEPROM (`reference/datasheets/atmega328p/CONTEXT.md`) | The Ethernet library alone takes roughly a third of the flash; Ethernet plus SD plus FAT roughly three quarters, and about half the SRAM. These are estimates from the stock library examples. `just ino-build` prints the real numbers and is the only figure to trust. No `String`, all text in `F()`, fixed-size tables. |
| W5100 sockets | Four hardware sockets (W5100 public documentation; the datasheet is still to fetch) | One socket listens for HTTP, one is a UDP receiver, one does probes, DNS and NTP, and one may run the raw sniffer. That is all four, so every feature below has to fit that budget. |
| W5100 link status | The Arduino library returns `Unknown` for link state on the W5100; the current sketch already notes this. | "Link up" cannot be shown. "Have a lease and the gateway answers" stands in for it. |
| A switch port sees little | On a switched LAN a port receives only frames to its own MAC, broadcasts, multicasts and flooded unknown unicasts. | "Everything it can see" is broadcast and multicast traffic: ARP, DHCP, mDNS, SSDP, NetBIOS, LLMNR. That is enough for a passive host inventory, not for traffic accounting between other machines. Traffic metrics for other hosts come only from the hosts themselves or from a managed switch. |
| One hardware UART | D0/D1 are the USB console and bootloader. | No serial-console-over-Ethernet gateway from this board. |
| No TLS, no authentication | The W5100 and 2 KB of RAM rule both out. | The page is read-only and LAN-only, which matches the owner's "only through the switch". Any control action is a separate decision and needs a guard (see option F). |
| Shared SPI bus | W5100 on D10, the nexus FPGA on D9, the SD card on its own select (pin to confirm from the Seeed SD Card Shield V3.1 page, not yet in `reference/`). | Early Arduino Ethernet shields did not tri-state MISO when deselected and needed a buffer before an SD card worked on the same bus. Whether the Seeed V1.1 board does this correctly is to confirm from its schematic, and on the bench: initialise the SD card with the Ethernet shield present before building anything on it. |

Design position that follows from the table: the Uno is an independent, always-on exporter and
passive observer, not a collector. Hosts push their status to it in a one-line format; the browser does
the rendering and charting from files the Uno streams off the SD card; anything that needs to parse JSON
or hold more than about a kilobyte of state runs on a host (m-flow or m-desk) and scrapes the Uno
instead. Its value is being the thing that still answers when the Linux machines do not.

## The menu

Each option names what it shows, what it costs, and what it depends on. Costs are rough; measure with
`just ino-build`.

### A. The page, with the board's own metrics (the floor)

What it shows: IP, subnet, gateway and DNS server from DHCP; lease age; uptime; requests served; free
SRAM; reset cause from `MCUSR` (power-on, brown-out, watchdog, external); supply voltage from the
internal bandgap reference and chip temperature from the internal sensor (both to cite from the
ATmega328P datasheet ADC chapter before use); W5100 presence; last NTP sync and the time.
Also a `/metrics` endpoint in Prometheus text format, so m-flow can scrape the node with stock tools,
and `/status.json` for scripts.

Cost: fits in the current sketch with room to spare. Depends on nothing new.

### B. Storage on the SD card

| Feature | What it gives |
|---|---|
| Static site from the card | The HTML, CSS and a small charting script live on the card, not in flash. The Uno streams bytes; the browser renders. The page can be big and can change without reflashing. No CDN, since the page is LAN-only: the script is a file on the card. |
| Config file on the card | Static IP or DHCP, host list to probe, thresholds, push-protocol port. Reconfigure by editing a file. |
| CSV time series | One file per day, one row per sample (time, free RAM, probe results, heartbeat ages). Served as `/log/2026-10-28.csv`; the browser-side script plots it. |
| Event log | Host up and down transitions, DHCP joins, resets, with a timestamp from NTP or the nexus RTC. The thing to read after a bad night. |

Cost: the SD and FAT libraries are the single largest addition (about 512 bytes of SRAM for the block
buffer plus FAT state, and roughly 10 KB of flash). Depends on the SD shield's chip-select pin and the
bus-sharing check above. Card wear is not a concern at one row a minute.

### C. Active probes of the family's machines

TCP connects to known ports (ssh on m-edge, m-desk, m-flow, m-admin; Ollama on m-edge and m-desk;
whatever m-flow exposes), measured as reachable or not and round-trip time in milliseconds. HTTP GET of a
health URL, judged by status line only. DNS resolution time against the local resolver. NTP offset. ICMP
ping is possible on the W5100 in its IP-raw socket mode but the Arduino library does not expose it; a
third-party library does, and it costs a socket. TCP connect probes answer the same question without it.

Cost: small. Uses one socket, time-sliced across targets. Depends on a host list (config file, option B,
or a table in flash to start).

### D. Heartbeat receiver: the out-of-band watchdog

Each host sends one UDP datagram a minute: `m-edge up=3d load=0.31 mem=61 disk=44 gpu=12 ollama=ok`.
A cron job or a systemd timer does it, no agent. The Uno keeps a table of last-seen time and the last line
per host, shows it on the page, logs it to the card, and raises an alarm (page banner, LED, buzzer,
event-log row) when a host goes quiet. A syslog receiver on UDP 514 is the same socket and the same
code path, writing lines to the card, if hosts forward a filtered log stream.

Cost: small in code, one socket, a table of perhaps eight hosts at about 80 bytes each. This is the
feature that makes the board worth having: m-flow's own monitoring cannot report that m-flow is down.

### E. Passive LAN inventory

Put W5100 socket 0 in MAC-raw mode (W5100 documentation; to confirm from the datasheet when fetched) and
read every broadcast and multicast frame. Decode ARP (who-has and replies give MAC and IP of every active
host over time), DHCP (joins, lease grants, the server's identity), mDNS and NetBIOS names, SSDP
announcements. Keep a table of hosts seen, first and last seen, name if learnt, and flag a MAC never seen
before as a new-device event. The Arduino library does not expose MAC-raw; it is written against the
library's low-level W5100 register access.

Cost: one socket, the largest piece of new code, a frame buffer of a few hundred bytes, and real
protocol-decoding work. Highest payoff for "what is on my network" and highest risk. Build last.

### F. Controls and alerts

| Feature | Note |
|---|---|
| Wake-on-LAN | One UDP magic packet to a MAC in the host table. Wakes m-desk from the page. A control action: needs a guard (a physical enable switch, or a token in the config file and a POST only) and its own decision. |
| Local alarm | An LED and the buzzer on free pins when any monitored host or heartbeat is down. The Uno as the box that beeps. |
| Reset or power control of another node | A relay or opto on a free pin, pulsed when a heartbeat is missing. Risky and easy to get wrong; not recommended until D has run for weeks. |
| NTP into the nexus | The Uno has the network and the nexus has the RTC. Set the DS3231 over the D9 link once an hour (this existed before MC-26 moved the RTC). Needs a write register in the FPGA's `net_link`. |

### G. Show the rest of m-con on the same page

The D9 SPI link today is write-only from the Uno's point of view (it pushes its own status). Extend the
FPGA's `net_link` register file so the Uno can read back the nexus state: RTC time and temperature,
the self-test results for FRAM, RTC, SD and flash, meter levels, the T5 console state. Then the page is
the system's status page, not only the network node's. Depends on RTL work in `fpga/rtl/` and on the
nexus top that is live at the time.

### H. More hardware on the free pins

After D10 (W5100), D9 (nexus SPI select), the SD select and D0/D1, the Uno has D2, D3, D5, D8 and A0 to A5
free, subject to the SD shield's own use of pins (to confirm). D6/D7 stay reserved for the nexus UART under
MC-24 until a decision adopts the D9 SPI link that the working-tree sketch uses instead; then they are free too. Candidates: a DS18B20 for room temperature on
one pin; a current sensor on an analog pin for the bench supply; a door or cabinet switch; the alarm LED
and buzzer from F. Each is one driver and one row on the page.

## Recommended path

| Phase | Build | Proves | Options |
|---|---|---|---|
| 1 | Fetch the W5100 datasheet, the Seeed Ethernet Shield V1.1 schematic and the SD Card Shield V3.1 page into `reference/`; stack the SD shield; a bench sketch that initialises the card with Ethernet present and lists the root directory | The two shields share the bus without a buffer; the SD select pin | prerequisite |
| 2 | The page with the board's own metrics, `/metrics` and `/status.json`; static IP or a DHCP reservation so the URL stays put | The floor, scrapeable from m-flow | A |
| 3 | Static site, config file, CSV samples and the event log on the card | The page can grow without reflashing; history survives a reset | B |
| 4 | Heartbeat receiver and a host-push timer on each family machine; TCP probes from the config file; LED and buzzer alarm | The out-of-band watchdog | D, C, F (alarm) |
| 5 | Read-back registers in `net_link`; nexus state on the page; NTP into the DS3231 | The system's status page | G, F (NTP) |
| 6 | MAC-raw inventory | What is on the network | E |
| later | Wake-on-LAN with a guard; sensors | | F, H |

Phases 2 to 4 are each an afternoon and each leaves a working node. Flash is the constraint from phase 3
on; if it runs out before phase 6, the inventory moves to a second Uno with its own shield rather than
squeezing this one.

## Candidate decisions

| Candidate | Proposal |
|---|---|
| Addressing | Static IP from the config file, DHCP as the fallback when the file is missing. A monitor's URL must not move. |
| Role | `net` is an exporter and passive observer; hosts push, hosts scrape. No parsing of other systems' output on the Uno. |
| Push format | One UDP datagram per host per minute, one line, `key=value` pairs, ASCII, under 200 bytes, port from the config file. |
| Page delivery | HTML, CSS and script from the SD card; the Uno emits only the data endpoints from flash, so the page works even without a card. |
| Access | Read-only, no authentication, LAN-only, no port forwarding on the router. Any control endpoint is a separate decision with a guard. |
| Bus | SD select pin and the MISO tri-state question settled in phase 1, recorded in the decision. |

## Status, later on 2026-10-28

Built the same day (MC-44, MC-45). Everything in phases 2 to 6 is in `firmware/arduino/net-monitor/` behind
feature flags and fits: 29.5 KB flash, 1.5 KB SRAM, after a rewrite onto raw W5100 sockets and a static
address (DHCP is a flag that no longer fits). Phase 5's RTL is in `net_link.v` v2 and `ds3231_rw.v`,
simulated. Phase 1 changed the hardware plan: the SD shield selects on D10 and the W5100 never releases MISO,
so both shields need modifying before they stack (`docs/runbooks/net-monitor.md`). Verified on the bare Uno
only; the shields were not yet attached. The questions below are still open.

## Questions for the owner

| # | Question | Why |
|---|---|---|
| 1 | Is the switch managed (SNMP)? | If yes, the Uno can pull per-port counters and the page gets real traffic metrics. If no, traffic metrics for other hosts come only from their heartbeats. |
| 2 | Which hosts and services matter: m-edge (Ollama), m-desk, m-flow, m-admin, m-sys, the Mojo, the T5? Which ports? | The probe table and the heartbeat table. |
| 3 | A static address for the node, and which? | Candidate decision above. |
| 4 | Is Wake-on-LAN wanted from the page? | It is the one control action with an obvious payoff and it needs a guard. |
| 5 | Is a second Uno available if flash runs out? | Decides whether the inventory (E) is planned for this board or a sibling. |

generated_by: claude-fable-5-1
