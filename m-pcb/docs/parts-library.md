# Parts in the project library

Every symbol in `library/symbols/m-pcb.kicad_sym` and footprint in `library/footprints/m-pcb.pretty`, where it came
from and what was checked. `tools/mojo_v3.py` regenerates the Mojo and merges in `library/symbols/vendored/*.sexp`.

| Part | Symbol | Footprint | Source | Checked |
| --- | --- | --- | --- | --- |
| Mojo V3 | `Mojo_V3` (3 units) | `Mojo-V3_facedown`, `Mojo-V3_upright` | see `docs/mojo-v3.md` | pin by pin against the vendor schematic |
| Z84C0020PEG | `Z84C0020PEG` | `DIP-40_W15.24mm` | KiCad `CPU:Z84C00xxP` flattened with its parent, `Package_DIP` | 40 pins, Zilog pinout |
| FM16W08-SG | `FM16W08-SG` | `SOIC-28W_7.5x17.9mm_P1.27mm` | KiCad `Memory_NVRAM`, `Package_SO` | 26 pins, 1 and 26 NC, standard 8K x 8 pinout |
| DS17887-5+ | `DS17887-5+` | `EDIP-24_W15.24mm_33.78x15.24mm` (hand drawn) | pin table from ADI DS17285-DS17887 rev 2, 24-pin column | pin 1 is PWR (Intel bus: ALE, RD, WR), NC at 2, 3, 16, 20, one GND at 12 |
| DM3AT-SF-PEJM5 | `DM3AT-SF-PEJM5` | `microSD_HC_Hirose_DM3AT-SF-PEJM5` | KiCad `Connector:Micro_SD_Card_Det_Hirose_DM3AT` flattened, `Connector_Card` | 8 card pins, DET_A/DET_B, shield |

KiCad's libraries are CC-BY-SA 4.0 with the exception that boards made with them carry no obligation.

## DS17887 notes

The EDIP is a module with the crystal and a lithium cell inside: hand or wave solder only, 85 C maximum, 9.4 mm
tall. Its body is exactly 600 mil wide, so the pins leave at the body edge and the silk long edges are drawn
between the pads. KS and the wake-up functions need VBAUX; if unused, ground both KS and VBAUX. PWR and IRQ are
open drain and need pull-ups. The -5 part runs 4.5 to 5.5 V; the Z80 and the F-RAM both accept 5 V, the Mojo's
I/O does not (3.3 V): level shifting between the Mojo and this bus is a design decision still to make.

generated_by: claude-fable-5-1, 2026-10-22

## Added 2026-10-22, evening: the shield's parts

| Part | Symbol | Footprint | Source | Checked |
| --- | --- | --- | --- | --- |
| Z84C0010VEG | `Z84C0010VEG` (hand drawn) | `PLCC-44_THT-Socket` (KiCad `Package_LCC`) | pin assignment read from Zilog PS0178 figure 2b (the scanned spec, rendered and read) | 44 pins, NC at 6, 12, 24, 25, VCC 13, GND 33 |
| DS3231SN | `DS3231SN` | `SOIC-16W_7.5x10.3mm_P1.27mm` | KiCad `Timer_RTC:DS3231M` renamed (identical pinout; pins 5 to 12 are the no-connects the datasheet grounds) | 16 pins |

Placement on the shield (centre of the shield at the origin of these numbers): U2 the PLCC socket body 15 mm
left of centre; U3 the F-RAM 12 mm right and 13.5 mm up; U4 the DS3231 12 mm right and 15 mm down; J1 the
card socket 30 mm right, turned so the card leaves through the right edge. The upright Mojo footprint's
courtyard is now only its three header strips and four holes, since the Mojo sits under the shield and
parts may go anywhere else. The board minimum clearance is 0.25 mm because the DM3AT's detect pads sit
0.25 mm from pad 8; the netclass clearance stays 0.3 mm for everything routed.

The panelizer loads footprints fresh from the project library for each copy: a duplicated footprint's rule
areas (the card socket's keepouts) did not follow the duplicate in KiCad 10's Python bindings.

## 2026-10-22, late: the shield is rethought

The Z80, the DS3231, their pull-ups, decoupling and the cell holder came off the shield (the symbols and
footprints stay in the library). Single-sided routing of the Z80 bus was tried with FreeRouting and left
60 of 113 connections unrouted; two-sided routing reached 13 to 22 unrouted with 39 to 79 vias, each a wire
to solder on a home-etched board. The owner then changed the shield's content:

| Part | Symbol | Footprint | Source | Notes |
| --- | --- | --- | --- | --- |
| RN2483A-I/RM | `RN2483A` (hand drawn) | `RN2483` (KiCad `RF_Module`) | pin table from Microchip DS50002346D table 1-1; datasheet in `datasheets/` | placed where the socket was, turned so RFH/RFL face the free left edge; 868 MHz uses RFH |

The shield now carries U1 the Mojo headers, U2 the RN2483A, U3 the FM16W08 and J1 the microSD socket, with
no nets yet. The Z80 netlist tool (`tools/wire.py`) and the FreeRouting driver (`tools/route.py`) were
removed with the Z80; the devShell keeps FreeRouting for the next routing pass.
