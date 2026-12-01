# runbooks

| Runbook | When |
|---|---|
| `programming.md` | Reading and writing the chip over ISP with the AVRISP or the Uno. Start here. |
| `nano-as-isp.md` | Loading the programmer firmware onto the Arduino Nano and wiring it to core. |
| `fuses.md` | Before touching any fuse. Factory values, what each bit does, the safe order, recovery. |
| `bring-up.md` | Wiring a bare ATmega2561 on a breadboard for first light. |
| `cpld-program.md` | Fitting a CoolRunner-II CPLD with ISE and programming it over JTAG with a Bus Pirate v4. |
| `buspirate.md` | The Bus Pirate v4 as the bench programmer/analyzer: the `bp` tool, what it programs, pull-ups, firmware, JP1. |
| `mplabx-pickit.md` | MPLAB X on NixOS, recovering a bricked PICkit 5, and flashing the Bus Pirate's PIC24 (bootloader over ICSP + firmware over USB). |
| `net-monitor.md` | The `net` node as the LAN observability node: the two shield modifications, firmware build and flash, endpoints, the card, heartbeats, bring-up order. |

generated_by: claude-fable-5-1
