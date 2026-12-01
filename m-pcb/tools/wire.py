"""The shield's netlist: an ENC28J60 Ethernet circuit on the Mojo's SPI, with the Bel MagJack.

Writes the connections into board/m-pcb.kicad_sch as net labels on the pins (a label on a pin end
connects it), adds the support parts with their labels, and writes fab/nets.json for tools/route.py.
Run from the project root: `uv run tools/wire.py`. A rerun replaces what an earlier run added (its
uuids start with MARK).

The circuit follows Microchip DS39662E section 2 and figure 2-4: 25 MHz parallel crystal on OSC1/OSC2
with two load capacitors; 2.32 k 1 % on RBIAS; 10 uF low-ESR on VCAP; 0.1 uF on every VDD pin plus
10 uF bulk; TPOUT+/- through 49.9 ohm 1 % to the jack's TD+/TD-, the TX centre tap fed from +3V3 through
a ferrite bead and decoupled with 0.1 uF; TPIN+/- straight to RD+/RD-, each also through 49.9 ohm to a
node that the RX centre tap and a 0.1 uF to ground share; the jack's LEDs sunk by LEDA/LEDB through
180 ohm from +3V3 (sinking makes LEDB select full duplex at reset, section 2.6); the jack's common-mode
termination is inside the jack (Bel drawing page 2). SPI, INT, RESET, CLKOUT and WOL go to the Mojo's top
header; power is the Mojo's +3V3. The microSD socket stays unwired.

generated_by: claude-fable-5-1, 2026-10-22
"""

from __future__ import annotations

import json
import re
import uuid
from pathlib import Path

SCH = Path("board/m-pcb.kicad_sch")
LIB = Path("library/symbols/m-pcb.kicad_sym")
OUT = Path("fab/nets.json")
MARK = "a11ced00"

SV1 = lambda k: str(k)  # noqa: E731
SV2 = lambda k: str(50 + k)  # noqa: E731

# ENC28J60 (U2) pin -> net
ENC = {
    1: "VCAP",
    2: "GND",
    3: "CLKOUT",
    4: "/INT",
    5: "/WOL",
    6: "SO",
    7: "SI",
    8: "SCK",
    9: "/CS",
    10: "/RESET",
    11: "GND",
    12: "TPIN-",
    13: "TPIN+",
    14: "RBIAS",
    15: "+3V3",
    16: "TPOUT-",
    17: "TPOUT+",
    18: "GND",
    19: "+3V3",
    20: "+3V3",
    21: "GND",
    22: "GND",
    23: "OSC1",
    24: "OSC2",
    25: "+3V3",
    26: "LEDB",
    27: "LEDA",
    28: "+3V3",
}
# the Mojo end of the SPI and control lines, top header pins 5 to 12 (P51 P50 P41 P40 P35 P34 P33 P32)
MOJO = {
    "/CS": SV2(5),
    "SCK": SV2(6),
    "SI": SV2(7),
    "SO": SV2(8),
    "/INT": SV2(9),
    "/RESET": SV2(10),
    "CLKOUT": SV2(11),
    "/WOL": SV2(12),
}
# MagJack (J2) pins
JACK = {
    1: "TXCT",
    2: "TD+",
    3: "TD-",
    4: "TPIN+",
    5: "TPIN-",
    6: "RXTERM",
    7: "LEDA",
    8: "LED1A",
    9: "LED2A",
    10: "LEDB",
    "SH": "GND",
}
# two-pin parts: ref, value, symbol, footprint, pin 1 net, pin 2 net
PARTS = [
    (
        "Y1",
        "25MHz",
        "Crystal",
        "m-pcb:Crystal_SMD_5032-2Pin_5.0x3.2mm_HandSoldering",
        "OSC1",
        "OSC2",
    ),
    ("C1", "18p", "C", "m-pcb:C_0805_2012Metric", "OSC1", "GND"),
    ("C2", "18p", "C", "m-pcb:C_0805_2012Metric", "OSC2", "GND"),
    ("C3", "10u", "C", "m-pcb:C_0805_2012Metric", "VCAP", "GND"),
    ("C4", "100n", "C", "m-pcb:C_0805_2012Metric", "+3V3", "GND"),
    ("C5", "100n", "C", "m-pcb:C_0805_2012Metric", "+3V3", "GND"),
    ("C6", "100n", "C", "m-pcb:C_0805_2012Metric", "+3V3", "GND"),
    ("C7", "100n", "C", "m-pcb:C_0805_2012Metric", "+3V3", "GND"),
    ("C8", "100n", "C", "m-pcb:C_0805_2012Metric", "+3V3", "GND"),
    ("C9", "10u", "C", "m-pcb:C_0805_2012Metric", "+3V3", "GND"),
    ("C10", "100n", "C", "m-pcb:C_0805_2012Metric", "TXCT", "GND"),
    ("C11", "100n", "C", "m-pcb:C_0805_2012Metric", "RXTERM", "GND"),
    ("R1", "2.32k 1%", "R", "m-pcb:R_0805_2012Metric", "RBIAS", "GND"),
    ("R2", "49.9 1%", "R", "m-pcb:R_0805_2012Metric", "TPOUT+", "TD+"),
    ("R3", "49.9 1%", "R", "m-pcb:R_0805_2012Metric", "TPOUT-", "TD-"),
    ("R4", "49.9 1%", "R", "m-pcb:R_0805_2012Metric", "TPIN+", "RXTERM"),
    ("R5", "49.9 1%", "R", "m-pcb:R_0805_2012Metric", "TPIN-", "RXTERM"),
    ("R6", "180", "R", "m-pcb:R_0805_2012Metric", "+3V3", "LED1A"),
    ("R7", "180", "R", "m-pcb:R_0805_2012Metric", "+3V3", "LED2A"),
    ("FB1", "BLM21 80mA", "FerriteBead", "m-pcb:L_0805_2012Metric", "+3V3", "TXCT"),
]


