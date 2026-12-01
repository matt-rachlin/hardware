# services

Code that sits above the drivers and below the apps and is shared by nodes.

| Service | Job | Notes |
|---|---|---|
| `protocol/` | The m-con message framing and message types every node speaks. | `docs/design/protocol.md`. The wire header is shared by all nodes, so it lives here. |
| `sched/` | Calendar scheduler: one-shot and recurring entries fired from RTC time. | Entries persisted on SD or EEPROM. |
| `fs/` | FatFs glue: disk I/O over the SD driver, mount, file helpers. | FatFs itself is vendored in `third_party/`. |
| `ui/` | Framebuffer graphics and a small menu system for the mono LCD. | 128x64 needs 1 KB of the core's 8 KB SRAM. |
| `cli/` | Console command line over the UART for bring-up and diagnostics. | |
| `log/` | Logging to console, SD and the network through `net`. | |
| `stk500v1/` | The STK500 v1 programmer protocol engine used by `apps/nano/isp`. | Portable C behind an I/O interface; `tests/test_stk500v1.c` drives it against a simulated ATmega2561. |

generated_by: claude-fable-5-1
