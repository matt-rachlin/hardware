#!/usr/bin/env python3
# cpld-jtag-wiring -- Bus Pirate v4 <-> CoolRunner-II CPLD (JTAG header JT) programming harness.
# Source for docs/runbooks/cpld-program.md (MC-38/MC-39). Run `just hw-diagram cpld-jtag-wiring`
# (needs the default devShell's schemdraw) to regenerate the .svg beside this file.
# generated_by: claude-opus-4-8 (D-61)
import os
import schemdraw
from schemdraw import elements as elm

here = os.path.dirname(os.path.abspath(__file__))
base = os.path.join(here, "cpld-jtag-wiring")

# one row per wire: (Bus Pirate pin, JTAG signal, JT header pin, direction)
#   ">" Bus Pirate drives the CPLD   "<" CPLD drives back (TDO read)   "-" shared rail, no arrow
rows = [
    ("MOSI", "TDI", "5", ">"),
    ("CLK",  "TCK", "3", ">"),
    ("MISO", "TDO", "4", "<"),
    ("CS",   "TMS", "6", ">"),
    ("GND",  "GND", "2", "-"),
    ("+5V",  "V+",  "1", ">"),
]
n = len(rows)

with schemdraw.Drawing(file=base + ".svg", show=False) as d:
    d.config(fontsize=11)
    bp = d.add(elm.Ic(
        pins=[elm.IcPin(name=bpn, side="right", slot=f"{n-i}/{n}")
              for i, (bpn, _, _, _) in enumerate(rows)],
        edgepadW=0.6, edgepadH=0.4, pinspacing=1.0, label="Bus Pirate v4").at((0, 0)))
    jt = d.add(elm.Ic(
        pins=[elm.IcPin(name=f"{sig} ({jtp})", side="left", slot=f"{n-i}/{n}")
              for i, (_, sig, jtp, _) in enumerate(rows)],
        edgepadW=0.6, edgepadH=0.4, pinspacing=1.0, label="CPLD  JT").at((5.5, 0)))
    arrows = {">": "->", "<": "<-", "-": ""}
    for i, (_, _, _, dirn) in enumerate(rows):
        d.add(elm.Wire(arrow=arrows[dirn])
              .at(getattr(bp, f"inR{i+1}")).to(getattr(jt, f"inL{i+1}")))
    d.add(elm.Ground().at(bp.inR5))  # shared-ground reference marker
    d += (elm.Label().label("Vpu → +3V3 for pin highs; power via +5V")
          .at((4.5, -(n + 0.7))).color("#555555"))

print("wrote", base + ".svg")
