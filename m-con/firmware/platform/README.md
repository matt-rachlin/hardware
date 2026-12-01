# platform

The layer apps program against. Planned modules, one `.c`/`.h` pair each, all `F_CPU`-aware and board-agnostic through `BOARD_H`:
`gpio`, `uart` (USART0 and USART1, interrupt driven with ring buffers), `timer` (a millisecond tick and delays), `spi`, `twi`, `adc`, `eeprom`, `wdt`, `clock`.

Rules: no dynamic allocation, no busy waits inside interrupt handlers, every shared variable `volatile`, register access through avr-libc names only.

generated_by: claude-fable-5-1
