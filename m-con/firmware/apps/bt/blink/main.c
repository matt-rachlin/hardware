/* blink for node bt: first-light firmware for the Arduino Uno that becomes the Bluetooth gateway (MC-27).
 * Toggles the board LED twice a second and prints a heartbeat line on USART0 (9600 8N1). Same as
 * apps/net/blink; the real bt firmware is the Arduino sketch firmware/arduino/bt-gateway. The BT shield
 * uses D2/D3 and A1, so the board LED on D13 is free here.
 * generated_by: claude-fable-5-1 (D-61)
 */
#include <stdint.h>
#include <stdlib.h>
#include <avr/io.h>
#include <util/delay.h>
#include BOARD_H

#define BAUD CONSOLE_BAUD
#include <util/setbaud.h> /* derives UBRR_VALUE and USE_2X from F_CPU and BAUD */

#define STR_(x) #x
#define STR(x) STR_(x)

static void uart0_init(void)
{
    UBRR0H = UBRRH_VALUE;
    UBRR0L = UBRRL_VALUE;
#if USE_2X
    UCSR0A |= _BV(U2X0);
#else
    UCSR0A &= (uint8_t)~_BV(U2X0);
#endif
    UCSR0C = _BV(UCSZ01) | _BV(UCSZ00); /* asynchronous, 8 data bits, no parity, 1 stop bit */
    UCSR0B = _BV(TXEN0) | _BV(RXEN0);
}

static void uart0_putc(char c)
{
    loop_until_bit_is_set(UCSR0A, UDRE0);
    UDR0 = (uint8_t)c;
}

static void uart0_puts(const char *s)
{
    while (*s) {
        uart0_putc(*s++);
    }
}

int main(void)
{
    char buf[8];
    uint16_t tick = 0;

    LED_DDR |= _BV(LED_BIT);
    uart0_init();
    uart0_puts("\r\nm-con blink: node bt, board " BOARD_NAME ", F_CPU " STR(F_CPU) "\r\n");

    for (;;) {
        LED_PORT ^= _BV(LED_BIT);
        uart0_puts("tick ");
        uart0_puts(utoa(tick++, buf, 10));
        uart0_puts("\r\n");
        _delay_ms(500);
    }
}
