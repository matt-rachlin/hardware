---
title: Seeed Ethernet Shield V1.0 (W5100) working context
part: Seeed Studio Ethernet Shield V1.0, model ARD124B2P (WIZnet W5100); the project calls it V1.1
category: board
vendor: Seeed Studio
generated_by: claude-fable-5-1 (D-61)
updated: 2026-10-28
---

# Seeed Ethernet Shield V1.0 / V1.1  (WIZnet W5100)

## Role in m-con
The Ethernet shield on node `net`, the Uno R3 network gateway (MC-11, MC-17). It carries the WIZnet
W5100 (`[[w5100]]`), its 3.3 V regulator, 25 MHz crystal, magnetics-in-jack RJ45 and status LEDs, and
passes every Arduino header pin through for stacking. `net-gateway` (MC-21) talks to it with the
Arduino Ethernet library over SPI on D10-D13. The repo names the board "V1.1"
(`docs/decisions.md:28`, `net-gateway.ino:3`); Seeed's wiki documents only V1.0 (released 2012-03-29)
and lists no later revision, so the silk-screen revision on the bench board is to confirm. It is the
W5100 board, not the W5200 "Ethernet Shield V2.0" that has a micro-SD slot and Grove sockets.

## At a glance
| Spec | Value | Source |
|---|---|---|
| Controller | WIZnet W5100, 4 sockets, 16 KB buffer | wiki "Features"; Eagle part U1 |
| Supply in | 3.5 to 5.5 V (5 V typical) on the Arduino 5V pin; 120 / 210 / 350 mA min / typ / max | wiki "Specifications" table |
| Regulator | LD1117-3.3 (SOT-223) from the 5V pin to the W5100's 3.3 V rail; the Uno's 3V3 pin is unused | Eagle U3, nets `POWER_IN` -> `VCC3V3` |
| Jack | HR911105A RJ45 with integrated magnetics and two LEDs | Eagle RJ1 |
| LEDs | PWR, RST (red), LINK, SPD (100 Mbps), FDX, COL, RX, TX | wiki "Interface"; Eagle |
| SD slot | **none** | wiki comparison table on the "Ethernet Shield" overview page |
| MAC storage | **none** (no EEPROM); the sketch supplies the MAC | Eagle part list; `net-gateway.ino:27` |
| Size, weight | 72.6 x 58.4 x 23.2 mm, 24.2 g | wiki |
| Mega support | SPI can be moved to the ICSP header by solder jumpers | Eagle jumpers `MISO`/`MOSI`/`SCK`; wiki "compatible with Arduino Mega" |

## Pinout & wiring
From the Eagle schematic (`W5100_ethernet_shield.sch` in `seeed-ethernet-shield-v1.0-eagle.zip`; the
PDF `seeed-ethernet-shield-v1.0-schematic.pdf` is the same drawing as an image) and the wiki's pin
table.

| Arduino pin | Shield use | Path | Notes |
|---|---|---|---|
| D10 | W5100 /SCS | header -> net `SS` -> U1 pin 29 | hard-wired, no jumper |
| D11 | MOSI | header -> jumper `MOSI` pad `00` | pad `11` takes the ICSP header instead |
| D12 | MISO | header <- jumper `MISO` pad `00` <- U1 pin 27 | **direct, no buffer** |
| D13 | SCK | header -> jumper `SCK` pad `00` | |
| D2 | W5100 /INT | only through solder pads `INT2` | marked DNP (open) in the Eagle design; wiki lists D2 as INT |
| D3 | reset | only through solder pads `INT1` to the RESET net | DNP (open); bridging it lets D3 reset the whole Uno, not just the W5100 |
| RESET | W5100 /RESET | RESET net -> R6 1 k -> Q1 (S8050 NPN, collector 3.3 V) emitter -> U1 pin 59, R5 1 k to GND | 5 V reset line shifted to 3.3 V; also drives the RST LED. Reset button on the shield pulls the same net |
| 5V | power in | `POWER_IN` -> LD1117 -> 3.3 V | also on the ICSP header's VCC pin |
| ICSP (2x3) | SPI alternate, RESET, 5V, GND | nets `*_ISP` | selected by the three jumpers |
| D0, D1, D4-D9, A0-A5, 3V3, VIN, AREF | pass-through only | | wiki: "unused" |

W5100 strap pins: SEN pulled up by R8 10 k (SPI mode always on; pads `JP1` to GND unpopulated);
OPMODE2-0 and TEST_MODE3-0 grounded (auto-negotiation, normal mode). The LINKLED pin drives the LINK
LED and the jack's green LED through R14/R18; it is the only link indication the board has.

## How we use it (m-con specifics)
- Node `net` wiring: Ethernet on D10-D13 (MC-17, MC-19, `docs/decisions.md:28,30`); D6/D7 reserved
  for the nexus UART (MC-24); D0/D1 the USB console; D9 is a second SPI chip-select for the Mojo FPGA
  (`net-gateway.ino:7-8,23`). The DS3231 of MC-22 used A4/A5 and D2 before the RTC moved to the nexus
  (MC-26); D2 is free as long as `INT2` stays open.
