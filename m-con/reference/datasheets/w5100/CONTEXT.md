---
title: WIZnet W5100 working context
part: WIZnet W5100 (hardwired TCP/IP Ethernet controller, 80-pin LQFP)
category: chip
vendor: WIZnet
generated_by: claude-fable-5-1 (D-61)
updated: 2026-10-28
---

# WIZnet W5100

## Role in m-con
The W5100 is the Ethernet controller on node `net`: an Arduino Uno R3 carrying the Seeed Ethernet
Shield V1.x (`[[seeed-ethernet-shield-v1]]`, MC-17). It holds a hardwired TCP/IP stack (ARP, IP, ICMP,
TCP, UDP), a 10/100 PHY and 16 KB of packet memory behind an SPI slave port, so the 2 KB ATmega328P
only moves socket data. `net-gateway` drives it with the stock Arduino Ethernet library (MC-21,
`firmware/arduino/net-gateway/net-gateway.ino:3`). The 2026-10-28 observability proposal
(`docs/notes/2026-10-28-net-observability-options.md`) wants socket 0 in MAC-raw mode as a passive
LAN sniffer and an SD card on the same SPI bus; both hinge on facts recorded here.

## At a glance
| Spec | Value | Source |
|---|---|---|
| Supply | 3.3 V (VDD 3.0 to 3.6 V); on-chip 1.8 V regulator, `V18` out on pin 11 | datasheet §7 DC Characteristics (p.64); §1.4 |
| Inputs | 5 V tolerant: VIH 2.0 to 5.5 V, abs. max VIN 5.5 V | §7 Absolute Maximum Ratings, DC Characteristics (p.64) |
| Outputs | VOH min 2.4 V, VOL max 0.4 V at 2 to 16 mA | §7 DC Characteristics (p.64) |
| Clock | 25 MHz parallel-resonant crystal on XTLP/XTLN (76/75); an oscillator must be 1.8 V level | §1.5 (p.12); §7 Crystal Characteristics (p.68) |
| Host interfaces | Direct bus (15-bit address, 8-bit data), indirect bus, SPI | §6 (p.60-63) |
| SPI | Slave, **mode 0 only**; 32-bit frame = 1 byte op-code + 2 byte address + 1 byte data; MSB first | §6.3.1, §6.3.2 (p.62); errata sheet v2.6 "Errata 4" (mode 3 not supported) |
| SPI clock | SCLK period min 70 ns, so about **14.3 MHz** max; the Arduino library runs 14 MHz | §7 SPI Timing item 6 (p.67); Arduino `Ethernet/src/utility/w5100.h:21` |
| Sockets | **4** hardware sockets, 0 to 3 | §5.2 (p.41); §3.2 |
| Socket modes | TCP, UDP, IPRAW on every socket; **MACRAW and PPPoE on socket 0 only** | Sn_MR P3-P0 table, §4.2 (p.27) |
| Packet memory | 8 KB TX at 0x4000-0x5FFF, 8 KB RX at 0x6000-0x7FFF | §2 Memory Map (p.14) |
| Memory split | RMSR 0x001A / TMSR 0x001B, 2 bits per socket (1/2/4/8 KB); reset 0x55 = **2 KB per socket** | §4.1 (p.24) |
| PHY | 10/100BASE-T(X), auto-negotiation or forced via OPMODE2-0 pins; auto MDI/MDIX | §1.2 (p.10); §7 Transformer Characteristics |
| Link status | **No register.** Only the LINKLED output (pin 66, active low) | §1.6 (p.13); §3.1 register map has no PHY register |
| Interrupt | /INT pin 56, active low, held low until every unmasked bit in IR/Sn_IR is cleared | §1.1 (p.9); §4.1 IR (p.22) |
| Reset | /RESET (59) low for at least 2 us; internal PLL lock within 10 ms; **no power-on reset** of its own | §1.1; §7 Reset Timing (p.65); SPI app note Table 1 |
| Temperature | -40 to 85 C operating | §7 (p.64) |

## Pinout & wiring
Pins the Seeed Ethernet Shield V1.0 connects (Eagle nets in `W5100_ethernet_shield.sch` inside
`../../vendor-boards/seeed-ethernet-shield-v1/seeed-ethernet-shield-v1.0-eagle.zip`; W5100 pin numbers
from datasheet §1.1, §1.6):

