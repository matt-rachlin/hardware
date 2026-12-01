/* isp: makes node nano (the Arduino Nano) an in-system programmer for node core.
 * Speaks STK500 v1 on the board's USB serial port at 19200 baud, which is what avrdude expects from
 * `-c arduino_as_isp`. Pin roles follow the ArduinoISP sketch, so every "Arduino as ISP" wiring diagram applies
 * (the Nano and the Uno map D7..D13 to the same port pins):
 *   D10 PB2  target RESET    D11 PB3  MOSI    D12 PB4  MISO    D13 PB5  SCK
 *   D9  PB1  heartbeat LED   D8  PB0  error LED   D7 PD7  programming LED   (optional, through resistors to GND)
 * SCK runs at F_CPU/128, 125 kHz on a 16 MHz board, safe for a factory-fresh target at 1 MHz.
 * The Nano is a 5 V board and core is 3.3 V: SCK and MOSI go through a level shifter, MISO and RESET are direct,
 * and the Nano never powers the target (docs/runbooks/nano-as-isp.md). RESET is released as an input with the
 * pull-up on, so a buffer-type shifter on that line sees a defined high.
 * generated_by: claude-fable-5-1 (D-61)
 */
#include <stdbool.h>
#include <stdint.h>
#include <avr/io.h>
#include <util/delay.h>
#include BOARD_H
#include "stk500v1/stk500v1.h"

#define BAUD 19200
#include <util/setbaud.h>

#define RST_BIT      PB2
#define MOSI_BIT     PB3
#define MISO_BIT     PB4
#define SCK_BIT      PB5
#define LED_HB_BIT   PB1
#define LED_ERR_BIT  PB0
#define LED_PROG_BIT PD7

static void uart_init(void)
{
    UBRR0H = UBRRH_VALUE;
    UBRR0L = UBRRL_VALUE;
#if USE_2X
    UCSR0A |= _BV(U2X0);
#else
    UCSR0A &= (uint8_t)~_BV(U2X0);
#endif
    UCSR0C = _BV(UCSZ01) | _BV(UCSZ00);
    UCSR0B = _BV(TXEN0) | _BV(RXEN0);
}

/* Timer0 free-runs at F_CPU/1024 and overflows about 61 times a second at 16 MHz. */
static void heartbeat_tick(void)
{
    static uint8_t overflows;
    if (TIFR0 & _BV(TOV0)) {
        TIFR0 = _BV(TOV0);
        if (++overflows >= 32) {
            overflows = 0;
            PORTB ^= _BV(LED_HB_BIT);
        }
    }
}

static uint8_t io_getch(void)
{
    while (!(UCSR0A & _BV(RXC0))) {
        heartbeat_tick();
    }
    return UDR0;
}

static void io_putch(uint8_t c)
{
    loop_until_bit_is_set(UCSR0A, UDRE0);
    UDR0 = c;
}

static void io_isp(const uint8_t out[4], uint8_t in[4])
{
    for (uint8_t i = 0; i < 4; i++) {
        SPDR = out[i];
        loop_until_bit_is_set(SPSR, SPIF);
        in[i] = SPDR;
    }
}

static void io_isp_enable(bool on)
{
    if (on) {
        PORTB &= (uint8_t)~(_BV(SCK_BIT) | _BV(MOSI_BIT) | _BV(MISO_BIT));
        DDRB |= _BV(SCK_BIT) | _BV(MOSI_BIT);
        DDRB &= (uint8_t)~_BV(MISO_BIT);
        SPCR = _BV(SPE) | _BV(MSTR) | _BV(SPR1) | _BV(SPR0); /* mode 0, MSB first, F_CPU/128 */
        SPSR = 0;
    } else {
        SPCR = 0;
        DDRB &= (uint8_t)~(_BV(SCK_BIT) | _BV(MOSI_BIT));
        PORTB &= (uint8_t)~(_BV(SCK_BIT) | _BV(MOSI_BIT));
    }
}

/* PB2 is also SS. It stays an output while SPI runs, which keeps the SPI in master mode. */
static void io_reset(bool assert)
{
    if (assert) {
        PORTB &= (uint8_t)~_BV(RST_BIT);
        DDRB |= _BV(RST_BIT);
    } else {
        DDRB &= (uint8_t)~_BV(RST_BIT);
        PORTB |= _BV(RST_BIT); /* input with pull-up; the target's own pull-up takes over */
    }
}

static void io_delay_ms(uint16_t ms)
{
    while (ms--) {
        _delay_ms(1);
    }
}

static void io_delay_us(uint16_t us)
{
    while (us--) {
        _delay_us(1);
    }
}

static void io_lamp(uint8_t which, bool on)
{
    if (which == STK500_LAMP_PROG) {
        if (on) PORTD |= _BV(LED_PROG_BIT); else PORTD &= (uint8_t)~_BV(LED_PROG_BIT);
    } else {
        if (on) PORTB |= _BV(LED_ERR_BIT); else PORTB &= (uint8_t)~_BV(LED_ERR_BIT);
    }
}

int main(void)
{
    static struct stk500 s; /* holds a 256-byte page buffer: keep it off the stack */
    static const struct stk500_io io = {
        io_getch, io_putch, io_isp, io_isp_enable, io_reset, io_delay_ms, io_delay_us, io_lamp,
    };

    DDRB |= _BV(LED_HB_BIT) | _BV(LED_ERR_BIT);
    DDRD |= _BV(LED_PROG_BIT);
    io_reset(false);
    TCCR0B = _BV(CS02) | _BV(CS00); /* Timer0 at F_CPU/1024 for the heartbeat */
    uart_init();
    stk500_init(&s, &io);
    for (;;) {
        stk500_handle(&s);
    }
}
