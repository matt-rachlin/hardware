/* Board "nano": node nano, an Arduino Nano (ATmega328P, 16 MHz crystal, FT232RL USB bridge on this one).
 * Selected by nodes/nano.mk. Same MCU and Dn-to-port mapping as the Uno; only the USB bridge and the
 * bootloader differ (the older Nano loader talks at 57600 baud).
 * generated_by: claude-fable-5-1 (D-61)
 *
 * LED on PB5 (D13), shared with SCK.
 * Console: USART0 (PD0 RXD, PD1 TXD) through the USB bridge, which is also the bootloader's port.
 */
#ifndef M_CON_BOARD_NANO_H
#define M_CON_BOARD_NANO_H

#include <avr/io.h>

#define BOARD_NAME "nano"

#define LED_DDR   DDRB
#define LED_PORT  PORTB
#define LED_BIT   PB5

#define CONSOLE_BAUD 9600

#endif /* M_CON_BOARD_NANO_H */
