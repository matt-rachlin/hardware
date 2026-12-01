---
title: Programming the nodes
generated_by: claude-fable-5-1
---

# Programming the nodes

`core` (ATmega2561) is programmed over ISP by the Nano running the isp app (MC-04); the old serial AVRISP remains an alternative. `nano` and `net` (the Arduino boards) are programmed through their own bootloaders over USB. All recipes go through `tools/pgm.sh`, which reads these settings from the environment; `.envrc` carries this machine's values.

| Variable | Default | Meaning |
|---|---|---|
| `CORE_PROGRAMMER` | `arduino_as_isp` | avrdude id. Alternatives: `avrisp` (AVRISP firmware 1.x, STK500 v1), `avrispv2` (AVRISP firmware 2.x, STK500 v2) |
| `CORE_PORT` | `/dev/ttyUSB0` | serial device of the programmer; `.envrc` uses the FTDI board's `/dev/serial/by-id/` path |
| `CORE_BAUD` | 19200 for `arduino_as_isp`, 115200 otherwise | |
| `CORE_BITCLOCK` | none for `arduino_as_isp`, 8 otherwise | ISP clock period in microseconds for the AVRISP. SCK must stay under a quarter of the chip's clock: 8 (125 kHz) is safe at the factory 1 MHz. The Arduino firmware's SCK is fixed at 125 kHz. |
| `NANO_PORT` | `/dev/ttyUSB0` | the Nano's USB serial device; `.envrc` uses its `/dev/serial/by-id/` path |
| `NANO_BAUD` | `57600` | the older Nano loader; 115200 for a 2018+ Nano with optiboot |
| `NANO_PART` | `m328p` | `m168` for a Nano v2 |
| `NET_PORT`, `NET_BAUD`, `NET_PART` | `/dev/ttyACM0`, `115200`, `m328p` | the Uno, when it joins |
| `CONSOLE`, `CONSOLE_BAUD` | `/dev/ttyUSB1`, `9600` | the target console for `just term` |

## 1. Serial port access (once per host)

Serial devices belong to root and group `dialout`, so avrdude cannot open the Nano's port until the host grants access:

```bash
ls -l /dev/serial/by-id/ && id
```

m-sys's convention (D-120, D-152) is not `dialout` membership but a udev rule matched on the device's USB ids with `TAG+="uaccess"`, which gives whoever is logged in at the seat an ACL on that one device. On the host the Nano is plugged into, add this line inside the existing `services.udev.extraRules` block of its `hosts/<host>/default.nix` in m-sys (m-admin has one next to the Mojo rule; m-desk has one for the Razer devices):

```nix
    SUBSYSTEM=="tty", ATTRS{idVendor}=="0403", ATTRS{idProduct}=="6001", ATTRS{serial}=="AQ01L2PI", SYMLINK+="nano", TAG+="uaccess"
```

The serial number is this Nano's FT232RL, so a second FTDI adapter does not also become `/dev/nano`. Deploy the host the family way, `just deploy <host>` from the m-sys checkout on m-admin, then unplug and replug the Nano: `ls -l /dev/nano` shows the symlink and a `+` on the permissions, with no logout needed. m-sys's row for this rule on m-admin is D-199 (spec 1.43), as D-152 is for the Mojo; the rule sits next to the Mojo's in `hosts/m-admin/default.nix` and `bench-udev-retrigger` re-applies it to a board that was already attached, so a replug is only the fallback. `NANO_PORT` in `.envrc` uses the by-id path, which is the same on every host; `/dev/nano` works too once the rule is in.

The fallback, if a host should hand every serial device to the user permanently, is `"dialout"` in that host's `users.users.m.extraGroups`, followed by a deploy and a fresh login.

## 2. ISP wiring for core

6-pin ISP header, pin 1 marked:

| Pin | Signal | ATmega2561 pin | Nano as ISP |
|---|---|---|---|
| 1 | MISO | PB3 | D12 |
| 2 | VCC | VCC, from the target's own 3.3 V supply | nothing |
| 3 | SCK | PB1 | D13 |
| 4 | MOSI | PB2 | D11 |
| 5 | RESET | RESET | D10 |
| 6 | GND | GND | GND |

10-pin header: 1 MOSI, 2 VCC, 3 NC, 4 GND, 5 RESET, 6 GND, 7 SCK, 8 GND, 9 MISO, 10 GND.

The target runs at 3.3 V (MC-14) and the Nano at 5 V: SCK and MOSI are level shifted, MISO and RESET are direct, and the programmer never powers the target. `nano-as-isp.md` section 3 has the options.

The 100-pin ATmega2560 uses PE0/PE1 as its ISP data pins. The 64-pin 2561 uses the SPI pins PB2/PB3. Confirm in the datasheet's serial programming pin mapping table before wiring, and record the table number here.

## 3. Path A: the Nano as ISP (the plan)

`nano-as-isp.md` covers loading the isp app, the wiring and the reset capacitor. Once done:

```bash
just probe core     # signature and fuses, writes nothing
just fuses core     # the four bytes on their own lines
```

Expected signature: `0x1e9802`. Expected factory fuses: low `0x62`, high `0x99`, extended `0xff` (`fuses.md`).

## 4. Path B: the old Atmel AVRISP (alternative)

The original AVRISP talks RS-232 at 115200 baud through a true RS-232 adapter, not a TTL cable. Its firmware decides the protocol: 1.x speaks STK500 v1 (`avrisp`), the AVR Studio upgrade to 2.x speaks STK500 v2 (`avrispv2`). `just identify-programmer` tries both. Then:

```bash
export CORE_PROGRAMMER=avrispv2 CORE_PORT=/dev/ttyUSB1 CORE_BAUD=115200
```

The target must be powered by its own supply: the AVRISP takes its power from the target's VCC.

## 5. Flash core

```bash
just flash core blink      # builds, then writes and verifies firmware/build/core/blink/blink.hex
just verify core blink     # verify only
```

## 6. Flash nano or net (the Arduino boards)

No programmer needed: avrdude talks to the board's bootloader over USB, and the board auto-resets when the port opens.

```bash
just probe nano
just flash nano isp
just flash net blink      # the Uno, once it is plugged in
```

If the Nano has its 10 uF reset capacitor fitted, remove it first, since the capacitor defeats the auto-reset the bootloader needs.

## 7. Trouble

| Symptom | Likely cause |
|---|---|
| `Permission denied` on the port | Section 1. |
| `not in sync` or `timeout` before any signature | Wrong protocol or baud for the programmer, the Nano's reset capacitor missing or still fitted, wrong port. |
| `no device` | The target did not answer Programming Enable: power, RESET, ISP pins, clock. |
| `device signature = 0x000000` or `0xffffff` | Target unpowered, wiring, or a clock fuse pointing at a crystal that is not there (`fuses.md`, recovery). |
| Signature reads but flash verify fails | Long leads, missing decoupling, or (AVRISP) bit clock too fast. |
| Programs only the first 128 KB of the 2561 | The programmer path does not send the extended address command. The isp app's host test covers this; check with an app placed above 128 KB before relying on it. |
| The Nano or Uno does not answer | Wrong port or bootloader baud, the reset capacitor is fitted, or another program holds the port. |

generated_by: claude-fable-5-1
