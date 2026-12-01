/* Minimal W5100 socket layer over the Ethernet library's register accessors (utility/w5100.h). The
 * library's own socket functions are private to its Client/Server/UDP classes, whose virtual tables pull
 * in a DNS client and a few kilobytes this node cannot spare; this layer is a fixed-socket, no-vtable
 * replacement. Socket numbers are assigned statically in config: 0 inventory, 1 HTTP, 2 heartbeat, 3 transient.
 * Register sequences follow the W5100 datasheet (reference/datasheets/w5100/CONTEXT.md).
 * generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>

enum { SK_INV = 0, SK_HTTP = 1, SK_HB = 2, SK_TMP = 3 };

void spiOthers(bool on);   // on: W5100 SEN low so another SPI slave may drive MISO; off: SEN high again (no-op without PIN_W5100_SEN)

bool     skOpen(uint8_t s, uint8_t mode, uint16_t port);     // mode = SnMR::TCP / UDP / MACRAW; true when SR shows the mode
uint8_t  skStatus(uint8_t s);                                 // SnSR value
void     skListen(uint8_t s);
void     skDisconnect(uint8_t s);
void     skClose(uint8_t s);
uint16_t skRxAvail(uint8_t s);
void     skRingRead(uint8_t s, uint16_t ptr, uint8_t *dst, uint16_t len);   // raw read at ring pointer, no advance
uint16_t skRxPtr(uint8_t s);
void     skRxAdvance(uint8_t s, uint16_t ptr);                // set RX_RD and issue RECV
int      skRead(uint8_t s, uint8_t *dst, uint16_t len);       // read and advance; returns bytes read
bool     skWrite(uint8_t s, const uint8_t *src, uint16_t len); // TCP send or UDP payload; waits for SEND_OK
bool     skConnect(uint8_t s, const uint8_t ip[4], uint16_t port, uint16_t timeoutMs, uint16_t *rttMs);
void     skSetDest(uint8_t s, const uint8_t ip[4], uint16_t port);   // UDP destination before skWrite
int      skUdpRecv(uint8_t s, uint8_t *dst, uint16_t max, uint8_t srcIp[4]);  // one datagram, -1 if none

// Print sink on a TCP socket: buffers 32 bytes, flushes on full and on flush().
class SockPrint : public Print {
public:
  explicit SockPrint(uint8_t s) : _s(s), _n(0) {}
  size_t write(uint8_t b) override { _buf[_n++] = b; if (_n == sizeof(_buf)) flush(); return 1; }
  size_t write(const uint8_t *p, size_t n) override;
  void   flush() override { if (_n) { skWrite(_s, _buf, _n); _n = 0; } }
private:
  uint8_t _s, _n;
  uint8_t _buf[32];
};
