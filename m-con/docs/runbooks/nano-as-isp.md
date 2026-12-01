---
title: The Arduino Nano as the ISP programmer for core
generated_by: claude-fable-5-1
---

# The Arduino Nano as the ISP programmer for core

The Nano (node `nano`) runs `firmware/apps/nano/isp`: our own C implementation of the STK500 v1 subset that avrdude uses for `-c arduino_as_isp`, modelled on the ArduinoISP sketch (MC-16). Nothing from the Arduino IDE is needed. It builds with the same toolchain as everything else and loads through the Nano's own bootloader. The Nano is dedicated to this job; the Unos are for other roles.

## 1. Which bootloader and chip it has

This Nano carries an FT232RL USB bridge, which points to the older bootloader (ATmegaBOOT at 57600 baud) rather than the optiboot loader at 115200 that Nanos made since 2018 ship with. Nano v3 boards have an ATmega328P; v2 boards an ATmega168. Ask the board rather than guess:

```bash
just probe nano                     # 57600, the default for this node
NANO_BAUD=115200 just probe nano    # optiboot, if the first does not sync
```

The signature line names the chip: `0x1e950f` is an ATmega328P, `0x1e9406` an ATmega168. For a 168, export `NANO_PART=m168` and build with `MCU=atmega168` in the environment. Record the answers in `inventory/parts.csv` and, if the baud differs, in `.envrc`.

## 2. Build, test and load the programmer firmware

```bash
just test                  # host test: the protocol engine against a simulated ATmega2561
just flash nano isp        # build and load through the bootloader
```

A heartbeat LED on D9, if fitted, starts pulsing about once a second.

## 3. Wire the Nano to the target: the target is a 3.3 V circuit

The Nano is a 5 V board and the target runs at 3.3 V (MC-14). A 5 V signal on a 3.3 V ATmega2561 input exceeds its absolute maximum rating (VCC + 0.5 V), so the two lines the Nano drives into the target, SCK and MOSI, must be shifted down. The other two need nothing: MISO is a 3.3 V output driving a 5 V input whose high threshold is 3.0 V, and the RESET pin is rated to 13 V, and the Nano only ever pulls it low or lets it go. Never connect the Nano's 5V pin to the target; the target has its own 3.3 V supply and the two share only ground.

| Nano | Between | ATmega2561 | 6-pin ISP header |
|---|---|---|---|
| D13 (SCK) | level shift, 5 V to 3.3 V | PB1 SCK | 3 |
| D11 (MOSI) | level shift, 5 V to 3.3 V | PB2 MOSI | 4 |
| D12 (MISO) | direct | PB3 MISO | 1 |
| D10 | direct, no divider to ground on this line | RESET | 5 |
| nothing | | VCC, from the target's own 3.3 V regulator | 2 |
| GND | | GND | 6 |

Any of these shifts SCK and MOSI:

| Option | How | Notes |
|---|---|---|
| Resistor divider, one per line | 1 k in series from the Nano pin, 2 k from the target pin to GND: 5 V becomes 3.3 V | Zero parts of note; fine at the 125 kHz SCK. Not on RESET: with the Nano released, 2 k to ground would hold the target in reset. |
| 74LVC125 or 74LVC244 powered from the target's 3.3 V | Nano pin in, target pin out; LVC inputs tolerate 5 V | The standard SD card shifter. MISO can bypass it. |
| BSS138 bidirectional module | HV side to the Nano's 5V and signals, LV side to the target's 3.3 V and signals | Works for all four lines including MISO; its own pull-ups are harmless here. |

The Nano's D7..D13 map to the same port pins as the Uno's, so ArduinoISP wiring diagrams apply unchanged apart from the shifting. Optional LEDs through 330 ohm to GND on the Nano: D9 heartbeat, D8 error, D7 programming.

Then fit a 10 uF capacitor between the Nano's RST and GND, positive to RST. avrdude pulls DTR when it opens the port, which would otherwise reset the Nano into its bootloader in the middle of a session. Remove the capacitor before loading anything else onto the Nano.

## 4. Use

`tools/pgm.sh` and `.envrc` already select `arduino_as_isp` on the Nano's port:

```bash
just probe core           # signature 0x1e9802 and the fuses, writes nothing
just flash core blink
```

SCK is fixed at 125 kHz: fine for the factory 1 MHz clock and anything faster. avrdude ignores `-B` for this programmer type, so no bit clock setting is needed.

## 5. Trouble

| Symptom | Cause |
|---|---|
| `not in sync` on `just probe nano` | Wrong bootloader baud (try 115200), or the reset capacitor is still fitted. |
| `not in sync` on `just probe core` | The capacitor is missing (the Nano reset into its bootloader), or the isp app is not what is loaded on it. |
| `no device` | The target did not answer Programming Enable: unpowered, RESET not reaching it, wrong ISP pins (PB2/PB3 on the 2561, not PE0/PE1), or SCK too fast for its clock. |
| Signature `0x000000` or `0xffffff` | Wiring or power. |
| Error LED on D8 lit | A malformed frame. avrdude resynchronises by itself; persistent errors mean a baud mismatch or noise on the USB serial link. |

## Reloading

The isp app is an app like any other: remove the capacitor, `just flash nano isp`, refit it. Since the Nano does nothing else, it can stay loaded.

generated_by: claude-fable-5-1
