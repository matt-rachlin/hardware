# /// script
# requires-python = ">=3.11"
# dependencies = ["reportlab>=4.0"]
# ///
"""Breakout-board panel for a home-etched positive-resist board (D-245): 5 x 8 in, two sides.

Each little board is two-layer, routed here by a grid router with explicit trace and clearance rules and
a via cost. Components sit on top, headers come out the bottom. Vias are plain holes: solder a wire
through each one on both sides. Header pins that a top-side trace reaches must be soldered on top too.

Pages: 1 = top copper, mirrored (toner down on the top).  2 = bottom copper, as drawn (toner down on
the bottom). Both at 1:1 on Letter. Black = copper.

    uv run tools/breakouts.py fab/transparencies/breakouts.pdf

Pin assignments: ENC28J60 from Microchip DS39662E table 1-1; RN2483A from the project symbol (Microchip
DS50002346D table 1-1); ATF1504AS 44-lead PLCC from Atmel 0950N page 2; PLCC-44 socket, SSOP-28 and
SOIC-W pad geometry from the KiCad footprint libraries (CC-BY-SA 4.0, design exception).

generated_by: claude-fable-5-1, 2026-10-22
"""

from __future__ import annotations

import heapq
import math
import sys
from dataclasses import dataclass, field
from pathlib import Path

from pcbart import Art
from reportlab.lib.pagesizes import letter
from reportlab.lib.units import mm
from reportlab.pdfgen import canvas

GENERATED_BY = "claude-fable-5-1"
DATE = "2026-10-22"
PANEL_W, PANEL_H = 127.0, 203.2  # 5 x 8 in
PAGE_W, PAGE_H = letter[0] / mm, letter[1] / mm
RES = 0.1  # router grid, mm
IN = 25.4


# --- geometry ------------------------------------------------------------------------------------------


@dataclass
class Pad:
    net: int
    x: float
    y: float
    w: float
    h: float
    shape: str = "rect"  # rect | circle | oval
    drill: float = 0.0
    name: str = ""
    layers: tuple[int, ...] = (0,)  # 0 top, 1 bottom


