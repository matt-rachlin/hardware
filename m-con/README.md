# m-con

A small distributed control platform: several controllers ("nodes") with different jobs, joined by message links and sharing one build, one protocol and one set of conventions. The first node is a board designed here around the Microchip (formerly Atmel) ATmega2561; the second is an Arduino Uno with an Ethernet shield. Later nodes may be programmable logic (CPLD, FPGA, PLDs) or other microcontrollers.

**Status:** scaffolded 2026-09-26. Toolchain pinned, `blink` builds for both system nodes, the Nano's ISP programmer app builds and passes its host test, nothing has been flashed yet. Next: load the isp app onto the Nano and read the 2561's signature (`docs/plan/roadmap.md`, M1). The system as understood so far, with the open questions, is in `docs/design/system-overview.md`.

## Nodes

| Node | Hardware | Job | Peripherals |
|---|---|---|---|
| `core` | ATmega2561 board | Hub: display, storage, time and scheduling, physical UI, message routing | graphic mono LCD, SD card, flash chip, RTC with calendar, buttons, switches, buzzer, LEDs |
| `net` | Arduino Uno + Ethernet shield | Gateway between the network and the system | Ethernet controller on the shield |
| `nano` (tool) | Arduino Nano | Not part of the system: the ISP programmer for `core` | |

## Quick start

```bash
direnv allow                 # once; or `nix develop` each time
just                         # list recipes
just build core blink        # firmware/build/core/blink/blink.hex
just build net blink         # the same app for the Uno
just test                    # host tests (the ISP protocol engine against a simulated 2561)
just flash nano isp          # make the Nano an ISP programmer, once (docs/runbooks/nano-as-isp.md)
just probe core              # read the 2561's signature and fuses through it, writes nothing
just flash core blink        # build and program core over ISP
just flash net blink         # build and program the Uno through its bootloader
just term                    # serial console
```

Programmer, ports and baud rates are environment variables read by `tools/pgm.sh` (`CORE_PROGRAMMER`, `CORE_PORT`, `NANO_PORT`, ...); `.envrc` holds this machine's values. Details in `docs/runbooks/programming.md`.

## Hardware on hand

| Item | Role | Notes |
|---|---|---|
| ATmega2561 | the `core` MCU | 64-pin, 256 KB flash, 8 KB SRAM, 4 KB EEPROM, two USARTs, SPI, TWI, 8-channel ADC, JTAG. The core circuit runs at 3.3 V, so 8 MHz at most (MC-14) |
| Arduino Nano | the ISP programmer for `core` | FT232RL USB bridge, `/dev/ttyUSB0`; chip and bootloader baud to confirm with `just probe nano`. `docs/runbooks/nano-as-isp.md` |
| Arduino Uno boards + Ethernet shield | the `net` node and other roles later | |
| Atmel AVRISP (original, serial) | alternative ISP programmer | Not the plan. RS-232 to the PC; STK500 v1 or v2 depending on its firmware, `just identify-programmer` finds out |
| LCD, SD, flash chip, RTC module, buttons, switches, buzzer, LEDs | `core` peripherals | part numbers to record in `inventory/parts.csv` |

## Layout

| Directory | Holds |
|---|---|
| `firmware/` | Node files, apps per node, the platform layer, drivers, services, board headers, bootloader, tests. `make` builds. |
| `hardware/` | Board designs (KiCad), symbol and footprint libraries, pin assignment tables. |
| `reference/` | Datasheets, errata, application notes, protocol specs, tool manuals. Every file indexed in `reference/README.md`. |
| `docs/` | Decisions (`decisions.md`), design (system overview, protocol, architecture), runbooks, plan, dated notes. |
| `tools/` | Scripts around the workflow: programmer wrappers, probes. |
| `inventory/` | Parts on hand: `parts.csv`. |
| `lab/` | Measurements, captures, photos and bring-up records, one dated directory per session. |
| `flake.nix`, `justfile` | Toolchain and task runner. |

## Conventions

Decisions are numbered `MC-nn` in `docs/decisions.md`. Every document and source file an AI produces names its model (D-61). Prose style and the rest are in `CLAUDE.md`.

generated_by: claude-fable-5-1
