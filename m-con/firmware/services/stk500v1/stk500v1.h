/* STK500 v1 programmer protocol (Atmel AVR061), the subset avrdude uses for `-c arduino_as_isp`.
 * Modelled on the ArduinoISP sketch so that avrdude's expectations of that firmware are met exactly:
 * word addresses for flash and EEPROM, the extended address byte arriving as a universal command,
 * four extended device parameters, version 1.18. Portable C: every side effect goes through
 * struct stk500_io, so the same code runs on the Arduino and inside the host test.
 * generated_by: claude-fable-5-1 (D-61)
 */
#ifndef M_CON_STK500V1_H
#define M_CON_STK500V1_H

#include <stdbool.h>
#include <stdint.h>

#define STK500_LAMP_PROG 0 /* lit while the target is being written or read */
#define STK500_LAMP_ERR  1 /* lit after a protocol error, until the next GET_SYNC */

struct stk500_io {
    uint8_t (*getch)(void);                           /* blocking read of one byte from the host */
    void (*putch)(uint8_t c);                         /* one byte to the host */
    void (*isp)(const uint8_t out[4], uint8_t in[4]); /* one four-byte ISP transaction over SPI */
    void (*isp_enable)(bool on);                      /* on: SCK and MOSI driven low, SPI master ready; off: lines released */
    void (*reset)(bool assert);                       /* assert: target RESET held low; release: high-impedance with pull-up */
    void (*delay_ms)(uint16_t ms);
    void (*delay_us)(uint16_t us);
    void (*lamp)(uint8_t which, bool on);
};

struct stk500_params { /* from SET_DEVICE, as avrdude derives them from avrdude.conf */
    uint8_t devicecode, revision, progtype, parmode, polling, selftimed, lockbytes, fusebytes, flashpoll;
    uint16_t eeprompoll, pagesize, eepromsize;
    uint32_t flashsize;
};

struct stk500 {
    const struct stk500_io *io;
    struct stk500_params param;
    uint16_t here;      /* current word address, from LOAD_ADDRESS */
    uint8_t error;      /* protocol errors since the last GET_SYNC */
    bool pmode;         /* target held in reset, programming enabled */
    uint8_t buff[256];  /* one flash page or EEPROM chunk from the host */
};

void stk500_init(struct stk500 *s, const struct stk500_io *io);

/* Read one command from the host, act on it, reply. The firmware calls this forever. */
void stk500_handle(struct stk500 *s);

#endif /* M_CON_STK500V1_H */
