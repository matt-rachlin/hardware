# /// script
# requires-python = ">=3.11"
# dependencies = ["reportlab>=4.0"]
# ///
"""EE reference panel for a home-etched positive-resist board (D-245).

A 139.7 x 215.9 mm (5.5 x 8.5 in) copper reference: pitch guides, through-hole and SMD footprints
labelled with package, pitch and body size, and info boxes (current capacity, drills, clearance,
codes, pinouts, the etch process). Two different sides, both mirrored for toner-down exposure. Black = copper.

    uv run tools/reference-panel.py fab/transparencies/reference-panel.pdf

Footprint dimensions are nominal, close to the KiCad library values, for identification and rough
layout. Check a datasheet before committing a real board.

generated_by: claude-fable-5-1, 2026-10-22
"""

from __future__ import annotations

import math
import sys
from collections.abc import Callable
from pathlib import Path

from pcbart import Art
from reportlab.lib.pagesizes import letter
from reportlab.lib.units import mm
from reportlab.pdfgen import canvas

GENERATED_BY = "claude-fable-5-1"
DATE = "2026-10-22"
BOARD_W, BOARD_H = 139.7, 215.9
PAGE_W, PAGE_H = letter[0] / mm, letter[1] / mm
LEFT, RIGHT = 4.0, BOARD_W - 4.0


