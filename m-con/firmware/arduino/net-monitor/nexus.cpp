/* generated_by: claude-fable-5-1 (D-61) */
#include "nexus.h"
#include "config.h"
#include "clock.h"
#include <SPI.h>
#include "sock.h"

#if FEAT_NEXUS
static const SPISettings NEXUS_CFG(1000000, MSBFIRST, SPI_MODE0);
static bool ok = false;

static void xfer(uint8_t cmd, uint8_t *buf, uint8_t n, bool write) {
  spiOthers(true);
  SPI.beginTransaction(NEXUS_CFG);
  digitalWrite(PIN_NEXUS_CS, LOW);
  SPI.transfer(cmd);
  for (uint8_t i = 0; i < n; i++) { uint8_t r = SPI.transfer(write ? buf[i] : 0); if (!write) buf[i] = r; }
  digitalWrite(PIN_NEXUS_CS, HIGH);
  SPI.endTransaction();
  spiOthers(false);
}

void nexusBegin() {
  pinMode(PIN_NEXUS_CS, OUTPUT); digitalWrite(PIN_NEXUS_CS, HIGH);
  uint8_t id; xfer(0x00, &id, 1, false);
  ok = (id == 0x4E);
}
bool nexusOk() { return ok; }

void nexusPushStatus(uint8_t flags, const uint8_t ip[4], uint16_t req) {
  uint8_t v[7] = { flags, ip[0], ip[1], ip[2], ip[3], (uint8_t)(req & 0xFF), (uint8_t)(req >> 8) };
  xfer(0x80 | 0x01, v, 7, true);
  uint8_t id; xfer(0x00, &id, 1, false); ok = (id == 0x4E);
}

bool nexusReadRtc(NexusRtc &r) {
  if (!ok) return false;
  xfer(0x10, (uint8_t *)&r, 8, false);
  return true;
}

void nexusSetTime(uint32_t t) {
  if (!ok) return;
  uint8_t v[7]; clockFields(t, v); v[6] = 1;          // 0x20..0x25 fields, 0x26 = set now (net_link v2)
  xfer(0x80 | 0x20, v, 7, true);
}
#else
void nexusBegin() {}
bool nexusOk() { return false; }
void nexusPushStatus(uint8_t, const uint8_t[4], uint16_t) {}
bool nexusReadRtc(NexusRtc &) { return false; }
void nexusSetTime(uint32_t) {}
#endif
