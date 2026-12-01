/* Board-level metrics of the ATmega328P itself. generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>

uint8_t  boardResetCause();    // MCUSR bits: PORF=1 EXTRF=2 BORF=4 WDRF=8 (datasheet "MCUSR" register, 0x54)
uint16_t boardFreeRam();       // bytes between the heap end and the stack pointer
uint16_t boardVccMv();         // supply from the 1.1 V bandgap on ADC MUX 1110 (datasheet table 28-4)
int16_t  boardTempRaw();       // temperature sensor, ADC MUX 1000 with the 1.1 V reference (datasheet 28.8)
int16_t  boardTempC(int16_t raw); // (raw - cfg.tempCal) / 1.22; uncalibrated +-10 C (datasheet 28.8, table 28-2)
void     printResetCause(Print &p, uint8_t c);
