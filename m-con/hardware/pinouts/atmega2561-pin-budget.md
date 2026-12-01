---
title: ATmega2561 pin budget
status: draft, port level only
generated_by: claude-fable-5-1
---

# ATmega2561 pin budget

Port-level view of the 54 I/O lines and what the platform intends to reserve. Package pin numbers are to be filled from the datasheet pinout (`reference/datasheets/atmega2561/`), which also decides the final table.

| Port | Lines | Alternate functions (from memory, to verify) | Platform intent |
|---|---|---|---|
| A | PA0..PA7 | AD0..AD7, external memory bus | Free GPIO unless external SRAM is ever used |
| B | PB0..PB7 | PB0 SS, PB1 SCK, PB2 MOSI, PB3 MISO, PB4..PB7 OC2A/OC0A/OC1x PWM, PCINT0..7 | PB1..PB3 ISP and SPI, PB7 heartbeat LED, PB4..PB6 PWM |
| C | PC0..PC7 | A8..A15, external memory bus | Free GPIO |
| D | PD0..PD7 | PD0 SCL, PD1 SDA, PD2 RXD1/INT2, PD3 TXD1/INT3, PD4 ICP1, PD5 XCK1, PD6 T1, PD7 T0 | PD0/PD1 TWI, PD2/PD3 USART1 |
| E | PE0..PE7 | PE0 RXD0/PCINT8, PE1 TXD0, PE2 XCK0/AIN0, PE3 OC3A/AIN1, PE4 OC3B/INT4, PE5 OC3C/INT5, PE6 T3/INT6, PE7 ICP3/INT7 | PE0/PE1 console and bootloader, PE3..PE5 PWM or interrupts |
| F | PF0..PF7 | ADC0..ADC7; PF4 TCK, PF5 TMS, PF6 TDO, PF7 TDI (JTAG) | ADC0..3 always; ADC4..7 only if JTAG is disabled (fuse decision) |
| G | PG0..PG5 | PG0 WR, PG1 RD, PG2 ALE, PG3 TOSC2, PG4 TOSC1, PG5 OC0B | PG3/PG4 32 kHz crystal for an RTC if wanted, else free |

Fixed pins: RESET, XTAL1, XTAL2, AREF, AVCC, VCC and GND pairs.

generated_by: claude-fable-5-1
