# m-con: instructions for agents working in this repository

m-con is a small distributed control platform: nodes with different jobs joined by message links. Node `core` is the ATmega2561 board (display, storage, RTC and scheduler, physical UI, hub); node `net` is an Arduino Uno with an Ethernet shield (network gateway); programmable logic and other controllers may follow. `docs/design/system-overview.md` is the current understanding of the whole and its open questions. The owner's global rules in `~/.claude/CLAUDE.md` apply here too: model routing, repositories under `~/projects`, and D-61.

## Orientation
- `README.md`: what exists and how to build and flash.
- `docs/decisions.md`: every decision, numbered `MC-nn`. Cite one, or add one, before changing behaviour.
- `docs/design/`: `system-overview.md` (nodes, functions, links, open questions), `protocol.md` (the message protocol), `platform-architecture.md` (firmware layers). `docs/runbooks/`: procedures that touch hardware. `docs/plan/roadmap.md`: what is next. `docs/notes/`: dated working notes.
- `reference/`: datasheets and other primary sources, indexed in `reference/README.md`.
- `firmware/`, `hardware/`, `tools/`, `inventory/`, `lab/`: each has a README saying what belongs there.

## Rules
- Hardware facts come from the document in `reference/`, cited by document and section or table. If the document is not there yet, say so. Do not guess pin numbers, register bits, timings or fuse values.
- Never write fuses or lock bits, erase a chip, or change clock settings unless the owner asks for that exact action in the current conversation, with `docs/runbooks/fuses.md` followed. Reading (`just probe`, `just fuses`) is always fine.
- Every asset names its model (D-61): `generated_by: <model>` in a document's frontmatter or footer, a header comment in code, the model in any lab record. Record the actual model.
- Builds and flashes run inside the devShell (direnv, or `nix develop`). Recipes take the node first: `just build core blink`, `just flash net blink`. Add a recipe rather than pasting long avrdude lines into documents.
- No secrets in this repository. Nothing here should need one.
- Dated files are `YYYY-MM-DD-<slug>.md` in `docs/notes/` and `YYYY-MM-DD-<slug>/` in `lab/`. Time zone America/New_York in prose, UTC in logs.
- Prose: short sentences, no em-dashes, tables for parallel items.
- Python tooling: uv, ruff, PEP-723 single-file scripts. Shell: bash with `set -euo pipefail`, shellcheck clean. Task runner: `just`; `make` only builds firmware.
- Commit only reviewed work after `just check`. Add files by name, never `git add -A`.

generated_by: claude-fable-5-1
