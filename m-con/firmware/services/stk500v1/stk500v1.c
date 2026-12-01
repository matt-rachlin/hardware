/* STK500 v1 programmer protocol engine. See stk500v1.h.
 * generated_by: claude-fable-5-1 (D-61)
 */
#include "stk500v1/stk500v1.h"

/* Responses and the frame terminator (AVR061). */
#define STK_OK       0x10
#define STK_FAILED   0x11
#define STK_UNKNOWN  0x12
#define STK_NODEVICE 0x13
#define STK_INSYNC   0x14
#define STK_NOSYNC   0x15
#define CRC_EOP      0x20

/* Commands avrdude sends to an Arduino-as-ISP programmer. */
#define CMD_GET_SYNC       0x30
#define CMD_GET_SIGN_ON    0x31
#define CMD_SET_PARAMETER  0x40
#define CMD_GET_PARAMETER  0x41
#define CMD_SET_DEVICE     0x42
#define CMD_SET_DEVICE_EXT 0x45
#define CMD_ENTER_PROGMODE 0x50
#define CMD_LEAVE_PROGMODE 0x51
#define CMD_LOAD_ADDRESS   0x55
#define CMD_UNIVERSAL      0x56
#define CMD_PROG_FLASH     0x60
#define CMD_PROG_DATA      0x61
#define CMD_PROG_PAGE      0x64
#define CMD_READ_PAGE      0x74
#define CMD_READ_SIGN      0x75

/* GET_PARAMETER ids. */
#define PARM_HW_VER   0x80
#define PARM_SW_MAJOR 0x81
#define PARM_SW_MINOR 0x82
#define PARM_PROGMODE 0x93

/* Version reported to the host. Above 1.10 makes avrdude send four extended device parameters. */
#define HW_VER   2
#define SW_MAJOR 1
#define SW_MINOR 18

/* Target write times with margin. avrdude.conf for the ATmega2561: flash page 4.5 ms, EEPROM byte 9 ms. */
#define FLASH_PAGE_MS  6
#define EEPROM_BYTE_MS 10
#define EEPROM_CHUNK   32

/* ISP instructions (first byte), datasheet "Serial programming instruction set". */
#define ISP_PROG_ENABLE   0xAC
#define ISP_READ_SIG      0x30
#define ISP_READ_FLASH_LO 0x20
#define ISP_READ_FLASH_HI 0x28
#define ISP_LOAD_PAGE_LO  0x40
#define ISP_LOAD_PAGE_HI  0x48
#define ISP_WRITE_PAGE    0x4C
#define ISP_READ_EEPROM   0xA0
#define ISP_WRITE_EEPROM  0xC0

static uint8_t getch(struct stk500 *s) { return s->io->getch(); }
static void putch(struct stk500 *s, uint8_t c) { s->io->putch(c); }

static void fill(struct stk500 *s, uint16_t n)
{
    for (uint16_t i = 0; i < n; i++) {
        s->buff[i] = getch(s);
    }
}

static void drain(struct stk500 *s, uint16_t n)
{
    while (n--) {
        (void)getch(s);
    }
}

static uint8_t isp4(struct stk500 *s, uint8_t a, uint8_t b, uint8_t c, uint8_t d)
{
    uint8_t out[4] = { a, b, c, d };
    uint8_t in[4];
    s->io->isp(out, in);
    return in[3];
}

static void error(struct stk500 *s)
{
    s->error++;
    s->io->lamp(STK500_LAMP_ERR, true);
}

/* Every command ends with CRC_EOP. A frame without it gets NOSYNC, which makes avrdude resynchronise. */
static bool eop(struct stk500 *s)
{
    if (getch(s) == CRC_EOP) {
        return true;
    }
    error(s);
    putch(s, STK_NOSYNC);
    return false;
}

static void empty_reply(struct stk500 *s)
{
    if (eop(s)) {
        putch(s, STK_INSYNC);
        putch(s, STK_OK);
    }
}

static void byte_reply(struct stk500 *s, uint8_t b)
{
    if (eop(s)) {
        putch(s, STK_INSYNC);
        putch(s, b);
        putch(s, STK_OK);
    }
}

static void get_parameter(struct stk500 *s)
{
    switch (getch(s)) {
    case PARM_HW_VER:   byte_reply(s, HW_VER); break;
    case PARM_SW_MAJOR: byte_reply(s, SW_MAJOR); break;
    case PARM_SW_MINOR: byte_reply(s, SW_MINOR); break;
    case PARM_PROGMODE: byte_reply(s, 'S'); break;
    default:            byte_reply(s, 0); break; /* voltages, oscillator, SCK duration: none adjustable here */
    }
}