def build_pads() -> dict[str, dict[str, str]]:
    pads: dict[str, dict[str, str]] = {"U1": {}, "U2": {}, "J2": {}}
    for pin, net in ENC.items():
        pads["U2"][str(pin)] = net
    for net, pad in MOJO.items():
        pads["U1"][pad] = net
    for pad in (SV1(1), SV1(3), SV1(50), SV2(1), SV2(3), SV2(50), "101"):
        pads["U1"][pad] = "GND"
    for pad in (SV1(4), SV2(4)):
        pads["U1"][pad] = "+3V3"
    for pin, net in JACK.items():
        pads["J2"][str(pin)] = net
    for ref, _v, _s, _f, n1, n2 in PARTS:
        pads[ref] = {"1": n1, "2": n2}
    return pads


def block(s: str, start: str, frm: int = 0) -> tuple[int, int]:
    i = s.index(start, frm)
    d, j = 0, i
    while True:
        if s[j] == "(":
            d += 1
        elif s[j] == ")":
            d -= 1
            if d == 0:
                return i, j + 1
        j += 1


def pin_points(libsym: str) -> dict[str, tuple[float, float, float]]:
    out, pos = {}, 0
    while True:
        try:
            i, j = block(libsym, "(pin ", pos)
        except ValueError:
            return out
        b = libsym[i:j]
        at = re.search(r"\(at ([-\d.]+) ([-\d.]+) ([-\d.]+)\)", b)
        num = re.search(r'\(number "([^"]+)"', b)
        out[num.group(1)] = (float(at.group(1)), float(at.group(2)), float(at.group(3)))
        pos = j


def uid() -> str:
    return MARK + str(uuid.uuid4())[8:]


def label(text: str, x: float, y: float, rot: float) -> str:
    just = "right" if rot == 180 else "left"
    return (
        f'\t(label "{text}"\n\t\t(at {x:.2f} {y:.2f} {rot:g})\n\t\t(effects\n\t\t\t(font\n\t\t\t\t(size 1.27 1.27)\n\t\t\t)\n'
        f'\t\t\t(justify {just} bottom)\n\t\t)\n\t\t(uuid "{uid()}")\n\t)\n'
    )


def instance(
    lib_id: str,
    ref: str,
    value: str,
    footprint: str,
    x: float,
    y: float,
    root: str,
    pins: list[str],
    su: str,
) -> str:
    pinlines = "\n".join(f'\t\t(pin "{n}"\n\t\t\t(uuid "{uid()}")\n\t\t)' for n in pins)
    return f'''\t(symbol
\t\t(lib_id "{lib_id}")
\t\t(at {x} {y} 0)
\t\t(unit 1)
\t\t(exclude_from_sim no)
\t\t(in_bom yes)
\t\t(on_board yes)
\t\t(dnp no)
\t\t(uuid "{su}")
\t\t(property "Reference" "{ref}" (at {x + 2.54} {y - 1.27} 0) (effects (font (size 1.27 1.27)) (justify left)))
\t\t(property "Value" "{value}" (at {x + 2.54} {y + 1.27} 0) (effects (font (size 1.27 1.27)) (justify left)))
\t\t(property "Footprint" "{footprint}" (at {x} {y} 0) (effects (font (size 1.27 1.27)) (hide yes)))
{pinlines}
\t\t(instances
\t\t\t(project "m-pcb"
\t\t\t\t(path "/{root}"
\t\t\t\t\t(reference "{ref}")
\t\t\t\t\t(unit 1)
\t\t\t\t)
\t\t\t)
\t\t)
\t)
'''


