---
title: m-con system overview
status: draft from the 2026-09-26 conversation; the "to confirm" list is open
generated_by: claude-fable-5-1
---

# m-con system overview

m-con is a small distributed control platform: several controllers ("nodes") with different jobs, joined by message links, sharing one build, one protocol and one set of conventions. The first two nodes are AVR microcontrollers. Later nodes may be programmable logic (CPLD, FPGA, PLDs) or other microcontrollers.

## Nodes

| Node | Hardware | Job | Peripherals |
|---|---|---|---|
| `nano` | Arduino Nano (ATmega328) on `m-admin` | **Central controller** (MC-29): runs the app logic and reaches every peripheral over one SPI + IRQ link to the nexus | SPI master to the FPGA; reflashed over USB. Was the ISP programmer (MC-16), freed when `core` was dropped |
| `net` | Arduino Uno with the Ethernet shield and the SD Card shield | LAN observability node (MC-44): status page, metrics, heartbeats, probes, passive inventory, SD logs; the link to the nexus | WIZnet W5100 Ethernet (SPI, CS D10); SD card (SPI, CS moved to D4, MC-45); nexus SPI slave on D9 (`net_link`); alarm LED D8, buzzer D5 |
| `bt` | Arduino Uno with the Seeed Bluetooth shield | Bluetooth gateway: a discoverable SPP slave that answers any line with system status, the wireless sibling of `net` | BoluTek SPP module on a D2/D3 software serial (MC-27) |
| `nexus` | Mojo V3 (Spartan-6 XC6SLX9) on `m-admin` | **Peripheral & comms hub** (MC-29): drives the displays, holds the clock, fans out a UART per node | SSD1305 OLED (bar meters, MC-30); HCMS-2911 4-char LED (random digits, MC-32); DS3231 RTC (I2C, MC-26); FM16W08 FRAM (parallel); SD card (deferred); UART per node (MC-24); Nano SPI link (MC-31); bitstream flashed (Xilinx ISE, m-sys D-206) |
| later | CPLD, PLD, other MCUs, more Unos | to be defined as they arrive | |

Retired: `core`, the ATmega2561 board -- dropped in the MC-29 pivot (the Nano + FPGA replace it), which also retired the Nano's ISP-programmer role.

## Functions, as understood so far

| Function | Where | Notes |
|---|---|---|
| Time | `core` | The RTC keeps calendar time through power loss; `core` reads it at boot and keeps a system clock; the RTC alarm interrupt wakes the scheduler. Time could also arrive over the network through `net` (NTP or a message). |
| Scheduling | `core` | One-shot and recurring entries (times, dates, weekdays) that fire actions: messages, outputs, sounds, display changes. Entries persist on the SD card or in EEPROM. |
| Storage | `core` | SD card with a FAT filesystem for logs, schedules and data files. The flash chip for something that needs speed or must survive without a card: settings, fonts and bitmaps, or firmware images (to decide). The MCU's 4 KB EEPROM for small configuration. |
| Display and UI | `core` | The LCD shows status and menus; buttons and switches navigate and command; LEDs and the buzzer signal state and alarms. |
| Network | `net` | Ethernet: accept messages from the network (which transport is open: UDP, TCP, HTTP, MQTT) and hand them to `core`; send `core`'s messages, logs and notifications out. |
| Bluetooth | `bt` | A discoverable SPP gateway ("SeeedBTSlave", PIN 0000): a phone or PC pairs and exchanges m-con messages/status over Bluetooth, the wireless path into the system (MC-27). |
| Messaging | all | One framed message protocol over serial links; every node speaks it (`protocol.md`). |

## Links

