# /// script
# requires-python = ">=3.12"
# ///
"""Generate the Mojo V3 footprints and symbol for library/.

Geometry from Embedded Micro's v3.brd as rendered to SVG (cerkit/fritzing-parts, CC0), pin order and
names from the same repository's Fritzing part, both checked against the vendor schematic
(datasheets/embedded-micro-mojo-v3-schematic.pdf, sheets 2 and 3) on 2026-10-22. Pad numbers run
SV1 1-50 -> 1-50, SV2 1-50 -> 51-100, JP2 1-10 -> 101-110.

generated_by: claude-fable-5-1, 2026-10-22
"""

from __future__ import annotations

import uuid
from pathlib import Path

# --- the board, Eagle coordinates in mm (x right, y up), from v3.brd ---------------------------
X0, X1, Y0, Y1 = (
    15.24,
    93.98,
    21.59,
    85.09,
)  # outline: 78.74 x 63.5 mm, corners chamfered 2.2225
CHAMFER = 2.2225
CX, CY = (X0 + X1) / 2, (Y0 + Y1) / 2
HOLES = [(19.05, 25.40), (90.17, 25.40), (19.05, 81.28), (90.17, 81.28)]  # 3.2 mm, M3
PITCH = 2.54
# SV2 along the top edge (y 81.28 outer row = odd pins, 78.74 inner = even), pin 1 at x 24.13
# SV1 along the bottom edge (y 27.94 inner row = odd pins, 25.40 outer = even), pin 1 at x 24.13
# JP2 on the left (x 21.59 inner column = odd pins, 19.05 outer = even), pin 1 at y 73.66, going down
SV1 = [
    ("GND", "power_in"),
    ("+5V", "passive"),
    ("GND", "power_in"),
    ("+3V3", "power_out"),
    ("SUSPEND", "output"),
    ("DONE", "output"),
    ("P58", "bidirectional"),
    ("P57", "bidirectional"),
    ("P67", "bidirectional"),
    ("P66", "bidirectional"),
    ("P75", "bidirectional"),
    ("P74", "bidirectional"),
    ("P79", "bidirectional"),
    ("P78", "bidirectional"),
    ("P81", "bidirectional"),
    ("P80", "bidirectional"),
    ("P83", "bidirectional"),
    ("P82", "bidirectional"),
    ("P85", "bidirectional"),
    ("P84", "bidirectional"),
    ("P88", "bidirectional"),
    ("P87", "bidirectional"),
    ("P93", "bidirectional"),
    ("P92", "bidirectional"),
    ("P95", "bidirectional"),
    ("P94", "bidirectional"),
    ("P98", "bidirectional"),
    ("P97", "bidirectional"),
    ("P100", "bidirectional"),
    ("P99", "bidirectional"),
    ("P102", "bidirectional"),
    ("P101", "bidirectional"),
    ("P105", "bidirectional"),
    ("P104", "bidirectional"),
    ("P112", "bidirectional"),
    ("P111", "bidirectional"),
    ("P115", "bidirectional"),
    ("P114", "bidirectional"),
    ("P117", "bidirectional"),
    ("P116", "bidirectional"),
    ("P119", "bidirectional"),
    ("P118", "bidirectional"),
    ("P121", "bidirectional"),
    ("P120", "bidirectional"),
    ("TMS", "input"),
    ("TDO", "output"),
    ("TDI", "input"),
    ("TCK", "input"),
    ("RST_P38", "bidirectional"),
    ("GND", "power_in"),
]
SV2 = [  # the top header's +3V3 is the same rail as SV1 pin 4, declared once (passive here)
    ("GND", "power_in"),
    ("+5V", "passive"),
    ("GND", "power_in"),
    ("+3V3", "passive"),
    ("P51", "bidirectional"),
    ("P50", "bidirectional"),
    ("P41", "bidirectional"),
    ("P40", "bidirectional"),
    ("P35", "bidirectional"),
    ("P34", "bidirectional"),
    ("P33", "bidirectional"),
    ("P32", "bidirectional"),
    ("P30", "bidirectional"),
    ("P29", "bidirectional"),
    ("P27", "bidirectional"),
    ("P26", "bidirectional"),
    ("P24", "bidirectional"),
    ("P23", "bidirectional"),
    ("P22", "bidirectional"),
    ("P21", "bidirectional"),
    ("P17", "bidirectional"),
    ("P16", "bidirectional"),
    ("P15", "bidirectional"),
    ("P14", "bidirectional"),
    ("P12", "bidirectional"),
    ("P11", "bidirectional"),
    ("P10", "bidirectional"),
    ("P9", "bidirectional"),
    ("P8", "bidirectional"),
    ("P7", "bidirectional"),
    ("P6", "bidirectional"),
    ("P5", "bidirectional"),
    ("P2", "bidirectional"),
    ("P1", "bidirectional"),
    ("P144", "bidirectional"),
    ("P143", "bidirectional"),
    ("P142", "bidirectional"),
    ("P141", "bidirectional"),
    ("P140", "bidirectional"),
    ("P139", "bidirectional"),
    ("P138", "bidirectional"),
    ("P137", "bidirectional"),
    ("P134", "bidirectional"),
    ("P133", "bidirectional"),
    ("P132", "bidirectional"),
    ("P131", "bidirectional"),
    ("P127", "bidirectional"),
    ("P126", "bidirectional"),
    ("P124", "bidirectional"),
    ("P123", "bidirectional"),
]
JP2 = [
    ("GND", "power_in"),
    ("AREF", "input"),
    ("A8", "input"),
    ("A9", "input"),
    ("A6", "input"),
    ("A7", "input"),
    ("A4", "input"),
    ("A5", "input"),
    ("A0", "input"),
    ("A1", "input"),
]
assert len(SV1) == 50 and len(SV2) == 50 and len(JP2) == 10


