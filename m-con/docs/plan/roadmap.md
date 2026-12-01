---
title: Roadmap
generated_by: claude-fable-5-1
---

# Roadmap

Each milestone names what it proves. Hardware and firmware alternate so that nothing is designed twice: breadboard first, board when the parts and pins are known.

| Milestone | Proves | Status |
|---|---|---|
| M0 Repository and toolchain | The flake builds `blink` for both nodes on any family machine. | done 2026-09-26 |
| M1 Talk to the 2561 | `just probe nano` answers, `just flash nano isp` loads the programmer, `just probe core` reads signature 0x1E9802 through it. Closes MC-04. | next; blocked on deploying D-199 in m-sys: the `uaccess` rule for the Nano on m-admin, prepared and built, not yet switched to |
| M2 First light, both nodes | `blink` on a bare 2561 (LED and `tick` lines on the console) and on the Uno through its bootloader, once it is plugged in. | |
| M3 Parts and answers | The "to confirm" list in `docs/design/system-overview.md` is answered, parts recorded in `inventory/parts.csv`, datasheets in `reference/`, protocol v0 agreed (MC-12), supply decided (MC-14). | |
| M4 Platform v1 | uart (both USARTs, interrupt driven), tick, gpio, spi, twi, adc on both MCUs, each with a small demo app. | |
| M5 The link | PING and PONG between core and net over the protocol; host tests for COBS, CRC and the parser pass. | |
| M6 Peripherals on the breadboard | RTC (time set and read, alarm interrupt), LCD (text and a framebuffer), SD (FatFs mounts, a file is written and read), flash chip (id, erase, program, read), buttons with debounce, buzzer, LEDs. One demo app each. | |
| M7 Gateway | `net` brings up Ethernet -- **done 2026-09-27**: DHCP and a status web page, verified on hardware. **2026-10-28 (MC-44):** `net-monitor` makes it the LAN observability node: status page and `/metrics`, heartbeats, probes, passive inventory, SD logging, nexus RTC over the D9 SPI link (`net_link` v2, simulated). Built and booted on the bare Uno; the shields need MC-45's two modifications before the network side is verified. Next: the shields on, then the m-con protocol relay through the nexus. | firmware done, shields pending |
| M8 Core board rev A | Schematic and layout in KiCad, fabricated, assembled, brought up; clock fuses set for the crystal (a decision). | |
| M9 Bootloader | Apps load into core over USART0 without the ISP. Closes MC-10. | |
| M10 The product | Scheduler with persistent entries, the LCD menu system, logging to SD and network, the physical UI. | |

generated_by: claude-fable-5-1
