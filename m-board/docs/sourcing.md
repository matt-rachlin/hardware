# Sourcing: parts, boards, assembly

Three questions, answered per revision in `parts/orders/` and `docs/design.md`.

## Parts

| Vendor | Use it for | What the BOM needs | How |
| --- | --- | --- | --- |
| Mouser | the default for chips, connectors, crystals, passives in small quantities; one shipment, no minimums | the `Mouser` field, or the MPN (Mouser's BOM tool matches manufacturer numbers) | `just bom-vendors`, upload `parts/bom/mouser.csv` at mouser.com/tools/bom |
| Digi-Key | the same catalogue with different stock and cut tape pricing; use whichever has the part today | `DigiKey` or `MPN` | upload `parts/bom/digikey.csv` to a myList |
| LCSC | only when JLCPCB assembles the board: JLC solders what LCSC stocks, nothing else | the `LCSC` field (a C-number) | lands in `parts/bom/jlcpcb-bom.csv` |
| on hand | the drawer: the Mojo, the Z80s, the DS17887, the FM16W08, the DM3AT, the MagJack | `Stock` in `parts/parts.csv` | nothing to order |

Fill the vendor fields on the symbol (Manufacturer, MPN, Mouser, DigiKey, LCSC are properties the BOM
exports) so one source of truth feeds every cart; `parts/bom/shortfalls.txt` lists what is still blank.

## Boards

| Route | When | Output |
| --- | --- | --- |
| Home etch, positive resist | one or two boards, 0.3 mm rules, through-hole and wide SOIC, no plated vias (every via is a wire soldered both sides) | `just transparencies` |
| Fab house (JLCPCB, PCBWay, OSH Park) | plated vias, solder mask, silkscreen, fine pitch, five or more boards; typically a week | `just fab-house`: the Gerber zip; their site reads it |

## Assembly

| Route | When | Output |
| --- | --- | --- |
| By hand at the bench | the home-etched board, or a fab-house board with the parts from Mouser; the build log and photos in `assembly/` | `assembly/build-log.md` |
| Fab house assembly (JLCPCB SMT, PCBWay) | SMD parts you would rather not place; only parts in their stock (LCSC for JLC), through-hole often not placed | `just cpl` and `parts/bom/jlcpcb-bom.csv` with the Gerber zip |

Mouser and Digi-Key do not make or populate boards; JLCPCB and PCBWay do, from their own stock. A board
with parts from the drawer (the DS17887 module, the MagJack) is assembled by hand whatever makes it.

generated_by: claude-fable-5-1, 2026-10-24
