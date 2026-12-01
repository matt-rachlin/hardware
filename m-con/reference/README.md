---
title: Reference documents
generated_by: claude-fable-5-1
---

# reference

Primary sources the project works from: datasheets, errata, application notes, protocol specifications, manuals for the programmers and tools. Committed to the repository (MC-05) and indexed below. Nothing goes in without a row here.

## Layout

| Directory | Holds | Naming |
|---|---|---|
| `datasheets/<part>/` | One directory per part number, lowercase: the datasheet, its errata, the part's own application notes. | `<vendor>-<part>-datasheet-<docid>-<rev>.pdf`, e.g. `microchip-atmega2561-datasheet-ds40002211-a.pdf` |
| `app-notes/` | Vendor application notes that are not tied to one part (AVR hardware design guidelines, ISP, EMC). | `<vendor>-<id>-<slug>.pdf` |
| `protocols/` | Bus and interface specifications: I2C, SPI conventions, RS-232, RS-485, CAN, USB. | `<org>-<name>-<version>.pdf` |
| `programmers/` | AVRISP user guide, STK500 protocol v1 and v2 descriptions, ArduinoISP notes. | |
| `toolchain/` | avr-libc manual, avrdude manual, gcc AVR options, linker notes. | |
| `vendor-boards/` | Schematics of boards used as references: Arduino Uno and Mega 2560, AVR dev boards. | |
| `articles/` | Articles, forum threads saved as PDF, book chapters within licence. | |
| `firmware/<device>/` | Firmware images we flash onto a part, plus the host tool source that flashes them. | vendor file names |

Large PDFs are fine; git-lfs when the tree passes about 500 MB.

## Index

| Path | What | Source | Revision or date | Added |
|---|---|---|---|---|
| `datasheets/atmega2561/` | ATmega640/V-1280/V-1281/V-2560/V-2561/V datasheet, the full one (not the summary). | Microchip product page for the ATmega2561; document DS40002211 (was Atmel doc 2549). | to record | not yet fetched |
| `datasheets/atmega2561/` | Errata for the ATmega2561 (in the datasheet's errata chapter for this family). | same | | |
| `programmers/` | AVRISP user guide; AVR061 (STK500 communication protocol) and AVR068 (STK500 v2 protocol). | Microchip | | not yet fetched |
| `app-notes/` | AVR042 AVR hardware design considerations; AVR910 in-system programming. | Microchip | | not yet fetched |
| `toolchain/` | avr-libc user manual for 2.2.x; avrdude 8 documentation. | avr-libc and avrdude projects | | not yet fetched |
| `vendor-boards/` | Arduino Uno rev3 schematic; Arduino Mega 2560 rev3 schematic (the closest sibling board); the Ethernet shield schematic (the Arduino Ethernet Shield 06 Rev 03 schematic now sits in `vendor-boards/seeed-ethernet-shield-v1/`). | arduino.cc | | not yet fetched |
| `datasheets/atmega328p/` | ATmega328P datasheet (the Uno's MCU, node `net`). | Microchip | | not yet fetched |
| `datasheets/w5100/` | WIZnet W5100 datasheet v1.2.8 (`wiznet-w5100-datasheet-v1.2.8.pdf`): the Seeed Ethernet Shield V1.x controller on node `net` (MC-17). `CONTEXT.md` is the working reference (sockets, MACRAW, SPI frame, interrupts, the MISO issue). | WIZnet, https://docs.wiznet.io/Product/iEthernet/W5100/document | v1.2.8, 2019-05-23 | 2026-10-28 |
| `datasheets/w5100/` | W3150A+/W5100 errata sheet (`wiznet-w5100-errata-v2.6.pdf`): UDP/IPRAW SEND erratum, ARP with a 0.0.0.0 source, SPI mode 3 withdrawn. | WIZnet, same page | v2.6, 2015-10-05 | 2026-10-28 |
| `datasheets/w5100/` | W3150A+/W5100 Application Note for SPI (`wiznet-w5100-an-spi-2009-03.pdf`): SPI frame and "Multiple SPI Slave Usage" (MISO driven while /SCS is high; SEN workaround). | WIZnet, via the mirror http://www.i-vis.co.jp/pdf/wiznet/tcpip_chip/w3150a+/W5100_AN_SPI.pdf (no longer on docs.wiznet.io) | PDF dated 2009-03-11 | 2026-10-28 |
| `datasheets/st7781r/` | Sitronix ST7781R TFT controller datasheet (the Seeed 2.8" TFT Touch Shield V1.0, MC-17). | Sitronix / Seeed | | to fetch |
| `datasheets/nhd-2.23-12832ucy3/` | Newhaven NHD-2.23-12832UCY3 product spec: SSD1305 128x32 OLED, the nexus display (MC-25) -- parallel pinout, command table, init sequence. | Newhaven Display | 2026-09-27 | fetched |
| `vendor-boards/seeed-ethernet-shield-v1/` | Seeed Ethernet Shield V1.0 (W5100, model ARD124B2P; the board the repo calls V1.1): schematic and PCB PDFs, Eagle files, the wiki page as HTML, `CONTEXT.md`. Also Arduino's "ETH SHIELD 06 Rev 03" schematic, kept for the 74LVC1G125 MISO-buffer comparison. | https://wiki.seeedstudio.com/Ethernet_Shield_V1.0/ and files.seeedstudio.com; https://www.arduino.cc/en/uploads/Main/arduino-ethernet-shield-06-schematic.pdf | board v1.0 (2012-03-29); wiki page updated 2023-02-16 | 2026-10-28 |
| `vendor-boards/seeed-sd-card-shield-v3/` | Seeed SD Card Shield V3.0/V3.1 (model INT106D1P): v3.0 and v3.1 schematic PDFs, v3.1 Eagle files, the wiki page as HTML, `CONTEXT.md` (card chip-select is D10, hard-wired). | https://wiki.seeedstudio.com/SD_Card_Shield_V3.0/ and files.seeedstudio.com | v3.0 2012-03-29, v3.1 2012-05-10; wiki page as served 2026-10-28 | 2026-10-28 |
| `vendor-boards/` | Seeed Bluetooth Shield (BoluTek SPP module, slave AT init), node `bt` (MC-27). The 2.8" TFT Touch shield was dropped (MC-27). | wiki.seeedstudio.com | | to fetch |
| `datasheets/ds3231/` | DS3231 / DS3231SN datasheet (the system RTC, on the Mojo nexus; MC-26). | Analog Devices (Maxim) | | to fetch |
| `datasheets/<lcd controller>/` | The LCD module's controller datasheet and the module's own sheet. | | | waiting on the part |
| `datasheets/<rtc>/` | DS3231, DS1307 or PCF8563 datasheet, once the module is identified. | | | waiting on the part |
| `datasheets/<flash>/` | The flash chip's datasheet. | | | waiting on the part |
| `protocols/` | SD Physical Layer Simplified Specification (SPI mode); I2C-bus specification; FatFs documentation (in `toolchain/`). | SD Association, NXP, ChaN | | not yet fetched |
| `firmware/buspirate/` | Bus Pirate v4 Community Firmware v7.0 image (`bp4.0-fw-7.0.hex`), its bootloader (`bp4-bootloader.hex`), and `pirate-loader.c` (the USB flash tool). Flashed to the bench board; procedure in `docs/runbooks/mplabx-pickit.md` (MC-41). | ElderlyPirate/Bus_Pirate releases v7.0 + v8.0-rc2 | 2026-10-01 | fetched |

generated_by: claude-fable-5-1
