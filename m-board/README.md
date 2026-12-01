# m-board

A printed circuit board, from the first symbol to a populated board in a box, designed with open software
(KiCad for the schematic, layout and plots; FreeRouting for routing; gerbv to check the Gerbers). Started
2026-10-24. The board itself is not drawn yet: `board/m-board.kicad_pcb` has the layers, the rules and an
empty outline waiting at the grid origin.

## Where everything lives

| Path | Holds | Who fills it |
| --- | --- | --- |
| `board/` | the KiCad project: `m-board.kicad_pro`, `.kicad_sch`, `.kicad_pcb`, the project library tables | the design |
| `library/symbols/m-board.kicad_sym`, `library/symbols/vendored/` | symbols drawn for or copied into this project (seeded with everything collected in m-pcb: the Mojo V3, Z80 in DIP and PLCC, FM16W08, DS17887, DS3231, ENC28J60, the Bel MagJack, RN2483A, the microSD socket, R, C, crystal, ferrite bead, cell, power flag) | the design |
| `library/footprints/m-board.pretty/`, `library/3d/` | the matching footprints (15 so far) and 3D models | the design |
| `datasheets/` | one vendor PDF per part, `<manufacturer>-<part>.pdf`; the symbol's Datasheet field points here | the design |
| `parts/parts.csv` | the parts register: every part chosen, with MPN, the vendor part numbers (Mouser, Digi-Key, LCSC), stock on hand, price, where it was bought | sourcing |
| `parts/bom/` | `just bom`: the BOM from the schematic; `just bom-vendors`: Mouser and Digi-Key cart uploads, the JLCPCB assembly BOM, and `shortfalls.txt` naming what still lacks a vendor number | sourcing (regenerated, not committed) |
| `parts/orders/` | one note per order, `YYYY-MM-DD-<vendor>.md`: what, how many, price, order number, when it arrived | sourcing |
| `fab/gerbers/`, `fab/drill/` | `just gerbers`: RS-274X Gerbers and Excellon drills | making (regenerated) |
| `fab/transparencies/` | `just transparencies`: the two 1:1 photoplots for a positive-resist board at home | making (regenerated) |
| `fab/fab-house/` | `just fab-house`: the zip a fab house takes | making (regenerated) |
| `fab/panel/` | a panelised board when several fit one blank (tools/panel.py from m-pcb is the model) | making |
| `fab/reports/` | DRC and ERC reports from `just check` | checks (regenerated) |
| `assembly/` | `just cpl`: the pick-and-place file in JLCPCB's columns; `build-log.md`: what was soldered when, by whom, with what; `photos/` of the build | populating |
| `firmware/` | whatever runs on the board or talks to it: FPGA projects, MCU code, host-side tools | bring-up |
| `test/` | `bring-up.md`: the power-on checklist; `procedures.md`: how each function is tested; `measurements/`: scope shots, logs, the numbers | bring-up |
| `docs/` | `design.md` (the decisions and why, numbered), `sourcing.md` (how parts and boards are bought), `errata.md` (what is wrong with each revision and the fix) | everyone |
| `mechanical/` | `step/` exports of the board for a case, `drawings/` for panels, cut-outs and mounting | the box |
| `releases/` | `just release <rev>`: a frozen bundle per revision (Gerbers, drills, BOM, CPL, transparencies, reports, manifest) | making |
| `tools/` | `bom.py` (vendor carts, CPL); add `panel.py`, `wire.py` from m-pcb when a board needs them | the design |

## The loop

```bash
direnv allow                      # once; the flake pins the same KiCad as the desk
kicad board/m-board.kicad_pro     # draw: outline on Edge.Cuts from the grid origin, parts, nets, routing
just check                        # DRC and ERC, non-zero on a violation
just bom-vendors                  # carts for Mouser / Digi-Key, the JLCPCB BOM, the shortfall list
just transparencies               # home etch
just fab-house && just cpl        # a fab house, with or without assembly
just release A                    # freeze revision A under releases/A/
```

Design rules start where m-pcb's did: 0.3 mm track and clearance (0.25 mm board minimum for fine-pitched
parts), 1.0 mm copper to edge, 0.6 mm minimum hole, 1.6/0.8 mm vias; loosen them when the board goes to a
fab house, tighten nothing before the first etch says what the process resolves.

generated_by: claude-fable-5-1, 2026-10-24