class Ref(Art):
    """The footprint library for the panel. Every method draws centred on (cx, cy)."""

    def lab(self, cx: float, y: float, *lines: str) -> None:
        for i, s in enumerate(lines):
            self.text(cx, y - i * 1.9, s, 1.15, bold=True, anchor="c")

    def outline(self, cx: float, cy: float, w: float, h: float, lw: float = 0.3) -> None:
        self.c.setLineWidth(lw * mm)
        self.c.rect((self.ox + cx - w / 2) * mm, (self.oy + cy - h / 2) * mm, w * mm, h * mm, stroke=1, fill=0)

    def tpad(self, cx: float, cy: float, d: float, drill: float, square: bool = False) -> None:
        if square:
            self.crect(cx, cy, d, d)
        else:
            self.circle(cx, cy, d)
        self.hole(cx, cy, drill)

    # through-hole -----------------------------------------------------------------------------------
    def dip(self, cx: float, cy: float, n: int, span: float = 7.62) -> None:  # type: ignore[override]
        per = n // 2
        x0 = cx - (per - 1) * 2.54 / 2
        for i in range(per):
            for side in (-1, 1):
                self.tpad(x0 + i * 2.54, cy + side * span / 2, 1.6, 0.8, square=(i == 0 and side == -1))
        self.outline(cx, cy, (per - 1) * 2.54 + 2.0, span - 2.4, 0.25)

    def to92(self, cx: float, cy: float) -> None:
        for i in (-1, 0, 1):
            self.tpad(cx + i * 1.27, cy - 0.6, 1.3, 0.7)
        self.c.setLineWidth(0.25 * mm)
        self.c.arc((self.ox + cx - 2.6) * mm, (self.oy + cy - 2.9) * mm, (self.ox + cx + 2.6) * mm, (self.oy + cy + 2.3) * mm, 200, 140)
        self.line(cx - 2.45, cy - 1.6, cx + 2.45, cy - 1.6, 0.25)

    def to220(self, cx: float, cy: float) -> None:  # type: ignore[override]
        for i in (-1, 0, 1):
            self.oval(cx + i * 2.54, cy - 2.5, 2.0, 3.0)
            self.hole(cx + i * 2.54, cy - 2.5, 1.0)
        self.outline(cx, cy + 2.4, 10.2, 4.6)

    def to247(self, cx: float, cy: float) -> None:
        for i in (-1, 0, 1):
            self.oval(cx + i * 5.45, cy - 2.5, 2.6, 3.6)
            self.hole(cx + i * 5.45, cy - 2.5, 1.5)
        self.outline(cx, cy + 2.6, 15.9, 5.0)

    def terminal(self, cx: float, cy: float, n: int, pitch: float) -> None:
        x0 = cx - (n - 1) * pitch / 2
        for i in range(n):
            self.tpad(x0 + i * pitch, cy, 2.6, 1.3, square=(i == 0))
        self.outline(cx, cy, n * pitch, 7.6, 0.25)

    def axial(self, cx: float, cy: float, pitch: float, pad: float, drill: float, body_w: float, body_h: float) -> None:  # type: ignore[override]
        for s in (-1, 1):
            self.tpad(cx + s * pitch / 2, cy, pad, drill)
        self.rect(cx - pitch / 2 + pad / 2, cy - 0.2, pitch - pad, 0.4)
        self.outline(cx, cy, body_w, body_h, 0.25)

    def led(self, cx: float, cy: float, d: float) -> None:
        self.tpad(cx - 1.27, cy, 1.6, 0.8, square=True)
        self.tpad(cx + 1.27, cy, 1.6, 0.8)
        self.ring(cx, cy, d + 0.6, 0.25)

    def radial(self, cx: float, cy: float, pitch: float, body: float, pad: float = 1.6, drill: float = 0.8) -> None:  # type: ignore[override]
        self.tpad(cx - pitch / 2, cy, pad, drill, square=True)
        self.tpad(cx + pitch / 2, cy, pad, drill)
        self.ring(cx, cy, body, 0.25)

    def hc49(self, cx: float, cy: float) -> None:
        for s in (-1, 1):
            self.tpad(cx + s * 2.44, cy, 1.6, 0.8)
        self.c.setLineWidth(0.25 * mm)
        self.c.roundRect((self.ox + cx - 5.75) * mm, (self.oy + cy - 2.35) * mm, 11.5 * mm, 4.7 * mm, 2.3 * mm, stroke=1, fill=0)

    def tact(self, cx: float, cy: float) -> None:
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.tpad(cx + sx * 3.25, cy + sy * 2.25, 1.8, 1.0)
        self.outline(cx, cy, 6.0, 6.0, 0.25)

    def header(self, cx: float, cy: float, cols: int, rows: int) -> None:  # type: ignore[override]
        for i in range(cols):
            for j in range(rows):
                x = cx + (i - (cols - 1) / 2) * 2.54
                y = cy + (j - (rows - 1) / 2) * 2.54
                self.tpad(x, y, 1.7, 1.0, square=(i == 0 and j == 0))

    def trimpot(self, cx: float, cy: float) -> None:
        for i in (-1, 0, 1):
            self.tpad(cx + i * 2.54, cy - 1.3, 1.6, 0.8, square=(i == -1))
        self.outline(cx, cy, 9.6, 4.8, 0.25)

    def fuse(self, cx: float, cy: float) -> None:
        for s in (-1, 1):
            self.tpad(cx + s * 11.0, cy, 2.6, 1.3)
        self.outline(cx, cy, 20.0, 5.0, 0.25)

    def mount(self, cx: float, cy: float, drill: float, pad: float) -> None:
        self.tpad(cx, cy, pad, drill)

    # SMD -----------------------------------------------------------------------------------------------
    def chip(self, cx: float, cy: float, pw: float, ph: float, centers: float) -> None:  # type: ignore[override]
        self.crect(cx - centers / 2, cy, pw, ph)
        self.crect(cx + centers / 2, cy, pw, ph)

    def sot23n(self, cx: float, cy: float, n_bottom: int, n_top: int, pitch: float, pw: float, ph: float, span: float) -> None:
        for i in range(n_bottom):
            self.crect(cx + (i - (n_bottom - 1) / 2) * pitch, cy - span / 2, pw, ph)
        for i in range(n_top):
            self.crect(cx + (i - (n_top - 1) / 2) * pitch, cy + span / 2, pw, ph)

    def sot89(self, cx: float, cy: float) -> None:
        for i in (-1, 0, 1):
            self.crect(cx + i * 1.5, cy - 1.6, 1.0, 1.5)
        self.crect(cx, cy + 1.6, 1.8, 1.8)
        self.crect(cx, cy, 1.0, 2.0)

    def sot223(self, cx: float, cy: float) -> None:  # type: ignore[override]
        for i in (-1, 0, 1):
            self.crect(cx + i * 2.3, cy - 3.2, 1.2, 2.2)
        self.crect(cx, cy + 3.2, 3.6, 2.2)

    def dpak(self, cx: float, cy: float) -> None:
        for i in (-1, 1):
            self.crect(cx + i * 2.28, cy - 4.3, 1.2, 2.2)
        self.crect(cx, cy + 1.2, 5.8, 6.2)

    def d2pak(self, cx: float, cy: float) -> None:
        for i in (-1, 1):
            self.crect(cx + i * 2.54, cy - 6.5, 1.4, 3.2)
        self.crect(cx, cy + 1.6, 10.2, 9.0)

    def sop(self, cx: float, cy: float, n: int, pitch: float, pw: float, pl: float, span: float) -> None:
        per = n // 2
        x0 = cx - (per - 1) * pitch / 2
        for i in range(per):
            for side in (-1, 1):
                self.crect(x0 + i * pitch, cy + side * span / 2, pw, pl)
        self.circle(x0, cy - span / 2 + pl + 0.5, 0.5)  # pin 1

    def qfp(self, cx: float, cy: float, per: int, pitch: float, pw: float, pl: float, span: float) -> None:  # type: ignore[override]
        s0 = -(per - 1) * pitch / 2
        for i in range(per):
            p = s0 + i * pitch
            for side in (-1, 1):
                self.crect(cx + p, cy + side * span / 2, pw, pl)
                self.crect(cx + side * span / 2, cy + p, pl, pw)
        self.circle(cx - span / 2 + pl + 0.5, cy + span / 2 - pl - 0.5, 0.5)

    def qfn(self, cx: float, cy: float, per: int, pitch: float, body: float, centre: float) -> None:
        s0 = -(per - 1) * pitch / 2
        pw, pl = 0.28, 0.8
        for i in range(per):
            p = s0 + i * pitch
            for side in (-1, 1):
                self.crect(cx + p, cy + side * (body / 2 - 0.1), pw, pl)
                self.crect(cx + side * (body / 2 - 0.1), cy + p, pl, pw)
        self.crect(cx, cy, centre, centre)

    def xtal(self, cx: float, cy: float, dx: float, dy: float, pw: float, ph: float) -> None:
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.crect(cx + sx * dx, cy + sy * dy, pw, ph)

    # side B additions ---------------------------------------------------------------------------------
    def sip(self, cx: float, cy: float, n: int) -> None:
        x0 = cx - (n - 1) * 2.54 / 2
        for i in range(n):
            self.tpad(x0 + i * 2.54, cy, 1.6, 0.8, square=(i == 0))
        self.outline(cx, cy + 1.3, (n - 1) * 2.54 + 2.5, 2.6, 0.25)

    def to18(self, cx: float, cy: float) -> None:
        for ang in (0, 90, 180):
            r = math.radians(ang)
            self.tpad(cx + 1.27 * math.cos(r), cy + 1.27 * math.sin(r), 1.3, 0.7)
        self.ring(cx, cy, 5.8, 0.25)

    def to126(self, cx: float, cy: float) -> None:
        for i in (-1, 0, 1):
            self.oval(cx + i * 2.28, cy - 2.4, 1.7, 2.6)
            self.hole(cx + i * 2.28, cy - 2.4, 0.9)
        self.outline(cx, cy + 1.9, 8.0, 3.2)

    def to251(self, cx: float, cy: float) -> None:
        for i in (-1, 0, 1):
            self.oval(cx + i * 2.28, cy - 3.0, 1.6, 2.6)
            self.hole(cx + i * 2.28, cy - 3.0, 0.9)
        self.outline(cx, cy + 1.6, 6.6, 6.2)

    def jst(self, cx: float, cy: float, n: int, pitch: float, pad: float, drill: float, body_h: float) -> None:
        x0 = cx - (n - 1) * pitch / 2
        for i in range(n):
            self.tpad(x0 + i * pitch, cy - body_h / 2 + 1.8, pad, drill, square=(i == 0))
        self.outline(cx, cy, (n - 1) * pitch + 2.4 + pitch, body_h, 0.25)

    def sevenseg(self, cx: float, cy: float) -> None:
        for i in range(5):
            for side in (-1, 1):
                self.tpad(cx + (i - 2) * 2.54, cy + side * 7.62, 1.6, 0.8, square=(i == 0 and side == -1))
        self.outline(cx, cy, 12.6, 19.0, 0.25)

    def buzzer(self, cx: float, cy: float) -> None:
        for s in (-1, 1):
            self.tpad(cx + s * 3.8, cy, 1.6, 0.8, square=(s == -1))
        self.ring(cx, cy, 12.0, 0.25)

    def tact12(self, cx: float, cy: float) -> None:
        for sx in (-1, 1):
            for sy in (-1, 1):
                self.tpad(cx + sx * 6.25, cy + sy * 2.5, 2.0, 1.1)
        self.outline(cx, cy, 12.0, 12.0, 0.25)

    def pot9(self, cx: float, cy: float) -> None:
        for i in (-1, 0, 1):
            self.tpad(cx + i * 2.5, cy - 3.5, 1.6, 0.9, square=(i == -1))
        for s in (-1, 1):
            self.crect(cx + s * 4.6, cy + 1.2, 1.4, 2.6)
            self.hole(cx + s * 4.6, cy + 1.2, 1.0)
        self.outline(cx, cy, 9.5, 11.0, 0.25)

    def dfn(self, cx: float, cy: float, per: int, pitch: float, body_w: float, body_h: float, centre_w: float, centre_h: float) -> None:
        s0 = -(per - 1) * pitch / 2
        for i in range(per):
            for side in (-1, 1):
                self.crect(cx + s0 + i * pitch, cy + side * (body_h / 2 - 0.1), 0.3, 0.8)
        self.crect(cx, cy, centre_w, centre_h)

    def powerpak(self, cx: float, cy: float) -> None:
        for i in range(4):
            self.crect(cx + (i - 1.5) * 1.27, cy - 2.4, 0.7, 1.3)
        self.crect(cx, cy + 0.7, 4.0, 3.6)

    def plcc(self, cx: float, cy: float, cols: int, rows: int, span_x: float, span_y: float) -> None:
        for i in range(cols):
            for side in (-1, 1):
                self.crect(cx + (i - (cols - 1) / 2) * 1.27, cy + side * span_y / 2, 0.65, 2.0)
        for j in range(rows):
            for side in (-1, 1):
                self.crect(cx + side * span_x / 2, cy + (j - (rows - 1) / 2) * 1.27, 2.0, 0.65)
        self.circle(cx, cy + span_y / 2 - 3.0, 0.6)

    def smdcap(self, cx: float, cy: float, d: float, pw: float, ph: float, centers: float) -> None:
        self.chip(cx, cy, pw, ph, centers)
        self.ring(cx, cy, d + 0.6, 0.25)

    def inductor(self, cx: float, cy: float, body: float, pw: float, ph: float, centers: float) -> None:
        self.chip(cx, cy, pw, ph, centers)
        self.outline(cx, cy, body, body, 0.25)

    def module(self, cx: float, cy: float, w: float, h: float, per_side: int, bottom: int, pitch: float, pw: float, pl: float) -> None:
        """A castellated radio module: per_side pads down each long edge, bottom pads along the short edge."""
        y0 = cy - h / 2 + 2.0 + (per_side - 1) * pitch / 2 - (per_side - 1) * pitch / 2
        ys = cy - h / 2 + 3.0
        for i in range(per_side):
            for side in (-1, 1):
                self.crect(cx + side * (w / 2 - pl / 2 + 0.3), ys + i * pitch, pl, pw)
        for i in range(bottom):
            self.crect(cx + (i - (bottom - 1) / 2) * pitch, cy - h / 2 + pl / 2 - 0.3, pw, pl)
        self.outline(cx, cy, w, h, 0.25)
        self.line(cx - w / 2, cy + h / 2 - 6.0, cx + w / 2, cy + h / 2 - 6.0, 0.25)  # antenna keep-out line


