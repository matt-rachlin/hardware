/* generated_by: claude-fable-5-1 (D-61) */
#include "ntp.h"
#include "config.h"
#include "clock.h"
#include "sock.h"
#include <Ethernet.h>
#include <utility/w5100.h>

int32_t g_ntpLastOffsetS = 0;

#if FEAT_NTP
bool ntpSync() {
  uint8_t srv[4]; memcpy(srv, cfg.ntp, 4);
  if (!srv[0]) { IPAddress g = Ethernet.gatewayIP(); for (uint8_t i = 0; i < 4; i++) srv[i] = g[i]; }   // many routers answer NTP; else ntp= in CONFIG.TXT
  if (!skOpen(SK_TMP, SnMR::UDP, NTP_LOCAL_PORT)) return false;
  uint8_t pkt[48]; memset(pkt, 0, 48);
  pkt[0] = 0x23;                                           // LI 0, version 4, mode 3 (client)
  skSetDest(SK_TMP, srv, NTP_PORT);
  bool got = skWrite(SK_TMP, pkt, 48);
  uint32_t t0 = millis();
  while (got && millis() - t0 < 1500) { if (skUdpRecv(SK_TMP, pkt, 48, 0) >= 48) break; if (millis() - t0 >= 1500) got = false; }
  skClose(SK_TMP);
  if (!got) return false;
  uint32_t secs = ((uint32_t)pkt[40] << 24) | ((uint32_t)pkt[41] << 16) | ((uint32_t)pkt[42] << 8) | pkt[43];
  if (secs < 2208988800UL) return false;
  uint32_t unixNow = secs - 2208988800UL;                 // 1900 -> 1970
  g_ntpLastOffsetS = clockValid() ? (int32_t)(unixNow - clockNow()) : 0;
  clockSet(unixNow);
  return true;
}
#else
bool ntpSync() { return false; }
#endif