@dataclass
class Board:
    """A single-layer board in its own coordinates: x right, y up, origin at the board centre.

    `copper_side` is "top" or "bottom". The artwork is always drawn in top view; a bottom-copper board
    mirrors its text so that it reads correctly on the copper.
    """

    name: str
    w: float
    h: float
    copper_side: str = "top"
    trace: float = 0.3
    clear: float = 0.3
    via_pad: float = 1.4
    via_drill: float = 0.6
    edge_keep: float = 0.6
    pads: list[Pad] = field(default_factory=list)
    texts: list[tuple[float, float, str, float, str]] = field(default_factory=list)  # x, y, s, h, anchor
    silk: list[tuple[float, float, str, float, str]] = field(default_factory=list)  # top label layer (bottom boards)
    lines: list[tuple[float, float, float, float, float]] = field(default_factory=list)
    silk_lines: list[tuple[float, float, float, float, float]] = field(default_factory=list)
    traces: list[tuple[int, list[tuple[float, float]]]] = field(default_factory=list)  # (layer, polyline)
    vias: list[tuple[float, float]] = field(default_factory=list)
    unrouted: list[int] = field(default_factory=list)

    def pad(self, net: int, x: float, y: float, w: float, h: float, shape: str = "rect", drill: float = 0.0, name: str = "") -> None:
        self.pads.append(Pad(net, x, y, w, h, shape, drill, name, (0, 1) if drill else (0,)))

    def text(self, x: float, y: float, s: str, h: float = 1.0, anchor: str = "l") -> None:
        self.texts.append((x, y, s, h, anchor))

    # --- the router: two layers, vias on a 0.5 mm lattice -----------------------------------------
    def route(self) -> None:
        nx = int(round(self.w / RES)) + 1
        ny = int(round(self.h / RES)) + 1
        n = nx * ny
        owner = [[0] * n, [0] * n]  # per layer: 0 free, k net k, -1 blocked

        def idx(i: int, j: int) -> int:
            return j * nx + i

        def cell_of(x: float, y: float) -> tuple[int, int]:
            return int(round((x + self.w / 2) / RES)), int(round((y + self.h / 2) / RES))

        def claim(layer: int, c: int, net: int) -> None:
            o = owner[layer][c]
            if o == 0:
                owner[layer][c] = net
            elif o != net:
                owner[layer][c] = -1

        ek = int(math.ceil(self.edge_keep / RES))
        for j in range(ny):
            for i in range(nx):
                if i < ek or j < ek or i >= nx - ek or j >= ny - ek:
                    owner[0][idx(i, j)] = -1
                    owner[1][idx(i, j)] = -1

        # copper text and drawn lines live on the top layer: block them with a clearance margin
        halo_p = self.clear + self.trace / 2 - 0.02
        for x, y, txt, hgt, anchor in self.texts:
            tw = 0.85 * hgt * len(txt) + 0.4
            x0 = x if anchor == "l" else x - tw if anchor == "r" else x - tw / 2
            i0, j0 = cell_of(x0 - halo_p, y - 0.3 * hgt - halo_p)
            i1, j1 = cell_of(x0 + tw + halo_p, y + hgt + halo_p)
            for j in range(max(0, j0), min(ny, j1 + 1)):
                for i in range(max(0, i0), min(nx, i1 + 1)):
                    owner[0][idx(i, j)] = -1
        for x0, y0, x1, y1, lw in self.lines:
            m = lw / 2 + halo_p
            i0, j0 = cell_of(min(x0, x1) - m, min(y0, y1) - m)
            i1, j1 = cell_of(max(x0, x1) + m, max(y0, y1) + m)
            for j in range(max(0, j0), min(ny, j1 + 1)):
                for i in range(max(0, i0), min(nx, i1 + 1)):
                    owner[0][idx(i, j)] = -1
        cores: dict[int, list[tuple[int, list[int]]]] = {}  # net -> [(layers mask, cells)]
        for p in self.pads:
            hx = p.w / 2 + halo_p
            hy = p.h / 2 + halo_p
            i0, j0 = cell_of(p.x - hx, p.y - hy)
            i1, j1 = cell_of(p.x + hx, p.y + hy)
            core: list[int] = []
            for j in range(max(0, j0), min(ny, j1 + 1)):
                for i in range(max(0, i0), min(nx, i1 + 1)):
                    dx = i * RES - self.w / 2 - p.x
                    dy = j * RES - self.h / 2 - p.y
                    if p.shape == "circle":
                        d = math.hypot(dx, dy) - p.w / 2
                        inside = d <= 0
                    elif p.shape == "oval":
                        r = min(p.w, p.h) / 2
                        d = math.hypot(max(abs(dx) - (p.w / 2 - r), 0), max(abs(dy) - (p.h / 2 - r), 0)) - r
                        inside = d <= 0
                    else:
                        d = math.hypot(max(abs(dx) - p.w / 2, 0), max(abs(dy) - p.h / 2, 0))
                        inside = abs(dx) <= p.w / 2 and abs(dy) <= p.h / 2
                    c = idx(i, j)
                    if d <= halo_p:
                        for layer in p.layers:
                            claim(layer, c, p.net)
                    if inside:
                        core.append(c)
            cores.setdefault(p.net, []).append((p.layers, core))  # type: ignore[arg-type]
        for net, lst in cores.items():
            for layers, core in lst:
                for layer in layers:
                    for c in core:
                        owner[layer][c] = net

        nets = sorted(cores.keys(), key=lambda k: -self._net_len(k))
        rt = self.trace + self.clear - 0.02
        disk = [(di, dj) for di in range(-12, 13) for dj in range(-12, 13) if math.hypot(di, dj) * RES <= rt]
        rv = self.via_pad / 2 + self.clear + self.trace / 2 - 0.02
        vdisk = [(di, dj) for di in range(-20, 21) for dj in range(-20, 21) if math.hypot(di, dj) * RES <= rv]

        for net in nets:
            if len(cores[net]) < 2:
                continue
            (ls, c0), (ld, c1) = cores[net][0], cores[net][1]
            src = {layer * n + c for layer in ls for c in c0}
            dst = {layer * n + c for layer in ld for c in c1}
            tgt = [p for p in self.pads if p.net == net][1]
            ti, tj = cell_of(tgt.x, tgt.y)
            path = self._astar(owner, nx, ny, net, src, dst, ti, tj, vdisk)
            if path is None:
                self.unrouted.append(net)
                continue
            # split into per-layer polylines, vias at layer changes
            seg: list[tuple[float, float]] = []
            cur = path[0][0]
            for layer, i, j in path:
                pt = (i * RES - self.w / 2, j * RES - self.h / 2)
                if layer != cur:
                    if len(seg) > 1:
                        self.traces.append((cur, _simplify(seg)))
                    self.vias.append(pt)
                    for di, dj in vdisk:
                        ii, jj = i + di, j + dj
                        if 0 <= ii < nx and 0 <= jj < ny:
                            claim(0, idx(ii, jj), net)
                            claim(1, idx(ii, jj), net)
                    seg = [pt]
                    cur = layer
                else:
                    seg.append(pt)
                for di, dj in disk:
                    ii, jj = i + di, j + dj
                    if 0 <= ii < nx and 0 <= jj < ny:
                        claim(layer, idx(ii, jj), net)
            if len(seg) > 1:
                self.traces.append((cur, _simplify(seg)))

    def _net_len(self, net: int) -> float:
        ps = [p for p in self.pads if p.net == net]
        if len(ps) < 2:
            return 0
        return abs(ps[0].x - ps[1].x) + abs(ps[0].y - ps[1].y)

    @staticmethod
    def _astar(owner: list[list[int]], nx: int, ny: int, net: int, src: set[int], dst: set[int], ti: int, tj: int, vdisk: list[tuple[int, int]]) -> list[tuple[int, int, int]] | None:
        n = nx * ny
        inf = float("inf")
        g: dict[int, float] = {}
        came: dict[int, int] = {}
        heap: list[tuple[float, float, int]] = []
        via_cache: dict[int, bool] = {}
        VIA = 18.0
        # layer 0 prefers vertical, layer 1 horizontal
        steps = [((1, 0), (1.25, 1.0)), ((-1, 0), (1.25, 1.0)), ((0, 1), (1.0, 1.25)), ((0, -1), (1.0, 1.25)),
                 ((1, 1), (1.55, 1.55)), ((1, -1), (1.55, 1.55)), ((-1, 1), (1.55, 1.55)), ((-1, -1), (1.55, 1.55))]

        def h(c: int) -> float:
            i, j = c % nx, c // nx
            di, dj = abs(i - ti), abs(j - tj)
            return (max(di, dj) + 0.4142 * min(di, dj)) * 0.999

        def passable(layer: int, c: int) -> bool:
            o = owner[layer][c]
            return o == 0 or o == net

        def via_ok(c: int) -> bool:
            r = via_cache.get(c)
            if r is not None:
                return r
            i, j = c % nx, c // nx
            ok = True
            for di, dj in vdisk:
                ii, jj = i + di, j + dj
                if not (0 <= ii < nx and 0 <= jj < ny):
                    ok = False
                    break
                cc = jj * nx + ii
                if not (passable(0, cc) and passable(1, cc)):
                    ok = False
                    break
            via_cache[c] = ok
            return ok

        for s in src:
            g[s] = 0.0
            heapq.heappush(heap, (h(s % n), 0.0, s))
        while heap:
            f, gc, s = heapq.heappop(heap)
            if gc > g.get(s, inf):
                continue
            if s in dst:
                path = [s]
                while s in came:
                    s = came[s]
                    path.append(s)
                path.reverse()
                return [(p // n, (p % n) % nx, (p % n) // nx) for p in path]
            layer, c = s // n, s % n
            i, j = c % nx, c // nx
            for (di, dj), cost in steps:
                ii, jj = i + di, j + dj
                if not (0 <= ii < nx and 0 <= jj < ny):
                    continue
                nc = jj * nx + ii
                if not passable(layer, nc):
                    continue
                if di and dj and not (passable(layer, j * nx + ii) and passable(layer, jj * nx + i)):
                    continue
                ng = gc + cost[layer]
                ns = layer * n + nc
                if ng < g.get(ns, inf):
                    g[ns] = ng
                    came[ns] = s
                    heapq.heappush(heap, (ng + h(nc), ng, ns))
            # layer change
            if i % 3 == 0 and j % 3 == 0 and via_ok(c):
                ol = 1 - layer
                ns = ol * n + c
                ng = gc + VIA
                if ng < g.get(ns, inf):
                    g[ns] = ng
                    came[ns] = s
                    heapq.heappush(heap, (ng + h(c), ng, ns))
        return None


def _simplify(pts: list[tuple[float, float]]) -> list[tuple[float, float]]:
    out = [pts[0]]
    for k in range(1, len(pts) - 1):
        (x0, y0), (x1, y1), (x2, y2) = out[-1], pts[k], pts[k + 1]
        if abs((x1 - x0) * (y2 - y1) - (y1 - y0) * (x2 - x1)) > 1e-9:
            out.append(pts[k])
    out.append(pts[-1])
    return out


# --- footprints (top view, y up; KiCad y is flipped) -----------------------------------------------------


def header_row(b: Board, x: float, n: int, names: list[tuple[int, str]], label_x: float, anchor: str, mirror_text: bool = False) -> None:
    """n positions top-down at x; names[k] = (net, name) or None for an empty position."""
    for k in range(n):
        y = (n - 1) / 2 * 2.54 - k * 2.54
        if k >= len(names) or names[k] is None:
            continue
        net, name = names[k]
        b.pad(net, x, y, 1.6, 2.2, "oval", 1.0, name)
        b.text(label_x, y - 0.5, name, 1.0, anchor)


def two_row_adapter(name: str, title: str, pads_kicad: list[tuple[int, float, float, float, float]], names: dict[int, str], spacing_in: float, trace: float, clear: float, subtitle: str = "") -> Board:
    """A dual-row SMD chip (pins 1..n/2 down the left, n/2+1..n up the right) to two 0.1 in rows."""
    n = len(pads_kicad)
    per = n // 2
    rows = spacing_in * IN
    w = rows + 2 * 7.5
    h = per * 2.54 + (7.5 if subtitle else 5.0)
    b = Board(name, w, h, "top", trace, clear, via_pad=1.2 if trace < 0.3 else 1.4)
    for pin, x, y, pw, ph in pads_kicad:
        b.pad(pin, x, -y, pw, ph, "rect", 0, str(pin))
    left = [(i, names.get(i, str(i))) for i in range(1, per + 1)]
    right = [(i, names.get(i, str(i))) for i in range(n, per, -1)]
    header_row(b, -rows / 2, per, left, -rows / 2 - 1.6, "r")
    header_row(b, rows / 2, per, right, rows / 2 + 1.6, "l")
    b.text(0, h / 2 - 2.2, title, 1.2, "c")
    if subtitle:
        b.text(0, h / 2 - 4.4, subtitle, 1.0, "c")
    # pin 1 mark at the chip
    p1 = pads_kicad[0]
    b.lines.append((p1[1] - p1[3] / 2 - 0.6, -p1[2], p1[1] - p1[3] / 2 - 0.6, -p1[2], 0.6))
    return b


def ssop28_pads() -> list[tuple[int, float, float, float, float]]:
    out = []
    for i in range(14):
        out.append((i + 1, -3.5, -4.225 + i * 0.65, 1.9, 0.4))
    for i in range(14):
        out.append((15 + i, 3.5, 4.225 - i * 0.65, 1.9, 0.4))
    return out


def dual_pads(n: int, x: float, pitch: float, pw: float, ph: float) -> list[tuple[int, float, float, float, float]]:
    """n pads, 1..n/2 down the left at -x, n/2+1..n up the right at +x (KiCad y down)."""
    per = n // 2
    y0 = -(per - 1) * pitch / 2
    out = []
    for i in range(per):
        out.append((i + 1, -x, y0 + i * pitch, pw, ph))
    for i in range(per):
        out.append((per + 1 + i, x, -y0 - i * pitch, pw, ph))
    return out


def qfp_pads(per: int, pitch: float, span: float, pl: float, pw: float) -> list[tuple[int, float, float, float, float]]:
    """KiCad QFP numbering: 1..per down the left, then bottom left-to-right, right bottom-up, top right-to-left."""
    s0 = -(per - 1) * pitch / 2
    out = []
    for i in range(per):
        out.append((1 + i, -span / 2, s0 + i * pitch, pl, pw))
    for i in range(per):
        out.append((per + 1 + i, s0 + i * pitch, span / 2, pw, pl))
    for i in range(per):
        out.append((2 * per + 1 + i, span / 2, -s0 - i * pitch, pl, pw))
    for i in range(per):
        out.append((3 * per + 1 + i, -s0 - i * pitch, -span / 2, pw, pl))
    return out


def qfp_breakout(name: str, title: str, per: int, pitch: float, span: float, names: dict[int, str], spacing_in: float, subtitle: str = "") -> Board:
    pads = qfp_pads(per, pitch, span, 1.475, 0.55)
    rows = spacing_in * IN
    n_row = 2 * per
    w = rows + 2 * 7.5
    h = n_row * 2.54 + 7.5
    b = Board(name, w, h, "top", 0.25, 0.25, via_pad=1.2)
    for pin, x, y, pw, ph in pads:
        b.pad(pin, x, -y, pw, ph, "rect", 0, str(pin))
    top = {pin: x for pin, x, y, _, _ in pads if 3 * per < pin}
    bottom = {pin: x for pin, x, y, _, _ in pads if per < pin <= 2 * per}
    left_top = sorted((pin for pin, x in top.items() if x <= 1e-6), key=lambda pin: -top[pin])
    right_top = sorted((pin for pin, x in top.items() if x > 1e-6), key=lambda pin: top[pin])
    left_bottom = sorted((pin for pin, x in bottom.items() if x < -1e-6), key=lambda pin: bottom[pin])
    right_bottom = sorted((pin for pin, x in bottom.items() if x >= -1e-6), key=lambda pin: -bottom[pin])
    left_order = left_top + list(range(1, per + 1)) + left_bottom
    right_order = right_top + list(range(3 * per, 2 * per, -1)) + right_bottom
    nm = lambda pin: f"{pin} {names[pin]}" if pin in names else str(pin)  # noqa: E731
    nm_r = lambda pin: f"{names[pin]} {pin}" if pin in names else str(pin)  # noqa: E731
    header_row(b, -rows / 2, n_row, [(pin, nm(pin)) for pin in left_order], -rows / 2 - 1.6, "r")
    header_row(b, rows / 2, n_row, [(pin, nm_r(pin)) for pin in right_order], rows / 2 + 1.6, "l")
    b.text(0, h / 2 - 2.2, title, 1.2, "c")
    if subtitle:
        b.text(0, h / 2 - 4.4, subtitle, 1.0, "c")
    b.circle(0, 0, 0) if False else None
    # pin 1 dot at the chip corner
    b.lines.append((-span / 2 - 1.2, (per - 1) * pitch / 2 + 0.9, -span / 2 - 0.6, (per - 1) * pitch / 2 + 0.9, 0.6))
    return b


def soicw_pads(n: int) -> list[tuple[int, float, float, float, float]]:
    per = n // 2
    y0 = -(per - 1) * 1.27 / 2
    out = []
    for i in range(per):
        out.append((i + 1, -4.65, y0 + i * 1.27, 2.05, 0.6))
    for i in range(per):
        out.append((per + 1 + i, 4.65, -y0 - i * 1.27, 2.05, 0.6))
    return out


ENC28J60 = {1: "VCAP", 2: "VSS", 3: "CLKOUT", 4: "INT", 5: "NC", 6: "SO", 7: "SI", 8: "SCK", 9: "CS", 10: "RESET", 11: "VSSRX", 12: "TPIN-", 13: "TPIN+", 14: "RBIAS",
            15: "VDDTX", 16: "TPOUT-", 17: "TPOUT+", 18: "VSSTX", 19: "VDDRX", 20: "VDDPLL", 21: "VSSPLL", 22: "VSSOSC", 23: "OSC1", 24: "OSC2", 25: "VDDOSC", 26: "LEDB", 27: "LEDA", 28: "VDD"}

RN2483A = {1: "GND", 2: "RTS", 3: "CTS", 4: "RSVD", 5: "RSVD", 6: "TX", 7: "RX", 8: "GND", 9: "GPIO13", 10: "GPIO12", 11: "GND", 12: "VDD", 13: "GPIO11", 14: "GPIO10",
           15: "NC", 16: "NC", 17: "NC", 18: "NC", 19: "NC", 20: "GND", 21: "GND", 22: "GND", 23: "RFH", 24: "GND", 25: "RFL", 26: "GND", 27: "GND", 28: "GND", 29: "NC",
           30: "PGC", 31: "PGD", 32: "RESET", 33: "GND", 34: "VDD", 35: "GPIO0", 36: "GPIO1", 37: "GPIO2", 38: "GPIO3", 39: "GPIO4", 40: "GPIO5", 41: "GND", 42: "NC",
           43: "GPIO6", 44: "GPIO7", 45: "GPIO8", 46: "GPIO9", 47: "GND"}

ATF1504AS = {7: "TDI", 8: "I/O", 9: "I/O", 10: "GND", 11: "PD1", 12: "I/O", 13: "TMS", 14: "I/O", 15: "VCC", 16: "I/O", 17: "I/O",
             39: "I/O", 38: "TDO", 37: "I/O", 36: "I/O", 35: "VCC", 34: "I/O", 33: "I/O", 32: "TCK", 31: "I/O", 30: "GND", 29: "I/O",
             18: "I/O", 19: "I/O", 20: "I/O", 21: "I/O", 22: "GND", 23: "VCC", 24: "I/O", 25: "PD2", 26: "I/O", 27: "I/O", 28: "I/O",
             6: "I/O", 5: "I/O", 4: "I/O", 3: "VCC", 2: "GCLK2/OE2", 1: "GCLR", 44: "OE1", 43: "GCLK1", 42: "GND", 41: "GCLK3", 40: "I/O"}

ATMEGA32U4 = {1: "PE6", 2: "UVCC", 3: "D-", 4: "D+", 5: "UGND", 6: "UCAP", 7: "VBUS", 8: "PB0", 9: "PB1", 10: "PB2", 11: "PB3", 12: "PB7", 13: "RESET", 14: "VCC", 15: "GND",
              16: "XTAL2", 17: "XTAL1", 18: "PD0", 19: "PD1", 20: "PD2", 21: "PD3", 22: "PD5", 23: "GND", 24: "AVCC", 25: "PD4", 26: "PD6", 27: "PD7", 28: "PB4", 29: "PB5", 30: "PB6",
              31: "PC6", 32: "PC7", 33: "HWB", 34: "VCC", 35: "GND", 36: "PF7", 37: "PF6", 38: "PF5", 39: "PF4", 40: "PF1", 41: "PF0", 42: "AREF", 43: "GND", 44: "AVCC"}

ATMEGA328P = {1: "PD3", 2: "PD4", 3: "GND", 4: "VCC", 5: "GND", 6: "VCC", 7: "XTAL1", 8: "XTAL2", 9: "PD5", 10: "PD6", 11: "PD7", 12: "PB0", 13: "PB1", 14: "PB2", 15: "PB3",
              16: "PB4", 17: "PB5", 18: "AVCC", 19: "ADC6", 20: "AREF", 21: "GND", 22: "ADC7", 23: "PC0", 24: "PC1", 25: "PC2", 26: "PC3", 27: "PC4", 28: "PC5", 29: "RESET", 30: "PD0", 31: "PD1", 32: "PD2"}

# KiCad PLCC-44_THT-Socket pad centres (x, y), KiCad y down
PLCC44_THT = {1: (0, 0), 2: (-2.54, -2.54), 3: (-2.54, 0), 4: (-5.08, -2.54), 5: (-5.08, 0), 6: (-7.62, -2.54), 7: (-10.16, 0), 8: (-7.62, 0), 9: (-10.16, 2.54), 10: (-7.62, 2.54),
              11: (-10.16, 5.08), 12: (-7.62, 5.08), 13: (-10.16, 7.62), 14: (-7.62, 7.62), 15: (-10.16, 10.16), 16: (-7.62, 10.16), 17: (-10.16, 12.7), 18: (-7.62, 15.24),
              19: (-7.62, 12.7), 20: (-5.08, 15.24), 21: (-5.08, 12.7), 22: (-2.54, 15.24), 23: (-2.54, 12.7), 24: (0, 15.24), 25: (0, 12.7), 26: (2.54, 15.24), 27: (2.54, 12.7),
              28: (5.08, 15.24), 29: (7.62, 12.7), 30: (5.08, 12.7), 31: (7.62, 10.16), 32: (5.08, 10.16), 33: (7.62, 7.62), 34: (5.08, 7.62), 35: (7.62, 5.08), 36: (5.08, 5.08),
              37: (7.62, 2.54), 38: (5.08, 2.54), 39: (7.62, 0), 40: (5.08, -2.54), 41: (5.08, 0), 42: (2.54, -2.54), 43: (2.54, 0), 44: (0, -2.54)}


def rn2483a_board() -> Board:
    rows = 0.9 * IN
    w = rows + 2 * 7.5
    h = 24 * 2.54 + 5
    b = Board("rn2483a", w, h, "top", 0.25, 0.25, via_pad=1.2)
    yc = -0.635  # module centre, so that pad i faces header position i with 14 up, 1 level, 5 down per side
    # pads: KiCad coords, y flipped; module centre at (0, yc) in board coordinates
    for i in range(20):
        b.pad(1 + i, -8.89, yc + 12.065 - i * 1.27, 1.524, 1.016, "rect", 0, str(1 + i))
        b.pad(47 - i, 8.89, yc + 12.065 - i * 1.27, 1.524, 1.016, "rect", 0, str(47 - i))
    for i in range(7):
        b.pad(21 + i, -3.81 + i * 1.27, yc - 13.335, 1.016, 1.524, "rect", 0, str(21 + i))
    left = [(i, f"{i} {RN2483A[i]}") for i in range(1, 24)]
    right = [(i, f"{RN2483A[i]} {i}") for i in range(47, 23, -1)]
    header_row(b, -rows / 2, 24, left, -rows / 2 - 1.5, "r")
    header_row(b, rows / 2, 24, right, rows / 2 + 1.5, "l")
    b.text(0, h / 2 - 2.0, "RN2483A  0.9 in", 1.2, "c")
    b.text(0, yc + 14.6, "antenna end", 1.0, "c")
    # module outline (copper hairline) 17.8 x 26.7
    mw, mh = 17.8, 26.7
    for x0, y0, x1, y1 in ((-mw / 2, yc - mh / 2, mw / 2, yc - mh / 2), (-mw / 2, yc + mh / 2, mw / 2, yc + mh / 2)):
        b.lines.append((x0, y0, x1, y1, 0.2))
    return b


def plcc44_board(title: str, names: dict[int, str]) -> Board:
    rows = 1.1 * IN
    w = rows + 2 * 11.5
    h = 22 * 2.54 + 5
    b = Board("plcc44", w, h, "top", 0.3, 0.3)
    cy = 6.35  # socket centre in KiCad y: pins span 0..15.24 at y, -2.54..15.24 overall; centre the ring
    for pin, (x, y) in PLCC44_THT.items():
        b.pad(pin, x, -(y - cy), 1.5, 1.5, "circle", 0.8, str(pin))
    left_order = list(range(2, 24))  # top-down
    right_order = [1] + list(range(44, 23, -1))  # top-down
    left = [(p, f"{p} {names.get(p, '')}".strip()) for p in left_order]
    right = [(p, f"{names.get(p, '')} {p}".strip() if names.get(p) else str(p)) for p in right_order]
    header_row(b, -rows / 2, 22, left, -rows / 2 - 1.5, "r")
    header_row(b, rows / 2, 22, right, rows / 2 + 1.5, "l")
    b.text(0, h / 2 - 2.0, title, 1.2, "c")
    # no socket outline: copper lines would block the fan-out; the socket's own key corner marks pin 1
    return b


# --- drawing ---------------------------------------------------------------------------------------------


def draw_board_copper(a: Art, b: Board, ox: float, oy: float, layer: int) -> None:
    """One copper layer of board b, centre at (ox, oy), in top view. Text mirrored on the bottom."""
    a.black()
    for p in b.pads:
        if layer not in p.layers:
            continue
        x, y = ox + p.x, oy + p.y
        if p.shape == "circle":
            a.circle(x, y, p.w)
        elif p.shape == "oval":
            a.oval(x, y, p.w, p.h)
        else:
            a.crect(x, y, p.w, p.h)
    for x, y in b.vias:
        a.circle(ox + x, oy + y, b.via_pad)
    for lyr, t in b.traces:
        if lyr != layer:
            continue
        a.c.setLineWidth(b.trace * mm)
        a.c.setLineCap(1)
        a.c.setLineJoin(1)
        path = a.c.beginPath()
        path.moveTo((a.ox + ox + t[0][0]) * mm, (a.oy + oy + t[0][1]) * mm)
        for x, y in t[1:]:
            path.lineTo((a.ox + ox + x) * mm, (a.oy + oy + y) * mm)
        a.c.drawPath(path, stroke=1, fill=0)
        a.c.setLineCap(0)
    for p in b.pads:
        if p.drill and layer in p.layers:
            a.hole(ox + p.x, oy + p.y, p.drill)
    for x, y in b.vias:
        a.hole(ox + x, oy + y, b.via_drill)
    if layer == 0:
        for x0, y0, x1, y1, w in b.lines:
            a.line(ox + x0, oy + y0, ox + x1, oy + y1, w)
        for x, y, s, hgt, anchor in b.texts:
            draw_text(a, ox + x, oy + y, s, hgt, anchor, False)
    else:
        for x, y, s, hgt, anchor in b.silk:
            draw_text(a, ox + x, oy + y, s, hgt, anchor, True)


def draw_text(a: Art, x: float, y: float, s: str, hgt: float, anchor: str, mirror: bool) -> None:
    if not mirror:
        a.text(x, y, s, hgt, bold=True, anchor=anchor)
        return
    a.c.saveState()
    a.c.translate((a.ox + x) * mm, (a.oy + y) * mm)
    a.c.scale(-1, 1)
    a.c.setFont("Helvetica-Bold", hgt / 0.72 * mm)
    if anchor == "l":
        a.c.drawString(0, 0, s)
    elif anchor == "c":
        a.c.drawCentredString(0, 0, s)
    else:
        a.c.drawRightString(0, 0, s)
    a.c.restoreState()


def outline(a: Art, b: Board, ox: float, oy: float) -> None:
    a.c.setLineWidth(0.25 * mm)
    a.c.rect((a.ox + ox - b.w / 2) * mm, (a.oy + oy - b.h / 2) * mm, b.w * mm, b.h * mm, stroke=1, fill=0)


def place(boards: list[Board], gap: float = 2.5) -> list[tuple[Board, float, float]]:
    """Shelf packing, top-left first, inside the panel with a 3 mm margin."""
    out = []
    x, y_top, shelf_h = 3.0, PANEL_H - 10.0, 0.0
    for b in boards:
        if x + b.w > PANEL_W - 3.0:
            x = 3.0
            y_top -= shelf_h + gap
            shelf_h = 0.0
        out.append((b, x + b.w / 2, y_top - b.h / 2))
        x += b.w + gap
        shelf_h = max(shelf_h, b.h)
    return out


def main(out: Path) -> None:
    boards = [  # in shelf-packing order, left to right, top to bottom
        plcc44_board("ATF1504AS  PLCC-44 socket 1.1 in  pin 1 top centre", ATF1504AS),
        qfp_breakout("tqfp44", "ATmega32U4  TQFP-44  0.7 in", 11, 0.8, 11.325, ATMEGA32U4, 0.7),
        two_row_adapter("enc28j60", "ENC28J60 SSOP-28", ssop28_pads(), ENC28J60, 0.6, 0.25, 0.25, "0.6 in"),
        rn2483a_board(),
        two_row_adapter("soic28w", "SOIC-28W > DIP-28  0.6 in", soicw_pads(28), {}, 0.6, 0.3, 0.3, "FM16W08, ENC28J60/SO"),
        qfp_breakout("tqfp32", "ATmega328P  TQFP-32  0.6 in", 8, 0.8, 8.325, ATMEGA328P, 0.6),
        two_row_adapter("soic16w", "SOIC-16W > DIP-16  0.6 in", soicw_pads(16), {}, 0.6, 0.3, 0.3, "DS3231SN"),
        two_row_adapter("tssop16", "TSSOP-16 > 0.4 in", dual_pads(16, 2.8625, 0.65, 1.475, 0.4), {}, 0.4, 0.25, 0.25),
        two_row_adapter("soic8", "SOIC-8 > 0.4 in", dual_pads(8, 2.475, 1.27, 1.95, 0.6), {}, 0.4, 0.3, 0.3),
        two_row_adapter("soic16n", "SOIC-16 > 0.4 in", dual_pads(16, 2.475, 1.27, 1.95, 0.6), {}, 0.4, 0.3, 0.3),
        two_row_adapter("sot23-6", "SOT-23-6 > 0.3 in", dual_pads(6, 1.3, 0.95, 1.12, 0.6), {}, 0.3, 0.25, 0.25),
    ]
    for b in boards:
        b.route()
        print(f"{b.name:10} {b.w:5.1f} x {b.h:5.1f} mm  nets {len({p.net for p in b.pads})}  traces {len(b.traces)}  vias {len(b.vias)}  unrouted {b.unrouted}")

    placed = place(boards)
    for b, ox, oy in placed:
        print(f"  {b.name:9} x {ox - b.w / 2:6.1f}..{ox + b.w / 2:6.1f}  y {oy - b.h / 2:6.1f}..{oy + b.h / 2:6.1f}")
        if oy - b.h / 2 < 2 or ox + b.w / 2 > PANEL_W - 2:
            raise SystemExit(f"{b.name} does not fit the panel")
    c = canvas.Canvas(str(out), pagesize=letter)
    c.setTitle("m-pcb breakout panel")
    c.setAuthor(GENERATED_BY)
    px, py = (PAGE_W - PANEL_W) / 2, (PAGE_H - PANEL_H) / 2

    def page(side: str, mirrored: bool) -> None:
        c.saveState()
        if mirrored:
            c.translate(PAGE_W * mm, 0)
            c.scale(-1, 1)
        a = Art(c, px, py)
        a.black()
        a.c.setLineWidth(0.3 * mm)
        a.c.rect(px * mm, py * mm, PANEL_W * mm, PANEL_H * mm, stroke=1, fill=0)
        a.text(PANEL_W / 2, PANEL_H - 5.5, f"BREAKOUTS  {side}  5 x 8 in  1:1  generated_by: {GENERATED_BY} {DATE}", 1.4, bold=True, anchor="c")
        for b, ox, oy in placed:
            outline(a, b, ox, oy)
            draw_board_copper(a, b, ox, oy, 0 if side == "top" else 1)
        c.restoreState()
        c.showPage()

    page("top", True)
    page("bottom", False)
    c.save()
    print(f"wrote {out}")


if __name__ == "__main__":
    main(Path(sys.argv[1] if len(sys.argv) > 1 else "fab/transparencies/breakouts.pdf"))