Item = tuple[Callable[[float, float], None], float, float, tuple[str, ...]]


def row(a: Ref, y_top: float, height: float, items: list[Item], title: str | None = None, stagger: bool = False) -> None:
    """Lay items across the board width with equal gaps. Each item: (draw(cx, cy), w, h, labels)."""
    if title:
        a.text(LEFT + 1, y_top - 1.6, title, 1.5, bold=True)
        y_top -= 3.2
        height -= 3.2
    total = sum(w for _, w, _, _ in items)
    gap = (RIGHT - LEFT - total) / (len(items) + 1)
    x = LEFT + gap
    nlab = max(len(l) for _, _, _, l in items)
    art_h = height - nlab * 1.9 * (2 if stagger else 1) - 1.0
    for k, (draw, w, h, labels) in enumerate(items):
        cx = x + w / 2
        cy = y_top - art_h / 2
        draw(cx, cy)
        drop = nlab * 1.9 + 0.3 if (stagger and k % 2) else 0
        a.lab(cx, y_top - art_h - 1.6 - drop, *labels)
        x += w + gap


def column(a: Ref, x: float, y_top: float, lines: list[str], h: float = 1.3, pitch: float = 2.1) -> float:
    y = y_top
    for s in lines:
        if s.startswith("#"):
            a.text(x, y - h, s[1:].strip(), h + 0.15, bold=True)
        else:
            a.text(x, y - h, s, h, bold=True)
        y -= pitch
    return y


TITLE = "Matthew Rachlin : 914.924.3233"


def title(a: Ref, side: str) -> None:
    W, H = BOARD_W, BOARD_H
    a.text(W / 2, H - 7.0, TITLE, 3.2, bold=True, anchor="c")
    a.text(LEFT + 1, 1.6, f"{side}   1:1   black = copper   nominal footprints, check the datasheet   generated_by: {GENERATED_BY}  {DATE}", 1.1, bold=True)


