---
title: Building and programming the CoolRunner-II CPLD
generated_by: claude-opus-4-8 (D-61)
---

# Building and programming the CoolRunner-II CPLD

The Dangerous Prototypes CPLD breakout carries a Xilinx **XC2C64A** (CoolRunner-II, 64 macrocells,
VQ44), all I/O 3.3 V, core 1.8 V from the board's own regulators. It is a JTAG part: there is no SPI
flash to write, you shift the fuse pattern straight into the device. This runbook fits a design with
Xilinx ISE and programs it with a **Bus Pirate v4**, over four wires, no level shifting.

## Why the Bus Pirate does it the hard way

The obvious routes do not work on a Bus Pirate **v4**:

| Route | Why not on v4 |
|---|---|
| XSVF-player bonus firmware | Dropped from v4 firmware builds for space; it was a v3 feature. |
| OpenOCD `buspirate` driver | Needs the firmware's `OCD1` JTAG sub-mode, which v4 never shipped (the v4 port stalled). |

What every Bus Pirate does have, on stock firmware, is **raw-bitbang mode** (`BBIO1`): set and read the
five probe pins over USB. So `scripts/cpld-prog` is the JTAG engine itself -- it walks the TAP state
machine and shifts IR/DR on the host -- and the Bus Pirate is only the probe that wiggles the pins.
This is practical because `scripts/cpld-build` emits the SVF with iMPACT's *svfUseTime*: the long
erase/program pulses become `RUNTEST ... SEC` waits (about 1 s of host `sleep`), so only the ~28 kbit of
real IR/DR shifting is bit-banged (batched over USB, a few seconds). The all-clocks form would be ~10^6
bit-bangs and take half an hour; do not turn svfUseTime off.

If the Bus Pirate disappoints, the **Arduino fallback** at the end is the proven path.

## 1. Build the programming files

```bash
nix develop .#fpga -c just cpld-lint  cpld_demo      # verilator + yosys
nix develop        -c just cpld-build cpld_demo      # ISE: fit + emit .jed/.svf/.xsvf
```

`scripts/cpld-build` runs the CPLD flow (xst → ngdbuild → **cpldfit** → **hprep6** → **iMPACT**) and writes
`fpga/cpld/build/cpld_demo.{jed,svf,xsvf}`:

| File | For |
|---|---|
| `.jed`  | the JEDEC fuse map -- any Xilinx-aware programmer (iMPACT, xc3sprog) |
| `.svf`  | text JTAG -- our Bus Pirate player, OpenOCD, urjtag |
| `.xsvf` | compressed binary JTAG -- the Arduino/XAPP058 player (fallback) |

The example `cpld_demo.v` is a deliberately **combinational** bring-up (the breakout has no oscillator):
`led0=!btn`, `led1=btn`, `led2=1`, `led3=0`. Pins are auto-placed until you fill real ones in
`fpga/cpld/constraints/cpld_demo.ucf` from the breakout's header map (same as the FRAM/RTC/SD pins were).
For a different board pass the part: `just cpld-build my_design xc2c64a-7-vq44`.

## 2. Wire the Bus Pirate v4 to the JTAG header

Everything is 3.3 V on both sides, so the pins connect directly. Header **JT** on the breakout (6×1;
confirm against the silkscreen): `1`=V+, `2`=GND, `3`=TCK, `4`=TDO, `5`=TDI, `6`=TMS.

![Bus Pirate v4 to CPLD JTAG wiring](../diagrams/cpld-jtag-wiring.svg)

(Figure source: `docs/diagrams/cpld-jtag-wiring.py`; regenerate with `just hw-diagram cpld-jtag-wiring`.)

| Bus Pirate v4 | JTAG signal | → JT pin |
|---|---|---|
| MOSI | TDI | 5 |
| CLK  | TCK | 3 |
| MISO | TDO | 4 |
| CS   | TMS | 6 |
| GND  | GND | 2 |

Two more for levels and power:

- **Vpu → +3.3V** (jumper the Bus Pirate's own pull-up rail to its 3.3 V pin). The bitbang highs ride
  the pull-ups; without Vpu tied they never reach a solid 3.3 V. `scripts/cpld-prog` enables the
  pull-ups by default.
- **Power.** Simplest is to let the Bus Pirate feed the board: **+5V → JT pin 1 (V+)**, which the
  breakout's regulators turn into 3.3 V / 1.8 V. The player switches the supply on by default. If you
  power the board from its own USB/bench supply instead, **share GND**, still tie Vpu → 3.3 V, and run
  with `--no-power`.

## 3. Program

Dry-run first -- it parses the SVF and walks the TAP with no hardware, so it catches a bad build before
you touch the bench:

```bash
scripts/cpld-prog fpga/cpld/build/cpld_demo.svf --dry-run
# cpld-prog --dry-run: OK  ...  shift bits: 28060  TDO checks: 6  waits: 0.992 s  final TAP state: IDLE
```

Then program (the Bus Pirate is a CDC-ACM port; find it with `ls /dev/ttyACM*`):

```bash
just cpld-flash cpld_demo /dev/ttyACM0
# or: scripts/cpld-prog fpga/cpld/build/cpld_demo.svf --dev /dev/ttyACM0
```

A good run ends `cpld-prog: programmed OK (28060 shift bits, 6 checks, Ns)`. The six checks include the
device **IDCODE** (`0x_6E5_093` masked) and the program verify; a mismatch prints `FAILED` with the got
/ want values and exits non-zero. With real LED pins set, `led2` lights, `led3` stays dark, and `led0`/
`led1` swap when you press the button.

## 4. When it does not take

| Symptom | Likely cause / fix |
|---|---|
| `no BBIO1` | Not a Bus Pirate on `--dev`, or it is stuck in a mode. Unplug/replug, try `--dev /dev/ttyACM1`. |
| IDCODE mismatch, wiring confirmed | **TDO sample edge.** The player reads TDO on the TCK-low command (OpenOCD bitbang convention); if your unit needs the other edge the read is off by one. In `scripts/cpld-prog`, `shift()` reads `reply[2*i]` -- try `reply[2*i+1]`. |
| IDCODE reads all 0 / all 1 | TDO not connected, or Vpu not tied to 3.3 V (highs can't rise). Check MISO↔JT4 and the Vpu jumper. |
| Verify fails after program | Power too soft for the program pulse, or a marginal TCK wire. Shorten leads; power the board from its own supply and `--no-power`. |
| Very slow (minutes) | The SVF was built without svfUseTime. Rebuild with `just cpld-build` (it sets the preference). |

## 5. Fallback: the Arduino as an XSVF player

If the Bus Pirate route fights back, the battle-tested path is Xilinx **XAPP058**'s XSVF player running
on an MCU: the firmware plays the whole program locally (all the timing on-chip, seconds total) and the
host just streams `cpld_demo.xsvf` over serial once. The Nano (node `nano`) can carry it -- note it is a
**5 V** part and the XC2C64A is **not** 5 V tolerant, so its three driving lines need dropping to 3.3 V:

| Nano (5 V) | signal | to CPLD | shift |
|---|---|---|---|
| any GPIO | TCK | JT3 | 1k/2k divider (or level shifter) |
| any GPIO | TMS | JT6 | 1k/2k divider |
| any GPIO | TDI | JT5 | 1k/2k divider |
| any GPIO | TDO | JT4 | direct (3.3 V reads high on the 5 V input) |

This is more soldering than the Bus Pirate's four direct wires, which is why the Bus Pirate is the
primary route here. The player firmware is not yet in `firmware/` -- add it (adapting XAPP058's
`playxsvf`) only if we commit to this path.

## 6. The empty crystal pads

The pads on the back are an **optional external clock** (a CoolRunner-II has no on-chip oscillator).
They need a powered **can oscillator**, not a bare crystal -- there is no on-chip amplifier to start a
passive crystal. Programming needs no clock (JTAG carries its own TCK), and `cpld_demo` is combinational,
so leave them empty until a design needs a synchronous clock; then fit a 3.3 V can oscillator and
constrain it on its GCK pin.
