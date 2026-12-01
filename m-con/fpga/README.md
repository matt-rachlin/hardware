# fpga

RTL for the Mojo nexus node — a Spartan-6 (XC6SLX9) on an Embedded Micro Mojo V3, attached to
`m-admin`. The plan (see `docs/design/system-overview.md`) is for it to be m-con's communications
nexus, routing the framed protocol between nodes, and to drive a Newhaven NHD-2.23-12832UCY3
(SSD1305) 128×32 OLED over its 8-bit 8080 parallel bus.

## Building, simulating, loading

Design, simulate and lint in the open flow; build the bitstream with Xilinx ISE 14.7 through the
flake's `ise-fhs` environment (Spartan-6 place-and-route is ISE-only — yosys/nextpnr do not target
it — m-sys **D-152**). ISE is installed once at `~/opt/Xilinx`; see
`docs/runbooks/ise-install.md` (m-sys **D-206**). Loading goes over the board's AVR serial link
(`/dev/mojo`, the Mojo Loader protocol), not JTAG.

```bash
nix develop .#fpga         # iverilog, yosys, verilator
just fpga-sim  ssd1305     # compile fpga/rtl/*.v + fpga/sim/ssd1305_tb.v, run the testbench
just fpga-lint ssd1305     # verilator --lint-only + yosys elaborate/check (synthesisability)

just fpga-bitstream        # xst -> ngdbuild -> map -> par -> bitgen  =>  fpga/build/mojo_top.bit (+ .bin)
just mojo-flash            # write the .bin to the Mojo's flash (persists across power cycles)
just mojo-load             # or load to FPGA RAM only (cleared on power-off)
```

`scripts/fpga-build` drives ISE; `scripts/mojo-load` is the stdlib-only programmer (`load` /
`flash` / `verify` / `erase`), which enters the AVR bootloader — distinct from m-sys's own
`scripts/mojo` (D-152), the comms tool that talks to a *running* design without resetting it.
The Mojo V3 part is `xc6slx9-2tqg144`.

## Layout

| Path | Holds |
|---|---|
| `rtl/` | Synthesisable modules, one per file. |
| `sim/` | Self-checking testbenches (`<module>_tb.v`), Icarus Verilog. |
| `constraints/` | Pin constraints (`mojo.ucf`) for the ISE build. |
| `build/` | Simulator and ISE artifacts, including the `.bit`/`.bin` (gitignored). |
| `cpld/` | CoolRunner-II CPLD tree (`rtl/`, `constraints/`, `sim/`, `build/`) — a different part and a different ISE back end; see below (MC-38). |

## CPLD (CoolRunner-II XC2C64A)

The Dangerous Prototypes XC2C64A breakout is a CPLD, not an FPGA: same ISE, different back end —
**fit** (`cpldfit`), not place-and-route, and a **JEDEC** fuse map programmed straight over **JTAG**,
not a bitstream loaded over serial. Its design tree is `fpga/cpld/` (kept separate so the Mojo RTL is
never pulled into a CPLD synthesis).

```bash
nix develop .#fpga -c just cpld-lint  cpld_demo   # verilator + yosys
nix develop        -c just cpld-build cpld_demo   # fit -> fpga/cpld/build/cpld_demo.{jed,svf,xsvf}
scripts/cpld-prog fpga/cpld/build/cpld_demo.svf --dry-run   # check the vectors, no hardware
just cpld-flash cpld_demo /dev/ttyACM0            # program over JTAG with a Bus Pirate v4
```

`scripts/cpld-build` runs `xst -> ngdbuild -> cpldfit -> hprep6 -> iMPACT`. Programming is by
`scripts/cpld-prog`, a host JTAG engine that bit-bangs the Bus Pirate v4's stock raw-bitbang mode
(the v4 has no working JTAG firmware). The whole path — wiring, the Bus Pirate rationale, and the
Arduino fallback — is in `docs/runbooks/cpld-program.md`.

## Modules

