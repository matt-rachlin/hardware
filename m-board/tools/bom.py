# /// script
# requires-python = ">=3.12"
# ///
"""Vendor carts and assembly files from the KiCad BOM.

`uv run tools/bom.py parts/bom/bom.csv parts/bom/` reads the BOM `just bom` wrote (one row per group,
with the fields Reference, Value, Footprint, Manufacturer, MPN, Mouser, DigiKey, LCSC, Qty) and writes:

| File | Format | Fill the field first |
| --- | --- | --- |
| mouser.csv | Mouser BOM tool: Mouser Part Number, Quantity, Customer Part Number | `Mouser` (or it falls back to the MPN, which Mouser matches too) |
| digikey.csv | Digi-Key myLists upload: Digi-Key Part Number, Manufacturer Part Number, Quantity, Reference | `DigiKey` or `MPN` |
| jlcpcb-bom.csv | JLCPCB assembly BOM: Comment, Designator, Footprint, LCSC Part # | `LCSC` (C-number); rows without one are flagged |
| shortfalls.txt | what no vendor field names yet | |

`uv run tools/bom.py --cpl assembly/m-board-pos.csv assembly/m-board-cpl.csv` turns KiCad's position
file into JLCPCB's column names (Designator, Val, Package, Mid X, Mid Y, Rotation, Layer).

generated_by: claude-fable-5-1, 2026-10-24
"""

from __future__ import annotations

import csv
import sys
from pathlib import Path


def read(path: Path) -> list[dict[str, str]]:
    with path.open(newline="") as f:
        return [
            {k.strip(): (v or "").strip() for k, v in row.items()}
            for row in csv.DictReader(f)
        ]


def write(path: Path, header: list[str], rows: list[list[str]]) -> None:
    with path.open("w", newline="") as f:
        w = csv.writer(f)
        w.writerow(header)
        w.writerows(rows)


def carts(bom: Path, out: Path) -> None:
    rows = read(bom)
    out.mkdir(parents=True, exist_ok=True)
    qty = lambda r: (
        r.get("Qty")
        or r.get("Quantity")
        or str(len(r.get("Reference", "").split(",")))
        or "1"
    )  # noqa: E731
    write(
        out / "mouser.csv",
        ["Mouser Part Number", "Quantity", "Customer Part Number"],
        [
            [r.get("Mouser") or r.get("MPN"), qty(r), r.get("Reference")]
            for r in rows
            if r.get("Mouser") or r.get("MPN")
        ],
    )
    write(
        out / "digikey.csv",
        ["Digi-Key Part Number", "Manufacturer Part Number", "Quantity", "Reference"],
        [
            [r.get("DigiKey"), r.get("MPN"), qty(r), r.get("Reference")]
            for r in rows
            if r.get("DigiKey") or r.get("MPN")
        ],
    )
    write(
        out / "jlcpcb-bom.csv",
        ["Comment", "Designator", "Footprint", "LCSC Part #"],
        [
            [
                r.get("Value"),
                r.get("Reference"),
                r.get("Footprint", "").split(":")[-1],
                r.get("LCSC"),
            ]
            for r in rows
        ],
    )
    missing = [
        f"{r.get('Reference')} {r.get('Value')}: no "
        + ", ".join(k for k in ("MPN", "Mouser", "DigiKey", "LCSC") if not r.get(k))
        for r in rows
        if not all(r.get(k) for k in ("MPN", "Mouser", "DigiKey", "LCSC"))
    ]
    (out / "shortfalls.txt").write_text("\n".join(missing) + ("\n" if missing else ""))
    print(
        f"{len(rows)} BOM lines; mouser.csv, digikey.csv, jlcpcb-bom.csv written; {len(missing)} lines with an empty vendor field (parts/bom/shortfalls.txt)"
    )


def cpl(pos: Path, out: Path) -> None:
    rows = read(pos)
    write(
        out,
        ["Designator", "Val", "Package", "Mid X", "Mid Y", "Rotation", "Layer"],
        [
            [
                r.get("Ref"),
                r.get("Val"),
                r.get("Package"),
                r.get("PosX"),
                r.get("PosY"),
                r.get("Rot"),
                ("Top" if r.get("Side", "").lower().startswith("top") else "Bottom"),
            ]
            for r in rows
        ],
    )
    print(f"{len(rows)} placements -> {out}")


if __name__ == "__main__":
    args = sys.argv[1:]
    if args[:1] == ["--cpl"]:
        cpl(Path(args[1]), Path(args[2]))
    else:
        carts(Path(args[0]), Path(args[1]))
