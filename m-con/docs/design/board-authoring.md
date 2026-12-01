---
title: Authoring schematics and boards as code
generated_by: claude-opus-4-8 (D-61)
---

# Authoring schematics and boards as code

m-con is a text-and-code repository, so the hardware is authored the same way: schematics and boards
are **code that renders**, not files drawn in a GUI. This keeps them diffable (the reason KiCad was
chosen for layout in the first place, MC-09) and lets an agent author them directly. Two tracks, by
what you are making (MC-39):

| Track | Tool | Lives in | Shell | Output |
|---|---|---|---|---|
| Wiring / schematic **diagrams** (documentation) | **schemdraw** (Python) | `docs/diagrams/` | `default` | `.svg` |
| Fabricatable **boards** (netlist → PCB) | **atopile** (`.ato`) | `hardware/boards/` | `.#kicad` | KiCad netlist + `.kicad_pcb` + BOM |

KiCad itself (GUI **and** `kicad-cli` for headless ERC / SVG-PDF plot) is in the `.#kicad` shell for
laying out and checking what atopile emits, or for hand-drawn schematics if ever needed.

## Diagrams — schemdraw

Each diagram is a self-contained script `docs/diagrams/<name>.py` that writes `<name>.svg` beside
itself. Author with `schemdraw.elements`; render with:

```bash
nix develop -c just hw-diagram cpld-jtag-wiring   # one
nix develop -c just hw-diagrams                   # all of docs/diagrams/*.py
```

Runbooks embed the `.svg` (e.g. `docs/runbooks/cpld-program.md` shows the Bus Pirate ↔ CPLD harness).
Keep `schemdraw.Drawing(..., show=False)` so rendering stays headless, and keep text labels short — the
SVG backend (no matplotlib) estimates text width and can clip a long caption out of the viewBox.

## Boards — atopile

A board is an atopile project under `hardware/boards/<board>/`: an `ato.yaml` (naming the build entry)
and `.ato` source describing components and how their pins connect. The compiler solves the design and
emits a KiCad netlist, a `.kicad_pcb`, and a BOM, which you then lay out in KiCad (`.#kicad` shell).

```bash
nix develop .#kicad          # kicad + kicad-cli + atopile
just ato-validate <board>    # syntax + consistency, offline
just ato-build    <board>    # -> hardware/boards/<board>/build/ + layouts/
```

Minimal shape (syntax confirmed against atopile's own library; `import Electrical` is required to make
bare nets):

```
import Resistor
import Electrical

module App:
    r = new Resistor
    r.resistance = 1kohm +/- 5%
    r.package = "R0805"
    a = new Electrical
    b = new Electrical
    a ~ r.p1; r.p2 ~ b
```

**The one gotcha — part picking needs the network.** `ato build`'s "Picking parts" step resolves each
generic component (a `Resistor` of some value/package) to a real orderable MPN by calling atopile's
components API (`https://components.atopileapi.com`; override with `ATO_SERVICES_COMPONENTS_API_URL`).
Where that host is unreachable, the build fails at that step with a connection error. Two ways around
it when building offline:

1. **Pin an explicit footprint** so a component needs no picking, e.g. `footprint =
   "Resistor_SMD:R_0805_2012Metric"` (the pattern atopile's own `TestPoint` uses). You lose the
   value→MPN BOM, but the layout is complete and the build runs with no API call.
2. **Reach the API** — build on a host with access to `components.atopileapi.com`.

The nixpkgs atopile is 0.12.5 (upstream is ahead); it prints an out-of-date warning and a benign
"KiCAD config path not found" plugin warning, both harmless for the CLI build. If we outgrow it, SKiDL
(also in nixpkgs, `python3Packages.skidl`) is a fully offline alternative that emits a KiCad netlist
from local symbol libraries — worth a look before committing to a heavier path.

## Where the first board waits

MC-09 gates the *first* board on an explicit go-ahead ("confirm before the first schematic"). This
document and the tooling are that groundwork; the first real `hardware/boards/<board>/` is authored
when a board is actually wanted (a CPLD carrier, the Nano→CPLD level-shifter adapter, a v-next node).
