---
title: Seeed SD Card Shield V3.0 / V3.1 working context
part: Seeed Studio SD Card Shield V3.0 (model INT106D1P) and V3.1 (MIC5205 regulator)
category: board
vendor: Seeed Studio
generated_by: claude-fable-5-1 (D-61)
updated: 2026-10-28
---

# Seeed SD Card Shield V3.0 / V3.1

## Role in m-con
The storage shield the owner wants stacked on node `net` (Uno R3 + Seeed Ethernet Shield) so the
observability page can log to a card (`docs/notes/2026-10-28-net-observability-options.md`). It is a
passive breakout: a full-size SD holder and a microSD ("TF") holder sharing one SPI connection, a
3.3 V regulator, resistor level dividers on the three inputs, and two 5 V Grove sockets (UART on
D0/D1, I2C on A4/A5). Nothing else is on it: no card-detect, no write-protect sense, no FRAM, no RTC.
The note lists it as "V3.1"; the owner's board revision is to confirm from the silk.

## At a glance
| Spec | Value | Source |
|---|---|---|
| **Card chip-select** | **D10, hard-wired** (through a 1.8 k series resistor); not jumper-selectable | Eagle net `CS_A` on header pin 3 (D10); wiki "pin 10 as a chip select" |
| SPI pins | D11 MOSI -> card DI, D12 card DO -> MISO, D13 SCK -> card CLK | Eagle nets `DI_A`, `DO`, `CLK_A`; wiki pin table |
| Level shifting | resistor dividers 1.8 k series / 3.3 k to GND on CS, DI, CLK (5 V -> about 3.2 V); DO from the card goes straight to D12 (3.3 V into a 5 V input) | Eagle R1-R6 |
| Regulator | V3.1: MIC5205-3.3 (`MIC5205-3.3/KB33`), VIN and EN on the Arduino 5V pin, 10 uF in/out; V3.0: part not stated | Eagle U1 (v3.1 files); wiki version history |
| Card supply | 2.7 to 3.6 V, 3.3 V typical; 0.159 / 40 / 200 mA min / typ / max | wiki "Specifications" |
| Slot select | slide switch routes 3.3 V to either the SD holder or the microSD holder; both share the data lines; one card at a time | Eagle `SELECT` (2-channel, nets `VCC_CARD1` TF, `VCC_CARD2` SD); wiki |
| Cards | SD up to 2 GB, microSD up to 2 GB, SDHC up to 16 GB (wiki); MMC not mentioned | wiki |
| Logic | "3.3 V and 5 V logic compatible" | wiki |
| Grove | UART socket on D0/D1 at 5 V; I2C socket on A4 (SDA) / A5 (SCL) at 5 V | Eagle `UART`, `IIC` |
| Other pins | none: no card-detect, no write-protect, no interrupt | Eagle netlist |
| Stacking | pass-through headers on all four rows, male below and female above | Eagle J2/J4, J5/J6, J7/J8, J9/J10 |
| Mega | wiki: "not compatible with Mega" (the Mega's SPI is on 50-52); a user note on the page rewires it | wiki |
| Size, weight | 57.15 x 44.70 x 19.00 mm, 16.6 g | wiki |
| Versions | V3.0 2012-03-29; V3.1 2012-05-10 (regulator upgraded to MIC5205); **V4.0 moved CS to D4** | wiki version history |

## Pinout & wiring
From `SD Card Shield.sch` in `seeed-sd-card-shield-v3.1-eagle.zip` (Eagle XML; header J9/J10 pins
1-8 = D8, D9, D10, D11, D12, D13, GND, AREF, confirmed by GND on pin 7). The two PDFs are image-only
drawings of the v3.0 and v3.1 schematics.

| Arduino pin | Net | Path to card | Notes |
|---|---|---|---|
| D10 | `CS_A` | R4 1.8 k -> `CS` -> SD `CD/DATA3` and TF `CS`; R2 3.3 k `CS` to GND | **chip-select, fixed** |
| D11 | `DI_A` | R3 1.8 k -> `DI` -> SD `CMD` and TF `DI`; R1 3.3 k to GND | MOSI |
| D12 | `DO` | SD `DATA0` and TF `DO` direct | MISO, no resistor |
| D13 | `CLK_A` | R5 1.8 k -> `CLK` -> SD `CLK` and TF `SCLK`; R6 3.3 k to GND | SCK |
| 5V | `5V` | MIC5205 VIN + EN; Grove VCC | |
| 3.3 V rail | `3V3` | switch COM -> `VCC_CARD1` (TF VDD) or `VCC_CARD2` (SD VDD), 100 nF each | the Uno's 3V3 pin is not used |
| D0, D1 | `D0`, `D1` | Grove UART socket pins 1-2 | pass-through; the USB console on `net` |
| A4, A5 | `A4`, `A5` | Grove I2C socket pins 2, 1 | pass-through |
| D2-D9, A0-A3, RESET, VIN, AREF | | header only | free |

The dividers give 5 V x 3.3 / 5.1 = 3.24 V at the card inputs and load D10/D11/D13 with 5.1 k to
ground. J11/J12 (2-pin, DNP) are unused pads.

## How we use it (m-con specifics)
Not wired yet. The intended host is `net`, whose SPI bus already has the W5100 on D10 and the Mojo
FPGA on D9 (`firmware/arduino/net-gateway/net-gateway.ino:7-8,23`). The 2026-10-28 note made
fetching this page and finding the CS pin its first roadmap item
(`docs/notes/2026-10-28-net-observability-options.md`, roadmap row 1) and reserved D4 as a candidate
("No SD slot, so D4 is free"). Decision pending: which pin the card CS moves to (no MC yet).

## Interfacing / programming
Standard SD SPI mode (`[[sd-card]]`): CS low, CMD0/CMD8/ACMD41/CMD58, 512-byte blocks. With the
Arduino SD library, `SD.begin(<cs>)` where `<cs>` is **10 on an unmodified board**, or the pin the CS
is rewired to. The library's default clock (SPI_HALF_SPEED, 4 MHz on a 16 MHz AVR) is a sensible
start given the 1.8 k series resistors on CLK and DI; raise it only after a bench test. Because MISO
is shared, initialise the card with the Ethernet shield present and the W5100 MISO problem solved
(below) before trusting any read.

## Gotchas & lessons
- **D10 collides with the Ethernet shield.** Both this board and the Seeed Ethernet Shield V1.x
  (`[[seeed-ethernet-shield-v1]]`) select on D10; the wiki itself warns "be sure other stacked
  shields do not make use of that same pin". Stacked as-is, every W5100 transaction also selects the
  card and corrupts both. Fix on this board: cut the trace from header pin D10 to R4 (or lift R4's
  header-side pad) and wire R4 to the chosen pin (D4 matches V4.0 and the Arduino Ethernet shield
  convention; D5 or D8 are also free on `net`). Then `SD.begin(<new pin>)`.
- **The W5100 never releases MISO.** The card's DO sits on D12 with no buffer, and so does the W5100's
  MISO on the Seeed Ethernet shield (`[[w5100]]` Gotchas). Card reads are garbage until the W5100
  side is buffered or its SEN pin is driven low during card access. The SD card itself tri-states DO
  when CS is high (normal SD SPI behaviour), so the card does not disturb the W5100.
- **No card-detect.** Neither holder's switch contacts are wired, so hot-plug is only visible as
  `SD.begin()` failing. Same situation as the FPGA SD bring-up (`[[sd-card]]`).
- **Resistor dividers, not a level shifter.** 1.8 k in series with the card's input capacitance slows
  CLK edges; 8 MHz (SPI_FULL_SPEED) is to confirm on the bench. The dividers also pull D10, D11 and
  D13 toward ground with 5.1 k when the Uno's pins are inputs (at reset): CS low at power-up is
  harmless for an SD card but means the card sees activity it should not, and D10 low at reset
  also selects the W5100 (the AVR's SS pin must be an output on an SPI master anyway).
- **3.3 V DO into a 5 V AVR.** Card DO is about 3.3 V; ATmega328P VIH at 5 V is 3.0 V. It works,
  with little margin.
- **One card at a time; the switch chooses.** The holders share every signal; only the powered one
  answers. Do not insert both.
- **V3.0 vs V3.1.** The only recorded change is the regulator (MIC5205 in v3.1). Pinout is identical
  per the wiki. **V4.0 is a different board** (CS on D4, other changes not recorded here).
- **Mega.** Not stackable on a Mega without jumper wires (SPI on 50-53 there).

## Datasheet & primary sources
- Local: `seeed-sd-card-shield-v3.0-schematic.pdf` ("SD Card Shield.pdf", v3.0 drawing, image PDF);
  `seeed-sd-card-shield-v3.1-schematic.pdf` ("SD_Card_Shield.pdf", v3.1 drawing, image PDF);
  `seeed-sd-card-shield-v3.1-eagle.zip` (`SD Card Shield.sch` + `.brd`, the netlist source for this
  document); `seeed-wiki-sd-card-shield-v3.0.html` (wiki page as served 2026-10-28; Docusaurus, text
  partly client-rendered). The v3.0 Eagle link on the wiki
  (`https://wiki.seeedstudio.com/images/0/09/Eagle_file_of_SD_Card_Shield_v3.0.ZIP`) returns an HTML
  error page, not a zip; not kept.
- Canonical URLs: wiki https://wiki.seeedstudio.com/SD_Card_Shield_V3.0/ (version history v3.0
  2012-03-29, v3.1 2012-05-10); v3.0 schematic
  https://files.seeedstudio.com/wiki/SD_Card_Shield_V3.0/res/SD%20Card%20Shield.pdf ; v3.1 schematic
  https://files.seeedstudio.com/wiki/SD_Card_Shield_V3.0/res/SD_Card_Shield.pdf ; v3.1 Eagle
  https://files.seeedstudio.com/wiki/SD_Card_Shield_V3.0/res/Eagle_file_for_SD_card_shiled.zip .
- Other refs: SD Association Physical Layer Simplified Specification (SPI mode), see `[[sd-card]]`;
  Arduino SD library https://github.com/arduino-libraries/SD .

## Related
`[[sd-card]]` (SPI-mode protocol, the FPGA bring-up) · `[[seeed-ethernet-shield-v1]]` / `[[w5100]]`
(the bus it must share, and the D10 clash) · `[[arduino-uno]]` · `[[atmega328p]]`.
