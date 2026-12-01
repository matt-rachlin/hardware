# /// script
# requires-python = ">=3.11"
# dependencies = ["reportlab>=4.0"]
# ///
"""Positive-resist process test artwork for home-etched boards (D-245).

Draws a 139.7 x 215.9 mm (5.5 x 8.5 in) test pattern, 1:1, black copper on clear, centred on a
US Letter page. Page 1 is the bottom plot (as drawn); page 2 is the same artwork mirrored for the
top of a double-sided board. Print at 100 % and check the rulers before exposing.

    uv run tools/process-test.py fab/transparencies/process-test.pdf

generated_by: claude-fable-5-1, 2026-10-22
"""

from __future__ import annotations

import sys
from pathlib import Path

from pcbart import Art
from reportlab.lib.pagesizes import letter
from reportlab.lib.units import mm
from reportlab.pdfgen import canvas

GENERATED_BY = "claude-fable-5-1"
DATE = "2026-10-22"
BOARD_W, BOARD_H = 139.7, 215.9  # mm, 5.5 x 8.5 in
PAGE_W, PAGE_H = letter[0] / mm, letter[1] / mm


def mil(x_mm: float) -> str:
    return f"{x_mm / 0.0254:.0f}"


def draw_board(a: Art, side: str) -> None:
    W, H = BOARD_W, BOARD_H
    a.black()

    # outline, corner fiducials, registration holes along the long edges
    a.c.setLineWidth(0.3 * mm)
    a.c.rect(a.ox * mm, a.oy * mm, W * mm, H * mm, stroke=1, fill=0)
    for fx in (6, W - 6):
        for fy in (6, H - 6):
            a.fiducial(fx, fy)
    for fy in (34, H / 2, H - 34):
        for fx in (3.5, W - 3.5):
            a.circle(fx, fy, 2.0)
            a.hole(fx, fy, 0.8)

    # header -------------------------------------------------------------------------------------
    a.text(
        W / 2, H - 6.5, f"m-sys PCB PROCESS TEST  {side}", 2.6, bold=True, anchor="c"
    )
    a.text(
        W / 2,
        H - 10.5,
        "139.7 x 215.9 mm (5.5 x 8.5 in)   print at 100 %   positive resist: black = copper",
        1.5,
        anchor="c",
    )
    a.text(
        W / 2,
        H - 13.5,
        f"generated_by: {GENERATED_BY}   {DATE}   D-245",
        1.3,
        anchor="c",
    )

    # rulers ---------------------------------------------------------------------------------------
    a.ruler_mm(14, H - 22.5, 100)
    a.ruler_in(14, H - 25.5, 4)

    # trace width ladder -------------------------------------------------------------------------
    y = H - 36
    a.text(6, y + 1.5, "TRACE WIDTH  mm / mil", 1.6, bold=True)
    widths = [0.15, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6, 0.8, 1.0, 1.5, 2.0]
    for i, w in enumerate(widths):
        yy = y - 2 - i * 3.3
        a.rect(6, yy - w / 2, 48, w)
        a.text(56, yy - 0.6, f"{w:.2f} / {mil(w)}", 1.4)

    # spacing ladder: pairs of 0.3 mm traces with a gap g -----------------------------------------
    x = 76
    a.text(x, y + 1.5, "GAP between 0.3 mm traces  mm / mil", 1.6, bold=True)
    gaps = [0.15, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6, 0.8, 1.0]
    for i, g in enumerate(gaps):
        yy = y - 2 - i * 3.6
        a.rect(x, yy + g / 2, 40, 0.3)
        a.rect(x, yy - g / 2 - 0.3, 40, 0.3)
        a.text(x + 42, yy - 0.6, f"{g:.2f} / {mil(g)}", 1.4)
    # three-trace bundle with 0.25 width and 0.25 gap, the fine-pitch escape case
    yy = y - 2 - 9 * 3.6
    for k in range(3):
        a.rect(x, yy - 1.0 + k * 0.5, 40, 0.25)
    a.text(x + 42, yy - 0.8, "3 x 0.25 / 0.25", 1.4)

    # equal width/gap combs, serpentines, checkerboard --------------------------------------------
    y = H - 82
    a.text(6, y + 1.5, "COMB  width = gap", 1.6, bold=True)
    for i, w in enumerate([0.15, 0.2, 0.25, 0.3, 0.4, 0.5]):
        cx = 6 + i * 12.5
        a.comb(cx, y - 15, w, 8, 13)
        a.text(cx + 7.5 * w, y - 17.5, f"{w:.2f}", 1.3, anchor="c")
    a.text(84, y + 1.5, "SERPENTINE 0.2/0.2  0.3/0.3   CHECKER 1 mm", 1.6, bold=True)
    a.serpentine(84, y - 15, 14, 0.2, 0.2)
    a.serpentine(102, y - 15, 14, 0.3, 0.3)
    a.checker(120, y - 15, 14, 1.0)

    # annular rings, isolated dots, slits in a fill, negative text -------------------------------
    y = H - 104
    a.text(6, y + 1.5, "ANNULAR  pad / 0.8 hole", 1.6, bold=True)
    for i, d in enumerate([1.2, 1.4, 1.6, 1.8, 2.0, 2.4, 3.0]):
        cx = 7.5 + i * 4.2
        a.circle(cx, y - 3, d)
        a.hole(cx, y - 3, 0.8)
        a.text(cx, y - 6.8, f"{d}", 1.1, anchor="c")
    a.text(6, y - 10, "ISOLATED DOT", 1.6, bold=True)
    for i, d in enumerate([0.2, 0.3, 0.4, 0.5, 0.7, 1.0, 1.5]):
        cx = 7.5 + i * 4.2
        a.circle(cx, y - 13.5, d)
        a.text(cx, y - 17, f"{d}", 1.1, anchor="c")

    a.text(44, y + 1.5, "SLITS in fill  0.10 .. 0.50", 1.6, bold=True)
    a.rect(44, y - 17, 34, 16.5)
    a.white()
    for i, s in enumerate([0.1, 0.15, 0.2, 0.25, 0.3, 0.4, 0.5]):
        a.rect(46.5 + i * 4.5, y - 15.5, s, 13.5)
    # isolated clear dots in the fill, the drill-dimple limit
    a.black()
    a.text(84, y + 1.5, "CLEAR DOTS in fill", 1.6, bold=True)
    a.rect(84, y - 17, 22, 16.5)
    a.white()
    for i, d in enumerate([0.3, 0.4, 0.5, 0.6, 0.8, 1.0]):
        a.circle(86.5 + i * 3.6, y - 8.5, d)
    a.black()
    a.text(109, y + 1.5, "NEGATIVE TEXT", 1.6, bold=True)
    a.rect(109, y - 17, 23, 16.5)
    a.white()
    for i, h in enumerate([1.0, 1.3, 1.6, 2.0, 2.5]):
        a.text(110.5, y - 3.5 - i * 3.0, f"{h} ABC 123", h, bold=True)
    a.black()

    # footprints ---------------------------------------------------------------------------------
    y = H - 126
    a.text(6, y + 1.5, "FOOTPRINTS", 1.6, bold=True)
    row1 = y - 8
    a.dip(14, row1, 8)
    a.label(14, row1 - 7.5, "DIP-8")
    a.soic(31, row1, 8, 1.27, 0.6, 1.55, 5.4)
    a.label(31, row1 - 7.5, "SOIC-8 1.27")
    a.soic(45, row1, 16, 0.65, 0.4, 1.5, 5.75)
    a.label(45, row1 - 7.5, "TSSOP-16 0.65")
    a.sot23(57, row1)
    a.label(57, row1 - 7.5, "SOT-23")
    a.sot223(68, row1)
    a.label(68, row1 - 7.5, "SOT-223")
    cx = 80
    for name, pw, ph, cen in (
        ("0402", 0.5, 0.6, 0.9),
        ("0603", 0.9, 1.0, 1.6),
        ("0805", 1.0, 1.3, 1.9),
        ("1206", 1.2, 1.6, 3.0),
    ):
        a.chip(cx, row1 + 1.5, pw, ph, cen)
        a.label(cx, row1 - 7.5 + (0 if name in ("0402", "0805") else 2.2), name)
        cx += 6.5
    a.to220(115, row1)
    a.label(115, row1 - 7.5, "TO-220")
    a.radial(130, row1)
    a.label(130, row1 - 7.5, "radial 2.5")

    row2 = y - 30
    a.dip(24, row2, 16)
    a.label(24, row2 - 7.5, "DIP-16  0.25 / 0.4 between pins")
    a.soic(50, row2, 16, 1.27, 0.6, 1.55, 5.4)
    a.label(50, row2 - 7.5, "SOIC-16 1.27")
    a.qfp(74, row2, 8, 0.8, 0.5, 1.5, 9.4)
    a.label(74, row2 - 8.5, "TQFP-32 0.8")
    a.qfp(96, row2, 12, 0.5, 0.3, 1.5, 9.4)
    a.label(96, row2 - 8.5, "LQFP-48 0.5")
    a.header(117, row2, 5, 2)
    a.label(117, row2 - 7.5, "header 2x5")
    a.axial(130, row2 + 3, 10.16, 1.8, 0.9)
    a.label(130, row2 - 2.5, "axial 10.16")
    a.thermal(130, row2 - 12)
    a.label(130, row2 - 20.5, "thermal")

    # resolution: siemens star, rings, text ladder ---------------------------------------------
    y = 44
    a.text(6, y + 1.5, "SIEMENS STAR 36", 1.6, bold=True)
    a.siemens(22, y - 18, 32, 36, 1.0)
    a.text(44, y + 1.5, "RINGS  0.15 .. 0.5", 1.6, bold=True)
    for i, w in enumerate([0.15, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6]):
        a.ring(60, y - 18, 6 + i * 4.2, w)
    a.text(82, y + 1.5, "TEXT  cap height mm", 1.6, bold=True)
    yy = y - 2.5
    for h in (0.8, 1.0, 1.2, 1.5, 2.0, 2.5, 3.0, 4.0):
        a.text(82, yy - h, f"{h} ABCgjq 0123", h)
        yy -= h + 1.3

    # bottom strip: toner density squares and a hatched fill ------------------------------------
    a.text(82, 8.5, "SOLID FILL", 1.4, bold=True)
    a.rect(82, 2.5, 20, 5)
    a.text(106, 8.5, "HATCH 0.3 / 1.0", 1.4, bold=True)
    for i in range(20):
        a.rect(106 + i * 1.0, 2.5, 0.3, 5)
    a.text(41, 3.5, "toner side faces the copper", 1.3, anchor="c")


def main(out: Path) -> None:
    c = canvas.Canvas(str(out), pagesize=letter)
    c.setTitle("m-sys PCB process test")
    c.setAuthor(GENERATED_BY)
    c.setSubject(f"positive-resist process test artwork, generated_by: {GENERATED_BY}")
    ox, oy = (PAGE_W - BOARD_W) / 2, (PAGE_H - BOARD_H) / 2

    # page 1: bottom, as drawn
    draw_board(Art(c, ox, oy), "BOTTOM  as drawn")
    c.showPage()
    # page 2: top, mirrored about the page's vertical axis
    c.saveState()
    c.translate(PAGE_W * mm, 0)
    c.scale(-1, 1)
    draw_board(Art(c, ox, oy), "TOP  mirrored")
    c.restoreState()
    c.showPage()
    c.save()
    print(f"wrote {out}  ({BOARD_W} x {BOARD_H} mm on Letter, 2 pages)")


if __name__ == "__main__":
    main(
        Path(
            sys.argv[1] if len(sys.argv) > 1 else "fab/transparencies/process-test.pdf"
        )
    )
