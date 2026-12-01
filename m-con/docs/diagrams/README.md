# diagrams

Wiring and schematic **diagrams authored as code** with [schemdraw](https://schemdraw.readthedocs.io)
(MC-39; see `docs/design/board-authoring.md`). Each `<name>.py` is self-contained and writes
`<name>.svg` beside itself; the runbooks embed the `.svg`.

```bash
nix develop -c just hw-diagram <name>   # render one   (default shell carries schemdraw)
nix develop -c just hw-diagrams         # render all *.py here
```

Both the `.py` source and the rendered `.svg` are committed (the SVG so docs render without a build
step; regenerate it whenever the source changes). Keep `schemdraw.Drawing(..., show=False)` for
headless rendering, and keep labels short — the no-matplotlib SVG backend estimates text width and can
clip a long caption out of the viewBox.

| Diagram | Used by |
|---|---|
| `cpld-jtag-wiring` | `docs/runbooks/cpld-program.md` — Bus Pirate v4 ↔ CoolRunner-II JTAG harness |

generated_by: claude-opus-4-8 (D-61)