def mojo_xy(pad: int) -> tuple[float, float]:
    """Pad 1..110 -> Eagle (x, y) on the Mojo, y up."""
    if pad <= 50:  # SV1, bottom edge
        k = pad - 1
        return 24.13 + PITCH * (k // 2), 27.94 if k % 2 == 0 else 25.40
    if pad <= 100:  # SV2, top edge
        k = pad - 51
        return 24.13 + PITCH * (k // 2), 81.28 if k % 2 == 0 else 78.74
    k = pad - 101  # JP2, left side
    return (21.59 if k % 2 == 0 else 19.05), 73.66 - PITCH * (k // 2)


def footprint(name: str, mirror: bool) -> str:
    """mirror=True: the Mojo lies face down on male headers, so its pattern is mirrored in x."""
    sx = -1.0 if mirror else 1.0

    def k(
        x: float, y: float
    ) -> tuple[float, float]:  # Eagle (y up) -> KiCad (y down), centred
        return round(sx * (x - CX), 3), round(-(y - CY), 3)

    def u() -> str:
        return str(uuid.uuid4())

    def f(v: float) -> str:
        return f"{v:.3f}".rstrip("0").rstrip(".")

    out = [
        f'(footprint "{name}"',
        "\t(version 20241229)",
        '\t(generator "m-pcb/tools/mojo_v3.py")',
        '\t(generator_version "9.0")',
        '\t(layer "F.Cu")',
    ]
    descr = (
        "Embedded Micro Mojo V3 (Spartan-6 LX9), 78.74 x 63.5 mm, SV1 and SV2 2x25 plus JP2 2x5 at 2.54 mm, four 3.2 mm holes. "
        + (
            "FACE DOWN: the Mojo's female headers press onto 2.54 mm male pin headers on this board, so the Mojo is upside down and its pattern is mirrored; the USB and all its parts face this board, keep the area under it free of tall parts (headers give about 8.5 mm). "
            if mirror
            else "UPRIGHT: the Mojo sits component side up and this board carries female headers that the Mojo's pins (fitted underneath) plug into, or this board is a shield above it. "
        )
        + "Pads 1-50 SV1 (bottom edge, pin 1 at the power end), 51-100 SV2 (top edge), 101-110 JP2 (side). Source: v3.brd via cerkit/fritzing-parts (CC0), checked against the vendor schematic 2026-10-22. generated_by: claude-fable-5-1"
    )
    out += [
        f'\t(descr "{descr}")',
        '\t(tags "mojo fpga spartan6 embedded-micro module")',
        f'\t(property "Reference" "U" (at 0 -34.5 0) (layer "F.SilkS") (uuid "{u()}") (effects (font (size 1 1) (thickness 0.15))))',
        f'\t(property "Value" "{name}" (at 0 34.5 0) (layer "F.Fab") (uuid "{u()}") (effects (font (size 1 1) (thickness 0.15))))',
        f'\t(property "Footprint" "" (at 0 0 0) (layer "F.Fab") (hide yes) (uuid "{u()}") (effects (font (size 1.27 1.27) (thickness 0.15))))',
        f'\t(property "Datasheet" "" (at 0 0 0) (layer "F.Fab") (hide yes) (uuid "{u()}") (effects (font (size 1.27 1.27) (thickness 0.15))))',
        f'\t(property "Description" "" (at 0 0 0) (layer "F.Fab") (hide yes) (uuid "{u()}") (effects (font (size 1.27 1.27) (thickness 0.15))))',
        "\t(attr through_hole)",
    ]
    # outline with chamfered corners, on silk, fab and (expanded) courtyard
    c = CHAMFER
    poly = [
        (X0 + c, Y0),
        (X1 - c, Y0),
        (X1, Y0 + c),
        (X1, Y1 - c),
        (X1 - c, Y1),
        (X0 + c, Y1),
        (X0, Y1 - c),
        (X0, Y0 + c),
    ]
    for layer, w in (("F.SilkS", 0.12), ("F.Fab", 0.1)):
        for (ax, ay), (bx, by) in zip(poly, poly[1:] + poly[:1]):
            (x1, y1), (x2, y2) = k(ax, ay), k(bx, by)
            out.append(
                f'\t(fp_line (start {f(x1)} {f(y1)}) (end {f(x2)} {f(y2)}) (stroke (width {w}) (type solid)) (layer "{layer}") (uuid "{u()}"))'
            )
    if mirror:
        # face down: the whole Mojo body hangs over this board, so the courtyard is the body
        (cx1, cy1), (cx2, cy2) = k(X0, Y1), k(X1, Y0)
        out.append(
            f'\t(fp_rect (start {f(min(cx1, cx2))} {f(min(cy1, cy2))}) (end {f(max(cx1, cx2))} {f(max(cy1, cy2))}) (stroke (width 0.05) (type solid)) (fill no) (layer "F.CrtYd") (uuid "{u()}"))'
        )
    else:
        # upright shield: the Mojo is below, so only the header pins and the holes occupy this board
        strips = (
            (24.13 - 1.27, 25.40 - 1.27, 85.09 + 1.27, 27.94 + 1.27),
            (24.13 - 1.27, 78.74 - 1.27, 85.09 + 1.27, 81.28 + 1.27),
            (19.05 - 1.27, 63.50 - 1.27, 21.59 + 1.27, 73.66 + 1.27),
        )
        for ax, ay, bx, by in strips:
            (cx1, cy1), (cx2, cy2) = k(ax, ay), k(bx, by)
            out.append(
                f'\t(fp_rect (start {f(min(cx1, cx2))} {f(min(cy1, cy2))}) (end {f(max(cx1, cx2))} {f(max(cy1, cy2))}) (stroke (width 0.05) (type solid)) (fill no) (layer "F.CrtYd") (uuid "{u()}"))'
            )
        for hx, hy in HOLES:
            px, py = k(hx, hy)
            out.append(
                f'\t(fp_circle (center {f(px)} {f(py)}) (end {f(px + 1.85)} {f(py)}) (stroke (width 0.05) (type solid)) (fill no) (layer "F.CrtYd") (uuid "{u()}"))'
            )
    # labels: orientation, pin-1 arrows, header names
    label = (
        "MOJO V3 FACE DOWN (parts toward this board)" if mirror else "MOJO V3 UPRIGHT"
    )
    lx, ly = k(CX, CY)
    out.append(
        f'\t(fp_text user "{label}" (at {f(lx)} {f(ly)} 0) (layer "F.SilkS") (uuid "{u()}") (effects (font (size 1.5 1.5) (thickness 0.2))))'
    )
    out.append(
        f'\t(fp_text user "${{REFERENCE}}" (at {f(lx)} {f(ly + 3)} 0) (layer "F.Fab") (uuid "{u()}") (effects (font (size 1 1) (thickness 0.15))))'
    )
    for text, (ex, ey) in (
        ("SV1", (24.13 - 1.5, 26.67)),
        ("SV2", (24.13 - 1.5, 80.01)),
        ("JP2", (20.32, 73.66 + 2.2)),
    ):
        tx, ty = k(ex, ey)
        out.append(
            f'\t(fp_text user "{text}" (at {f(tx)} {f(ty)} 0) (layer "F.SilkS") (uuid "{u()}") (effects (font (size 0.8 0.8) (thickness 0.12))))'
        )
    usbx, usby = k(X0 + 6, CY)
    # the micro-USB sits on the short edge beside JP2 on the Mojo; from the board photos, not the brd: verify once
    out.append(
        f'\t(fp_text user "USB side (verify)" (at {f(usbx)} {f(usby)} 90) (layer "F.Fab") (uuid "{u()}") (effects (font (size 1 1) (thickness 0.15))))'
    )
    # pads
    for pad in range(1, 111):
        ex, ey = mojo_xy(pad)
        px, py = k(ex, ey)
        shape = "rect" if pad in (1, 51, 101) else "circle"
        out.append(
            f'\t(pad "{pad}" thru_hole {shape} (at {f(px)} {f(py)}) (size 1.7 1.7) (drill 1.0) (layers "*.Cu" "*.Mask") (remove_unused_layers no) (uuid "{u()}"))'
        )
    for hx, hy in HOLES:
        px, py = k(hx, hy)
        out.append(
            f'\t(pad "" np_thru_hole circle (at {f(px)} {f(py)}) (size 3.2 3.2) (drill 3.2) (layers "*.Cu" "*.Mask") (uuid "{u()}"))'
        )
    out += ["\t(embedded_fonts no)", ")"]
    return "\n".join(out) + "\n"


def symbol() -> str:
    def f(v: float) -> str:
        return f"{v:.2f}".rstrip("0").rstrip(".")

    units = [
        ("SV1 bottom header", SV1, 1),
        ("SV2 top header", SV2, 51),
        ("JP2 analog header", JP2, 101),
    ]
    out = [
        "(kicad_symbol_lib",
        "\t(version 20241209)",
        '\t(generator "m-pcb/tools/mojo_v3.py")',
        '\t(generator_version "9.0")',
        '\t(symbol "Mojo_V3"',
        "\t\t(pin_names (offset 1.016))",
        "\t\t(exclude_from_sim no)",
        "\t\t(in_bom yes)",
        "\t\t(on_board yes)",
        '\t\t(property "Reference" "U" (at -12.7 35.56 0) (effects (font (size 1.27 1.27)) (justify left)))',
        '\t\t(property "Value" "Mojo_V3" (at 0 35.56 0) (effects (font (size 1.27 1.27)) (justify left)))',
        '\t\t(property "Footprint" "m-pcb:Mojo-V3_facedown" (at 0 0 0) (effects (font (size 1.27 1.27)) (hide yes)))',
        '\t\t(property "Datasheet" "${KIPRJMOD}/../datasheets/embedded-micro-mojo-v3-schematic.pdf" (at 0 0 0) (effects (font (size 1.27 1.27)) (hide yes)))',
        '\t\t(property "Description" "Embedded Micro Mojo V3: Spartan-6 XC6SLX9 TQG144 with an ATmega32U4 USB loader; unit A = SV1 (bottom header, JTAG, DONE, SUSPEND, reset), unit B = SV2 (top header), unit C = JP2 (AVR ADC inputs, AREF). Silk RAW is +5V, silk +V is the regulated +3V3. Pin numbers are the footprint pads. generated_by: claude-fable-5-1" (at 0 0 0) (effects (font (size 1.27 1.27)) (hide yes)))',
        '\t\t(property "Manufacturer" "Embedded Micro (Alchitry)" (at 0 0 0) (effects (font (size 1.27 1.27)) (hide yes)))',
        '\t\t(property "MPN" "Mojo V3" (at 0 0 0) (effects (font (size 1.27 1.27)) (hide yes)))',
        '\t\t(property "ki_keywords" "mojo fpga spartan6" (at 0 0 0) (effects (font (size 1.27 1.27)) (hide yes)))',
        '\t\t(property "ki_fp_filters" "Mojo-V3*" (at 0 0 0) (effects (font (size 1.27 1.27)) (hide yes)))',
    ]
    for ui, (title, pins, base) in enumerate(units, 1):
        rows = (len(pins) + 1) // 2
        top = rows * 2.54 / 2 + 1.27
        out += [
            f'\t\t(symbol "Mojo_V3_{ui}_1"',
            f"\t\t\t(rectangle (start -12.7 {f(top)}) (end 12.7 {f(-top)}) (stroke (width 0.254) (type default)) (fill (type background)))",
            f'\t\t\t(text "{title}" (at 0 {f(top - 1.27)} 0) (effects (font (size 1 1))))',
        ]
        for i, (name, etype) in enumerate(pins):
            row = i // 2
            y = top - 2.54 - row * 2.54
            left = i % 2 == 0
            x, rot = (-17.78, 0) if left else (17.78, 180)
            num = base + i
            out.append(
                f'\t\t\t(pin {etype} line (at {f(x)} {f(y)} {rot}) (length 5.08) (name "{name}" (effects (font (size 1.27 1.27)))) (number "{num}" (effects (font (size 1.27 1.27)))))'
            )
        out.append("\t\t)")
    out += ["\t\t(embedded_fonts no)", "\t)", ")"]
    return "\n".join(out) + "\n"


def _blocks(body: str) -> list[str]:
    """Top-level (symbol ...) blocks of a library body, by balanced parentheses."""
    out, i = [], 0
    while True:
        i = body.find("(symbol ", i)
        if i < 0:
            return out
        depth, j = 0, i
        while True:
            if body[j] == "(":
                depth += 1
            elif body[j] == ")":
                depth -= 1
                if depth == 0:
                    break
            j += 1
        out.append(body[i : j + 1])
        i = j + 1


def merge_symbol(path: Path, generated: str) -> None:
    """Write the generated Mojo_V3 into the library, keeping every other symbol already there
    (library/symbols/vendored/*.sexp are copied in too, so KiCad's Z80 and friends survive a rerun)."""
    header, _, _ = generated.partition("\t(symbol ")
    mojo = _blocks(generated)[0]
    kept = [b for b in _blocks(path.read_text())] if path.exists() else []
    vendored = [
        extra.read_text().strip()
        for extra in sorted((path.parent / "vendored").glob("*.sexp"))
    ]
    vendored_names = {b.split('"')[1] for b in vendored}
    # vendored files win over whatever the library holds under the same name; Mojo_V3 is regenerated
    kept = [
        b
        for b in kept
        if not b.startswith('(symbol "Mojo_V3"')
        and b.split('"')[1] not in vendored_names
    ]
    kept += vendored
    body = "\n".join("\t" + b.replace("\n", "\n\t") for b in [mojo, *kept])
    path.write_text(header + body + "\n)\n")


if __name__ == "__main__":
    fp = Path("library/footprints/m-pcb.pretty")
    (fp / "Mojo-V3_facedown.kicad_mod").write_text(
        footprint("Mojo-V3_facedown", mirror=True)
    )
    (fp / "Mojo-V3_upright.kicad_mod").write_text(
        footprint("Mojo-V3_upright", mirror=False)
    )
    merge_symbol(Path("library/symbols/m-pcb.kicad_sym"), symbol())
    print("wrote 2 footprints and the symbol")
