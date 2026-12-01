---
title: The Bus Pirate v4 as the bench programmer
generated_by: claude-opus-4-8 (D-61)
---

# The Bus Pirate v4 as the bench programmer

A Bus Pirate v4 (Dangerous Prototypes; a PIC24FJ256GB106 behind a USB CDC port) is the house probe for
talking to chips: SPI, I2C, UART, 1-Wire, raw bit-bang, JTAG/SWD, plus 0-5 V software pull-ups, voltage
and frequency measurement, and PWM. All 3.3 V I/O. This is the tooling-only setup (MC-40): everything
lives in the `.#buspirate` devShell and the `bp` dispatcher; nothing is installed into the system.

```bash
nix develop .#buspirate      # flashrom, avrdude, openocd, picocom, sigrok-cli, bp on PATH
bp info                      # firmware / bootloader / PIC version
```

`bp` is also a shell function (in your rc, `home/m/shell.nix`), so it runs from anywhere without
entering the shell first: the serial commands (`info`, `grant`, `device`, `volts`, `i2c-scan`) run
instantly, and the tool commands (`spi-*`, `avr`, `jtag`, `term`) transparently re-enter the
`.#buspirate` shell on demand (a one-time ~7 s the first time each runs outside it).

## Access (the one chore)

The board is a CDC-ACM node (`04d8:fb00`). `bp` always finds it by its stable serial path
(`/dev/serial/by-id/usb-Dangerous_Prototypes_*-if00`), so the name never wanders on replug. But `ops`
is not in `dialout` and that node gets no login ACL, so each time it is plugged in you grant access once:

```bash
bp grant        # = sudo setfacl -m u:$USER:rw <node>   (run in your terminal; needs your password)
```

A udev rule (`/dev/buspirate` + `uaccess`) would make this permanent, like `/dev/mojo` — deferred by
choice (MC-40); it is a one-line m-admin change if the `setfacl` dance gets old.

## The `bp` dispatcher

| Command | Does |
|---|---|
| `bp device` | print the resolved device path |
| `bp grant` | `sudo setfacl` this node to you |
| `bp info` | firmware / bootloader / PIC version (terminal `i`) |
| `bp volts` | voltage report incl. Vpullup (terminal `v`) |
| `bp term` | interactive terminal (picocom); quit with Ctrl-A Ctrl-X |
| `bp spi-id` | identify an attached SPI flash (flashrom probe) |
| `bp spi-read FILE` / `bp spi-write FILE` | dump / write an SPI flash (flashrom, verifies) |
| `bp avr ARGS...` | `avrdude -c buspirate -P <dev> ARGS` |
| `bp i2c-scan` | probe `0x08..0x77` for devices that ACK |
| `bp cpld SVF` | program a CoolRunner-II CPLD over JTAG (→ `scripts/cpld-prog`) |
| `bp jtag ARGS...` | run `openocd` (see JTAG note below) |

Extra flags pass straight through, e.g. `bp spi-id -c W25Q32.V`, `bp avr -p m328p -U flash:r:dump.hex:i`,
`bp spi-read bios.bin -c MX25L6405D`.

## What it can program / analyze

| Target | Chips | How |
|---|---|---|
| **SPI flash / EEPROM** | 25-series NOR, SPI EEPROM | `bp spi-id` → `bp spi-read` / `bp spi-write` (flashrom) |
| **AVR microcontrollers** | ATmega / ATtiny (ISP) | `bp avr -p <part> -U flash:w:app.hex:i` |
| **I2C devices** | 24-series EEPROM, sensors, RTCs | `bp i2c-scan`; read/write by hand in `bp term` (I2C mode) |
| **CoolRunner-II CPLD** | XC2C64A etc. (JTAG) | `bp cpld design.svf` (docs/runbooks/cpld-program.md) |
| **UART devices** | any serial | `bp term` → UART mode, transparent-bridge macro `(1)` |
| **1-Wire** | DS18B20, iButton | `bp term` → 1-Wire mode |
| **Anything bit-level** | arbitrary | `bp term` raw-wire, or script it over pyserial (see `scripts/cpld-prog`) |
| **Voltage / frequency / PWM** | — | `bp volts`; `bp term` `f` (measure), `g` (PWM) |
| **Logic analyzer** | 4-channel, slow | `sigrok-cli` SUMP (experimental; firmware-dependent) |

**JTAG / SWD note.** OpenOCD's Bus Pirate JTAG needs the firmware's `OCD1` sub-mode, which exists only
on **v3** — this v4 cannot do JTAG through OpenOCD (the same reason `bp cpld` is a host bit-banger, not
OpenOCD; see the CPLD runbook). SWD over the generic raw-wire mode may work on v4 and is worth a try for
Cortex-M parts, but is unverified here.

## Pull-ups and voltage (v4 specifics)

The bus pull-ups are not wired to a fixed rail. In the terminal, `P` turns them on/off and `e` selects
the pull-up source — **3.3 V, 5 V, or external on Vpu** (new in v4, software-selectable, no jumper).
`bp volts` (or `v`) shows the live Vpullup reading. Supply the target's logic level on Vpu (or pick the
on-board 3.3 V / 5 V) before talking to an open-drain bus like I2C.

## Firmware

`bp info` prints the running firmware, bootloader, and PIC revision. The latest **stable community
firmware is v7.0** (the v8.0 tag is an older pre-release). This board was taken from the 2011 `v6.0-a3`
alpha up to **v7.0** (MC-41); the full procedure, with every gotcha, is in
**docs/runbooks/mplabx-pickit.md**, and the firmware images are in `reference/firmware/buspirate/`.

- **Firmware only (over USB):** short **PGC↔PGD** on the ICSP header, plug in → the bootloader comes up
  (`04d8:faff`); `pirate-loader --dev=<ttyACM> --hex=bp4.0-fw-7.0.hex`; remove the jumper and replug. No
  programmer needed.
- **Bootloader (over ICSP):** needs a **PIC programmer** -- a PICkit does it (`ipecmd -TPPK5
  -P24FJ256GB106 -F bp4-bootloader.hex -M -OL -W3.3` under `.#mplabx-fhs`). **An Arduino cannot** --
  its PIC programmers are PIC16/18 only, not the Bus Pirate's PIC24F.

## JP1 and the hardware

- **JP1** is the optional **external-power input header** (fitted with the rectifier diode **D3**). Fit
  it only to power the board from an external supply instead of USB; for USB-powered bench use, **leave
  JP1 unpopulated**. It plays no part in signaling or pull-ups.
- **ICSP header** (PGC/PGD/MCLR/VDD/VSS): bootloader entry and bootloader reflashing (above).
- The **Arduino** on the bench (currently an Uno, `2341:0043`) stays our **AVR ISP** and a possible
  **XSVF player** for CPLD/FPGA — it just can't touch the Bus Pirate's own PIC.
