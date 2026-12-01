# drivers

One driver per external chip, named after the part or the controller (`ds3231.c`, `ks0108.c`, `w5500.c`, ...). A driver uses only the platform layer, never registers directly, so it works on every node. Its datasheet lives in `reference/datasheets/<part>/`.

Expected for the first system (part numbers to confirm, see `docs/design/system-overview.md`):

| Driver | Chip | Bus | Node |
|---|---|---|---|
| LCD controller | to confirm (KS0108, ST7920, ST7565, T6963C...) | parallel or SPI | core |
| SD card | SD/SDHC in SPI mode, block layer for FatFs | SPI | core |
| SPI flash | to confirm (W25Qxx class) | SPI | core |
| RTC | to confirm (DS3231, DS1307, PCF8563) | TWI plus an alarm interrupt line | core |
| Ethernet | to confirm (W5100, W5500, ENC28J60) | SPI | net |
| Input | buttons and switches, debounced, with events | gpio | core |
| Indicators | LEDs and buzzer | gpio, PWM | core |

generated_by: claude-fable-5-1