static void set_device(struct stk500 *s)
{
    fill(s, 20);
    const uint8_t *b = s->buff;
    struct stk500_params *p = &s->param;
    p->devicecode = b[0];
    p->revision   = b[1];
    p->progtype   = b[2];
    p->parmode    = b[3];
    p->polling    = b[4];
    p->selftimed  = b[5];
    p->lockbytes  = b[6];
    p->fusebytes  = b[7];
    p->flashpoll  = b[8]; /* b[9] repeats it */
    p->eeprompoll = (uint16_t)((uint16_t)b[10] << 8 | b[11]);
    p->pagesize   = (uint16_t)((uint16_t)b[12] << 8 | b[13]);
    p->eepromsize = (uint16_t)((uint16_t)b[14] << 8 | b[15]);
    p->flashsize  = (uint32_t)b[16] << 24 | (uint32_t)b[17] << 16 | (uint32_t)b[18] << 8 | b[19];
    empty_reply(s);
}

/* First byte is the block length counting itself; the parameters (EEPROM page size, PAGEL, BS2, reset
 * disposition) do not matter to a serial programmer, so they are consumed and acknowledged. */
static void set_device_ext(struct stk500 *s)
{
    uint8_t n = getch(s);
    if (n) {
        drain(s, (uint16_t)(n - 1));
    }
    empty_reply(s);
}

/* Datasheet "Serial programming algorithm": hold RESET low with SCK low, wait 20 ms, send Programming
 * Enable and check that its second byte (0x53) echoes back in the third. If not, pulse RESET and retry. */
static bool enter_pmode(struct stk500 *s)
{
    const struct stk500_io *io = s->io;
    io->reset(true);
    io->isp_enable(true);
    io->delay_ms(20);
    for (uint8_t attempt = 0; attempt < 8; attempt++) {
        io->reset(false);
        io->delay_us(100); /* at least two target clock cycles; 100 us covers anything above 20 kHz */
        io->reset(true);
        io->delay_ms(30);
        uint8_t out[4] = { ISP_PROG_ENABLE, 0x53, 0x00, 0x00 };
        uint8_t in[4];
        io->isp(out, in);
        if (in[2] == 0x53) {
            s->pmode = true;
            return true;
        }
    }
    io->isp_enable(false);
    io->reset(false);
    return false;
}

static void leave_pmode(struct stk500 *s)
{
    s->io->isp_enable(false);
    s->io->reset(false);
    s->pmode = false;
}

static void universal(struct stk500 *s)
{
    fill(s, 4);
    if (!eop(s)) {
        return;
    }
    uint8_t in[4];
    s->io->isp(s->buff, in);
    putch(s, STK_INSYNC);
    putch(s, in[3]);
    putch(s, STK_OK);
}

/* Word address of the page holding `here`, for the page size the host declared (bytes, a power of two). */
static uint16_t current_page(const struct stk500 *s)
{
    uint16_t words = s->param.pagesize / 2;
    if (words < 2 || (words & (words - 1))) {
        return s->here;
    }
    return s->here & (uint16_t)~(words - 1);
}

static void flash_commit(struct stk500 *s, uint16_t page)
{
    isp4(s, ISP_WRITE_PAGE, (uint8_t)(page >> 8), (uint8_t)page, 0x00);
    s->io->delay_ms(FLASH_PAGE_MS);
}

/* Load the words in buff into the target's page buffer from `here` on, writing each page as it fills. */
static uint8_t write_flash_pages(struct stk500 *s, uint16_t length)
{
    uint16_t x = 0;
    uint16_t page = current_page(s);
    s->io->lamp(STK500_LAMP_PROG, true);
    while (x + 1 < length) {
        if (page != current_page(s)) {
            flash_commit(s, page);
            page = current_page(s);
        }
        isp4(s, ISP_LOAD_PAGE_LO, (uint8_t)(s->here >> 8), (uint8_t)s->here, s->buff[x++]);
        isp4(s, ISP_LOAD_PAGE_HI, (uint8_t)(s->here >> 8), (uint8_t)s->here, s->buff[x++]);
        s->here++;
    }
    flash_commit(s, page);
    s->io->lamp(STK500_LAMP_PROG, false);
    return STK_OK;
}

static void eeprom_write_chunk(struct stk500 *s, uint16_t start, uint16_t length)
{
    fill(s, length);
    s->io->lamp(STK500_LAMP_PROG, true);
    for (uint16_t x = 0; x < length; x++) {
        uint16_t addr = (uint16_t)(start + x);
        isp4(s, ISP_WRITE_EEPROM, (uint8_t)(addr >> 8), (uint8_t)addr, s->buff[x]);
        s->io->delay_ms(EEPROM_BYTE_MS);
    }
    s->io->lamp(STK500_LAMP_PROG, false);
}

/* avrdude sends EEPROM addresses to Arduino-as-ISP programmers in words, like flash. */
static uint8_t write_eeprom(struct stk500 *s, uint16_t length)
{
    uint16_t start = (uint16_t)(s->here * 2);
    if (length > s->param.eepromsize) {
        drain(s, length);
        error(s);
        return STK_FAILED;
    }
    while (length > EEPROM_CHUNK) {
        eeprom_write_chunk(s, start, EEPROM_CHUNK);
        start = (uint16_t)(start + EEPROM_CHUNK);
        length = (uint16_t)(length - EEPROM_CHUNK);
    }
    eeprom_write_chunk(s, start, length);
    return STK_OK;
}