| Link | Between | Candidate | Notes |
|---|---|---|---|
| core to net | ATmega2561 USART1 (PD2/PD3) and the Uno | TTL UART now, RS-485 later for a multi-drop bus; I2C is the alternative | The Uno is 5 V and core is 3.3 V: the Uno's TX needs a divider or shifter, core's TX drives the Uno directly. The Uno's only hardware UART is its USB console and bootloader port, so the Uno side would be a timer-driven software UART on D8/D9, or the link is I2C (Uno A4/A5, core PD0/PD1, shared with the RTC) through a bidirectional shifter. |
| core to LCD | parallel 8-bit plus control lines (KS0108, T6963C) or SPI (ST7920, ST7565) | depends on the module | Port A or C can carry a parallel bus whole. |
| core to SD card and flash chip | SPI (PB1 SCK, PB2 MOSI, PB3 MISO) with one chip select each | | Both are 3.3 V parts, like the core (MC-14): direct connection. |
| core to RTC | TWI (PD0 SCL, PD1 SDA) plus the alarm output on an external interrupt pin | | |
| net to Ethernet | W5100 over SPI (D10 CS, D11 MOSI, D12 MISO, D13 SCK) | | The Seeed V1.x shield has no SD slot (MC-17). The W5100 drives MISO while deselected and the shield has no buffer: every other slave on D12 needs the MC-45 fix. |
| net to SD card | Seeed SD Card Shield V3.x over the same SPI, CS on D4 after the MC-45 trace cut (the shield wires it to D10) | | FAT, 8.3 names: `CONFIG.TXT`, the page files, `EVENTS.LOG`, daily CSV. |
| net to nexus | SPI, the Uno as master on the shield bus with the FPGA as a second slave selected by D9 (`fpga/rtl/net_link.v`, MC-44); the D6/D7 UART of MC-24 stays reserved | Mojo pins in `fpga/constraints/fram_demo.ucf` | Status pushed once a minute, RTC fields read back, NTP time written into the DS3231 (`net_link` v2, simulated). The MISO line needs the MC-45 fix. |
| bt to the system | the nexus UART on D6/D7 (reserved, MC-24) | | The BT module takes D2/D3; D6/D7 stay reserved for the nexus link as on net (MC-27). |

## To confirm

| # | Question | Why it matters now |
|---|---|---|
| 1 | Answered 2026-09-26 (MC-17): the Seeed Ethernet Shield V1.1 is a WIZnet W5100 on SPI. `net` runs Arduino C++ with the Ethernet library (MC-21). The TFT node was dropped and its Uno repurposed as the `bt` Bluetooth gateway using the shield freed from net (MC-27). | Settled the Ethernet driver and the Uno-side node split. |
| 2 | Which LCD module: controller (KS0108, ST7920, ST7565, T6963C, PCD8544, SSD1306...), resolution, logic voltage? | Pin count on `core` (a parallel controller takes 13 or more pins), driver, and the framebuffer size. |
| 3 | Which RTC module: DS3231, DS1307, PCF8563? | Alarm capability, accuracy, battery, whether a 32 kHz crystal is on the module. |
| 4 | Which flash chip, and what for? SPI NOR (W25Q class) or I2C EEPROM? | Voltage (3.3 V for SPI NOR), driver, wear handling. |
| 5 | SD: a module with regulator and level shifter, or a bare socket on the core board? | Decides the 3.3 V rail and level shifting on the board. |
| 6 | What are the messages? What arrives from the network, from whom (a PC, a service on the family's machines such as m-flow), and what goes out? | Shapes the protocol's message set and the transport `net` exposes. |
| 7 | Answered 2026-09-26: the core circuit runs at 3.3 V (MC-14), so 8 MHz at most, storage parts direct, 5 V parts shifted. Still open: which LCD, and whether its logic accepts 3.3 V. | Every other electrical choice follows from it. |
| 8 | Is there an enclosure or front panel? Are the buttons, switches, LEDs, buzzer and LCD on the core board or on a separate panel board with a ribbon? | Board count and connectors. |
| 9 | Do the existing LCD, RTC, SD and flash parts exist already (record them in `inventory/parts.csv`) or are they to be chosen? | Whether we design around parts on hand. |

generated_by: claude-fable-5-1