def main() -> None:
    sch = SCH.read_text()
    lib = LIB.read_text()
    root = re.search(r'\(uuid "([^"]+)"', sch).group(1)
    sch = re.sub(
        r'\t\((label|symbol)\b(?:(?!\n\t\)\n).)*?\(uuid "'
        + MARK
        + r'[^"]*"\)(?:(?!\n\t\)\n).)*?\n\t\)\n',
        "",
        sch,
        flags=re.S,
    )
    pads = build_pads()
    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text(json.dumps({"pads": pads, "parts": PARTS}, indent=1))

    def inst_of(lib_id: str, unit: int):
        pos = 0
        while True:
            i, j = block(sch, f'(symbol\n\t\t(lib_id "{lib_id}")', pos)
            b = sch[i:j]
            if re.search(r"\(unit %d\)" % unit, b):
                at = re.search(r"\(at ([-\d.]+) ([-\d.]+) ([-\d.]+)\)", b)
                return float(at.group(1)), float(at.group(2))
            pos = j

    def libpins(name: str, unit: int):
        i, j = block(lib, f'(symbol "{name}"')
        body = lib[i:j]
        ui, uj = block(body, f'(symbol "{name}_{unit}_1"')
        return pin_points(body[ui:uj])

    adds = []
    for lib_id, ref, units in (
        (
            "m-pcb:Mojo_V3",
            "U1",
            {1: range(1, 51), 2: range(51, 101), 3: range(101, 111)},
        ),
        ("m-pcb:ENC28J60-SO", "U2", {1: None}),
        ("m-pcb:08B0-1X1T-03-F", "J2", {1: None}),
    ):
        name = lib_id.split(":")[1]
        for unit, rng in units.items():
            sx, sy = inst_of(lib_id, unit)
            pts = libpins(name, unit)
            for pad, net in pads[ref].items():
                if rng is not None and (not pad.isdigit() or int(pad) not in rng):
                    continue
                if pad not in pts:
                    continue
                px, py, prot = pts[pad]
                adds.append(
                    label(
                        net,
                        sx + px,
                        sy - py,
                        180 if prot == 0 else 0 if prot == 180 else prot,
                    )
                )
    # the two-pin parts in rows below the chips, labels on both pins
    for k, (ref, value, sym, fp, n1, n2) in enumerate(PARTS):
        x = 50.8 + (k % 10) * 15.24
        y = 254.0 + (k // 10) * 22.86
        su = uid()
        adds.append(
            instance(f"m-pcb:{sym}", ref, value, fp, x, y, root, ["1", "2"], su)
        )
        pts = libpins(sym, 1)
        (p1x, p1y, _), (p2x, p2y, _) = pts["1"], pts["2"]
        adds.append(label(n1, x + p1x, y - p1y, 90))
        adds.append(label(n2, x + p2x, y - p2y, 270))
    for name in ("R", "C", "Crystal", "FerriteBead", "PWR_FLAG"):
        if f'(symbol "m-pcb:{name}"' not in sch:
            i, j = block(lib, f'(symbol "{name}"')
            entry = (
                lib[i:j]
                .replace(f'(symbol "{name}"', f'(symbol "m-pcb:{name}"', 1)
                .replace("\n", "\n\t\t")
            )
            li, lj = block(sch, "(lib_symbols")
            sch = sch[: lj - 1] + "\t\t" + entry + "\n\t" + sch[lj - 1 :]
    fx, fy = 50.8 + 10 * 15.24, 254.0 + 22.86
    su = uid()
    adds.append(
        instance("m-pcb:PWR_FLAG", "#FLG01", "PWR_FLAG", "", fx, fy, root, ["1"], su)
    )
    adds.append(label("GND", fx, fy, 270))
    k = sch.index("\t(sheet_instances")
    sch = sch[:k] + "".join(adds) + sch[k:]
    SCH.write_text(sch)
    nets = {n for p in pads.values() for n in p.values()}
    print(
        f"schematic: {sum(a.startswith(chr(9) + '(label') for a in adds)} labels, {len(PARTS) + 1} symbols; {len(nets)} nets; fab/nets.json written"
    )


if __name__ == "__main__":
    main()
