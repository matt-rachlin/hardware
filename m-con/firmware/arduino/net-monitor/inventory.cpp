/* Frames are read from the W5100's socket-0 RX ring (2 KB) through the Ethernet library's register
 * accessors. Each received MACRAW frame is prefixed by a 2-byte big-endian size that counts itself
 * (WIZnet convention, as the ioLibrary's recvfrom subtracts 2; reference/datasheets/w5100/CONTEXT.md).
 * generated_by: claude-fable-5-1 (D-61) */
#include "inventory.h"
#include "events.h"
#include <Ethernet.h>
#include <utility/w5100.h>
#include "sock.h"

InvEntry inv[INV_MAX];
InvStats invStats;

#if FEAT_INVENTORY
static bool active = false;
static uint16_t rdPtr = 0;      // our copy of Sn_RX_RD for socket 0

static void ringRead(uint16_t ptr, uint8_t *dst, uint16_t len) { skRingRead(SK_INV, ptr, dst, len); }

bool invBegin() {
  if (!skOpen(SK_INV, SnMR::MACRAW, 0)) return false;
  rdPtr = skRxPtr(SK_INV);
  active = true;
  return true;
}

bool invActive() { return active; }
uint8_t invCount() { uint8_t c = 0; for (uint8_t i = 0; i < INV_MAX; i++) if (inv[i].flags) c++; return c; }

static InvEntry *touch(const uint8_t *mac, const uint8_t *ip, uint8_t flag) {
  uint16_t nowMin = (uint16_t)(millis() / 60000UL);
  InvEntry *e = 0, *oldest = &inv[0];
  for (uint8_t i = 0; i < INV_MAX; i++) {
    if (inv[i].flags && memcmp(inv[i].mac, mac, 6) == 0) { e = &inv[i]; break; }
    if (!inv[i].flags) { if (!e) e = &inv[i]; }
    else if ((uint16_t)(nowMin - inv[i].lastMin) > (uint16_t)(nowMin - oldest->lastMin)) oldest = &inv[i];
  }
  if (e && !e->flags) { memset(e, 0, sizeof(InvEntry)); memcpy(e->mac, mac, 6); e->firstMin = nowMin; }
  else if (!e) {   // table full: evict the entry quiet the longest
    e = oldest; memset(e, 0, sizeof(InvEntry)); memcpy(e->mac, mac, 6); e->firstMin = nowMin; invStats.dropped++;
  }
  if (e->firstMin == nowMin && e->flags == 0) {
    char s[13]; for (uint8_t i = 0; i < 6; i++) { s[2*i] = "0123456789ABCDEF"[mac[i] >> 4]; s[2*i+1] = "0123456789ABCDEF"[mac[i] & 15]; } s[12] = 0;
    eventLog(F("new-mac"), s);
  }
  if (ip && (ip[0] | ip[1] | ip[2] | ip[3])) memcpy(e->ip, ip, 4);
  e->flags |= flag; e->lastMin = nowMin;
  return e;
}

// Decode one frame of flen bytes starting at ring position ptr (the first byte after the size prefix).
static void decode(uint16_t ptr, uint16_t flen) {
  uint8_t h[64];
  uint16_t n = flen < sizeof(h) ? flen : sizeof(h);
  ringRead(ptr, h, n);
  if (n < 42) { invStats.other++; return; }
  uint16_t type = ((uint16_t)h[12] << 8) | h[13];
  if (type == 0x0806) {                                    // ARP: sender MAC at 22, sender IP at 28
    invStats.arp++;
    touch(h + 22, h + 28, INV_ARP);
    return;
  }
  if (type == 0x0800 && (h[14] >> 4) == 4 && h[23] == 17) {   // IPv4 UDP
    uint8_t ihl = (h[14] & 0x0F) * 4;
    uint16_t sport = ((uint16_t)h[14 + ihl] << 8) | h[15 + ihl];
    uint16_t dport = ((uint16_t)h[16 + ihl] << 8) | h[17 + ihl];
    uint16_t udp = 14 + ihl + 8;
    if (dport == 5353 || sport == 5353) { invStats.mdns++; touch(h + 6, h + 26, INV_MDNS); return; }
    if ((sport == 68 && dport == 67) || (sport == 67 && dport == 68)) {
      invStats.dhcp++;
      if (flen < udp + 240) return;
      uint8_t b[32];
      ringRead(ptr + udp, b, 32);                          // op, htype, hlen, hops, xid, secs, flags, ciaddr, yiaddr, siaddr, giaddr(start)
      uint8_t chaddr[6]; ringRead(ptr + udp + 28, chaddr, 6);
      if (b[0] == 1) {                                     // request from a client: its MAC, maybe its hostname
        InvEntry *e = touch(chaddr, 0, INV_DHCP);
        uint16_t o = udp + 240, end = flen;
        while (o + 2 <= end) {
          uint8_t t[2]; ringRead(ptr + o, t, 2);
          if (t[0] == 255) break;
          if (t[0] == 0) { o++; continue; }
          if (t[0] == 12 && e) {
            uint8_t l = t[1] < INV_NAME_LEN - 1 ? t[1] : INV_NAME_LEN - 1;
            ringRead(ptr + o + 2, (uint8_t *)e->name, l); e->name[l] = 0;
          }
          o += 2 + t[1];
        }
      } else if (b[0] == 2) {                              // reply from a server: server MAC + IP, client's new IP
        touch(h + 6, h + 26, INV_DHCPSRV);
        touch(chaddr, b + 16, INV_DHCP);                   // yiaddr at BOOTP offset 16
      }
      return;
    }
    invStats.other++;
    return;
  }
  invStats.other++;
}

void invPoll() {
  if (!active) return;
  uint8_t guard = 8;                                       // frames per call, so HTTP stays responsive
  while (guard--) {
    uint16_t rsr = skRxAvail(SK_INV);
    if (rsr < 2) break;
    uint8_t hd[2]; ringRead(rdPtr, hd, 2);
    uint16_t size = ((uint16_t)hd[0] << 8) | hd[1];        // counts the 2 prefix bytes
    if (size < 16 || size > 1600 || size > rsr) {          // lost sync: drop everything buffered
      invStats.dropped++;
      rdPtr += rsr;
      skRxAdvance(SK_INV, rdPtr);
      break;
    }
    invStats.frames++; invStats.bytes += size - 2;
    decode(rdPtr + 2, size - 2);
    rdPtr += size;
    skRxAdvance(SK_INV, rdPtr);
  }
  if (skStatus(SK_INV) != SnSR::MACRAW) { active = false; eventLog(F("inv-lost"), ""); }
}
#else
bool invBegin() { return false; }
void invPoll() {}
bool invActive() { return false; }
uint8_t invCount() { return 0; }
#endif
