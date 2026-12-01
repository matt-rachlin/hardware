/* Wall-clock time: NTP-set unix time carried on millis(). generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>

void     clockSet(uint32_t unixNow);
bool     clockValid();
uint32_t clockNow();                       // unix seconds, 0 when never set
uint32_t clockLastSyncAge();               // seconds since the last set, 0xFFFFFFFF if never
void     clockFormat(char *out20, uint32_t t);   // "YYYY-MM-DD HH:MM:SS" (UTC), 20 bytes incl. NUL
void     clockDateFile(char *out13, uint32_t t); // "YYYYMMDD.CSV", 13 bytes incl. NUL
void     clockFields(uint32_t t, uint8_t out6[6]);   // sec, min, hour, date, month, year(0-99), binary, UTC
