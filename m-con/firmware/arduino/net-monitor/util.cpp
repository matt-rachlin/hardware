/* generated_by: claude-fable-5-1 (D-61) */
#include "util.h"

uint16_t parseU16(const char *&p) {
  uint16_t v = 0;
  while (*p >= '0' && *p <= '9') { v = v * 10 + (*p - '0'); p++; }
  return v;
}
bool parseIp(const char *s, uint8_t out[4]) {
  for (uint8_t i = 0; i < 4; i++) {
    const char *b = s; uint16_t v = parseU16(s);
    if (s == b || v > 255) return false;
    out[i] = (uint8_t)v;
    if (i < 3) { if (*s != '.') return false; s++; }
  }
  return true;
}
void printPad2(Print &p, uint8_t v) { if (v < 10) p.print('0'); p.print(v); }
void printIp4(Print &p, const uint8_t ip[4]) { for (uint8_t i = 0; i < 4; i++) { if (i) p.print('.'); p.print(ip[i]); } }
void printMac(Print &p, const uint8_t m[6]) { for (uint8_t i = 0; i < 6; i++) { if (i) p.print(':'); if (m[i] < 16) p.print('0'); p.print(m[i], HEX); } }
void printJsonStr(Print &p, const char *s) { p.print('"'); for (; *s; s++) { if (*s == '"' || *s == '\\') p.print('\\'); p.print(*s); } p.print('"'); }
void printKey(Print &p, const __FlashStringHelper *k) { p.print(F(",\"")); p.print(k); p.print(F("\":")); }
void printBool(Print &p, bool v) { p.print(v ? F("true") : F("false")); }
