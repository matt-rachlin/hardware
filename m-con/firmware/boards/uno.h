/* Board "uno": node net, an Arduino Uno R3 (ATmega328P, 16 MHz crystal) carrying the Ethernet shield.
 * Selected by nodes/net.mk.
 * generated_by: claude-fable-5-1 (D-61)
 *
 * LED on PB5 (Arduino D13). It shares the pin with SCK, so the shield's SPI traffic flickers it too; fine for a heartbeat.
 * Console: USART0 (PD0 RXD, PD1 TXD) through the board's USB-serial bridge, so it is also the bootloader's port.
 */
#ifndef M_CON_BOARD_UNO_H
#define M_CON_BOARD_UNO_H

#include <avr/io.h>

#define BOARD_NAME "uno"

#define LED_DDR   DDRB
#define LED_PORT  PORTB
#define LED_BIT   PB5

#define CONSOLE_BAUD 9600

#endif /* M_CON_BOARD_UNO_H */
