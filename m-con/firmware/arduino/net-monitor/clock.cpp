/* generated_by: claude-fable-5-1 (D-61) */
#include "clock.h"

static uint32_t base = 0, baseMs = 0;
static bool valid = false;

void clockSet(uint32_t t) { base = t; baseMs = millis(); valid = true; }
bool clockValid() { return valid; }
uint32_t clockNow() { return valid ? base + (millis() - baseMs) / 1000UL : 0; }
uint32_t clockLastSyncAge() { return valid ? (millis() - baseMs) / 1000UL : 0xFFFFFFFFUL; }

// days since 1970-01-01 -> civil date, by subtraction (uint16 days cover 1970-2149)
static const uint8_t mdays[12] PROGMEM = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
static bool leap(uint16_t y) { return (y % 4 == 0 && y % 100 != 0) || y % 400 == 0; }
static void civil(uint16_t days, uint16_t &y, uint8_t &m, uint8_t &d) {
  y = 1970;
  for (;;) { uint16_t n = leap(y) ? 366 : 365; if (days < n) break; days -= n; y++; }
  m = 1;
  for (;;) { uint8_t n = pgm_read_byte(&mdays[m - 1]); if (m == 2 && leap(y)) n = 29; if (days < n) break; days -= n; m++; }
  d = (uint8_t)days + 1;
}

static void put2(char *p, uint8_t v) { p[0] = '0' + v / 10; p[1] = '0' + v % 10; }

void clockFormat(char *o, uint32_t t) {
  uint16_t y; uint8_t m, d;
  uint16_t days = (uint16_t)(t / 86400UL);
  civil(days, y, m, d);
  uint32_t s = t - (uint32_t)days * 86400UL;
  o[0] = '0' + y / 1000; o[1] = '0' + (y / 100) % 10; o[2] = '0' + (y / 10) % 10; o[3] = '0' + y % 10;
  o[4] = '-'; put2(o + 5, m); o[7] = '-'; put2(o + 8, d); o[10] = ' ';
  put2(o + 11, s / 3600); o[13] = ':'; put2(o + 14, (s / 60) % 60); o[16] = ':'; put2(o + 17, s % 60);
  o[19] = 0;
}

void clockDateFile(char *o, uint32_t t) {
  char f[20]; clockFormat(f, t);
  o[0] = f[0]; o[1] = f[1]; o[2] = f[2]; o[3] = f[3]; o[4] = f[5]; o[5] = f[6]; o[6] = f[8]; o[7] = f[9];
  o[8] = '.'; o[9] = 'C'; o[10] = 'S'; o[11] = 'V'; o[12] = 0;
}

void clockFields(uint32_t t, uint8_t o[6]) {
  uint16_t y; uint8_t m, d;
  uint16_t days = (uint16_t)(t / 86400UL);
  civil(days, y, m, d);
  uint32_t s = t - (uint32_t)days * 86400UL;
  o[0] = s % 60; o[1] = (s / 60) % 60; o[2] = s / 3600; o[3] = d; o[4] = m; o[5] = (uint8_t)(y % 100);
}