| Module | What it does | Status |
|---|---|---|
| `oled_wr8080` | One timed 8080-mode byte write (CS/D-C/DB/WR, latched on the /WR rising edge). | done, lint-clean |
| `ssd1305` | 128×32 OLED driver: reset, the datasheet init sequence, and continuous page-addressed refresh of a 512-byte framebuffer read from external sync memory. | done; `ssd1305_tb` verifies all 558 writes (init + 4 pages × 128 data + display-on) |
| `mojo_top` | Mojo V3 top: 50 MHz clock, reset synchroniser; drives the SSD1305 with **four animated bar meters** (`COL_START=4`) and the HCMS-2911 with **cycling random digits** (LFSR + ~0.7 s timer), wired to the Mojo pins (`constraints/mojo.ucf`). | **built and flashed to hardware** (`xc6slx9-2tqg144`, all timing met); `mojo_top_tb` verifies the meter frame; verilator + yosys clean |
| `spi_slave` | Mode-0, MSB-first SPI **slave** (async SCK/CS/MOSI synchronised): the Nano-link byte engine (MC-31). | done; `spi_slave_tb` verifies rx bytes + MISO readback; **in `mojo_top`** |
| `spi_regs` | Register file behind `spi_slave`: the command/address protocol, drives the meter levels + HCMS digits, raises `host_active` (MC-33). | done; `spi_regs_tb` verifies writes, host_active, ID readback; **in `mojo_top`** |
| `hcms_display` | HCMS-2911 4-char LED driver: reset/wake (CW0 = 0x7F), then the 160-bit dot register from a 5×7 digit font (MC-32). | **built and flashed**; `hcms_display_tb` verifies the control word + dot bytes |
| `i2c_master` | Single-master I2C engine: START / STOP / write / read primitives, open-drain SCL/SDA. | done, lint-clean; **in `mojo_top`** and **`fram_demo`** (drives `ds3231`) |
| `ds3231` | DS3231 RTC reader over `i2c_master`: burst-reads the registers and decodes the time, OSF and temperature. | done; `ds3231_tb` (behavioural I2C slave) verifies the decode; **in `mojo_top`** (Phase C, MC-34) and **`fram_demo`** (MC-36, **hardware-verified**) |
| `fm16w08` | Parallel controller for the FM16W08 8 K×8 F-RAM: WE-controlled write, OE-controlled read, tri-stated DQ, per-access precharge; timing parameterised past the datasheet minima. | done; verified inside `fram_demo` (sim + fault-injection + **hardware**) |
| `uart_tx` | 8N1 UART transmitter, 500000 baud (the Mojo AVR-bridge rate) -- streams the report to `/dev/mojo`. | done, lint-clean; **in `fram_demo`** |
| `sd_spi` | SD-card bring-up over SPI mode (MC-37): init handshake (CMD0/8, ACMD41 loop, CMD58/CMD16), then a block-0 read that captures the `0x55AA` signature. Init runs ≤ 400 kHz then the byte engine switches to a **25 MHz** post-init clock (`CLK_DIV_FAST`); `INIT_RETRY` restarts the whole sequence on a hiccup. | **hardware-verified in `fram_demo`** (`i:K rd:K sg:55AA` at 25 MHz; retry observed recovering a stuck-idle card); `sd_spi_tb` (behavioural SD slave) |
| `fram_demo` | **v2 top** (MC-35/36/37): self-tests the FM16W08 (persistence / data-line / 8191-address march), reads the DS3231, and brings up an SD card (`sd_spi`), streaming a three-line pass/fail + live clock report over `uart_tx`. | **built and flashed; passes on the perfboard** (FRAM `D:P M:P R:P`, RTC ticking, SD `i:K rd:K sg:55AA`); persistence `P:F` there pending a `/WE` pull-up + power-cycle (MC-37 caveat); `fram_demo_tb` (+ behavioural FRAM/DS3231/SD slaves) and `fram_demo_fault_tb` |
| `fram_only` | FRAM-first validation top (MC-37): the `fm16w08` self-test alone (one-line report), used to bring the parallel bus up on the perfboard before combining with the RTC and SD. | done; `fram_only_tb`; built against `constraints/fram_only.ucf` |

