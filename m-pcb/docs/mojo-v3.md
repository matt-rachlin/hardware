# Mojo V3 on this board

The Mojo sits face down: its female headers press onto 2.54 mm male pin headers on this board (two 2x25,
one 2x5), so its component side faces us and its pattern is mirrored. Footprint `m-pcb:Mojo-V3_facedown`;
`Mojo-V3_upright` exists for the other orientation and must not be chosen by accident. Symbol `Mojo_V3`
has three units: A = SV1 (bottom edge: power, SUSPEND, DONE, JTAG, the reset pin P38), B = SV2 (top edge),
C = JP2 (the AVR's ADC inputs and AREF).

| Fact | Value | Source |
| --- | --- | --- |
| Outline | 78.74 x 63.5 mm, corners chamfered 2.22 mm | `v3.brd` rendered to SVG in cerkit/fritzing-parts (CC0) |
| Holes | 3.2 mm at (3.81, 3.81) from each corner | same |
| Headers | SV1 and SV2 2x25, JP2 2x5, 2.54 mm; pin 1 at the power end, square pad | same, square pads |
| Pin names | the Fritzing part's connector list | checked pin by pin against sheets 2 and 3 of the vendor schematic |
| Silk RAW | the +5V rail (USB VBUS through D1, or the barrel jack) | schematic sheet 3 |
| Silk +V | the regulated +3V3 | schematic sheet 3 |
| Pin 49 of SV1 | FPGA P38, pulled up, the reset button pulls it low | schematic sheets 2 and 3 |

Pads are numbered 1-50 (SV1), 51-100 (SV2), 101-110 (JP2). Pad 1.7 mm on a 1.0 mm drill. The header stack
gives about 8.5 mm between the boards: nothing taller than that under the Mojo, and nothing at all under its
micro-USB, which is on the short edge beside JP2 (from photographs; confirm with the board in hand).

Regenerate both footprints and the symbol with `uv run tools/mojo_v3.py`.

generated_by: claude-fable-5-1, 2026-10-22

## Z84C0020PEG (added 2026-10-22)

Zilog CMOS Z80 CPU, 20 MHz, DIP-40. Symbol `m-pcb:Z84C0020PEG` and footprint `m-pcb:DIP-40_W15.24mm` are
copied from the KiCad libraries (symbol `CPU:Z84C00xxP`, footprint `Package_DIP:DIP-40_W15.24mm`, CC-BY-SA 4.0
with the exception that designs using them carry no obligation); the copy lives in `library/symbols/vendored/`
and `library/footprints/`, so the project does not depend on the global tables. The datasheet slot is
`datasheets/zilog-z84c0020peg.pdf` (Zilog PS0178, the Z80 CPU product specification).
