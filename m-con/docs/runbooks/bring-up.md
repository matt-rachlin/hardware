---
title: Bringing up a bare ATmega2561
generated_by: claude-fable-5-1
---

# Bringing up a bare ATmega2561

For a chip on a breakout or adapter board on a breadboard, before any custom board exists. Fill the pin numbers from the datasheet pinout once it is in `reference/`.

## Minimum circuit
| Item | Notes |
|---|---|
| 3.3 V supply | Regulated (MC-14). Nothing on the ISP header powers the target; the old AVRISP, if ever used, takes its own power from this rail. |
| All VCC and GND pins | Every one, on all sides of the package. |
| 100 nF per VCC pin | As close to the pin as possible. |
| AVCC | Through a 10 uH inductor (or a link) from VCC, with its own 100 nF. Needed even when the ADC is unused. |
| AREF | 100 nF to GND, nothing else. |
| RESET | 10 k pull-up to VCC. Optional 100 nF to GND for noise, but omit it for programming through the Uno's D10. |
| XTAL1, XTAL2 | Leave open: the factory fuses use the internal RC. |
| ISP header | PB1 SCK, PB2 MOSI, PB3 MISO, RESET, VCC, GND. Level shifting between it and the 5 V Nano: `nano-as-isp.md`. |
| LED | PB7 through 330 ohm to GND (matches `firmware/boards/dev.h`). |
| Console | PE1 TXD0 to the adapter's RX, PE0 RXD0 to the adapter's TX, common GND. A 3.3 V-level adapter (TTL-232R-3V3 class), or a divider on the adapter's TX: a 5 V adapter's TX would exceed the pin rating. 9600 baud. |

## Sequence
1. Power up with nothing connected but the supply; check 3.3 V at the chip and that nothing warms up.
2. `just probe core`: signature `0x1e9802`. Record the fuse bytes in the lab note.
3. `just flash core blink`: LED blinks at 1 Hz.
4. `just term`: `tick n` lines. Garbage means F_CPU does not match the clock.
5. Write the lab note `lab/YYYY-MM-DD-first-light/` with what was measured.

generated_by: claude-fable-5-1
