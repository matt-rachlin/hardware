# m-pcb

A shield for the Mojo V3: 78.74 x 62 mm, it sits on top of the Mojo with 2.54 mm male pin headers pointing
straight down into the Mojo's female headers (footprint `m-pcb:Mojo-V3_upright`, the Mojo's own outline
trimmed 0.75 mm per side). Shields stack with stackable headers. The 130 x 230 mm double-sided
positive-presensitised copper board is the panel: `just panel` lays five shields on it (a 2 x 2 block turned
90 degrees and one as drawn, 2 mm gaps and edges), and `just panel-transparencies` plots both sides of the
whole panel with the shield outlines as thin etched cut guides. Every tool is open source: KiCad for the
design, the plots and the panelizer (its Python bindings), gerbv to check the Gerbers.

## Layout

| Path | Holds |
| --- | --- |
| `board/` | the KiCad project: `m-pcb.kicad_pro`, `.kicad_sch`, `.kicad_pcb`, the project library tables |
| `library/symbols/m-pcb.kicad_sym` | symbols drawn or edited for this board |
| `library/footprints/m-pcb.pretty/` | footprints drawn or edited for this board |
| `library/3d/` | STEP or WRL models those footprints reference |
| `datasheets/` | one vendor PDF per part, named `<manufacturer>-<part>.pdf` (see its README) |
| `parts/` | `parts.csv`, the parts register: what is chosen, bought, in the drawer; `bom.csv` from `just bom` |
| `fab/gerbers/` | `just gerbers`: Gerbers and drill files (not committed; regenerate) |
| `fab/transparencies/` | `just transparencies` (one shield) and `just panel-transparencies` (the panel): the photoplots (not committed; regenerate) |
| `fab/panel/` | `just panel`: the panel board, its DRC report and drill file (not committed; regenerate) |
| `tools/` | `mojo_v3.py` (the Mojo footprints and the symbol library merge), `panel.py` (the panelizer) |
| `docs/` | design notes, measurements, what was decided and why |

## Working

```bash
direnv allow        # once; the flake pins the same KiCad as the desk
kicad board/m-pcb.kicad_pro
just check          # DRC and ERC
just transparencies # fab/transparencies/m-pcb-top-mirrored.pdf and m-pcb-bottom.pdf
just gerbers && just view
just panel-check && just panel-transparencies   # the 130 x 230 panel, five shields
```

## The shield and the panel

The shield outline is 78.74 x 62 mm on `Edge.Cuts`, its top-left 40 mm from the left and 33.5 mm from the top
of the A4 sheet; the Mojo footprint sits at its centre, so the four 3.2 mm holes line up with the Mojo's. Two
copper layers, 1.6 mm. Design rules start conservative for home etching: 0.3 mm minimum track and clearance,
1.0 mm copper-to-edge, 0.6 mm minimum hole, 1.6/0.8 mm vias. The full Mojo width would fit the panel only
three times; at 62 mm it fits five. Cut the panel along the etched guide lines; the shields' mounting holes,
which have rings on both sides, are the registration marks for aligning the two transparencies.

## Positive resist, the plot rules

| Rule | Why |
| --- | --- |
| Copper is black, everything else clear (a positive plot) | positive resist dissolves where light reaches it; the black keeps the copper |
| Top plot mirrored, bottom plot as drawn | so the printed side of each sheet lies against the copper it exposes; print side down stops light creeping under the ink |
| Print at 100 %, never fit to page; measure the outline | the drill holes have to meet from both sides |
| Register the two sheets on the outline corners before exposing | both sides share the drill origin on the board's corner |

generated_by: claude-fable-5-1, 2026-10-22