| Signal | W5100 pin | Shield net | Arduino pin | Notes |
|---|---|---|---|---|
| /SCS | 29 | `SS` | D10 | hard-wired, no jumper |
| SCLK | 30 | `SCK` | D13 (or ICSP) | 3-pad solder jumper `SCK` picks the D13 header or the ICSP header |
| MOSI | 28 | `MOSI` | D11 (or ICSP) | solder jumper `MOSI`, same choice |
| MISO | 27 | `MISO` | D12 (or ICSP) | solder jumper `MISO`; **no buffer in the path** |
| SEN | 31 | `SEN` | none | 10 k pull-up to 3.3 V (R8); pads `JP1` to GND unpopulated, so SPI mode is permanently on |
| /RESET | 59 | `RESET` | RESET net | NPN emitter follower Q1 from the Arduino RESET line, 3.3 V level |
| /INT | 56 | `INT` | D2 | only through solder pads `INT2`, unpopulated in the Eagle design |
| LINKLED | 66 | `LINKLED` | none | drives the LINK LED and the jack's green LED |
| TEST_MODE3-0, OPMODE2-0 | 34-37, 63-65 | `GND` | none | normal mode, auto-negotiation with all capabilities (§1.2, §1.3) |

The direct/indirect bus pins (ADDR, DATA, /CS, /RD, /WR) are not brought out on the shield.

## How we use it (m-con specifics)
- Node `net` = Uno R3 + Seeed Ethernet Shield, CS D10, bus D11-D13 (MC-17, `docs/decisions.md:28`).
  Firmware is Arduino C++ with the Ethernet library (MC-21, `docs/decisions.md:32`).
- `net-gateway.ino:27` supplies the MAC `02:4D:43:6E:65:74` (locally administered). The shield has no
  MAC EEPROM; SHAR (0x0009-0x000E) is written by the library at `Ethernet.begin()`.
- `net-gateway.ino:56` uses `Ethernet.hardwareStatus()` (works: the library probes MR,
  `w5100.cpp:219-232`); `net-gateway.ino:59` notes that `Ethernet.linkStatus()` returns `Unknown` on a
  W5100 (`w5100.cpp:272-293`, `default: return UNKNOWN`).
- The Uno is SPI master to two slaves: the W5100 on D10 and the Mojo FPGA on D9 at 1 MHz
  (`net-gateway.ino:7-8,23,25`). The library clocks the W5100 at 14 MHz (`w5100.h:21`).
- Default memory split (2 KB TX + 2 KB RX per socket) is what the Arduino library assumes
  (`w5100.h:312-313`, `SSIZE = 2048`).
- Planned: socket 0 in MACRAW for a broadcast/multicast sniffer, an SD card on the shared bus
  (`docs/notes/2026-10-28-net-observability-options.md`). See Gotchas before building either.

## Interfacing / programming

**SPI frame** (§6.3.2, p.62). Every access is one 4-byte transaction with /SCS low throughout:

| Operation | Byte 0 op-code | Bytes 1-2 | Byte 3 |
|---|---|---|---|
| Write | `0xF0` | register address, MSB first | data |
| Read | `0x0F` | register address, MSB first | dummy out, data in |

Mode 0: data latched on the rising SCLK edge, output on the falling edge. 16-bit registers
(Sn_RX_RSR, Sn_RX_RD, Sn_TX_FSR, Sn_TX_WR, ...) are read upper byte first, then lower (§4.2, p.33-36).

**Initialisation** (§5.1, p.38-39): MR, IMR, RTR (0x0017, 100 us units, reset 2000 = 200 ms), RCR
(0x0019, reset 8); then GAR, SHAR, SUBR, SIPR; then RMSR/TMSR and the per-socket base and mask:
`gS0_RX_BASE = 0x6000`, `gS0_RX_MASK = 0x07FF` for 2 KB, each next socket's base = previous base +
mask + 1.

**Open a socket** (§5.2.x): write Sn_MR protocol bits, Sn_PORT for TCP/UDP, Sn_CR = OPEN (0x01), then
check Sn_SR for SOCK_INIT 0x13 / SOCK_UDP 0x22 / SOCK_IPRAW 0x32 / SOCK_MACRAW 0x42; on a mismatch
CLOSE (0x10) and retry. Sn_CR self-clears when the command is accepted; poll it to 0x00.