- Firmware: Arduino Ethernet library, `Ethernet.begin(mac, 8000)` DHCP (`net-gateway.ino:83`), MAC
  `02:4D:43:6E:65:74` (`:27`). `hardwareStatus()` detects the chip; `linkStatus()` is `Unknown` on a
  W5100 (`:56,59`).
- Bench record: shield unseated -> "no W5100 found"; re-seated -> DHCP lease
  (`lab/2026-09-27-net-ethernet-only/README.md:16-18`).
- Build/flash: `just ino-build net-gateway`, `just ino-flash net-gateway /dev/ttyACM0`
  (`justfile`, MC-21).

## Interfacing / programming
Nothing board-specific beyond the W5100 itself: SPI mode 0, op-code 0xF0 write / 0x0F read, 2-byte
address, 1 data byte, up to 14 MHz (`[[w5100]]` Interfacing). The Arduino library needs only
`Ethernet.init(10)` (the default). To use the interrupt, bridge `INT2` and attach D2 (INT0) falling
edge; to let software reset the shield, bridge `INT1` and know that it resets the Uno too. To move
SPI to the ICSP header (Mega), cut the `00` side and bridge `11` on all three jumpers.

## Gotchas & lessons
- **MISO is not buffered and SEN is tied high.** The W5100 drives MISO continuously, even with /SCS
  high (WIZnet SPI app note p.3, in `[[w5100]]`). This board gives it a straight wire to D12 and
  fixes SEN high through R8, so it cannot be told to release the bus. Any other slave on D12 (the
  FPGA on D9, an SD card) reads back garbage or fights the W5100. Arduino's "ETH SHIELD 06 - Rev 03"
  added 74LVC1G125 buffers for this (`arduino-ethernet-shield-06-rev3-schematic.pdf` here, IC8-IC11);
  Seeed's V1.0 did not. Options: a 74LVC1G125 (or similar 3.3 V tri-state buffer) spliced into the
  `MISO` jumper with /OE from D10; or lift R8 and drive SEN from a GPIO (low while other slaves
  talk); or an inverter D10 -> SEN as WIZnet's Figure 3.
- **D10 is also the SD Card Shield V3.x chip-select.** `[[seeed-sd-card-shield-v3]]` hard-wires its
  card CS to D10 as well. The two shields cannot stack unmodified; one CS has to move, and the SD
  shield is the easier one to cut.
- **Reset is shared.** The W5100 /RESET follows the Uno's RESET line, so opening the serial port
  (DTR auto-reset) restarts the Ethernet stack; DHCP runs again on every console connect.
- **Only pin 10 is fixed; D11-D13 depend on jumper position.** The wiki says D11-D13; the schematic
  allows the ICSP header instead. Check the three jumpers if SPI is dead on a new board.
- **No MAC, no EEPROM.** A sketch that changes its MAC changes the DHCP lease.
- **5 V in, not 3.3 V.** The LD1117 needs the 5V pin; running the Uno from a weak USB port with
  210 mA typical shield draw is marginal. The W5100's I/O is 5 V tolerant, so no level shifters.
- **Stacking height.** The RJ45 is 23 mm tall; a shield above needs stacking headers that clear it,
  which the board has ("extra rows for stacking", wiki).
- **Revision.** No Seeed source for a "V1.1" was found (wiki, product listing). Treat V1.0 facts as
  current until the board silk says otherwise.

## Datasheet & primary sources
- Local: `seeed-ethernet-shield-v1.0-schematic.pdf` (Seeed "W5100_ethernet_shield SCH", image PDF);
  `seeed-ethernet-shield-v1.0-pcb.pdf` (board PDF); `seeed-ethernet-shield-v1.0-eagle.zip`
  (`W5100_ethernet_shield.sch` + `.brd`, Eagle XML; the netlist facts above come from the `.sch`);
  `seeed-wiki-ethernet-shield-v1.0.html` (wiki page as served 2026-10-28; Docusaurus, text partly
  client-rendered); `arduino-ethernet-shield-06-rev3-schematic.pdf` (Arduino's W5100 shield with the
  74LVC1G125 buffers, kept here for comparison).
- Canonical URLs: wiki https://wiki.seeedstudio.com/Ethernet_Shield_V1.0/ (page last updated
  2023-02-16; version history v1.0 2012-03-29); schematic
  https://files.seeedstudio.com/wiki/Ethernet_Shield_V1.0/res/W5100_ethernet_shield%20SCH.pdf ; PCB
  https://files.seeedstudio.com/wiki/Ethernet_Shield_V1.0/res/W5100_ethernet_shield.pdf ; Eagle
  https://files.seeedstudio.com/wiki/Ethernet_Shield_V1.0/res/Ethernet_Shield.zip ; overview
  https://wiki.seeedstudio.com/Ethernet_Shield/ ; Arduino shield schematic
  https://www.arduino.cc/en/uploads/Main/arduino-ethernet-shield-06-schematic.pdf .
- Other refs: WIZnet SPI application note (in `../../datasheets/w5100/`); Arduino Ethernet library
  https://github.com/arduino-libraries/Ethernet .

## Related
`[[w5100]]` · `[[arduino-uno]]` · `[[atmega328p]]` · `[[seeed-sd-card-shield-v3]]` (the shield that
wants to stack on top) · `[[mojo-v3]]` (the other slave on this SPI bus) · `[[ds3231]]`.
