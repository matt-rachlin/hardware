# tools

Scripts that support the work but are not firmware.

| Script | Purpose |
|---|---|
| `pgm.sh` | Runs avrdude with one node's settings from the environment: `tools/pgm.sh core -v`, `tools/pgm.sh nano -v`. Every `just` programming recipe goes through it. |
| `mcon-heartbeat.sh` | One UDP status line to the `net` node (`host= up= ld= m= d= [g=] [ol=]`). Run every minute from `mcon-heartbeat/` (systemd service + timer, NixOS module). `just net-heartbeat`. |
| `net-sd/` | The `net` node's SD card contents: `INDEX.HTM`, `APP.JS`, `STYLE.CSS`, sample `CONFIG.TXT`. `just net-sd <mount>`. |
| `probe.sh` | For the alternative AVRISP path: tries the programmer ids the old AVRISP might answer to. `just identify-programmer`. |

Conventions: bash with `set -euo pipefail`, shellcheck clean (`just check`). Python tools are single-file PEP-723 scripts run with `uv run`.

Planned: a serial logger that stamps console lines with time, a fuse calculator that explains a byte.

generated_by: claude-fable-5-1
