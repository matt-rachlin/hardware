/* Board "core-dev": node core, a bare ATmega2561 on a breadboard or adapter, before the core board exists.
 * Selected with `make NODE=core` (nodes/core.mk selects it). One header per board; apps include BOARD_H.
 * generated_by: claude-fable-5-1 (D-61)
 *
 * Pin choices. Verify against the datasheet in reference/datasheets/atmega2561/ before wiring.
 *   LED on PB7. Port B bit 7 is clear of the ISP pins (PB1 SCK, PB2 MOSI, PB3 MISO), of JTAG
 *   (PF4..PF7) and of USART0 (PE0 RXD0, PE1 TXD0). It is also the pin the Arduino Mega uses for its LED.
 */
#ifndef M_CON_BOARD_CORE_DEV_H
#define M_CON_BOARD_CORE_DEV_H

#include <avr/io.h>

#define BOARD_NAME "core-dev"

/* Heartbeat LED: active high, through a series resistor to GND. */
#define LED_DDR   DDRB
#define LED_PORT  PORTB
#define LED_BIT   PB7

/* Console: USART0, PE1 TXD0 to the adapter's RX, PE0 RXD0 from the adapter's TX. */
#define CONSOLE_BAUD 9600

#endif /* M_CON_BOARD_CORE_DEV_H */
