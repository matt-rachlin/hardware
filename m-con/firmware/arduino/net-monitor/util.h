/* Small formatting and parsing helpers in place of printf/strtol. generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>

uint16_t parseU16(const char *&p);                 // decimal digits at p; advances p
bool     parseIp(const char *s, uint8_t out[4]);
void     printPad2(Print &p, uint8_t v);
void     printIp4(Print &p, const uint8_t ip[4]);
void     printMac(Print &p, const uint8_t m[6]);
void     printJsonStr(Print &p, const char *s);
void     printKey(Print &p, const __FlashStringHelper *k);   // ,"k":
void     printBool(Print &p, bool v);