**MACRAW** (socket 0 only; §4.2 Sn_MR, §5.2.4 p.58-59): `S0_MR = 0x04`, or `0x44` with MF (bit 6) set
so the chip keeps only frames to its own MAC plus broadcasts. `S0_CR = OPEN`; expect `S0_SR = 0x42`.

**Receive in MACRAW** (§5.2.4 says "same as UDP" with a 2-byte header; the UDP pseudo-code is §5.2.2
p.52-53; register semantics §4.2 p.36):

1. Poll `S0_IR` RECV bit (0x0402, bit 2) or read `S0_RX_RSR` (0x0426/0x0427) until non-zero. Read the
   two bytes upper first.
2. `offset = S0_RX_RD (0x0428/0x0429) & 0x07FF`; `addr = 0x6000 + offset`. Sn_RX_RD "has a random
   value as its initial value", so read it, never assume 0.
3. Read 2 header bytes at `addr`: the frame length, big-endian. In WIZnet's own driver the value
   **includes the two header bytes**, so frame bytes = length - 2, and a result over 1514 means the
   pointer is lost and the socket is closed (ioLibrary `Ethernet/socket.c:1105-1121`, see sources).
4. Read the frame. If `offset + n` passes `0x0800`, read to the end of the 2 KB window and continue
   from `0x6000` (the wrap pattern in §5.2.2's pseudo-code).
5. `S0_RX_RD += 2 + frame bytes` (modulo 16 bits; the chip masks), then `S0_CR = RECV (0x40)` and poll
   `S0_CR == 0`. RECV recomputes `S0_RX_RSR`; the RECV bit of `S0_IR` is set again if data remains.
6. Clear `S0_IR` RECV by writing 1 to it (Sn_IR is "cleared by writing 1", §4.2 p.28).

UDP sockets prefix each datagram with an 8-byte header (peer IP 4, port 2, length 2); IPRAW with 6
bytes (§5.2.2 p.52; §5.2.3 p.58).

**Interrupts** (§4.1 p.22-23, §4.2 p.28-29):

| Register | Address | Bits | Notes |
|---|---|---|---|
| IR | 0x0015 | 7 CONFLICT, 6 UNREACH, 5 PPPoE, 3..0 S3_INT..S0_INT | CONFLICT/UNREACH/PPPoE clear by writing 1; Sn_INT bits clear when Sn_IR reads 0 |
| IMR | 0x0016 | same layout, 1 = enable | reset 0x00: nothing drives /INT until unmasked |
| Sn_IR | 0x0402 + 0x100 n | 4 SEND_OK, 3 TIMEOUT, 2 RECV, 1 DISCON, 0 CON | write 1 to clear |

/INT stays low while any unmasked bit is set. On the Seeed shield it reaches D2 only if the `INT2`
pads are bridged, so `net` polls today.

## Gotchas & lessons
- **MISO is driven whenever SEN is high, even with /SCS high.** WIZnet's SPI application note,
  "Multiple SPI Slave Usage" (p.3): "the MISO output is continuously driven in the W5100 whether the
  /SCS is asserted as high or as low", so "other SPI devices cannot be read or written by the SPI
  master" while the W5100 shares the bus. WIZnet's fixes: drive SEN low while talking to anything
  else, or feed SEN from /SCS through an inverter (app note Figure 3). A bench report
  (hackaday.io Cat-644 log, 2015-05-09) saw it hold MISO low when idle. The Seeed shield ties SEN
  high and has no buffer (`[[seeed-ethernet-shield-v1]]`), so on `net` the FPGA on D9 and any SD card
  share a MISO line the W5100 never releases. Arduino's own "ETH SHIELD 06 - Rev 03" put
  74LVC1G125 single-gate buffers in the SPI path (IC8-IC11, one of them on MISO; the local copy
  `../../vendor-boards/seeed-ethernet-shield-v1/arduino-ethernet-shield-06-rev3-schematic.pdf`)
  for exactly this reason; the part is a 74LVC, not a 74HC. Fix options for m-con: a tri-state
  buffer on the shield's MISO with /OE from D10; a wire from SEN (lift R8's pull-up) to a spare GPIO
  driven low around other slaves' transactions; or an inverter from D10 to SEN as WIZnet draws it.
- **Link state is not readable.** No PHY status register exists in the map (§3.1); the Arduino library
  returns `Unknown` for chip 51 (`w5100.cpp:290-291`). The only signal is LINKLED (pin 66, active low,
  §1.6), which the shield wires to its LINK LED. A wire from that LED net to a spare input is the
  only way to show "link up".
