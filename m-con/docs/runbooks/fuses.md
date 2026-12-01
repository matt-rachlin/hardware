---
title: Fuses on the ATmega2561
generated_by: claude-fable-5-1
---

# Fuses on the ATmega2561

Fuse bits are inverted: a programmed bit reads 0. Values below are from memory of the datasheet's fuse tables and must be checked against `reference/datasheets/atmega2561/` before the first write. Any write is a decision in `docs/decisions.md` (MC-07).

## Factory values

| Byte | Value | Bits, 7 to 0 | Meaning |
|---|---|---|---|
| Low | `0x62` | CKDIV8=0, CKOUT=1, SUT=10, CKSEL=0010 | Internal 8 MHz RC, divided by 8: 1 MHz. No clock output. |
| High | `0x99` | OCDEN=1, JTAGEN=0, SPIEN=0, WDTON=1, EESAVE=1, BOOTSZ=00, BOOTRST=1 | JTAG on (PF4..PF7 taken), ISP on, watchdog off, EEPROM erased by chip erase, 8 KB boot section, reset goes to address 0. |
| Extended | `0xFF` | BODLEVEL=111 | Brown-out detection off. |

## Likely targets for a 3.3 V board (MC-14: 8 MHz at most)

| Byte | Value | Change |
|---|---|---|
| Low, internal RC at 8 MHz | `0xE2` | Only CKDIV8 switched off: the factory oscillator, eight times faster, no crystal needed. The natural first step. |
| Low, 8 MHz crystal | `0xFD` | Low-power crystal, 3 to 8 MHz range, slowest start-up, CKDIV8 off. `0xFF` (8 to 16 MHz range) also covers 8 MHz and is what 8 MHz Arduino boards ship with. |
| High | `0xD9` | JTAG off (frees PF4..PF7). `0xD8` additionally sets BOOTRST for a bootloader (MC-10). |
| Extended | `0xFD` | Brown-out at 2.7 V, right for a 3.3 V supply. Never `0xFC` (4.3 V) on this board: the chip would sit in reset. |

Cross-check: the Arduino Mega 2560 ships with low `0xFF`, high `0xD8`, extended `0xFD` at 5 V and 16 MHz; the 3.3 V, 8 MHz Arduino Pro boards use low `0xFF`, extended `0xFD`.

## Rules
1. Read first: `just fuses`. Record the values in the lab note for the session.
2. Never change CKSEL/SUT to a crystal or external clock unless that clock is physically on the board and working. A wrong clock fuse means ISP no longer works. Never select a clock above 8 MHz on the 3.3 V board.
3. Write one byte at a time, verify by reading back, and set `CORE_BITCLOCK` to match the new clock afterwards.
4. Do not touch SPIEN through ISP (it cannot be changed from ISP anyway) or the lock bits.
5. Leave JTAGEN alone until the pins are needed; re-enabling it is a plain fuse write.

Writing a byte, for the record and only after the above:

```bash
tools/pgm.sh core -U lfuse:w:0xFF:m
```

## Recovery from a wrong clock fuse
If the chip was set to an external crystal or clock that is missing, feed a clock into XTAL1 (an Arduino sketch toggling a pin at a few hundred kHz, or a function generator) and program with a slow `BITCLOCK`. The chip needs at most SCK below a quarter of that injected clock. High-voltage parallel programming is the last resort (STK500 board or an AVR Dragon).

generated_by: claude-fable-5-1
