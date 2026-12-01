# hardware

Board designs and everything that goes to a fab.

| Directory | Holds |
|---|---|
| `boards/<name>/` | One board per directory: `kicad/` (project, schematic, layout), `bom/` (bill of materials per revision), `fab/` (gerbers, drill, pick and place, per revision, zipped as sent), `doc/` (assembly notes, test results, photos of each revision). |
| `lib/` | Shared KiCad symbols, footprints and 3D models made here. Vendor libraries are referenced, not copied. |
| `pinouts/` | Pin assignment tables: the MCU pin budget and one table per board. Kept in Markdown so they diff. |

Tool: KiCad, `nix develop .#kicad` (MC-09, proposed). Revisions are letters: rev A is the first fabricated board. A revision's fab files are never edited after they are sent.

generated_by: claude-fable-5-1