**v2 (MC-35/36/37):** `fram_demo` is a second top-level, built with its own `constraints/fram_demo.ucf`
(`scripts/fpga-build fram_demo` -- the build now picks up a per-top `<top>.ucf`, falling back to
`mojo.ucf`). It brings up the **FM16W08 parallel F-RAM** (`fm16w08`), the **DS3231 RTC**
(`ds3231`+`i2c_master`) and an **SD card over SPI** (`sd_spi`) directly on the FPGA and reports all three
over the AVR serial bridge (`uart_tx`, read with m-sys `scripts/mojo`). All three are hardware-verified on
the perfboard; the SD read runs at a 25 MHz post-init clock and the init self-heals via retry. One caveat
carries forward: the FRAM persistence magic reads `P:F` on the perfboard because it does not survive an
FPGA reconfig (the FRAM control lines float Hi-Z during config and can glitch a write) -- the data-line and
march tests confirm the FRAM is otherwise fully functional, and a `/WE`/`/CE` pull-up plus a clean
power-cycle is the follow-up. `fram_only` is the FRAM-first bring-up top used before combining. The v1
`mojo_top` design below is untouched.

`mojo_top` instantiates `ssd1305`+`oled_wr8080` (meters), `hcms_display` (digits), `spi_slave`+`spi_regs`
(the Nano link, MC-33), and `ds3231`+`i2c_master` (the RTC, MC-34): the meters and HCMS free-run until
the host writes a register, then follow it; the RTC fields are snapshotted in `spi_regs` on each reading
and read back over registers `0x20..0x28`. The platform is a **Nano controller + FPGA peripheral hub**
(MC-29); the ATmega2561 `core` is dropped. The Nano's own firmware lives at
`firmware/arduino/nano-control/`.

## Pins — Mojo ↔ NHD-2.23-12832UCY3 OLED

From `constraints/mojo.ucf`. All Mojo I/O and the NHD panel are 3.3 V, so the link needs **no level
shifting**. SSD1305 latches each byte on the **rising** edge of /WR.

| Mojo pin | FPGA signal | OLED function | NHD pin |
|---|---|---|---|
| P21 P23 P26 P29 P32 P34 P40 P50 | `oled_db<0..7>` | D0..D7 (8080 data) | 7–14 |
| P80 | `oled_dc` | D/C (0=cmd, 1=data) | 4 |
| P82 | `oled_wr_n` | /WR | 5 |
| P83 | `oled_cs_n` | /CS | 17 |
| P84 | `oled_res_n` | /RES | 16 |
| P95 | `frame_tick` | — (heartbeat, one pulse/frame) | — |
| P56 | `clk` | — (Mojo's fixed 50 MHz) | — |
| P38 | `rst_n` | — (reset from the AVR) | — |

Strap/fixed pins (wire directly, not driven by the FPGA): **BS1, BS2 → 3.3 V** (selects 8-bit 8080),
**/RD (pin 6) → 3.3 V** (write-only), **VDD → 3.3 V**, **VSS → GND**; the module's charge-pump/bias
pins per the datasheet in `reference/datasheets/nhd-2.23-12832ucy3/`. Reserved for the net link
(MC-24, not in this RTL): `net_rx` P85, `net_tx` P88 → the `net` Uno through a 5 V↔3.3 V shifter.

Other peripheral pins (all in `constraints/mojo.ucf`): **HCMS-2911** `hcms_din/clk/rs/ce_n/rst_n/blank`
= P41/P43/P44/P45/P46/P48 (logic 3.3 V direct, VB = 5 V on the LEDs only); **Nano SPI link** `spi_sck`
P66, `spi_mosi` P67, `spi_cs_n` P70 (in, through 1k/2k dividers), `spi_miso` P74, `spi_irq` P75 (out,
direct); **DS3231 I2C** `scl` P39, `sda` P47 (open-drain, the module's own 4.7k pull-ups — P42 is not
bonded on the TQG144 package, so `sda` is P47, a free header pin between the HCMS pins).

## Next

- The nexus itself: a UART receiver/transmitter per node plus a router, speaking the m-con protocol
  (`docs/design/protocol.md`), with a framebuffer the router can write for the OLED.
- `FM16W08` FRAM on a dedicated parallel bus (Phase D, MC-29), read/written over registers `0x30+`.
- Set-time (from `net`'s NTP over the MC-24 link) and the DS3231 alarm as an IRQ source.
- Tune the SSD1305 AC timing (`WR_LOW`, `WR_HIGH`, `CS_SU`) against the datasheet on hardware.

generated_by: claude-fable-5-1; build/load flow, pins table, ISE integration, the SPI/RTC (Phase B/C) sections and the v2 FRAM+RTC+SD bring-up (MC-35/36/37) by claude-opus-4-8 (D-61)
