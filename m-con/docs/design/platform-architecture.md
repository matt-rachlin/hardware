---
title: Platform architecture
status: draft
generated_by: claude-fable-5-1
---

# Platform architecture

What "platform" means here: a set of nodes (`system-overview.md`), one firmware layering that every node shares, and one build and programming workflow that is the same for every app on every node.

## Layers

| Layer | Lives in | Knows about |
|---|---|---|
| Node file | `firmware/nodes/<node>.mk` | Which MCU, which clock, which board header. |
| Board header | `firmware/boards/<board>.h` | Which pins do what on one physical board. Macros only. |
| Platform | `firmware/platform/` | The MCU's peripherals through avr-libc register names. Board-agnostic through `BOARD_H`; MCU differences (USART1 exists on the 2561, not on the 328P) behind `#ifdef`. |
| Drivers | `firmware/drivers/` | External chips, through the platform layer only. |
| Services | `firmware/services/` | Protocol, scheduler, filesystem glue, UI, console, logging. Use drivers and platform. |
| Apps | `firmware/apps/<node>/<app>/` | The product on one node. Uses services, drivers and platform, never registers. |
| Bootloader | `firmware/bootloader/` | Loads apps over a UART; lives in the boot section of `core`. The Uno keeps its own. |

Rules for all firmware: no dynamic allocation; no busy waiting inside interrupt handlers; every variable shared with an interrupt is `volatile` and accessed atomically; time comes from one tick service, never from `_delay_ms` outside bring-up code; each module has one header with a short comment on what it owns.

## The core chip, in one table

Figures below are from memory of the ATmega640/1280/1281/2560/2561 datasheet and must be checked against the copy in `reference/datasheets/atmega2561/` once it is there (CLAUDE.md rule).

| Item | ATmega2561 |
|---|---|
| Flash / SRAM / EEPROM | 256 KB / 8 KB / 4 KB |
| Boot section | up to 8 KB (BOOTSZ) |
| Package, I/O | 64-pin TQFP or QFN, 54 I/O lines, ports A to G |
| Serial | USART0 (PE0 RXD0, PE1 TXD0), USART1 (PD2 RXD1, PD3 TXD1), SPI (PB0 SS, PB1 SCK, PB2 MOSI, PB3 MISO), TWI (PD0 SCL, PD1 SDA) |
| ISP pins | PB1 SCK, PB2 MOSI, PB3 MISO, RESET. The 100-pin 2560 uses PE0/PE1 for MOSI/MISO instead; do not copy Mega 2560 wiring blindly. |
| JTAG | PF4 TCK, PF5 TMS, PF6 TDO, PF7 TDI, enabled from the factory (JTAGEN), which costs four ADC pins until disabled |
| ADC | 8 channels on PF0..PF7, 10-bit |
| Timers | 0 and 2 (8-bit), 1, 3, 4, 5 (16-bit); timers 4 and 5 have no pins bonded out on the 64-pin package |
| Clock | Internal 8 MHz RC, or a crystal: up to 8 MHz at 3.3 V, which is this board's supply (MC-14); 16 MHz would need 4.5 V. Factory fuses give 1 MHz. |
| Signature | 0x1E 0x98 0x02 |

## Budget sketch for core

| Resource | Rough claim | Comment |
|---|---|---|
| SRAM 8 KB | LCD framebuffer 1 KB (128x64), FatFs work area and one 512-byte sector about 1 KB, two UART ring buffers 0.5 KB, protocol buffers 0.3 KB, stack 1 KB | Comfortable, with room for the scheduler and UI state. |
| Flash 256 KB | FatFs 10 to 15 KB, graphics and fonts 5 to 20 KB, drivers and services 20 KB, bootloader 2 to 8 KB | Most of the flash stays free; fonts and bitmaps could also live on the flash chip. |
| Pins 54 | LCD 13 (parallel) or 4 (SPI), SPI bus 3 plus 2 chip selects, TWI 2, USART0 2, USART1 2, RTC alarm 1, buttons and switches 6 to 10, LEDs 4, buzzer 1, ISP shares SPI | A parallel LCD still leaves about 15 pins; JTAG's four are extra if disabled. |

## Decisions already taken
C on avr-libc (MC-02), 1 MHz until fuses are set with a crystal on the board (MC-07), ISP first then a bootloader (MC-04, MC-10), two nodes `core` and `net` (MC-11), a 3.3 V core at up to 8 MHz (MC-14).

## Open questions
The electrical and part questions are in `system-overview.md`. Architecture questions on top of those:
1. Link between core and net: UART with a software UART on the Uno, or I2C. UART keeps the protocol identical on every future link; I2C reuses hardware both chips have.
2. `net` in C on this platform (MC-13, uniform) or Arduino C++ (faster to a working gateway thanks to the Ethernet library). The decision only affects `net`; the protocol is the same either way.
3. Where the scheduler's entries live (SD, EEPROM, flash chip) and their format (a text file that is also editable on a PC is attractive).
4. How much of the platform is written so it also compiles for the host (tests for protocol, scheduler and UI logic without hardware).
5. JTAG: keep it for debugging (needs a JTAGICE or Dragon, none on hand) or disable it and take the four ADC pins.

generated_by: claude-fable-5-1
