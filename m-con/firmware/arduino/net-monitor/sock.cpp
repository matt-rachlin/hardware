/* generated_by: claude-fable-5-1 (D-61) */
#include "sock.h"
#include <Ethernet.h>
#include <utility/w5100.h>
#include "config.h"

void spiOthers(bool on) {
#if PIN_W5100_SEN >= 0
  digitalWrite(PIN_W5100_SEN, on ? LOW : HIGH);
#else
  (void)on;
#endif
}

static uint16_t stable16(uint8_t s, bool tx) {      // the W5100 updates these counters asynchronously: read until two agree
  uint16_t a, b = 0;
  do { a = tx ? W5100.readSnTX_FSR(s) : W5100.readSnRX_RSR(s); if (a != 0) b = tx ? W5100.readSnTX_FSR(s) : W5100.readSnRX_RSR(s); } while (a != b);
  return a;
}

bool skOpen(uint8_t s, uint8_t mode, uint16_t port) {
  if (W5100.readSnSR(s) != SnSR::CLOSED) skClose(s);
  W5100.writeSnMR(s, mode);
  W5100.writeSnPORT(s, port);
  W5100.writeSnIR(s, 0xFF);
  W5100.execCmdSn(s, Sock_OPEN);
  uint8_t sr = W5100.readSnSR(s);
  return (mode == SnMR::TCP && sr == SnSR::INIT) || (mode == SnMR::UDP && sr == SnSR::UDP) || (mode == SnMR::MACRAW && sr == SnSR::MACRAW);
}
uint8_t  skStatus(uint8_t s) { return W5100.readSnSR(s); }
void     skListen(uint8_t s) { W5100.execCmdSn(s, Sock_LISTEN); }
void     skDisconnect(uint8_t s) { W5100.execCmdSn(s, Sock_DISCON); }
void     skClose(uint8_t s) { W5100.execCmdSn(s, Sock_CLOSE); W5100.writeSnIR(s, 0xFF); }
uint16_t skRxAvail(uint8_t s) { return stable16(s, false); }
uint16_t skRxPtr(uint8_t s) { return W5100.readSnRX_RD(s); }

void skRingRead(uint8_t s, uint16_t ptr, uint8_t *dst, uint16_t len) {
  uint16_t off = ptr & W5100.SMASK, base = W5100.RBASE(s);
  if (off + len > W5100.SSIZE) {
    uint16_t first = W5100.SSIZE - off;
    W5100.read(base + off, dst, first);
    W5100.read(base, dst + first, len - first);
  } else W5100.read(base + off, dst, len);
}
void skRxAdvance(uint8_t s, uint16_t ptr) { W5100.writeSnRX_RD(s, ptr); W5100.execCmdSn(s, Sock_RECV); }

int skRead(uint8_t s, uint8_t *dst, uint16_t len) {
  uint16_t avail = skRxAvail(s);
  if (avail == 0) return 0;
  if (len > avail) len = avail;
  uint16_t ptr = skRxPtr(s);
  skRingRead(s, ptr, dst, len);
  skRxAdvance(s, ptr + len);
  return len;
}

bool skWrite(uint8_t s, const uint8_t *src, uint16_t len) {
  uint32_t t0 = millis();
  while (stable16(s, true) < len) {                 // wait for TX room
    uint8_t sr = W5100.readSnSR(s);
    if (sr == SnSR::CLOSED || sr == SnSR::CLOSE_WAIT || millis() - t0 > 1000) return false;
  }
  uint16_t ptr = W5100.readSnTX_WR(s), off = ptr & W5100.SMASK, base = W5100.SBASE(s);
  if (off + len > W5100.SSIZE) {
    uint16_t first = W5100.SSIZE - off;
    W5100.write(base + off, src, first);
    W5100.write(base, src + first, len - first);
  } else W5100.write(base + off, src, len);
  W5100.writeSnTX_WR(s, ptr + len);
  W5100.execCmdSn(s, Sock_SEND);
  while ((W5100.readSnIR(s) & SnIR::SEND_OK) == 0) {
    uint8_t ir = W5100.readSnIR(s);
    if ((ir & SnIR::TIMEOUT) || W5100.readSnSR(s) == SnSR::CLOSED || millis() - t0 > 1500) { W5100.writeSnIR(s, SnIR::SEND_OK | SnIR::TIMEOUT); return false; }
  }
  W5100.writeSnIR(s, SnIR::SEND_OK);
  return true;
}

size_t SockPrint::write(const uint8_t *p, size_t n) {
  for (size_t i = 0; i < n; i++) write(p[i]);
  return n;
}

void skSetDest(uint8_t s, const uint8_t ip[4], uint16_t port) {
  W5100.writeSnDIPR(s, (uint8_t *)ip);
  W5100.writeSnDPORT(s, port);
}

bool skConnect(uint8_t s, const uint8_t ip[4], uint16_t port, uint16_t timeoutMs, uint16_t *rttMs) {
  static uint16_t local = 49152;
  if (!skOpen(s, SnMR::TCP, local++)) return false;
  if (local < 49152) local = 49152;
  skSetDest(s, ip, port);
  uint32_t t0 = millis();
  W5100.execCmdSn(s, Sock_CONNECT);
  for (;;) {
    uint8_t sr = W5100.readSnSR(s);
    if (sr == SnSR::ESTABLISHED) { if (rttMs) *rttMs = (uint16_t)(millis() - t0); skDisconnect(s); delay(2); skClose(s); return true; }
    if (sr == SnSR::CLOSED || millis() - t0 > timeoutMs) { skClose(s); return false; }
  }
}

int skUdpRecv(uint8_t s, uint8_t *dst, uint16_t max, uint8_t srcIp[4]) {
  uint16_t avail = skRxAvail(s);
  if (avail < 8) return -1;
  uint8_t h[8];
  uint16_t ptr = skRxPtr(s);
  skRingRead(s, ptr, h, 8);                         // 4 source IP, 2 source port, 2 length (W5100 UDP header)
  uint16_t len = ((uint16_t)h[6] << 8) | h[7];
  if (srcIp) memcpy(srcIp, h, 4);
  uint16_t take = len < max ? len : max;
  skRingRead(s, ptr + 8, dst, take);
  skRxAdvance(s, ptr + 8 + len);
  return take;
}