def draw_board(a: Ref, side: str) -> None:
    W, H = BOARD_W, BOARD_H
    a.black()
    a.c.setLineWidth(0.3 * mm)
    a.c.rect(a.ox * mm, a.oy * mm, W * mm, H * mm, stroke=1, fill=0)

    # title ----------------------------------------------------------------------------------------
    title(a, side)

    # rulers ---------------------------------------------------------------------------------------
    a.ruler_mm(10, H - 18.5, 100)
    a.ruler_in(10, H - 21.5, 4)
    a.text(W - 5, H - 15, "M3 mount 3.2 / 6.0", 1.15, bold=True, anchor="r")
    a.mount(W - 7, H - 7, 3.2, 6.0)

    # pitch guide ----------------------------------------------------------------------------------
    y = H - 31
    a.text(LEFT + 1, y, "PITCH GUIDE  mm / mil", 1.5, bold=True)
    x = LEFT + 1
    for pitch, pw, ph, n in ((2.54, 1.6, 1.6, 6), (2.0, 1.3, 1.3, 6), (1.27, 0.6, 1.8, 8), (1.0, 0.5, 1.8, 8), (0.8, 0.45, 1.8, 8), (0.65, 0.35, 1.8, 8), (0.5, 0.28, 1.8, 8)):
        for i in range(n):
            px = x + i * pitch
            if pw == ph:
                a.tpad(px, y - 4.5, pw, pw / 2)
            else:
                a.crect(px, y - 4.5, pw, ph)
        a.text(x + (n - 1) * pitch / 2, y - 8.3, f"{pitch} / {pitch / 0.0254:.0f}", 1.15, bold=True, anchor="c")
        x += (n - 1) * pitch + 7.5
    # a numbered 0.1 in row for counting pins
    x0 = 108
    for i in range(10):
        a.tpad(x0 + i * 2.54, y - 4.5, 1.5, 0.8, square=(i == 0))
        if i == 0 or (i + 1) % 5 == 0:
            a.text(x0 + i * 2.54, y - 8.3, str(i + 1), 1.15, bold=True, anchor="c")
    a.text(x0 + 9 * 2.54 / 2, y - 0.2, "10 x 2.54  pin counter", 1.15, bold=True, anchor="c")

    # through-hole row 1 ---------------------------------------------------------------------------
    y = H - 42
    row(a, y, 28, [
        (lambda cx, cy: a.dip(cx, cy, 8), 10, 10, ("DIP-8", "2.54 / 7.62")),
        (lambda cx, cy: a.dip(cx, cy, 16), 20, 10, ("DIP-16", "2.54 / 7.62")),
        (lambda cx, cy: a.dip(cx, cy, 28, 15.24), 36, 18, ("DIP-28W  2.54 / 15.24", "ATmega328, Nano 2x15")),
        (lambda cx, cy: a.to92(cx, cy), 6, 6, ("TO-92", "1.27 inline")),
        (lambda cx, cy: a.to220(cx, cy), 11, 10, ("TO-220", "2.54")),
        (lambda cx, cy: a.to247(cx, cy), 17, 11, ("TO-247", "5.45")),
        (lambda cx, cy: a.terminal(cx, cy, 2, 5.08), 11, 8, ("terminal", "5.08 x 2")),
    ], "THROUGH-HOLE  pitch / row span mm")

    # through-hole row 2 ---------------------------------------------------------------------------
    y = H - 70
    row(a, y, 19, [
        (lambda cx, cy: a.axial(cx, cy, 7.62, 1.6, 0.8, 3.5, 1.8), 10, 4, ("axial 7.62", "1/8 W, DO-35")),
        (lambda cx, cy: a.axial(cx, cy, 10.16, 1.6, 0.8, 6.3, 2.5), 12, 4, ("axial 10.16", "1/4 W")),
        (lambda cx, cy: a.axial(cx, cy, 10.16, 2.0, 1.0, 5.2, 2.7), 12, 4, ("DO-41 10.16", "1N400x")),
        (lambda cx, cy: a.led(cx, cy, 3.0), 5, 5, ("LED 3", "2.54")),
        (lambda cx, cy: a.led(cx, cy, 5.0), 6, 6, ("LED 5", "2.54")),
        (lambda cx, cy: a.radial(cx, cy, 2.0, 5.0), 6, 6, ("radial", "2.0 / 5")),
        (lambda cx, cy: a.radial(cx, cy, 2.5, 6.3), 7, 7, ("radial", "2.5 / 6.3")),
        (lambda cx, cy: a.radial(cx, cy, 3.5, 8.0), 8, 8, ("radial", "3.5 / 8")),
        (lambda cx, cy: a.radial(cx, cy, 5.0, 10.0, 2.0, 1.0), 10, 10, ("radial", "5.0 / 10")),
        (lambda cx, cy: a.hc49(cx, cy), 12, 5, ("HC-49/S", "4.88")),
        (lambda cx, cy: a.tact(cx, cy), 9, 7, ("tact 6x6", "6.5 x 4.5")),
        (lambda cx, cy: a.header(cx, cy, 4, 1), 11, 3, ("header 1x4", "2.54")),
        (lambda cx, cy: a.header(cx, cy, 3, 2), 9, 6, ("header 2x3", "ISP")),
        (lambda cx, cy: a.trimpot(cx, cy), 10, 5, ("trimpot", "3296W")),
    ], "")
    y2 = y - 19
    row(a, y2 - 1, 10, [
        (lambda cx, cy: a.fuse(cx, cy), 25, 5, ("fuse 5x20  22.0",)),
        (lambda cx, cy: a.mount(cx, cy, 2.2, 4.5), 5, 5, ("M2 2.2/4.5",)),
        (lambda cx, cy: a.mount(cx, cy, 2.7, 5.0), 5, 5, ("M2.5 2.7/5",)),
        (lambda cx, cy: a.mount(cx, cy, 3.2, 6.0), 6, 6, ("M3 3.2/6",)),
        (lambda cx, cy: a.mount(cx, cy, 4.3, 8.0), 8, 8, ("M4 4.3/8",)),
        (lambda cx, cy: a.axial(cx, cy, 12.7, 1.8, 0.9, 9.0, 3.2), 15, 4, ("axial 12.7  1/2 W",)),
        (lambda cx, cy: a.axial(cx, cy, 15.24, 2.2, 1.1, 8.9, 3.6), 18, 4, ("axial 15.24  1 W / 5 W",)),
    ])

    # SMD passives ---------------------------------------------------------------------------------
    y = H - 101
    row(a, y, 21, [
        (lambda cx, cy: a.chip(cx, cy, 0.4, 0.4, 0.6), 2, 1, ("0201", "0.6x0.3")),
        (lambda cx, cy: a.chip(cx, cy, 0.6, 0.6, 1.0), 2, 1, ("0402", "1.0x0.5")),
        (lambda cx, cy: a.chip(cx, cy, 0.9, 1.0, 1.6), 3, 1, ("0603", "1.6x0.8")),
        (lambda cx, cy: a.chip(cx, cy, 1.0, 1.45, 1.9), 3, 2, ("0805", "2.0x1.25")),
        (lambda cx, cy: a.chip(cx, cy, 1.15, 1.8, 3.0), 4, 2, ("1206", "3.2x1.6")),
        (lambda cx, cy: a.chip(cx, cy, 1.15, 2.7, 3.0), 4, 3, ("1210", "3.2x2.5")),
        (lambda cx, cy: a.chip(cx, cy, 1.4, 2.8, 4.7), 6, 3, ("2010", "5.0x2.5")),
        (lambda cx, cy: a.chip(cx, cy, 1.65, 3.5, 5.9), 8, 4, ("2512", "6.3x3.2")),
        (lambda cx, cy: a.chip(cx, cy, 1.6, 1.4, 2.8), 4, 2, ("tant A", "3216")),
        (lambda cx, cy: a.chip(cx, cy, 1.6, 2.4, 3.0), 5, 3, ("tant B", "3528")),
        (lambda cx, cy: a.chip(cx, cy, 2.2, 2.6, 5.2), 7, 3, ("tant C", "6032")),
        (lambda cx, cy: a.chip(cx, cy, 2.4, 3.0, 6.0), 8, 3, ("tant D", "7343")),
        (lambda cx, cy: a.chip(cx, cy, 0.6, 0.5, 2.1), 3, 1, ("SOD-323", "1.7x1.25")),
        (lambda cx, cy: a.chip(cx, cy, 0.9, 1.2, 3.2), 4, 2, ("SOD-123", "2.7x1.5")),
        (lambda cx, cy: a.chip(cx, cy, 2.5, 1.8, 4.0), 7, 2, ("SMA", "DO-214AC")),
        (lambda cx, cy: a.chip(cx, cy, 2.5, 2.3, 4.4), 7, 3, ("SMB", "DO-214AA")),
        (lambda cx, cy: a.xtal(cx, cy, 1.1, 0.85, 1.4, 1.2), 4, 3, ("xtal 3225", "4 pad")),
        (lambda cx, cy: a.xtal(cx, cy, 1.85, 1.25, 1.9, 1.4), 6, 4, ("xtal 5032", "4 pad")),
    ], "SMD PASSIVES  package / body mm", stagger=True)

    # SMD discretes --------------------------------------------------------------------------------
    y = H - 123
    row(a, y, 26, [
        (lambda cx, cy: a.sot23n(cx, cy, 2, 1, 1.9, 0.9, 1.1, 2.2), 4, 4, ("SOT-23", "0.95")),
        (lambda cx, cy: a.sot23n(cx, cy, 3, 2, 0.95, 0.6, 1.1, 2.6), 4, 4, ("SOT-23-5", "0.95")),
        (lambda cx, cy: a.sot23n(cx, cy, 3, 3, 0.95, 0.6, 1.1, 2.6), 4, 4, ("SOT-23-6", "0.95")),
        (lambda cx, cy: a.sot23n(cx, cy, 3, 3, 0.65, 0.4, 0.9, 2.0), 3, 3, ("SC-70-6", "0.65")),
        (lambda cx, cy: a.sot89(cx, cy), 5, 5, ("SOT-89", "1.5")),
        (lambda cx, cy: a.sot223(cx, cy), 7, 9, ("SOT-223", "2.3")),
        (lambda cx, cy: a.dpak(cx, cy), 7, 11, ("DPAK", "TO-252 2.28")),
        (lambda cx, cy: a.d2pak(cx, cy), 11, 15, ("D2PAK", "TO-263 2.54")),
        (lambda cx, cy: a.sop(cx, cy, 8, 0.65, 0.4, 1.3, 4.4), 4, 6, ("MSOP-8", "0.65 / 4.4")),
        (lambda cx, cy: a.sop(cx, cy, 8, 0.65, 0.4, 1.5, 5.75), 4, 7, ("TSSOP-8", "0.65 / 5.75")),
        (lambda cx, cy: a.sop(cx, cy, 8, 1.27, 0.6, 1.55, 5.4), 6, 7, ("SOIC-8", "1.27 / 5.4")),
        (lambda cx, cy: a.sop(cx, cy, 14, 1.27, 0.6, 1.55, 5.4), 9, 7, ("SOIC-14", "1.27 / 5.4")),
        (lambda cx, cy: a.sop(cx, cy, 16, 1.27, 0.6, 1.55, 5.4), 10, 7, ("SOIC-16", "1.27 / 5.4")),
        (lambda cx, cy: a.sop(cx, cy, 16, 1.27, 0.6, 1.9, 9.4), 10, 11, ("SOIC-16W", "1.27 / 9.4")),
    ], "SMD DISCRETES, SMALL ICs  pitch / row span mm", stagger=True)

    # SMD ICs -----------------------------------------------------------------------------------------
    y = H - 150
    row(a, y, 24, [
        (lambda cx, cy: a.sop(cx, cy, 20, 0.65, 0.4, 1.5, 5.75), 7, 7, ("TSSOP-20", "0.65 / 5.75")),
        (lambda cx, cy: a.sop(cx, cy, 28, 0.65, 0.4, 1.6, 7.8), 9, 9, ("SSOP-28", "0.65 / 7.8")),
        (lambda cx, cy: a.qfp(cx, cy, 8, 0.8, 0.5, 1.5, 9.4), 11, 11, ("TQFP-32", "0.8 / 7 body")),
        (lambda cx, cy: a.qfp(cx, cy, 12, 0.5, 0.3, 1.5, 9.4), 11, 11, ("LQFP-48", "0.5 / 7 body")),
        (lambda cx, cy: a.qfp(cx, cy, 16, 0.5, 0.3, 1.5, 12.4), 14, 14, ("LQFP-64", "0.5 / 10 body")),
        (lambda cx, cy: a.qfn(cx, cy, 4, 0.5, 3.0, 1.7), 4, 4, ("QFN-16", "0.5 / 3x3")),
        (lambda cx, cy: a.qfn(cx, cy, 8, 0.5, 5.0, 3.2), 6, 6, ("QFN-32", "0.5 / 5x5")),
        (lambda cx, cy: a.qfn(cx, cy, 12, 0.5, 7.0, 5.0), 8, 8, ("QFN-48", "0.5 / 7x7")),
    ], "SMD ICs  pitch / body mm")

    # info boxes ------------------------------------------------------------------------------------
    y = H - 176
    a.line(LEFT, y + 1.2, RIGHT, y + 1.2, 0.3)
    c1 = [
        "# TRACE WIDTH vs A   1 oz outer, +10 C",
        "0.25 mm  0.9 A    0.5 mm  1.4 A",
        "1.0 mm   2.4 A    2.0 mm  4.0 A",
        "3.0 mm   5.3 A    2 oz: x 1.6",
        "# DRILL / PAD mm",
        "via 0.6/1.2   IC, R 0.8/1.6   hdr 1.0/1.8",
        "diode 1.0/2.0   TO-220 1.0/2.0   term 1.3/2.6",
        "M2 2.2  M2.5 2.7  M3 3.2  M4 4.3  (clearance)",
        "# CLEARANCE bare board, IPC-2221",
        "<=30 V 0.1   <=150 V 0.6   <=300 V 1.25",
        "<=500 V 2.5   mains: 3 mm+, slot at 230 V",
        "# PROCESS",
        "develop NaOH 10 g/L 20 C 30-90 s, rinse",
        "etch FeCl3 40-50 C ~10 min, agitate",
        "strip resist: acetone.  expose: ___ min",
        "1 oz = 35 um   1 mil = 0.0254 mm",
    ]
    c2 = [
        "# RESISTOR COLOUR CODE",
        "blk0 brn1 red2 org3 yel4 grn5",
        "blu6 vio7 gry8 wht9  gold 5% slv 10%",
        "4 band: d d x tol   5 band: d d d x tol",
        "# SMD CODES",
        "472 = 4.7k   4R7 = 4.7 R   1002 = 10k",
        "cap 104 = 100 nF   22 = 22 pF",
        "# E12  10 12 15 18 22 27 33 39 47 56 68 82",
        "E24 + 11 13 16 20 24 30 36 43 51 62 75 91",
        "# LED Vf   R = (Vs - Vf) / I",
        "red 1.8  yel 2.0  grn 2.1  blu 3.2  wht 3.2",
        "# AWG  dia mm / A chassis",
        "18 1.02/16  20 0.81/11  22 0.64/7",
        "24 0.51/3.5  26 0.40/2.2  28 0.32/1.4",
        "30 0.25/0.9   0.1 in header pin 0.64 sq",
    ]
    c3 = [
        "# PINOUTS",
        "TO-92 flat, L-R: 2N3904/2N2222 E B C",
        "BC547 C B E   2N7000 S G D",
        "78xx IN GND OUT   79xx GND IN OUT",
        "LM317 ADJ OUT IN   (TO-220 front, L-R)",
        "555: 1 GND 2 TRG 3 OUT 4 RST",
        "     5 CTL 6 THR 7 DIS 8 VCC",
        "LM358/TL072: 1 OUT1 2 IN1- 3 IN1+ 4 V-",
        "     5 IN2+ 6 IN2- 7 OUT2 8 V+",
        "ISP 2x3: MISO VCC / SCK MOSI / RST GND",
        "FTDI 1x6: GND CTS VCC TXD RXD DTR",
        "USB: 1 VBUS 2 D- 3 D+ 4 GND",
        "SWD 2x5 1.27: VCC SWDIO / GND SWCLK /",
        "     GND SWO / KEY NC / GND nRST",
        "I2C pull-up 4.7k   UART idle high",
    ]
    column(a, LEFT + 1, y, c1)
    column(a, 49, y, c2)
    column(a, 94, y, c3)


