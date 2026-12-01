# hardware

Boards, firmware and the tooling around them. Three projects, each complete in its own folder.

| Project | What it is | State |
|---|---|---|
| [m-con](m-con/) | A small distributed control platform: several controllers with different jobs, joined by message links and sharing one build and one protocol. AVR firmware in C++, FPGA logic in Verilog, host tools and tests | Firmware builds for its nodes and host tests run; see its README for what has been flashed and verified on the bench |
| [m-pcb](m-pcb/) | A printed circuit board made at home: KiCad for the design, a panel tool, and photoplot outputs for a positive-resist board | Design and tooling |
| [m-board](m-board/) | The project skeleton for taking a board from first symbol to a populated board in a box: design, parts, fabrication, assembly, bring-up and release, each with its own folder and recipe | Scaffold; the board itself is not drawn yet |

Driver work for two of the parts used here, the ENC28J60 and the DS3231, is in [chipsim](https://github.com/matt-rachlin/chipsim), tested against register-level simulators.

## What is not here

Vendor documents are not redistributed. The datasheets, vendor schematics, vendor board files and third-party firmware images the projects work from were removed before publishing. Each `datasheets/` and `reference/` folder keeps its README, which names every document, its publisher and where it was fetched from, so you can get them yourself. A schematic symbol's datasheet link will not open until you do.

## Third-party library parts

`m-pcb` and `m-board` carry KiCad symbols and footprints under `library/`. Some were drawn for these projects. Others were copied in from the KiCad standard libraries or from part vendors, and those remain under their original terms (the KiCad libraries are CC-BY-SA 4.0 with an exception for use in designs). The `vendored/` folders hold the copied symbols. Check a part's origin before reusing its library file elsewhere.

## Notes for a reader

- Addresses such as `192.168.1.250` in the firmware and notes are ordinary home-network defaults. Change them for your network.
- Host names such as `m-admin` and `m-desk` are the machines these were built from. They mean "the build machine" and "the desk".
- The projects are published as their final state, without their earlier history.

## Licence

MIT for the code, firmware, HDL and original design files. See [LICENSE](LICENSE). Third-party library parts keep their own terms, as above.

Assembled by Claude Fable 5.2 (claude-fable-5-2), 2026-12-01, from the `m-con`, `m-pcb` and `m-board` repositories.
