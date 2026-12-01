/* Board-level metrics. Optiboot clears MCUSR and leaves its value in r2 before the sketch starts, so the
 * reset cause is captured from r2 in .init3, before main. generated_by: claude-fable-5-1 (D-61) */
#include "board.h"
#include <avr/io.h>
#include "config.h"

static uint8_t g_mcusr __attribute__((section(".noinit")));

void captureMcusr(void) __attribute__((naked, section(".init3"), used));
void captureMcusr(void) {
  __asm__ __volatile__("mov %0, r2 \n\t" : "=r"(g_mcusr));
  uint8_t direct = MCUSR; MCUSR = 0;
  // Optiboot 6+ passes MCUSR in r2; the Uno R3's older optiboot clears MCUSR and leaves r2 as garbage. Accept r2
  // only when it looks like a reset register: low nibble only, at most two flags (PORF+BORF is the real pair).
  uint8_t r2 = g_mcusr, bits = 0;
  for (uint8_t b = r2; b; b >>= 1) bits += b & 1;
  if (r2 & 0xF0 || bits > 2) r2 = 0;
  g_mcusr = r2 ? r2 : direct;                            // 0 = unknown (the bootloader consumed it)
}

uint8_t boardResetCause() { return g_mcusr & 0x0F; }

uint16_t boardFreeRam() {
  extern int __heap_start, *__brkval;
  int v;
  return (uint16_t)((int)&v - (__brkval == 0 ? (int)&__heap_start : (int)__brkval));
}

static uint16_t adcRead(uint8_t admux, uint8_t settleMs) {
  ADMUX = admux;
  delay(settleMs);                           // the Uno has 100 nF on AREF: the 1.1 V reference takes ~20 ms to settle through it
  ADCSRA |= _BV(ADSC); while (ADCSRA & _BV(ADSC)) { }
  ADCSRA |= _BV(ADSC); while (ADCSRA & _BV(ADSC)) { }   // second conversion is the trusted one
  return ADC;
}

uint16_t boardVccMv() {
  uint16_t a = adcRead(_BV(REFS0) | 0x0E, 2);   // AVcc reference, measure the 1.1 V bandgap
  if (a == 0) return 0;
  return (uint16_t)((1100UL * 1023UL) / a);
}

int16_t boardTempRaw() {
  return (int16_t)adcRead(_BV(REFS1) | _BV(REFS0) | 0x08, 25);   // 1.1 V reference on AREF, temperature channel
}

// Single-point calibration (datasheet 28.8: offset and gain vary per chip; the typical 270 LSB at 25 C is far
// from most real parts). Default offset 324 LSB at 0 C with 1.22 LSB per C is the long-standing Arduino value;
// CONFIG.TXT `tempcal=` sets the offset for this chip once a thermometer is beside it.
int16_t boardTempC(int16_t raw) { return (int16_t)(((int32_t)(raw - cfg.tempCal) * 100L) / 122L); }

void printResetCause(Print &p, uint8_t c) {
  bool any = false;
  if (c & 1) { p.print(F("power-on")); any = true; }
  if (c & 2) { if (any) p.print(' '); p.print(F("external")); any = true; }
  if (c & 4) { if (any) p.print(' '); p.print(F("brown-out")); any = true; }
  if (c & 8) { if (any) p.print(' '); p.print(F("watchdog")); any = true; }
  if (!any) p.print(F("unknown (bootloader cleared it)"));
}
