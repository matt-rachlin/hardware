# firmware

Everything that runs on the nodes. All nodes are AVRs so far, built with avr-gcc from the devShell.

| Directory | Holds |
|---|---|
| `nodes/<node>.mk` | One file per node: MCU, clock, default board. `core` is the ATmega2561, `net` the Uno with the Ethernet shield, `nano` the Nano that programs core (a tool, built the same way). |
| `apps/<node>/<app>/` | One application per directory with its `main.c` and an optional `app.mk` naming the drivers and services it uses. `blink` is first light on each system node; `nano/isp` makes the Nano the ISP programmer for core. |
| `boards/` | One header per physical board with its pin map and constants: `core-dev.h` (bare 2561), `uno.h`, `nano.h`. |
| `arduino/<sketch>/` | Arduino C++ sketches built with arduino-cli (MC-21), outside the make tree: `net-monitor` (the `net` node, MC-44; `net-gateway` is its minimal predecessor), `bt-gateway`, `actl` (MC-43), `pinload` (bench check: which header pins a stacked shield loads to ground), the T5 and HCMS sketches. |
| `platform/` | The MCU layer: clock, gpio, uart, timers, spi, twi, adc, eeprom, watchdog. Board-independent through `BOARD_H`, MCU differences behind `#ifdef`. |
| `drivers/` | Drivers for the chips around the MCUs: LCD, SD card, SPI flash, RTC, Ethernet controller, buttons, buzzer, LEDs. |
| `services/` | Code above the drivers that is not an app: the message protocol, the scheduler, the filesystem glue, the LCD UI, the console command line, logging. |
| `bootloader/` | A serial bootloader for `core` so ISP is needed once per chip. Later milestone. |
| `third_party/` | Vendored code with its licence beside it (FatFs, the WIZnet driver). Never edited in place. |
| `tests/` | Host-side tests for board-independent code. |
| `build/<node>/<app>/` | Build products, gitignored. |

Build: `make NODE=core APP=blink` here, or `just build core blink` from the root. Flashing lives in the root `justfile`.

generated_by: claude-fable-5-1
