/* generated_by: claude-fable-5-1 (D-61) */
#include "hosts.h"
#include "events.h"
#include "clock.h"
#include "sock.h"
#include <Ethernet.h>
#include <utility/w5100.h>

HbHost hb[HB_MAX];
Probe  probes[PROBE_MAX];

#if FEAT_HEARTBEAT
static bool hbOpen = false;
void hbBegin() { hbOpen = skOpen(SK_HB, SnMR::UDP, cfg.hbPort); }
uint32_t hbAgeS(const HbHost &h) { return (millis() - h.seenMs) / 1000UL; }

static HbHost *hbFind(const char *name) {
  for (uint8_t i = 0; i < HB_MAX; i++) if (hb[i].used && strncmp(hb[i].name, name, HB_NAME_LEN - 1) == 0) return &hb[i];
  for (uint8_t i = 0; i < HB_MAX; i++) if (!hb[i].used) {
    memset(&hb[i], 0, sizeof(HbHost));
    strncpy(hb[i].name, name, HB_NAME_LEN - 1);
    hb[i].used = 1;
    eventLog(F("hb-new"), hb[i].name);
    return &hb[i];
  }
  return 0;
}

void hbPoll() {
  if (!hbOpen) return;
  uint8_t buf[HB_LINE_LEN + HB_NAME_LEN + 8];
  for (uint8_t k = 0; k < 4; k++) {
    int r = skUdpRecv(SK_HB, buf, sizeof(buf) - 1, 0);
    if (r < 0) break;
    buf[r] = 0;
    char *p = (char *)buf; while (*p == ' ') p++;
    if (strncmp_P(p, PSTR("host="), 5) == 0) p += 5;      // "host=NAME k=v ..." or "NAME k=v ..."
    char *sp = strchr(p, ' ');
    char *rest = sp ? sp + 1 : p + strlen(p);
    if (sp) *sp = 0;
    for (char *q = rest; *q; q++) if (*q == '\r' || *q == '\n') { *q = 0; break; }
    if (!*p) continue;
    HbHost *h = hbFind(p);
    if (!h) continue;
    strncpy(h->line, rest, HB_LINE_LEN - 1); h->line[HB_LINE_LEN - 1] = 0;
    h->seenMs = millis();
    if (h->down) { h->down = 0; eventLog(F("hb-up"), h->name); }
  }
  for (uint8_t i = 0; i < HB_MAX; i++)
    if (hb[i].used && !hb[i].down && hbAgeS(hb[i]) > cfg.hbStaleS) { hb[i].down = 1; eventLog(F("hb-down"), hb[i].name); }
}
uint8_t hbDownCount() { uint8_t c = 0; for (uint8_t i = 0; i < HB_MAX; i++) if (hb[i].used && hb[i].down) c++; return c; }
#else
void hbBegin() {}
void hbPoll() {}
uint8_t hbDownCount() { return 0; }
uint32_t hbAgeS(const HbHost &) { return 0; }
#endif

#if FEAT_PROBES
bool probeAdd(const char *name, const uint8_t ip[4], uint16_t port) {
  for (uint8_t i = 0; i < PROBE_MAX; i++) if (!probes[i].used) {
    memset(&probes[i], 0, sizeof(Probe));
    strncpy(probes[i].name, name, HB_NAME_LEN - 1);
    memcpy(probes[i].ip, ip, 4);
    probes[i].port = port; probes[i].used = 1;
    return true;
  }
  return false;
}

void probePoll() {
  static uint32_t last = 0; static uint8_t next = 0;
  if (millis() - last < PROBE_PERIOD_S * 1000UL) return;
  last = millis();
  for (uint8_t k = 0; k < PROBE_MAX; k++) {
    uint8_t i = (next + k) % PROBE_MAX;
    if (!probes[i].used) continue;
    next = i + 1;
    Probe &p = probes[i];
    uint8_t ip[4]; memcpy(ip, p.ip, 4);
    if (!(ip[0] | ip[1] | ip[2] | ip[3])) { IPAddress g = Ethernet.gatewayIP(); for (uint8_t j = 0; j < 4; j++) ip[j] = g[j]; }
    uint16_t rtt = 0;
    if (skConnect(SK_TMP, ip, p.port, PROBE_TIMEOUT_MS, &rtt)) {
      p.rttMs = rtt;
      if (!p.ok && p.fails >= PROBE_FAIL_DOWN) eventLog(F("probe-up"), p.name);
      p.ok = 1; p.fails = 0;
    } else {
      if (p.fails < 255) p.fails++;
      if (p.fails == PROBE_FAIL_DOWN) eventLog(F("probe-down"), p.name);
      p.ok = 0;
    }
    return;
  }
}
uint8_t probeDownCount() { uint8_t c = 0; for (uint8_t i = 0; i < PROBE_MAX; i++) if (probes[i].used && probes[i].fails >= PROBE_FAIL_DOWN) c++; return c; }
#else
bool probeAdd(const char *, const uint8_t[4], uint16_t) { return false; }
void probePoll() {}
uint8_t probeDownCount() { return 0; }
#endif
