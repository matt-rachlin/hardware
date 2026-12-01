# boards

Boards are authored as **atopile** code, not drawn in a GUI (MC-39; see
`docs/design/board-authoring.md`). One directory per board `<name>/`:

- `ato.yaml` + `*.ato` — the source: components and how their pins connect
- `layouts/` — the KiCad `.kicad_pcb` atopile generates, then laid out by hand (committed — the layout is real work)
- `build/` — generated netlist, BOM, logs (gitignored)
- `fab/`, `doc/` — gerbers/drill/pick-and-place per revision (never edited after sending); assembly notes, test results, photos

Build with `just ato-build <name>` inside `nix develop .#kicad`. Revisions are letters: rev A is the
first fabricated board. The first board is gated on an explicit go-ahead (MC-09).

generated_by: claude-fable-5-1; atopile-as-code flow by claude-opus-4-8 (D-61, MC-39)
