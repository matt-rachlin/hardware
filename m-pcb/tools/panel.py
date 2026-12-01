"""Panelize the shield onto the 130 x 230 mm positive-resist copper board.

Runs on KiCad's own Python bindings (pcbnew), so run it inside `nix develop` (the flake puts the
KiCad 10 python on PYTHONPATH) or with `just panel`. Five shields fit: a 2 x 2 block of boards turned
90 degrees (62 mm across, 78.74 mm along) and one board as drawn in the strip that remains, 2 mm gaps
and edges. Each shield's outline lands on User.Drawings as a thin copper cut guide; the panel's own
Edge.Cuts is the copper board. The shields' mounting holes, with rings on both sides, are the
registration marks for the two transparencies.

generated_by: claude-fable-5-1, 2026-10-22
"""

from __future__ import annotations

import sys
from pathlib import Path

import pcbnew  # type: ignore[import-not-found]

PANEL_W, PANEL_L = 130.0, 230.0
GAP = 2.0
SHIELD_L, SHIELD_W = 78.74, 62.0  # as drawn: 78.74 along x, 62 along y


def mm(v: float) -> int:
    return pcbnew.FromMM(v)


def placements() -> list[tuple[float, float, int]]:
    """(target top-left x, y, rotation degrees) for every copy, in panel mm."""
    out = []
    for row in range(2):
        for col in range(2):
            out.append((GAP + col * (SHIELD_W + GAP), GAP + row * (SHIELD_L + GAP), 90))
    block_l = 2 * SHIELD_L + GAP
    out.append(((PANEL_W - SHIELD_L) / 2, GAP + block_l + GAP, 0))
    assert out[-1][1] + SHIELD_W + GAP <= PANEL_L, "the fifth shield does not fit"
    return out


def outline_bbox(items) -> pcbnew.BOX2I:
    box = None
    for it in items:
        if it.GetLayer() == pcbnew.Edge_Cuts:
            b = it.GetBoundingBox()
            box = b if box is None else box.Merge(b) or box
    if box is None:
        raise SystemExit("the shield has no Edge.Cuts outline")
    return box


def dup(item):
    """Duplicate() takes addToParentGroup on footprints in KiCad 10 and nothing elsewhere."""
    try:
        return item.Duplicate(False)
    except TypeError:
        return item.Duplicate()


def copy_shield(
    src: pcbnew.BOARD,
    panel: pcbnew.BOARD,
    x: float,
    y: float,
    rot: int,
    index: int,
    lib: str,
) -> None:
    """One copy of the shield: tracks, zones and drawings are duplicated and transformed; footprints
    are loaded fresh from the project library and placed, because a duplicated footprint's rule areas
    (the card socket's keepouts) do not follow it in KiCad 10's bindings."""
    others = []
    for tr in src.GetTracks():
        others.append(dup(tr))
    for zone in src.Zones():
        others.append(dup(zone))
    for dr in src.GetDrawings():
        others.append(dup(dr))
    others = [
        pcbnew.Cast_to_BOARD_ITEM(i) if not isinstance(i, pcbnew.BOARD_ITEM) else i
        for i in others
    ]
    centre = pcbnew.VECTOR2I(0, 0)
    angle = pcbnew.EDA_ANGLE(rot, pcbnew.DEGREES_T)
    if rot:
        for it in others:
            it.Rotate(centre, angle)
    box = outline_bbox(others)
    delta = pcbnew.VECTOR2I(mm(x) - box.GetX(), mm(y) - box.GetY())
    for it in others:
        it.Move(delta)
        if it.GetLayer() == pcbnew.Edge_Cuts:
            it.SetLayer(
                pcbnew.Dwgs_User
            )  # the shield outline becomes a cut guide, not a board edge
        panel.Add(it)
    for fp in src.GetFootprints():
        name = fp.GetFPID().GetLibItemName().wx_str()
        new = pcbnew.FootprintLoad(lib, name)
        if new is None:
            raise SystemExit(f"{name} is not in {lib}")
        new.SetReference(f"{fp.GetReference()}.{index + 1}")
        new.SetValue(fp.GetValue())
        if fp.IsFlipped():
            new.Flip(centre, False)
        px, py = fp.GetPosition().x, fp.GetPosition().y
        if rot:
            # KiCad's Rotate(+90) about the origin maps (x, y) to (y, -x), as the outline above shows
            assert rot % 90 == 0
            for _ in range((rot // 90) % 4):
                px, py = py, -px
        new.SetOrientation(fp.GetOrientation() + angle)
        new.SetPosition(pcbnew.VECTOR2I(px + delta.x, py + delta.y))
        try:
            new.SetLocalClearance(fp.GetLocalClearance())
        except (AttributeError, TypeError):
            pass
        for pad in fp.Pads():
            np_ = new.FindPadByNumber(pad.GetNumber())
            if np_ is not None and pad.GetNetname():
                np_.SetNet(panel.FindNet(pad.GetNetname()))
        panel.Add(new)


def main(src_path: str, out_path: str) -> None:
    src = pcbnew.LoadBoard(src_path)
    panel = pcbnew.CreateEmptyBoard()
    ds = panel.GetDesignSettings()
    ds.SetCopperLayerCount(2)
    for net in src.GetNetInfo().NetsByName().values():
        if net.GetNetname():
            panel.Add(pcbnew.NETINFO_ITEM(panel, net.GetNetname()))
    lib = str(
        Path(src_path).resolve().parent.parent
        / "library"
        / "footprints"
        / "m-pcb.pretty"
    )
    for i, (x, y, rot) in enumerate(placements()):
        copy_shield(src, panel, x, y, rot, i, lib)
    # the copper board itself
    rect = pcbnew.PCB_SHAPE(panel)
    rect.SetShape(pcbnew.SHAPE_T_RECT)
    rect.SetStart(pcbnew.VECTOR2I(0, 0))
    rect.SetEnd(pcbnew.VECTOR2I(mm(PANEL_W), mm(PANEL_L)))
    rect.SetLayer(pcbnew.Edge_Cuts)
    rect.SetWidth(mm(0.1))
    panel.Add(rect)
    label = pcbnew.PCB_TEXT(panel)
    label.SetText(
        f"m-pcb panel  {PANEL_W:g} x {PANEL_L:g} mm  {len(placements())} shields  generated_by: claude-fable-5-1"
    )
    label.SetPosition(pcbnew.VECTOR2I(mm(PANEL_W / 2), mm(PANEL_L + 4)))
    label.SetLayer(pcbnew.Cmts_User)
    label.SetTextSize(pcbnew.VECTOR2I(mm(1.5), mm(1.5)))
    panel.Add(label)
    ds.SetAuxOrigin(pcbnew.VECTOR2I(0, 0))
    ds.SetGridOrigin(pcbnew.VECTOR2I(0, 0))
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    pcbnew.SaveBoard(out_path, panel)
    print(
        f"wrote {out_path}: {len(placements())} shields, {len(list(panel.GetFootprints()))} footprints"
    )


if __name__ == "__main__":
    main(
        sys.argv[1] if len(sys.argv) > 1 else "board/m-pcb.kicad_pcb",
        sys.argv[2] if len(sys.argv) > 2 else "fab/panel/m-pcb-panel.kicad_pcb",
    )