static void program_page(struct stk500 *s)
{
    uint16_t length = (uint16_t)((uint16_t)getch(s) << 8);
    length |= getch(s);
    uint8_t memtype = getch(s);

    if (memtype == 'F' && length <= sizeof s->buff) {
        fill(s, length);
        if (eop(s)) {
            putch(s, STK_INSYNC);
            putch(s, write_flash_pages(s, length));
        }
        return;
    }
    if (memtype == 'E') {
        uint8_t result = write_eeprom(s, length);
        if (eop(s)) {
            putch(s, STK_INSYNC);
            putch(s, result);
        }
        return;
    }
    drain(s, length);
    error(s);
    if (eop(s)) {
        putch(s, STK_INSYNC);
        putch(s, STK_FAILED);
    }
}

static void read_page(struct stk500 *s)
{
    uint16_t length = (uint16_t)((uint16_t)getch(s) << 8);
    length |= getch(s);
    uint8_t memtype = getch(s);
    if (!eop(s)) {
        return;
    }
    putch(s, STK_INSYNC);
    s->io->lamp(STK500_LAMP_PROG, true);
    if (memtype == 'F') {
        for (uint16_t x = 0; x < length; x++) {
            bool high = x & 1;
            putch(s, isp4(s, high ? ISP_READ_FLASH_HI : ISP_READ_FLASH_LO, (uint8_t)(s->here >> 8), (uint8_t)s->here, 0x00));
            if (high) {
                s->here++;
            }
        }
        putch(s, STK_OK);
    } else if (memtype == 'E') {
        uint16_t start = (uint16_t)(s->here * 2);
        for (uint16_t x = 0; x < length; x++) {
            uint16_t addr = (uint16_t)(start + x);
            putch(s, isp4(s, ISP_READ_EEPROM, (uint8_t)(addr >> 8), (uint8_t)addr, 0xFF));
        }
        putch(s, STK_OK);
    } else {
        error(s);
        putch(s, STK_FAILED);
    }
    s->io->lamp(STK500_LAMP_PROG, false);
}

static void read_signature(struct stk500 *s)
{
    if (!eop(s)) {
        return;
    }
    putch(s, STK_INSYNC);
    for (uint8_t i = 0; i < 3; i++) {
        putch(s, isp4(s, ISP_READ_SIG, 0x00, i, 0x00));
    }
    putch(s, STK_OK);
}

void stk500_init(struct stk500 *s, const struct stk500_io *io)
{
    s->io = io;
    s->here = 0;
    s->error = 0;
    s->pmode = false;
    s->param = (struct stk500_params){ 0 };
}

void stk500_handle(struct stk500 *s)
{
    uint8_t cmd = getch(s);
    switch (cmd) {
    case CMD_GET_SYNC:
        s->error = 0;
        s->io->lamp(STK500_LAMP_ERR, false);
        empty_reply(s);
        break;
    case CMD_GET_SIGN_ON:
        if (eop(s)) {
            putch(s, STK_INSYNC);
            for (const char *p = "AVR ISP"; *p; p++) {
                putch(s, (uint8_t)*p);
            }
            putch(s, STK_OK);
        }
        break;
    case CMD_SET_PARAMETER: /* accepted and ignored: nothing here is adjustable */
        (void)getch(s);
        (void)getch(s);
        empty_reply(s);
        break;
    case CMD_GET_PARAMETER:
        get_parameter(s);
        break;
    case CMD_SET_DEVICE:
        set_device(s);
        break;
    case CMD_SET_DEVICE_EXT:
        set_device_ext(s);
        break;
    case CMD_ENTER_PROGMODE:
        if (eop(s)) {
            putch(s, STK_INSYNC);
            putch(s, (s->pmode || enter_pmode(s)) ? STK_OK : STK_NODEVICE);
        }
        break;
    case CMD_LEAVE_PROGMODE:
        leave_pmode(s);
        s->error = 0;
        empty_reply(s);
        break;
    case CMD_LOAD_ADDRESS: {
        uint16_t a = getch(s);
        a |= (uint16_t)((uint16_t)getch(s) << 8);
        s->here = a;
        empty_reply(s);
        break;
    }
    case CMD_UNIVERSAL:
        universal(s);
        break;
    case CMD_PROG_FLASH: /* byte-wise programming from the STK500 era; avrdude uses pages */
        (void)getch(s);
        (void)getch(s);
        empty_reply(s);
        break;
    case CMD_PROG_DATA:
        (void)getch(s);
        empty_reply(s);
        break;
    case CMD_PROG_PAGE:
        program_page(s);
        break;
    case CMD_READ_PAGE:
        read_page(s);
        break;
    case CMD_READ_SIGN:
        read_signature(s);
        break;
    case CRC_EOP: /* a stray terminator: the host is resynchronising */
        error(s);
        putch(s, STK_NOSYNC);
        break;
    default:
        error(s);
        putch(s, getch(s) == CRC_EOP ? STK_UNKNOWN : STK_NOSYNC);
        break;
    }
}
