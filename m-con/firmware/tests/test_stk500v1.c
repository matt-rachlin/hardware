/* Host test for services/stk500v1: drives the protocol engine the way avrdude does and checks both the replies
 * and the ISP instructions that reach a simulated ATmega2561 (256 KB flash in two 64 K-word banks selected by the
 * extended address byte, 128-word pages, 4 KB EEPROM, signature 1E 98 02).
 * generated_by: claude-fable-5-1 (D-61)
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "stk500v1/stk500v1.h"

/* ---- fake host: bytes fed to the engine, bytes it sends back ---- */
static uint8_t in_buf[8192];
static size_t in_len, in_pos;
static uint8_t out_buf[4096];
static size_t out_len;

static uint8_t fake_getch(void)
{
    if (in_pos >= in_len) {
        fprintf(stderr, "engine read past the end of the input\n");
        exit(2);
    }
    return in_buf[in_pos++];
}

static void fake_putch(uint8_t c) { out_buf[out_len++] = c; }

/* ---- fake target on the ISP side ---- */
#define FLASH_BYTES (256u * 1024u)
#define PAGE_WORDS 128u
static uint8_t flash[FLASH_BYTES];
static uint8_t eeprom[4096];
static uint8_t page_buf[PAGE_WORDS * 2];
static uint8_t ext_addr;
static bool target_present = true;
static bool in_pmode, reset_asserted, spi_on;
static bool lamp_state[2];
static unsigned total_delay_ms, commits;

static void fake_isp(const uint8_t out[4], uint8_t in[4])
{
    static const uint8_t sig[3] = { 0x1E, 0x98, 0x02 };
    in[0] = 0x00;
    in[1] = out[0];
    in[2] = out[1];
    in[3] = 0x00;
    if (!spi_on || !reset_asserted || !target_present) {
        in[2] = 0xFF;
        in[3] = 0xFF;
        return;
    }
    if (out[0] == 0xAC && out[1] == 0x53) {
        in_pmode = true;
        return;
    }
    if (!in_pmode) {
        in[3] = 0xFF;
        return;
    }
    uint32_t word = ((uint32_t)ext_addr << 16) | ((uint32_t)out[1] << 8) | out[2];
    uint16_t eaddr = (uint16_t)(((uint16_t)out[1] << 8 | out[2]) & 0x0FFF);
    switch (out[0]) {
    case 0xAC: if (out[1] == 0x80) { memset(flash, 0xFF, sizeof flash); memset(eeprom, 0xFF, sizeof eeprom); } break;
    case 0x30: in[3] = out[2] < 3 ? sig[out[2]] : 0; break;
    case 0x4D: ext_addr = out[2] & 0x01; break;
    case 0x40: page_buf[(out[2] & (PAGE_WORDS - 1)) * 2] = out[3]; break;
    case 0x48: page_buf[(out[2] & (PAGE_WORDS - 1)) * 2 + 1] = out[3]; break;
    case 0x4C: /* the page buffer auto-erases to 0xFF after a page write, so unloaded words stay erased */
        memcpy(&flash[(word & ~(PAGE_WORDS - 1)) * 2], page_buf, sizeof page_buf);
        memset(page_buf, 0xFF, sizeof page_buf);
        commits++;
        break;
    case 0x20: in[3] = flash[word * 2]; break;
    case 0x28: in[3] = flash[word * 2 + 1]; break;
    case 0xC0: eeprom[eaddr] = out[3]; break;
    case 0xA0: in[3] = eeprom[eaddr]; break;
    default: break;
    }
}

static void fake_isp_enable(bool on) { spi_on = on; }
static void fake_reset(bool assert)
{
    reset_asserted = assert;
    if (!assert) {
        in_pmode = false;
    }
}
static void fake_delay_ms(uint16_t ms) { total_delay_ms += ms; }
static void fake_delay_us(uint16_t us) { (void)us; }
static void fake_lamp(uint8_t which, bool on) { lamp_state[which & 1] = on; }

static const struct stk500_io io = {
    fake_getch, fake_putch, fake_isp, fake_isp_enable, fake_reset, fake_delay_ms, fake_delay_us, fake_lamp,
};
static struct stk500 s;

/* ---- test helpers ---- */
static int checks, failures;
#define CHECK(cond, ...) do { checks++; if (!(cond)) { failures++; printf("FAIL %s:%d: ", __FILE__, __LINE__); printf(__VA_ARGS__); printf("\n"); } } while (0)

static void hexdump(const char *label, const uint8_t *b, size_t n)
{
    printf("  %s (%zu):", label, n);
    for (size_t i = 0; i < n && i < 40; i++) {
        printf(" %02X", b[i]);
    }
    printf(n > 40 ? " ...\n" : "\n");
}

