"""Drawing primitives for 1:1 positive-resist artwork, shared by the m-pcb tools.

Coordinates are millimetres with the origin at the board's lower-left corner, y up. Black is copper.
generated_by: claude-fable-5-1, 2026-10-22
"""

from __future__ import annotations

import math

from reportlab.lib.units import mm
from reportlab.pdfgen import canvas


class Art:
    """All coordinates in mm, origin at the board's lower-left corner, y up."""

    def __init__(self, c: canvas.Canvas, ox: float, oy: float) -> None:
        self.c = c
        self.ox, self.oy = ox, oy

    # primitives ---------------------------------------------------------------------------------
    def rect(self, x: float, y: float, w: float, h: float, fill: int = 1) -> None:
        self.c.rect(
            (self.ox + x) * mm, (self.oy + y) * mm, w * mm, h * mm, stroke=0, fill=fill
        )

    def crect(self, cx: float, cy: float, w: float, h: float) -> None:
        self.rect(cx - w / 2, cy - h / 2, w, h)

    def circle(self, cx: float, cy: float, d: float) -> None:
        self.c.circle(
            (self.ox + cx) * mm, (self.oy + cy) * mm, d / 2 * mm, stroke=0, fill=1
        )

    def ring(self, cx: float, cy: float, d: float, w: float) -> None:
        self.c.setLineWidth(w * mm)
        self.c.circle(
            (self.ox + cx) * mm, (self.oy + cy) * mm, d / 2 * mm, stroke=1, fill=0
        )

    def oval(self, cx: float, cy: float, w: float, h: float) -> None:
        r = min(w, h) / 2
        self.c.roundRect(
            (self.ox + cx - w / 2) * mm,
            (self.oy + cy - h / 2) * mm,
            w * mm,
            h * mm,
            r * mm,
            stroke=0,
            fill=1,
        )

    def line(self, x1: float, y1: float, x2: float, y2: float, w: float) -> None:
        self.c.setLineWidth(w * mm)
        self.c.setLineCap(0)
        self.c.line(
            (self.ox + x1) * mm,
            (self.oy + y1) * mm,
            (self.ox + x2) * mm,
            (self.oy + y2) * mm,
        )

    def white(self) -> None:
        self.c.setFillColorRGB(1, 1, 1)
        self.c.setStrokeColorRGB(1, 1, 1)

    def black(self) -> None:
        self.c.setFillColorRGB(0, 0, 0)
        self.c.setStrokeColorRGB(0, 0, 0)

    def hole(self, cx: float, cy: float, d: float) -> None:
        """Clear centre in a pad: etched away, a drill-centring dimple."""
        self.white()
        self.circle(cx, cy, d)
        self.black()

    def text(
        self,
        x: float,
        y: float,
        s: str,
        h: float = 1.6,
        bold: bool = False,
        anchor: str = "l",
    ) -> None:
        """Text of cap height ~h mm. Helvetica cap height is ~0.72 of the point size."""
        size = h / 0.72 * mm / 1.0  # in points
        self.c.setFont("Helvetica-Bold" if bold else "Helvetica", size)
        px, py = (self.ox + x) * mm, (self.oy + y) * mm
        if anchor == "l":
            self.c.drawString(px, py, s)
        elif anchor == "c":
            self.c.drawCentredString(px, py, s)
        else:
            self.c.drawRightString(px, py, s)

    # compound features ----------------------------------------------------------------------------
    def fiducial(self, cx: float, cy: float) -> None:
        self.circle(cx, cy, 1.5)
        self.ring(cx, cy, 4.0, 0.25)
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            self.line(cx + dx * 2.6, cy + dy * 2.6, cx + dx * 5, cy + dy * 5, 0.2)

    def ruler_mm(self, x: float, y: float, length: float) -> None:
        self.line(x, y, x + length, y, 0.25)
        for i in range(int(length) + 1):
            t = 3.5 if i % 10 == 0 else 2.2 if i % 5 == 0 else 1.2
            self.line(x + i, y, x + i, y + t, 0.15)
            if i % 10 == 0:
                self.text(x + i, y + 4.2, str(i), 1.4, anchor="c")
        self.text(x + length + 2, y + 0.5, "mm", 1.4)

    def ruler_in(self, x: float, y: float, inches: int) -> None:
        length = inches * 25.4
        self.line(x, y, x + length, y, 0.25)
        n = inches * 10
        for i in range(n + 1):
            t = 3.5 if i % 10 == 0 else 2.2 if i % 5 == 0 else 1.2
            px = x + i * 2.54
            self.line(px, y, px, y - t, 0.15)
            if i % 10 == 0:
                self.text(px, y - 5.6, str(i // 10), 1.4, anchor="c")
        self.text(x + length + 2, y - 1.6, "in", 1.4)

    def comb(self, x: float, y: float, w: float, n: int, h: float) -> None:
        """n vertical bars of width w separated by gaps of w."""
        for i in range(n):
            self.rect(x + i * 2 * w, y, w, h)

    def serpentine(self, x: float, y: float, size: float, w: float, g: float) -> None:
        pitch = w + g
        n = int(size // pitch)
        for i in range(n):
            yy = y + i * pitch
            self.rect(x, yy, size, w)
            if i < n - 1:
                if i % 2 == 0:
                    self.rect(x + size - w, yy, w, pitch + w)
                else:
                    self.rect(x, yy, w, pitch + w)

    def checker(self, x: float, y: float, size: float, sq: float) -> None:
        n = int(size // sq)
        for i in range(n):
            for j in range(n):
                if (i + j) % 2 == 0:
                    self.rect(x + i * sq, y + j * sq, sq, sq)

    def siemens(self, cx: float, cy: float, d: float, spokes: int, hub: float) -> None:
        path = self.c.beginPath()
        for k in range(spokes):
            a0 = 2 * math.pi * k / spokes
            a1 = a0 + math.pi / spokes
            path.moveTo(
                (self.ox + cx + hub / 2 * math.cos(a0)) * mm,
                (self.oy + cy + hub / 2 * math.sin(a0)) * mm,
            )
            path.lineTo(
                (self.ox + cx + d / 2 * math.cos(a0)) * mm,
                (self.oy + cy + d / 2 * math.sin(a0)) * mm,
            )
            path.lineTo(
                (self.ox + cx + d / 2 * math.cos(a1)) * mm,
                (self.oy + cy + d / 2 * math.sin(a1)) * mm,
            )
            path.lineTo(
                (self.ox + cx + hub / 2 * math.cos(a1)) * mm,
                (self.oy + cy + hub / 2 * math.sin(a1)) * mm,
            )
            path.close()
        self.c.drawPath(path, stroke=0, fill=1)

    # footprints -------------------------------------------------------------------------------------
    def label(self, cx: float, y: float, s: str) -> None:
        self.text(cx, y, s, 1.3, anchor="c")

    def dip(self, cx: float, cy: float, n: int, span: float = 7.62) -> None:
        per = n // 2
        x0 = cx - (per - 1) * 2.54 / 2
        for i in range(per):
            for side in (-1, 1):
                x, y = x0 + i * 2.54, cy + side * span / 2
                if i == 0 and side == -1:
                    self.crect(x, y, 1.6, 2.4)  # pin 1 square
                else:
                    self.oval(x, y, 1.6, 2.4)
                self.hole(x, y, 0.8)
        # traces between pads: one 0.25 mm trace between pins, three 0.3 mm traces between rows
        if per >= 4:
            x = x0 + 1.27
            self.rect(x - 0.125, cy - span / 2 - 1.2, 0.25, span + 2.4)
            x = x0 + 2.54 + 1.27
            self.rect(x - 0.2, cy - span / 2 - 1.2, 0.4, span + 2.4)
            for k in (-1, 0, 1):
                self.rect(x0 - 1.2, cy + k * 1.2 - 0.15, (per - 1) * 2.54 + 2.4, 0.3)

    def soic(
        self,
        cx: float,
        cy: float,
        n: int,
        pitch: float,
        pad_w: float,
        pad_l: float,
        span: float,
    ) -> None:
        per = n // 2
        x0 = cx - (per - 1) * pitch / 2
        for i in range(per):
            for side in (-1, 1):
                self.crect(x0 + i * pitch, cy + side * span / 2, pad_w, pad_l)
        self.crect(cx, cy, span - pad_l - 0.6, 0.25)  # a trace through the body gap

    def qfp(
        self,
        cx: float,
        cy: float,
        per: int,
        pitch: float,
        pad_w: float,
        pad_l: float,
        span: float,
    ) -> None:
        s0 = -(per - 1) * pitch / 2
        for i in range(per):
            p = s0 + i * pitch
            for side in (-1, 1):
                self.crect(cx + p, cy + side * span / 2, pad_w, pad_l)
                self.crect(cx + side * span / 2, cy + p, pad_l, pad_w)
        self.circle(
            cx - span / 2 + pad_l + 0.6, cy + span / 2 - pad_l - 0.6, 0.6
        )  # pin 1 dot
        self.text(cx, cy - 0.5, f"{pitch} mm", 1.2, anchor="c")

    def chip(
        self, cx: float, cy: float, pad_w: float, pad_h: float, centers: float
    ) -> None:
        self.crect(cx - centers / 2, cy, pad_w, pad_h)
        self.crect(cx + centers / 2, cy, pad_w, pad_h)

    def sot23(self, cx: float, cy: float) -> None:
        self.crect(cx - 0.95, cy - 1.1, 0.9, 1.1)
        self.crect(cx + 0.95, cy - 1.1, 0.9, 1.1)
        self.crect(cx, cy + 1.1, 0.9, 1.1)

    def sot223(self, cx: float, cy: float) -> None:
        for i in (-1, 0, 1):
            self.crect(cx + i * 2.3, cy - 3.2, 1.2, 2.2)
        self.crect(cx, cy + 3.2, 3.6, 2.2)

    def to220(self, cx: float, cy: float) -> None:
        for i in (-1, 0, 1):
            x = cx + i * 2.54
            self.oval(x, cy, 2.0, 3.0)
            self.hole(x, cy, 1.0)

    def header(self, cx: float, cy: float, cols: int, rows: int) -> None:
        for i in range(cols):
            for j in range(rows):
                x = cx + (i - (cols - 1) / 2) * 2.54
                y = cy + (j - (rows - 1) / 2) * 2.54
                if i == 0 and j == 0:
                    self.crect(x, y, 1.7, 1.7)
                else:
                    self.circle(x, y, 1.7)
                self.hole(x, y, 1.0)

    def axial(
        self, cx: float, cy: float, pitch: float, pad: float, drill: float
    ) -> None:
        for s in (-1, 1):
            self.circle(cx + s * pitch / 2, cy, pad)
            self.hole(cx + s * pitch / 2, cy, drill)
        self.rect(
            cx - pitch / 2 + pad / 2, cy - 0.3, pitch - pad, 0.6
        )  # body-side trace of 0.6

    def radial(self, cx: float, cy: float) -> None:
        for s in (-1, 1):
            self.circle(cx + s * 1.25, cy, 1.6)
            self.hole(cx + s * 1.25, cy, 0.8)
        self.ring(cx, cy, 5.2, 0.2)

    def thermal(self, cx: float, cy: float) -> None:
        """A pad inside a fill with four 0.4 mm spokes and a 0.4 mm clearance ring."""
        self.rect(cx - 6, cy - 6, 12, 12)
        self.white()
        self.circle(cx, cy, 3.4)
        self.black()
        self.circle(cx, cy, 2.6)
        for a in (45, 135, 225, 315):
            r = math.radians(a)
            self.line(
                cx + 1.2 * math.cos(r),
                cy + 1.2 * math.sin(r),
                cx + 1.8 * math.cos(r),
                cy + 1.8 * math.sin(r),
                0.4,
            )
        self.hole(cx, cy, 1.0)
