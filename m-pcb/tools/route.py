"""Apply fab/nets.json to the board, place the support parts, and route both copper layers with
FreeRouting (open source). Runs on KiCad's pcbnew bindings inside `nix develop` (`just route`).

Placement is by hand here (millimetres from the shield's centre, x right, y down, top view): the jack
at the left edge with its opening outward, the ENC28J60 beside it with the line side toward the jack,
the crystal and its capacitors at the oscillator pins, RBIAS at its pin, the terminations between chip
and jack, decoupling at the supply pins. A keepout frame keeps copper 1.3 mm from the edge. Every via
is a wire soldered on both sides of a home-etched board, so the count is reported.

generated_by: claude-fable-5-1, 2026-10-22
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

import pcbnew  # type: ignore[import-not-found]

BOARD = Path("board/m-pcb.kicad_pcb")
NETS = Path("fab/nets.json")
LIB = str(Path("library/footprints/m-pcb.pretty").resolve())
CX, CY = 79.37, 64.5
OUTLINE = (40.0, 33.5, 118.74, 95.5)
EDGE_KEEPOUT = 1.3

# ref -> (x, y, rotation); two-pin parts come from the library on first use
PLACE = {
    # the jack: posts 7.75 mm behind the front face, which is flush with the left edge; turned 90 so the
    # opening faces -x; its body then spans y 0.5 to 16.8 and x -39.4 to -13.8
    "J2": (-39.37 + 7.75, 15.0, 90),
    # the ENC28J60 turned 270 so pins 12 to 17 (the line side, the package's bottom) face the jack;
    # top row is pins 14 (left) to 1 (right) at y 4.1, bottom row pins 15 (left) to 28 (right) at y 11.9
    "U2": (-1.0, 8.0, 270),
    "R2": (-11.8, 1.5, 90),  # TPOUT+ to TD+
    "R3": (-11.8, 5.0, 90),  # TPOUT- to TD-
    "R4": (-11.8, 8.5, 90),  # TPIN+ termination
    "R5": (-11.8, 12.0, 90),  # TPIN- termination
    "C10": (-24.0, -3.0, 0),  # TX centre tap
    "FB1": (-20.5, -3.0, 0),
    "C11": (-17.0, -3.0, 0),  # RX termination node
    "R1": (-9.0, 0.0, 0),  # RBIAS at pin 14
    "C3": (9.5, 1.0, 90),  # VCAP at pin 1
    "Y1": (1.5, 18.5, 0),  # under OSC1/OSC2 (pins 23, 24)
    "C1": (-2.5, 21.8, 0),
    "C2": (5.5, 21.8, 0),
    "C4": (9.5, 12.0, 90),  # VDD, pin 28
    "C5": (7.5, 17.0, 90),  # VDDOSC, 25
    "C6": (-5.5, 17.0, 90),  # VDDPLL, 20
    "C7": (-8.0, 17.0, 90),  # VDDRX, 19
    "C8": (-10.5, 17.0, 90),  # VDDTX, 15
    "C9": (12.0, 8.0, 90),  # bulk
    "R6": (-16.0, 20.5, 0),  # LED1 anode
    "R7": (-20.0, 20.5, 0),  # LED2 anode
    "J1": (27.5, 8.0, 90),
}


def mm(v: float) -> int:
    return pcbnew.FromMM(v)


def keepout_frame(board: pcbnew.BOARD) -> None:
    for z in list(board.Zones()):
        if z.GetZoneName() == "edge-keepout":
            board.Remove(z)
    x1, y1, x2, y2 = OUTLINE
    k = EDGE_KEEPOUT
    for ax, ay, bx, by in (
        (x1, y1, x2, y1 + k),
        (x1, y2 - k, x2, y2),
        (x1, y1, x1 + k, y2),
        (x2 - k, y1, x2, y2),
    ):
        z = pcbnew.ZONE(board)
        z.SetIsRuleArea(True)
        z.SetDoNotAllowTracks(True)
        z.SetDoNotAllowVias(True)
        for name in ("SetDoNotAllowZoneFills", "SetDoNotAllowCopperPour"):
            if hasattr(z, name):
                getattr(z, name)(True)
                break
        z.SetZoneName("edge-keepout")
        ls = pcbnew.LSET()
        ls.addLayer(pcbnew.F_Cu)
        ls.addLayer(pcbnew.B_Cu)
        z.SetLayerSet(ls)
        pts = pcbnew.VECTOR_VECTOR2I()
        for px, py in ((ax, ay), (bx, ay), (bx, by), (ax, by)):
            pts.append(pcbnew.VECTOR2I(mm(px), mm(py)))
        z.AddPolygon(pts)
        board.Add(z)


def main(route: bool) -> None:
    board = pcbnew.LoadBoard(str(BOARD))
    if route:  # a fresh routing: the old tracks go first, while the board object is still pristine
        for t in list(board.GetTracks()):
            board.Remove(t)
    data = json.loads(NETS.read_text())
    fps = {fp.GetReference(): fp for fp in board.GetFootprints()}
    for ref, value, _sym, fpname, _n1, _n2 in data["parts"]:
        if ref not in fps:
            fp = pcbnew.FootprintLoad(LIB, fpname.split(":")[1])
            if fp is None:
                raise SystemExit(f"{fpname} is not in the project library")
            fp.SetReference(ref)
            fp.SetValue(value)
            board.Add(fp)
            fps[ref] = fp
    for ref, (x, y, rot) in PLACE.items():
        fp = fps[ref]
        if fp.IsFlipped():
            fp.Flip(fp.GetPosition(), False)
        fp.SetPosition(pcbnew.VECTOR2I(mm(CX + x), mm(CY + y)))
        fp.SetOrientationDegrees(rot)
    netinfo = board.GetNetInfo()
    for ref, padnets in data["pads"].items():
        for padnum, net in padnets.items():
            if netinfo.GetNetItem(net) is None:
                board.Add(pcbnew.NETINFO_ITEM(board, net))
            pad = fps[ref].FindPadByNumber(padnum)
            if pad is None:
                raise SystemExit(f"{ref} has no pad {padnum}")
            pad.SetNet(board.FindNet(net))
    keepout_frame(board)
    ds = board.GetDesignSettings()
    ds.m_TrackMinWidth = mm(0.3)
    ds.m_MinClearance = mm(0.25)
    pcbnew.SaveBoard(str(BOARD), board)
    print(f"nets applied to {len(data['pads'])} footprints; parts placed")
    if not route:
        return
    dsn, ses = Path("fab/route/m-pcb.dsn"), Path("fab/route/m-pcb.ses")
    dsn.parent.mkdir(parents=True, exist_ok=True)
    pcbnew.ExportSpecctraDSN(board, str(dsn))
    fr_home = Path("fab/route/fr").resolve()
    fr_home.mkdir(parents=True, exist_ok=True)
    settings = {
        "router": {
            "max_passes": 400,
            "max_threads": 8,
            "via_costs": 60,
            "plane_via_costs": 5,
            "start_ripup_costs": 150,
            "vias_allowed": True,
            "automatic_neckdown": True,
            "ignore_net_classes": [],
        }
    }
    (fr_home / "freerouting.json").write_text(json.dumps(settings, indent=1))
    cmd = [
        "freerouting",
        f"--user_data_path={fr_home}",
        "-de",
        str(dsn),
        "-do",
        str(ses),
        "-mp",
        "400",
        "-mt",
        "8",
        "-dct",
        "0",
        "-oit",
        "1",
    ]
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=1500)
    print(f"freerouting exit {r.returncode}")
    print("\n".join((r.stdout + r.stderr).strip().splitlines()[-4:]))
    if not ses.exists():
        raise SystemExit("FreeRouting produced no session file")
    if not pcbnew.ImportSpecctraSES(board, str(ses)):
        raise SystemExit("session import failed")
    pcbnew.SaveBoard(str(BOARD), board)
    text = BOARD.read_text()
    segs = re.findall(r'\(segment.*?\(layer "([^"]+)"', text, flags=re.S)
    print(
        f"routed: {len(segs)} segments ({segs.count('F.Cu')} front, {segs.count('B.Cu')} back), {text.count('(via')} vias"
    )


if __name__ == "__main__":
    main(route="--route" in sys.argv)