/* Feed one command, run the engine until it has consumed it, compare the reply. */
static void transact(const char *what, const uint8_t *cmd, size_t cmd_len, const uint8_t *want, size_t want_len)
{
    memcpy(in_buf, cmd, cmd_len);
    in_len = cmd_len;
    in_pos = 0;
    out_len = 0;
    while (in_pos < in_len) {
        stk500_handle(&s);
    }
    checks++;
    if (out_len != want_len || memcmp(out_buf, want, want_len) != 0) {
        failures++;
        printf("FAIL %s: reply mismatch\n", what);
        hexdump("want", want, want_len);
        hexdump("got ", out_buf, out_len);
    }
}

#define T(what, cmd, want) transact(what, cmd, sizeof cmd, want, sizeof want)

static const uint8_t ok[] = { 0x14, 0x10 };
static const uint8_t nosync[] = { 0x15 };

int main(void)
{
    memset(flash, 0xFF, sizeof flash);
    memset(eeprom, 0xFF, sizeof eeprom);
    memset(page_buf, 0xFF, sizeof page_buf);
    stk500_init(&s, &io);

    /* Handshake, as avrdude does it. */
    T("get sync", ((uint8_t[]){ 0x30, 0x20 }), ok);
    T("sign on", ((uint8_t[]){ 0x31, 0x20 }), ((uint8_t[]){ 0x14, 'A', 'V', 'R', ' ', 'I', 'S', 'P', 0x10 }));
    T("hw version", ((uint8_t[]){ 0x41, 0x80, 0x20 }), ((uint8_t[]){ 0x14, 2, 0x10 }));
    T("sw major", ((uint8_t[]){ 0x41, 0x81, 0x20 }), ((uint8_t[]){ 0x14, 1, 0x10 }));
    T("sw minor", ((uint8_t[]){ 0x41, 0x82, 0x20 }), ((uint8_t[]){ 0x14, 18, 0x10 }));
    T("unknown parameter", ((uint8_t[]){ 0x41, 0x84, 0x20 }), ((uint8_t[]){ 0x14, 0, 0x10 }));
    T("set parameter", ((uint8_t[]){ 0x40, 0x86, 0x08, 0x20 }), ok);

    /* SET_DEVICE for the m2561: devcode B2, page size 256, EEPROM 4096, flash 0x40000. */
    T("set device", ((uint8_t[]){ 0x42, 0xB2, 0, 0, 1, 1, 1, 1, 3, 0xFF, 0xFF, 0xFF, 0xFF, 0x01, 0x00, 0x10, 0x00,
                                  0x00, 0x04, 0x00, 0x00, 0x20 }), ok);
    CHECK(s.param.devicecode == 0xB2, "devicecode %02X", s.param.devicecode);
    CHECK(s.param.pagesize == 256, "pagesize %u", s.param.pagesize);
    CHECK(s.param.eepromsize == 4096, "eepromsize %u", s.param.eepromsize);
    CHECK(s.param.flashsize == 0x40000, "flashsize %lu", (unsigned long)s.param.flashsize);
    T("set device ext, 4 params", ((uint8_t[]){ 0x45, 5, 8, 0xD7, 0xA0, 1, 0x20 }), ok);
    T("set device ext, 3 params", ((uint8_t[]){ 0x45, 4, 8, 0xD7, 0xA0, 0x20 }), ok);

    /* Programming mode and signature. */
    T("enter progmode", ((uint8_t[]){ 0x50, 0x20 }), ok);
    CHECK(s.pmode && reset_asserted && spi_on && in_pmode, "programming mode state");
    T("read signature", ((uint8_t[]){ 0x75, 0x20 }), ((uint8_t[]){ 0x14, 0x1E, 0x98, 0x02, 0x10 }));
    T("signature via universal", ((uint8_t[]){ 0x56, 0x30, 0x00, 0x01, 0x00, 0x20 }), ((uint8_t[]){ 0x14, 0x98, 0x10 }));

    /* A page above 128 KB: extended address 1, word address 0 inside the bank, byte address 0x20000. */
    uint8_t page[256];
    for (unsigned i = 0; i < 256; i++) {
        page[i] = (uint8_t)(i ^ 0x5A);
    }
    T("load extended address 1", ((uint8_t[]){ 0x56, 0x4D, 0x00, 0x01, 0x00, 0x20 }), ((uint8_t[]){ 0x14, 0x00, 0x10 }));
    CHECK(ext_addr == 1, "extended address byte reached the target");
    T("load address 0", ((uint8_t[]){ 0x55, 0x00, 0x00, 0x20 }), ok);
    {
        uint8_t cmd[4 + 256 + 1] = { 0x64, 0x01, 0x00, 'F' };
        memcpy(cmd + 4, page, 256);
        cmd[4 + 256] = 0x20;
        commits = 0;
        total_delay_ms = 0;
        transact("program page F", cmd, sizeof cmd, ok, sizeof ok);
        CHECK(memcmp(&flash[0x20000], page, 256) == 0, "page landed at byte address 0x20000");
        CHECK(flash[0] == 0xFF && flash[0x1FFFF] == 0xFF, "nothing written in the low bank");
        CHECK(commits == 1, "one page write for one aligned page, got %u", commits);
        CHECK(total_delay_ms >= 6, "waited for the page write (%u ms)", total_delay_ms);
        CHECK(s.here == 128, "address advanced by 128 words, is %u", s.here);
        CHECK(!lamp_state[STK500_LAMP_PROG], "programming lamp off afterwards");
    }
    T("load address 0 again", ((uint8_t[]){ 0x55, 0x00, 0x00, 0x20 }), ok);
    {
        uint8_t want[1 + 256 + 1] = { 0x14 };
        memcpy(want + 1, page, 256);
        want[1 + 256] = 0x10;
        transact("read page F", (uint8_t[]){ 0x74, 0x01, 0x00, 'F', 0x20 }, 5, want, sizeof want);
    }

    /* A write that starts mid-page in the low bank must commit two pages. */
    T("load extended address 0", ((uint8_t[]){ 0x56, 0x4D, 0x00, 0x00, 0x00, 0x20 }), ((uint8_t[]){ 0x14, 0x00, 0x10 }));
    T("load address word 64", ((uint8_t[]){ 0x55, 0x40, 0x00, 0x20 }), ok);
    {
        uint8_t cmd[4 + 256 + 1] = { 0x64, 0x01, 0x00, 'F' };
        for (unsigned i = 0; i < 256; i++) {
            cmd[4 + i] = (uint8_t)i;
        }
        cmd[4 + 256] = 0x20;
        commits = 0;
        transact("program page F across a page boundary", cmd, sizeof cmd, ok, sizeof ok);
        CHECK(commits == 2, "two page writes, got %u", commits);
        CHECK(flash[128] == 0 && flash[255] == 127 && flash[256] == 128 && flash[383] == 255, "bytes 128..383 hold 0..255");
        CHECK(flash[0] == 0xFF && flash[127] == 0xFF, "bytes before the write untouched");
    }

    /* EEPROM: word address 4 means byte address 8. */
    T("load address word 4", ((uint8_t[]){ 0x55, 0x04, 0x00, 0x20 }), ok);
    T("program page E", ((uint8_t[]){ 0x64, 0x00, 0x08, 'E', 1, 2, 3, 4, 5, 6, 7, 8, 0x20 }), ok);
    CHECK(eeprom[8] == 1 && eeprom[15] == 8 && eeprom[7] == 0xFF && eeprom[16] == 0xFF, "EEPROM bytes 8..15 written");
    T("load address word 4 again", ((uint8_t[]){ 0x55, 0x04, 0x00, 0x20 }), ok);
    T("read page E", ((uint8_t[]){ 0x74, 0x00, 0x08, 'E', 0x20 }), ((uint8_t[]){ 0x14, 1, 2, 3, 4, 5, 6, 7, 8, 0x10 }));
    {
        /* 4097 bytes exceed the EEPROM: the engine must swallow them all and answer FAILED after the terminator */
        static uint8_t cmd[4 + 4097 + 1] = { 0x64, 0x10, 0x01, 'E' };
        memset(cmd + 4, 0xAB, 4097);
        cmd[4 + 4097] = 0x20;
        transact("program page E too long", cmd, sizeof cmd, (uint8_t[]){ 0x14, 0x11 }, 2);
        CHECK(eeprom[0] == 0xFF && eeprom[4095] == 0xFF, "nothing written by the rejected EEPROM block");
    }

    /* Error paths. */
    T("bad terminator", ((uint8_t[]){ 0x30, 0x21 }), nosync);
    CHECK(s.error == 1 && lamp_state[STK500_LAMP_ERR], "error counted and lamp lit");
    T("unknown command", ((uint8_t[]){ 0x7A, 0x20 }), ((uint8_t[]){ 0x12 }));
    T("stray terminator", ((uint8_t[]){ 0x20 }), nosync);
    T("resync", ((uint8_t[]){ 0x30, 0x20 }), ok);
    CHECK(s.error == 0 && !lamp_state[STK500_LAMP_ERR], "GET_SYNC clears the error state");

    /* Leaving and a target that does not answer. */
    T("leave progmode", ((uint8_t[]){ 0x51, 0x20 }), ok);
    CHECK(!s.pmode && !reset_asserted && !spi_on, "target released");
    target_present = false;
    T("enter progmode, no target", ((uint8_t[]){ 0x50, 0x20 }), ((uint8_t[]){ 0x14, 0x13 }));
    CHECK(!s.pmode && !reset_asserted && !spi_on, "released again after the failed attempt");
    target_present = true;

    printf("%d checks, %d failures\n", checks, failures);
    return failures ? 1 : 0;
}
