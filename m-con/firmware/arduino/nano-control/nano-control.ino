/*
 * nano-control -- the m-con central controller (MC-29). An Arduino Nano drives the Mojo FPGA
 * peripheral hub over SPI: it confirms the link, then drives the four OLED bar meters and the
 * HCMS-2911 digits. The Nano is the SPI master, SS on D10; the FPGA is the register-file slave.
 *
 * Wiring (5 V Nano <-> 3.3 V FPGA): D13 SCK, D11 MOSI, D10 SS each through a 1k/2k divider
 * (5V->3.3V) into the FPGA; D12 MISO and D2 IRQ come back direct (3.3 V reads HIGH on the Nano).
 *
 * Link (Phase B, MC-31): SPI mode 0, MSB-first. Each transaction: byte 0 = command (bit7 = write,
 * bits6:0 = address), then data bytes with the address auto-incrementing in the FPGA. Registers:
 *   0x00 ID (r, 0x6D)  0x01 STATUS (r)  0x02 IRQ_EN (w)
 *   0x10-13 meter0-3 level 0..123 (w)   0x40-43 HCMS digit0-3 0..9 (w)
 *
 * RTC (Phase C, MC-26): the DS3231 lives on the FPGA now, which reads it over I2C and snapshots the
 * fields; the Nano reads them back over these registers (all binary, not BCD):
 *   0x20 sec  0x21 min  0x22 hour  0x23 date  0x24 month  0x25 year(00-99)
 *   0x26 status {bit1=i2c_err, bit0=osf}   0x27 temp integer C (signed)   0x28 temp quarter (0..3)
 * A burst read from 0x20 returns one coherent snapshot, printed here once a second over USB serial.
 *
 * generated_by: claude-opus-4-8 (D-61)
 */
#include <SPI.h>

static const uint8_t PIN_SS  = 10;
static const uint8_t PIN_IRQ = 2;
static const SPISettings SPI_CFG(1000000, MSBFIRST, SPI_MODE0);   // 1 MHz, well under the sync limit

static void writeRegs(uint8_t addr, const uint8_t *vals, uint8_t n) {
  SPI.beginTransaction(SPI_CFG);
  digitalWrite(PIN_SS, LOW);
  SPI.transfer(0x80 | (addr & 0x7F));          // write command
  for (uint8_t i = 0; i < n; i++) SPI.transfer(vals[i]);
  digitalWrite(PIN_SS, HIGH);
  SPI.endTransaction();
}

static uint8_t readReg(uint8_t addr) {
  SPI.beginTransaction(SPI_CFG);
  digitalWrite(PIN_SS, LOW);
  SPI.transfer(addr & 0x7F);                   // read command (bit7 = 0)
  uint8_t v = SPI.transfer(0x00);              // dummy byte -> the FPGA returns reg[addr]
  digitalWrite(PIN_SS, HIGH);
  SPI.endTransaction();
  return v;
}

// burst read: the FPGA auto-increments the address, so n dummy bytes after the command return
// reg[addr], reg[addr+1], ... in one transaction -- coherent when reading the RTC snapshot block.
static void readRegs(uint8_t addr, uint8_t *buf, uint8_t n) {
  SPI.beginTransaction(SPI_CFG);
  digitalWrite(PIN_SS, LOW);
  SPI.transfer(addr & 0x7F);                   // read command (bit7 = 0)
  for (uint8_t i = 0; i < n; i++) buf[i] = SPI.transfer(0x00);
  digitalWrite(PIN_SS, HIGH);
  SPI.endTransaction();
}

static void print2(uint8_t v) {                // zero-padded two-digit field
  if (v < 10) Serial.write('0');
  Serial.print(v);
}

// read the DS3231 snapshot (0x20..0x28) in one burst and print it over USB serial
static void printRtc() {
  uint8_t r[9];
  readRegs(0x20, r, 9);                         // sec,min,hour,date,month,year,status,tempC,tempQ
  Serial.print(F("RTC 20"));                    // year is 00..99 -> assume 20xx
  print2(r[5]); Serial.write('-'); print2(r[4]); Serial.write('-'); print2(r[3]);
  Serial.write(' ');
  print2(r[2]); Serial.write(':'); print2(r[1]); Serial.write(':'); print2(r[0]);
  // temperature: r[7] is signed integer C, r[8] holds the quarter (0..3); rebuild centi-degrees
  int16_t tq = ((int16_t)(int8_t)r[7] << 2) | (r[8] & 0x03);   // temp in 0.25 C units, signed
  int32_t tc = (int32_t)tq * 25;                                // centi-degrees C
  Serial.print(F("  "));
  if (tc < 0) { Serial.write('-'); tc = -tc; }
  Serial.print(tc / 100); Serial.write('.'); print2((uint8_t)(tc % 100)); Serial.print(F(" C"));
  if (r[6] & 0x01) Serial.print(F("  [OSF: time lost]"));
  if (r[6] & 0x02) Serial.print(F("  [I2C err]"));
  Serial.println();
}

void setup() {
  pinMode(PIN_IRQ, INPUT);
  pinMode(PIN_SS, OUTPUT);
  digitalWrite(PIN_SS, HIGH);
  SPI.begin();
  Serial.begin(115200);
  delay(50);
  uint8_t id = readReg(0x00);
  Serial.print(F("m-con FPGA link ID = 0x"));
  Serial.println(id, HEX);
  Serial.println(id == 0x6D ? F("link OK") : F("link FAIL (expected 0x6D)"));
}

// triangle 0..127 from an 8-bit phase, mapped into the bar's 4..123 range
static uint8_t meter_of(uint8_t p) {
  uint8_t t = (p & 0x80) ? (uint8_t)(127 - (p & 0x7F)) : (uint8_t)(p & 0x7F);
  uint8_t v = 4 + t;
  return v > 123 ? 123 : v;
}

static uint8_t  phase   = 0;
static uint16_t counter = 0;
static uint32_t last_rtc = 0;

void loop() {
  uint8_t m[4] = { meter_of(phase), meter_of(phase + 40),
                   meter_of(phase + 80), meter_of(phase + 120) };
  writeRegs(0x10, m, 4);                        // four phase-shifted meter sweeps

  uint8_t d[4] = { (uint8_t)((counter / 1000) % 10), (uint8_t)((counter / 100) % 10),
                   (uint8_t)((counter / 10) % 10),   (uint8_t)(counter % 10) };
  writeRegs(0x40, d, 4);                         // HCMS shows an up-counter

  if (millis() - last_rtc >= 1000) {             // print the FPGA-read clock once a second
    last_rtc = millis();
    printRtc();
  }

  phase   += 3;
  counter += 1;
  delay(80);
}