- **14 MHz is the ceiling.** SCLK min 70 ns (§7 SPI Timing). The Arduino library's 30 MHz setting is
  commented "too fast for W5100" (`w5100.h:23-28`), and SAMD boards are held to 8 MHz
  (`w5100.h:44-49`). The AVR at 16 MHz gives 8 MHz anyway.
- **Mode 0 only.** The errata sheet v2.6 (Errata 4) withdraws mode 3 support.
- **Logic-high margin into a 5 V AVR.** VOH min is 2.4 V (§7); the ATmega328P at 5 V needs VIH 0.6 VCC
  = 3.0 V. Real parts sit near 3.3 V so it works, but any series resistor "fix" on MISO eats this
  margin (the hackaday log above only ran slow clocks with a 10 k resistor).
- **No power-on reset.** /RESET must be held low at least 2 us after power (app note Table 1), and the
  PLL takes up to 10 ms to lock (§7). The shield derives /RESET from the Uno's RESET line, so every
  Uno reset (DTR auto-reset included) resets the W5100 and `Ethernet.begin()` runs again.
- **Memory split traps.** RMSR/TMSR 0xAA (4 KB each) leaves sockets 2 and 3 with no memory and
  unusable (§4.1 p.24). The Arduino library assumes 0x55; changing it needs a patched library.
- **16-bit reads can tear.** Sn_RX_RSR and friends change under you; read upper then lower (§4.2) and
  re-read until two values agree before trusting them.
- **Errata 1** (errata v2.6): in UDP or IPRAW, a SEND issued while a frame is arriving on the same
  socket may never finish (no SEND_OK, Sn_TX_RD != Sn_TX_WR). WIZnet's only remedy is to detect the
  stuck pointers and close/reopen the socket. **Errata 2/3**: ARP handling with a 0.0.0.0 source IP
  targets the gateway; matters only before DHCP completes.
- **IMR resets to 0x00**, so /INT is silent until the mask is written (§4.1 p.23).

## Datasheet & primary sources
- Local: `wiznet-w5100-datasheet-v1.2.8.pdf` (W5100 Datasheet Version 1.2.8, 72 pages, PDF dated
  2019-05-22; document history runs to v1.2.8 of 2019).
- Local: `wiznet-w5100-errata-v2.6.pdf` (W3150A+/W5100 Errata Sheet v2.6, 2015-10-05, 9 pages).
- Local: `wiznet-w5100-an-spi-2009-03.pdf` ("W3150A+ / W5100 Application Note for SPI", 6 pages,
  PDF dated 2009-03-11; the "Multiple SPI Slave Usage" citation).
- Canonical URLs: WIZnet documents page https://docs.wiznet.io/Product/iEthernet/W5100/document ;
  datasheet https://docs.wiznet.io/img/products/w5100/W5100_DS_V128E.pdf ; errata
  https://docs.wiznet.io/img/products/w5100/3150Aplus_5100_ES_V260E.pdf . The SPI app note is no
  longer on docs.wiznet.io; fetched from the mirror
  http://www.i-vis.co.jp/pdf/wiznet/tcpip_chip/w3150a+/W5100_AN_SPI.pdf (2026-10-28).
- Other refs: WIZnet reference schematic v2.1 + layout guide
  https://docs.wiznet.io/img/products/w5100/w5100_hardware.zip (not fetched); WIZnet ioLibrary_Driver
  https://github.com/Wiznet/ioLibrary_Driver (`Ethernet/socket.c` master, read 2026-10-28, for the
  MACRAW length semantics); Arduino Ethernet library
  https://github.com/arduino-libraries/Ethernet (`src/utility/w5100.h`, `w5100.cpp`, `src/Ethernet.cpp`
  master, read 2026-10-28); Arduino Ethernet Shield 06 Rev 03 schematic
  https://www.arduino.cc/en/uploads/Main/arduino-ethernet-shield-06-schematic.pdf .

## Related
`[[seeed-ethernet-shield-v1]]` (the board it sits on) · `[[seeed-sd-card-shield-v3]]` (the SPI
neighbour that the MISO issue affects) · `[[arduino-uno]]` / `[[atmega328p]]` (the host) ·
`[[enc28j60]]` (the other Ethernet controller in the project) · `[[mojo-v3]]` (the FPGA on D9 of
the same bus) · `[[sd-card]]` (SPI-mode card behaviour).
