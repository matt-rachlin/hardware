---
title: net reflashed to the Ethernet-only gateway
date: 2026-09-27
generated_by: claude-fable-5-1
---

# net: Ethernet-only gateway, reflash confirmation

The `net` Uno was reflashed with the RTC-free `net-gateway` (`firmware/arduino/net-gateway`, commit
`9eefa9d`) after the DS3231 moved to the Mojo nexus (MC-26). Bench confirmation on 2026-09-27:

- **Flashed with no `setfacl`.** `/dev/ttyACM0` (net Uno, USB serial `<usb-serial>`) was already
  owned by `ops` from m-sys **D-201**'s `OWNER="ops"` rule, so `just ino-flash net-gateway <by-id>`
  uploaded straight away. This is the first flash since D-201 deployed, and it confirms the access fix.
- **Size:** 16926 bytes flash (52% of 32 KB), 559 bytes SRAM (27%).
- **First boot, Ethernet shield unseated:** the firmware printed `DHCP failed` / `no W5100 found` --
  it correctly reported the missing shield (unseated while the RTC was moved off the stack).
- **After re-seating the shield and a reset:** `DHCP ok  ip=192.168.1.172`,
  `listening: http://192.168.1.172/`.
- **HTTP GET /** from m-admin (`192.168.1.217`): `200 OK`, the status page -- `node net`,
  "Network gateway; timekeeping is on the nexus (MC-26)", IP `192.168.1.172`, request counter.
  **No RTC or temperature lines** -- the RTC is off `net`.

Conclusion: `net` is a working Ethernet-only gateway again, verified end to end over the LAN. The D6/D7
UART link to the nexus (MC-24) is reserved for when the nexus router RTL lands.

generated_by: claude-fable-5-1