def draw_side_b(a: Ref, side: str) -> None:
    W, H = BOARD_W, BOARD_H
    a.black()
    a.c.setLineWidth(0.3 * mm)
    a.c.rect(a.ox * mm, a.oy * mm, W * mm, H * mm, stroke=1, fill=0)
    title(a, side)
    a.mount(W - 7, H - 7, 3.2, 6.0)
    a.mount(7, H - 7, 3.2, 6.0)

    y = H - 12
    row(a, y, 25, [
        (lambda cx, cy: a.dip(cx, cy, 40, 15.24), 52, 18, ("DIP-40W  2.54 / 15.24", "ATmega16, Z80, 6502")),
        (lambda cx, cy: a.dip(cx, cy, 24, 15.24), 32, 18, ("DIP-24W", "15.24")),
        (lambda cx, cy: a.dip(cx, cy, 14), 18, 10, ("DIP-14", "7.62")),
        (lambda cx, cy: a.dip(cx, cy, 18), 23, 10, ("DIP-18", "7.62")),
    ], "THROUGH-HOLE ICs  pitch 2.54 / row span mm")
    y -= 25
    row(a, y, 15, [
        (lambda cx, cy: a.dip(cx, cy, 28), 36, 10, ("DIP-28N  7.62", "PIC16F876")),
        (lambda cx, cy: a.dip(cx, cy, 20), 26, 10, ("DIP-20", "7.62")),
        (lambda cx, cy: a.dip(cx, cy, 24), 31, 10, ("DIP-24N", "7.62")),
        (lambda cx, cy: a.sip(cx, cy, 9), 24, 4, ("SIP-9 R network", "2.54")),
    ])
    y -= 15
    row(a, y, 21, [
        (lambda cx, cy: a.to18(cx, cy), 11, 7, ("TO-18 / TO-5", "can, 1.27 r")),
        (lambda cx, cy: a.to126(cx, cy), 10, 8, ("TO-126", "2.28")),
        (lambda cx, cy: a.to251(cx, cy), 10, 9, ("TO-251 IPAK", "2.28")),
        (lambda cx, cy: a.jst(cx, cy, 2, 2.5, 1.7, 1.0, 5.75), 9, 6, ("JST-XH 2", "2.5")),
        (lambda cx, cy: a.jst(cx, cy, 4, 2.5, 1.7, 1.0, 5.75), 14, 6, ("JST-XH 4", "2.5")),
        (lambda cx, cy: a.jst(cx, cy, 2, 2.0, 1.2, 0.7, 4.5), 8, 5, ("JST-PH 2", "2.0")),
        (lambda cx, cy: a.jst(cx, cy, 4, 2.0, 1.2, 0.7, 4.5), 12, 5, ("JST-PH 4", "2.0")),
        (lambda cx, cy: a.terminal(cx, cy, 3, 3.5), 12, 8, ("terminal", "3.5 x 3")),
        (lambda cx, cy: a.header(cx, cy, 5, 2), 14, 6, ("header 2x5", "JTAG, IDC-10")),
        (lambda cx, cy: a.buzzer(cx, cy), 13, 13, ("buzzer 12", "7.6")),
    ], "CONNECTORS, DISCRETES")
    y -= 21
    row(a, y, 24, [
        (lambda cx, cy: a.header(cx, cy, 20, 2), 51, 6, ("header 2x20  RPi 40-pin", "2.54")),
        (lambda cx, cy: a.sevenseg(cx, cy), 14, 19, ("7-seg 0.56in", "2x5, 15.24")),
        (lambda cx, cy: a.tact12(cx, cy), 13, 12, ("tact 12x12", "12.5 x 5.0")),
        (lambda cx, cy: a.pot9(cx, cy), 11, 11, ("pot 9 mm", "RK09, 2.5")),
        (lambda cx, cy: a.radial(cx, cy, 7.5, 16.0, 2.2, 1.1), 17, 16, ("radial", "7.5 / 16")),
    ])
    y -= 24
    row(a, y, 19, [
        (lambda cx, cy: a.chip(cx, cy, 3.0, 3.4, 6.6), 10, 4, ("SMC", "DO-214AB")),
        (lambda cx, cy: a.chip(cx, cy, 1.6, 2.5, 5.0), 7, 3, ("MELF 0207", "5.8x2.2")),
        (lambda cx, cy: a.chip(cx, cy, 1.2, 1.8, 3.2), 5, 2, ("MiniMELF", "0204 3.6x1.4")),
        (lambda cx, cy: a.chip(cx, cy, 0.6, 0.6, 1.5), 3, 1, ("SOD-523", "1.2x0.8")),
        (lambda cx, cy: a.sot23n(cx, cy, 2, 1, 1.3, 0.5, 0.9, 2.0), 3, 3, ("SC-70-3", "SOT-323 0.65")),
        (lambda cx, cy: a.sot23n(cx, cy, 2, 2, 1.9, 0.9, 1.1, 2.2), 4, 4, ("SOT-143", "1.9")),
        (lambda cx, cy: a.sop(cx, cy, 8, 0.8, 0.5, 0.95, 2.4), 4, 4, ("1206x4 array", "0.8")),
        (lambda cx, cy: a.sop(cx, cy, 8, 0.5, 0.3, 0.6, 1.5), 3, 3, ("0402x4 array", "0.5")),
        (lambda cx, cy: a.chip(cx, cy, 1.5, 2.2, 3.4), 5, 3, ("LED 3528", "PLCC-2")),
        (lambda cx, cy: a.sop(cx, cy, 6, 1.5, 1.0, 1.5, 5.0), 5, 7, ("LED 5050", "PLCC-6 1.5")),
        (lambda cx, cy: a.chip(cx, cy, 1.2, 1.9, 2.4), 4, 2, ("xtal 3215", "32.768 kHz")),
        (lambda cx, cy: a.xtal(cx, cy, 0.65, 0.6, 0.9, 0.65), 3, 2, ("xtal 2016", "4 pad")),
        (lambda cx, cy: a.xtal(cx, cy, 2.5, 1.8, 2.0, 1.6), 8, 6, ("xtal 7050", "4 pad")),
        (lambda cx, cy: a.chip(cx, cy, 1.6, 3.0, 5.0), 7, 3, ("fuse 2410", "6.1x2.6")),
    ], "SMD PASSIVES, DISCRETES  package / body mm", stagger=True)
    y -= 19
    row(a, y, 18, [
        (lambda cx, cy: a.smdcap(cx, cy, 6.3, 2.0, 1.6, 5.2), 8, 8, ("elec 6.3", "SMD can")),
        (lambda cx, cy: a.smdcap(cx, cy, 8.0, 3.0, 1.6, 6.8), 10, 10, ("elec 8", "SMD can")),
        (lambda cx, cy: a.smdcap(cx, cy, 10.0, 3.5, 1.8, 8.4), 12, 12, ("elec 10", "SMD can")),
        (lambda cx, cy: a.inductor(cx, cy, 4.0, 1.4, 3.4, 3.1), 5, 5, ("L 4x4", "CDRH4D")),
        (lambda cx, cy: a.inductor(cx, cy, 6.0, 1.8, 4.5, 4.8), 7, 7, ("L 6x6", "CDRH6D")),
        (lambda cx, cy: a.inductor(cx, cy, 10.0, 2.5, 6.0, 7.5), 11, 11, ("L 10x10", "CDRH104R")),
        (lambda cx, cy: a.powerpak(cx, cy), 6, 6, ("PowerPAK SO-8", "5x6 MOSFET")),
        (lambda cx, cy: a.dfn(cx, cy, 3, 0.65, 2.0, 2.0, 0.9, 1.4), 3, 3, ("DFN-6", "2x2 0.65")),
        (lambda cx, cy: a.dfn(cx, cy, 4, 0.65, 3.0, 3.0, 1.6, 2.4), 4, 4, ("DFN-8", "3x3 0.65")),
        (lambda cx, cy: a.dfn(cx, cy, 5, 0.5, 3.0, 3.0, 1.6, 2.4), 4, 4, ("DFN-10", "3x3 0.5")),
    ], "")
    y -= 18
    row(a, y, 19, [
        (lambda cx, cy: a.sop(cx, cy, 20, 1.27, 0.6, 1.9, 9.4), 14, 11, ("SOIC-20W", "1.27 / 9.4")),
        (lambda cx, cy: a.sop(cx, cy, 24, 1.27, 0.6, 1.9, 9.4), 16, 11, ("SOIC-24W", "1.27 / 9.4")),
        (lambda cx, cy: a.sop(cx, cy, 28, 1.27, 0.6, 1.9, 9.4), 18, 11, ("SOIC-28W", "1.27 / 9.4")),
        (lambda cx, cy: a.sop(cx, cy, 16, 1.27, 0.6, 1.8, 7.6), 10, 9, ("SOP-16 EIAJ", "1.27 / 7.6")),
        (lambda cx, cy: a.sop(cx, cy, 16, 0.635, 0.4, 1.55, 5.4), 6, 7, ("QSOP-16", "0.635 / 5.4")),
        (lambda cx, cy: a.sop(cx, cy, 16, 0.65, 0.4, 1.5, 5.75), 6, 7, ("TSSOP-16", "0.65 / 5.75")),
        (lambda cx, cy: a.sop(cx, cy, 24, 0.65, 0.4, 1.5, 5.75), 8, 7, ("TSSOP-24", "0.65 / 5.75")),
        (lambda cx, cy: a.sop(cx, cy, 28, 0.65, 0.4, 1.5, 5.75), 10, 7, ("TSSOP-28", "0.65 / 5.75")),
        (lambda cx, cy: a.sop(cx, cy, 48, 0.5, 0.3, 1.5, 7.75), 13, 9, ("TSSOP-48", "0.5 / 7.75")),
    ], "SMD ICs  pitch / row span or body mm")
    y -= 19
    row(a, y, 23, [
        (lambda cx, cy: a.qfp(cx, cy, 11, 0.8, 0.5, 1.5, 12.4), 14, 14, ("TQFP-44", "0.8 / 10 body")),
        (lambda cx, cy: a.qfp(cx, cy, 25, 0.5, 0.3, 1.5, 16.4), 18, 18, ("TQFP-100", "0.5 / 14 body")),
        (lambda cx, cy: a.qfn(cx, cy, 5, 0.5, 4.0, 2.6), 5, 5, ("QFN-20", "0.5 / 4x4")),
        (lambda cx, cy: a.qfn(cx, cy, 6, 0.5, 4.0, 2.6), 5, 5, ("QFN-24", "0.5 / 4x4")),
        (lambda cx, cy: a.qfn(cx, cy, 7, 0.5, 5.0, 3.2), 6, 6, ("QFN-28", "0.5 / 5x5")),
        (lambda cx, cy: a.qfn(cx, cy, 10, 0.5, 6.0, 4.2), 7, 7, ("QFN-40", "0.5 / 6x6")),
        (lambda cx, cy: a.qfn(cx, cy, 14, 0.4, 7.0, 3.4), 8, 8, ("QFN-56 0.4", "RP2040 7x7")),
        (lambda cx, cy: a.qfn(cx, cy, 16, 0.5, 9.0, 7.0), 10, 10, ("QFN-64", "0.5 / 9x9")),
        (lambda cx, cy: a.plcc(cx, cy, 7, 9, 12.2, 14.7), 15, 17, ("PLCC-32", "1.27 11.4x14")),
    ], "")
    y -= 23
    row(a, y, 31, [
        (lambda cx, cy: a.plcc(cx, cy, 11, 11, 17.4, 17.4), 21, 20, ("PLCC-44", "1.27 / 16.5 sq")),
        (lambda cx, cy: a.module(cx, cy, 18.0, 25.5, 14, 10, 1.27, 0.9, 1.5), 21, 26, ("ESP32-WROOM-32", "1.27, 18 x 25.5")),
        (lambda cx, cy: a.module(cx, cy, 16.0, 24.0, 8, 6, 2.0, 1.0, 2.0), 19, 25, ("ESP-12F", "2.0, 16 x 24")),
        (lambda cx, cy: column(a, cx - 27, cy + 12, [
            "# FAMILY SYNONYMS",
            "SOIC = SO = SOP-N   SOP EIAJ wider",
            "SMA DO-214AC  SMB DO-214AA  SMC DO-214AB",
            "DPAK TO-252  D2PAK TO-263  IPAK TO-251",
            "SOT-89 TO-243  SOT-223 TO-261  SC-70 SOT-323",
            "MLF = QFN   DFN = SON   TQFP thin, LQFP low",
            "0603 in = 1608 metric   0402 in = 1005 metric",
            "DIP N = 0.3 in rows   DIP W = 0.6 in rows",
            "mil = 1/1000 in = 0.0254 mm   100 mil = 2.54",
            "1 oz Cu = 35 um   solder mask dam >= 0.1 mm",
        ]), 56, 24, ("",)),
    ], "")


def main(out: Path) -> None:
    c = canvas.Canvas(str(out), pagesize=letter)
    c.setTitle("m-sys EE PCB reference panel")
    c.setAuthor(GENERATED_BY)
    c.setSubject(f"EE PCB reference panel artwork, generated_by: {GENERATED_BY}")
    ox, oy = (PAGE_W - BOARD_W) / 2, (PAGE_H - BOARD_H) / 2
    # both sides mirrored, so each film goes toner side down on its copper the same way
    for draw, label in ((draw_board, "side A, bottom, mirrored"), (draw_side_b, "side B, top, mirrored")):
        c.saveState()
        c.translate(PAGE_W * mm, 0)
        c.scale(-1, 1)
        draw(Ref(c, ox, oy), label)
        c.restoreState()
        c.showPage()
    c.save()
    print(f"wrote {out}  ({BOARD_W} x {BOARD_H} mm on Letter, 2 pages)")


if __name__ == "__main__":
    main(Path(sys.argv[1] if len(sys.argv) > 1 else "fab/transparencies/reference-panel.pdf"))
