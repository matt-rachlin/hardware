/* net-monitor: m-con node `net` as the LAN observability node (MC-44).
 *
 * Hardware: Arduino Uno R3 + Seeed Ethernet Shield V1.1 (WIZnet W5100, SPI, CS D10; MC-17) + Seeed SD Card
 * Shield V3.x (SPI, CS D4). Second SPI slave: the Mojo nexus on D9 (net_link.v). Alarm LED D8, buzzer D5.
 *
 * Job: serve a LAN-only, read-only status page and machine endpoints; receive one-line UDP heartbeats from
 * the family's hosts and raise an alarm when one goes quiet; TCP-probe configured services; keep a passive
 * inventory of hosts from broadcast traffic; log samples and events to the card; show the nexus RTC.
 *
 *   GET /             INDEX.HTM from the card, else a one-line built-in page
 *   GET /status.json  everything, for the page's script and for tools
 *   GET /metrics      Prometheus text format, for m-flow to scrape
 *   GET /events       EVENTS.LOG         GET /log/YYYYMMDD.CSV   one day of samples (the file sits in the card's root)
 *   GET /<file>       any other 8.3 file on the card (APP.JS, STYLE.CSS, CONFIG.TXT ...)
 *   POST /wol?mac=..&t=..  Wake-on-LAN, only with FEAT_WOL and the config token (off by default)
 *
 * W5100 sockets (four, fixed; sock.h): 0 inventory (MACRAW), 1 HTTP, 2 heartbeat UDP, 3 transient
 * (probes, NTP, WoL). Network addressing is static (CONFIG.TXT `ip=`, else DEFAULT_IP); FEAT_DHCP adds the
 * DHCP fallback at a flash cost. Flash and SRAM are the constraints: `just net-build` prints both.
 *
 * Arduino C++ with the Ethernet 2.0.2 (W5100 driver and registers only) and SD 1.3.0 libraries (MC-21):
 *   just net-build   just net-flash   just net-console
 * Design: docs/notes/2026-10-28-net-observability-options.md. Operation: docs/runbooks/net-monitor.md.
 * generated_by: claude-fable-5-1 (D-61)
 */
#include <SPI.h>
#include <Ethernet.h>
#include <utility/w5100.h>
#include "config.h"
#include "board.h"
#include "clock.h"
#include "events.h"
#include "hosts.h"
#include "inventory.h"
#include "nexus.h"
#include "storage.h"
#include "ntp.h"
#include "sock.h"
#include "util.h"

Config cfg;
uint16_t g_eventCount = 0;

static uint8_t  mac[] = { 0x02, 0x4D, 0x43, 0x6E, 0x65, 0x74 };   // locally administered, "MCnet"
static uint16_t requests = 0;
static bool     dhcp = false, netUp = false;
static uint32_t lastSample = 0, lastNtp = 0, httpSince = 0;
static uint8_t  alarmState = 0;

// ---------------------------------------------------------------- events
void eventLog(const __FlashStringHelper *kind, const char *detail) {
  char line[56];
  uint8_t n = 0;
  if (clockValid()) { clockFormat(line, clockNow()); n = 19; }
  else { line[n++] = '+'; ultoa(millis() / 1000UL, line + n, 10); n = strlen(line); line[n++] = 's'; }
  line[n++] = ' ';
  strncpy_P(line + n, (PGM_P)kind, 14); n = strlen(line);
  line[n++] = ' ';
  strncpy(line + n, detail, sizeof(line) - 1 - n); line[sizeof(line) - 1] = 0;
  Serial.println(line);
  storageAppendEvent(line);
  g_eventCount++;
}

// ---------------------------------------------------------------- helpers
static void localIp(uint8_t out[4]) { IPAddress ip = Ethernet.localIP(); for (uint8_t i = 0; i < 4; i++) out[i] = ip[i]; }
static void printIpAddr(Print &p, IPAddress ip) { uint8_t b[4]; for (uint8_t i = 0; i < 4; i++) b[i] = ip[i]; printIp4(p, b); }
static uint8_t statusFlags() {
  bool hw = Ethernet.hardwareStatus() != EthernetNoHardware;
  return (netUp ? 1 : 0) | (hw ? 2 : 0) | (Ethernet.linkStatus() == LinkON ? 4 : 0)
       | (storagePresent() ? 8 : 0) | (alarmState ? 16 : 0) | (clockValid() ? 32 : 0) | (invActive() ? 64 : 0);
}
static void printRtc(Print &c, const NexusRtc &r) {   // "20YY-MM-DD HH:MM:SS"
  c.print(F("20")); printPad2(c, r.year); c.print('-'); printPad2(c, r.month); c.print('-'); printPad2(c, r.date); c.print(' ');
  printPad2(c, r.hour); c.print(':'); printPad2(c, r.min); c.print(':'); printPad2(c, r.sec);
}

// ---------------------------------------------------------------- /status.json
static void sendStatusJson(Print &c) {
  char ts[20];
  c.print(F("{\"node\":\"net\""));
  printKey(c, F("uptime_s")); c.print(millis() / 1000UL);
  printKey(c, F("time")); if (clockValid()) { clockFormat(ts, clockNow()); printJsonStr(c, ts); } else c.print(F("null"));
  printKey(c, F("sync_age_s")); c.print(clockLastSyncAge());
  printKey(c, F("ntp_offset_s")); c.print(g_ntpLastOffsetS);
  printKey(c, F("requests")); c.print(requests);
  printKey(c, F("events")); c.print(g_eventCount);
  printKey(c, F("flags")); c.print(statusFlags());
  printKey(c, F("alarm")); c.print(alarmState);
  printKey(c, F("free_ram")); c.print(boardFreeRam());
  printKey(c, F("vcc_mv")); c.print(boardVccMv());
  int16_t tr = boardTempRaw();
  printKey(c, F("temp_raw")); c.print(tr);
  printKey(c, F("temp_c")); c.print(boardTempC(tr));
  printKey(c, F("reset")); c.print('"'); printResetCause(c, boardResetCause()); c.print('"');
  printKey(c, F("dhcp")); printBool(c, dhcp);
  printKey(c, F("ip")); c.print('"'); printIpAddr(c, Ethernet.localIP()); c.print('"');
  printKey(c, F("mask")); c.print('"'); printIpAddr(c, Ethernet.subnetMask()); c.print('"');
  printKey(c, F("gw")); c.print('"'); printIpAddr(c, Ethernet.gatewayIP()); c.print('"');
  printKey(c, F("mac")); c.print('"'); printMac(c, mac); c.print('"');
  c.print(','); storagePrintInfo(c);
  NexusRtc r;
  printKey(c, F("nexus")); printBool(c, nexusOk());
  if (nexusReadRtc(r)) {
    printKey(c, F("rtc")); c.print('"'); printRtc(c, r); c.print('"');
    printKey(c, F("rtc_status")); c.print(r.status);
    printKey(c, F("rtc_temp_c")); c.print(r.tempC);
  }
  printKey(c, F("heartbeats")); c.print('[');
  bool first = true;
  for (uint8_t i = 0; i < HB_MAX; i++) if (hb[i].used) {
    if (!first) c.print(','); first = false;
    c.print(F("{\"host\":")); printJsonStr(c, hb[i].name);
    printKey(c, F("age_s")); c.print(hbAgeS(hb[i]));
    printKey(c, F("down")); printBool(c, hb[i].down);
    printKey(c, F("line")); printJsonStr(c, hb[i].line); c.print('}');
  }
  c.print(']');
  printKey(c, F("probes")); c.print('[');
  first = true;
  for (uint8_t i = 0; i < PROBE_MAX; i++) if (probes[i].used) {
    if (!first) c.print(','); first = false;
    c.print(F("{\"name\":")); printJsonStr(c, probes[i].name);
    printKey(c, F("ip")); c.print('"'); printIp4(c, probes[i].ip); c.print('"');
    printKey(c, F("port")); c.print(probes[i].port);
    printKey(c, F("ok")); printBool(c, probes[i].ok);
    printKey(c, F("rtt_ms")); c.print(probes[i].rttMs);
    printKey(c, F("fails")); c.print(probes[i].fails); c.print('}');
  }
  c.print(']');
  printKey(c, F("inv_active")); printBool(c, invActive());
  printKey(c, F("inv_frames")); c.print(invStats.frames);
  printKey(c, F("inv_bytes")); c.print(invStats.bytes);
  printKey(c, F("inv_arp")); c.print(invStats.arp);
  printKey(c, F("inv_dhcp")); c.print(invStats.dhcp);
  printKey(c, F("inv_mdns")); c.print(invStats.mdns);
  printKey(c, F("inv_other")); c.print(invStats.other);
  printKey(c, F("inv_dropped")); c.print(invStats.dropped);
  printKey(c, F("hosts")); c.print('[');
  first = true;
  uint16_t nowMin = (uint16_t)(millis() / 60000UL);
  for (uint8_t i = 0; i < INV_MAX; i++) if (inv[i].flags) {
    if (!first) c.print(','); first = false;
    c.print(F("{\"mac\":\"")); printMac(c, inv[i].mac); c.print('"');
    printKey(c, F("ip")); c.print('"'); printIp4(c, inv[i].ip); c.print('"');
    printKey(c, F("name")); printJsonStr(c, inv[i].name);
    printKey(c, F("flags")); c.print(inv[i].flags);
    printKey(c, F("first_min")); c.print((uint16_t)(nowMin - inv[i].firstMin));
    printKey(c, F("last_min")); c.print((uint16_t)(nowMin - inv[i].lastMin)); c.print('}');
  }
  c.print(F("]}"));
}

// ---------------------------------------------------------------- /metrics
static void metric(Print &c, const __FlashStringHelper *name, const char *label, long v) {
  c.print(F("mcon_net_")); c.print(name);
  if (label) { c.print(F("{name=\"")); c.print(label); c.print(F("\"}")); }
  c.print(' '); c.println(v);
}
static void sendMetrics(Print &c) {
  metric(c, F("uptime_seconds"), 0, millis() / 1000UL);
  metric(c, F("free_ram_bytes"), 0, boardFreeRam());
  metric(c, F("vcc_millivolts"), 0, boardVccMv());
  metric(c, F("temp_celsius"), 0, boardTempC(boardTempRaw()));
  metric(c, F("http_requests_total"), 0, requests);
  metric(c, F("events_total"), 0, g_eventCount);
  metric(c, F("flags"), 0, statusFlags());
  metric(c, F("alarm"), 0, alarmState);
  metric(c, F("inventory_frames_total"), 0, invStats.frames);
  metric(c, F("inventory_hosts"), 0, invCount());
  for (uint8_t i = 0; i < HB_MAX; i++) if (hb[i].used) metric(c, F("heartbeat_age_seconds"), hb[i].name, hbAgeS(hb[i]));
  for (uint8_t i = 0; i < PROBE_MAX; i++) if (probes[i].used) {
    metric(c, F("probe_up"), probes[i].name, probes[i].ok);
    metric(c, F("probe_rtt_ms"), probes[i].name, probes[i].rttMs);
  }
}

// ---------------------------------------------------------------- HTTP
static void header(Print &c, const __FlashStringHelper *type, bool ok = true) {
  c.print(F("HTTP/1.1 ")); c.print(ok ? F("200 OK") : F("404 Not Found"));
  c.print(F("\r\nContent-Type: ")); c.print(type); c.print(F("\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"));
}

#if FEAT_WOL
static bool sendWol(const char *mac12) {
  uint8_t m[6];
  for (uint8_t i = 0; i < 6; i++) {
    uint8_t v = 0;
    for (uint8_t k = 0; k < 2; k++) { char ch = mac12[2 * i + k]; uint8_t d = (ch >= '0' && ch <= '9') ? ch - '0' : (ch >= 'a' && ch <= 'f') ? ch - 'a' + 10 : (ch >= 'A' && ch <= 'F') ? ch - 'A' + 10 : 255; if (d == 255) return false; v = (v << 4) | d; }
    m[i] = v;
  }
  if (!skOpen(SK_TMP, SnMR::UDP, NTP_LOCAL_PORT + 1)) return false;
  static const uint8_t bcast[4] = { 255, 255, 255, 255 };
  skSetDest(SK_TMP, bcast, 9);
  uint8_t pkt[102]; memset(pkt, 0xFF, 6); for (uint8_t k = 0; k < 16; k++) memcpy(pkt + 6 + 6 * k, m, 6);
  bool ok = skWrite(SK_TMP, pkt, sizeof(pkt));
  skClose(SK_TMP);
  return ok;
}
#endif

static void handleRequest() {
  char line[48]; uint8_t n = 0;
  uint32_t t0 = millis();
  while (millis() - t0 < 1000) {                            // the request line is all we need
    uint8_t b;
    if (skRxAvail(SK_HTTP) == 0) { uint8_t sr = skStatus(SK_HTTP); if (sr != SnSR::ESTABLISHED) break; continue; }
    skRead(SK_HTTP, &b, 1);
    if (b == '\n') break;
    if (b != '\r' && n < sizeof(line) - 1) line[n++] = b;
  }
  line[n] = 0;
  requests++;
  SockPrint c(SK_HTTP);
  char *path = strchr(line, ' ');
  if (!path) { header(c, F("text/plain"), false); c.flush(); return; }
  path++; char *sp = strchr(path, ' '); if (sp) *sp = 0;
  char *query = strchr(path, '?'); if (query) *query++ = 0;
  Serial.print(F("req ")); Serial.println(path);

  if (strcmp_P(path, PSTR("/status.json")) == 0)      { header(c, F("application/json")); sendStatusJson(c); }
  else if (strcmp_P(path, PSTR("/metrics")) == 0)     { header(c, F("text/plain; version=0.0.4")); sendMetrics(c); }
  else if (strcmp_P(path, PSTR("/events")) == 0)      { if (!storageSendFile(c, "EVENTS.LOG")) { header(c, F("text/plain"), false); c.print(F("no card or no events yet")); } }
  else if (strncmp_P(path, PSTR("/log/"), 5) == 0)    { if (!storageSendFile(c, path + 5)) header(c, F("text/plain"), false); }   // YYYYMMDD.CSV in the root
#if FEAT_WOL
  else if (strncmp_P(line, PSTR("POST"), 4) == 0 && strcmp_P(path, PSTR("/wol")) == 0 && query) {
    char *m = strstr_P(query, PSTR("mac=")); char *t = strstr_P(query, PSTR("t="));
    bool ok = m && t && cfg.wolToken[0] && strncmp(t + 2, cfg.wolToken, strlen(cfg.wolToken)) == 0 && sendWol(m + 4);
    header(c, F("text/plain"), ok); c.print(ok ? F("sent") : F("refused"));
    if (ok) eventLog(F("wol"), m + 4);
  }
#endif
  else if (strcmp_P(path, PSTR("/")) == 0) {
    if (!storageSendFile(c, "INDEX.HTM")) {
      header(c, F("text/html; charset=utf-8"));
      c.print(F("<!doctype html><title>m-con net</title><p>m-con node <b>net</b>, no SD card. Data: <a href=/status.json>/status.json</a> <a href=/metrics>/metrics</a>"));
    }
  }
  else if (!storageSendFile(c, path + 1)) { header(c, F("text/plain"), false); c.print(F("not found")); }
  c.flush();
}

static void httpPoll() {
  uint8_t sr = skStatus(SK_HTTP);
  switch (sr) {
    case SnSR::CLOSED:   if (skOpen(SK_HTTP, SnMR::TCP, HTTP_PORT)) skListen(SK_HTTP); httpSince = millis(); break;
    case SnSR::LISTEN:   httpSince = millis(); break;
    case SnSR::ESTABLISHED:
      if (skRxAvail(SK_HTTP) > 0) { handleRequest(); skDisconnect(SK_HTTP); }
      else if (millis() - httpSince > 3000) skDisconnect(SK_HTTP);     // idle client
      break;
    case SnSR::CLOSE_WAIT: skDisconnect(SK_HTTP); break;
    default:             if (millis() - httpSince > 3000) skClose(SK_HTTP); break;   // stuck in a transient state
  }
}

// ---------------------------------------------------------------- periodic work
static void sample() {
  uint8_t ip[4]; localIp(ip);
  nexusPushStatus(statusFlags(), ip, requests);
  if (!storagePresent() || !clockValid()) return;
  char name[13], line[72];
  uint32_t now = clockNow();
  clockDateFile(name, now);
  // unix,utc,free_ram,vcc_mv,temp_c,hb_down,probe_down,inv_hosts,inv_frames
  ultoa(now, line, 10); strcat(line, ","); clockFormat(line + strlen(line), now); strcat(line, ",");
  utoa(boardFreeRam(), line + strlen(line), 10); strcat(line, ",");
  utoa(boardVccMv(), line + strlen(line), 10); strcat(line, ",");
  itoa(boardTempC(boardTempRaw()), line + strlen(line), 10); strcat(line, ",");
  utoa(hbDownCount(), line + strlen(line), 10); strcat(line, ",");
  utoa(probeDownCount(), line + strlen(line), 10); strcat(line, ",");
  utoa(invCount(), line + strlen(line), 10); strcat(line, ",");
  ultoa(invStats.frames, line + strlen(line), 10);
  storageAppendSample(name, line, F("unix,utc,free_ram,vcc_mv,temp_c,hb_down,probe_down,inv_hosts,inv_frames"));
}

static void alarmPoll() {
#if FEAT_ALARM
  uint8_t s = (hbDownCount() || probeDownCount()) ? 1 : 0;
  if (s != alarmState) {
    alarmState = s;
    eventLog(s ? F("alarm-on") : F("alarm-off"), "");
    if (s && cfg.alarmOn) for (uint16_t i = 0; i < 700; i++) { digitalWrite(PIN_BUZZER, HIGH); delayMicroseconds(280); digitalWrite(PIN_BUZZER, LOW); delayMicroseconds(280); }   // ~1.8 kHz, 0.4 s
  }
  digitalWrite(PIN_ALARM_LED, (alarmState && cfg.alarmOn) ? ((millis() / 500) & 1) : LOW);
#endif
}

// ---------------------------------------------------------------- setup / loop
void setup() {
  Serial.begin(115200);
  Serial.println(F("\nm-con net-monitor"));
  pinMode(PIN_W5100_CS, OUTPUT); digitalWrite(PIN_W5100_CS, HIGH);
  pinMode(PIN_SD_CS, OUTPUT);    digitalWrite(PIN_SD_CS, HIGH);
  pinMode(PIN_ALARM_LED, OUTPUT); pinMode(PIN_BUZZER, OUTPUT);
#if PIN_W5100_SEN >= 0
  pinMode(PIN_W5100_SEN, OUTPUT); digitalWrite(PIN_W5100_SEN, HIGH);
#endif
  SPI.begin();
  nexusBegin();
  Serial.print(F("nexus: ")); Serial.println(nexusOk() ? F("ok") : F("none"));

  memset(&cfg, 0, sizeof(cfg));
  cfg.hbPort = HB_PORT; cfg.hbStaleS = HB_STALE_S; cfg.alarmOn = 1; cfg.tempCal = 324;
  Serial.print(F("sd: "));
  if (storageBegin()) { Serial.println(F("ok")); storageLoadConfig(); } else Serial.println(F("none"));

  Ethernet.init(PIN_W5100_CS);
#if FEAT_DHCP
  if (!cfg.ip[0]) { dhcp = true; netUp = Ethernet.begin(mac, 8000) != 0; }   // capped: a missing LAN must not hang the node
#endif
  if (!dhcp) {
    if (!cfg.ip[0]) { const uint8_t d[4] = { DEFAULT_IP }; memcpy(cfg.ip, d, 4); }
    IPAddress ip(cfg.ip), gw(cfg.gw), dns(cfg.dns), mask(cfg.mask);
    if (!cfg.gw[0]) { gw = ip; gw[3] = 1; }
    if (!cfg.dns[0]) dns = gw;
    if (!cfg.mask[0]) mask = IPAddress(255, 255, 255, 0);
    Ethernet.begin(mac, ip, dns, gw, mask);
    netUp = Ethernet.hardwareStatus() != EthernetNoHardware;
  }
  Serial.print(F("eth: "));
  if (!netUp) Serial.println(F("down (no W5100 or no lease)"));
  else { Serial.print(dhcp ? F("dhcp ") : F("static ")); printIpAddr(Serial, Ethernet.localIP()); Serial.println(); }

  if (netUp) {
    Serial.print(F("inventory: ")); Serial.println(invBegin() ? F("on") : F("off"));
    httpPoll();
    hbBegin();
    bool t = ntpSync(); lastNtp = millis();
    eventLog(t ? F("boot") : F("boot-no-ntp"), "");
    if (t) nexusSetTime(clockNow());
  } else eventLog(F("boot-offline"), "");
  Serial.print(F("ram: ")); Serial.println(boardFreeRam());
  sample();
}

void loop() {
#if FEAT_DHCP
  if (netUp && dhcp) Ethernet.maintain();
#endif
  if (netUp) {
    hbPoll();
    invPoll();
    httpPoll();
    probePoll();
    if (millis() - lastNtp >= NTP_PERIOD_S * 1000UL) { lastNtp = millis(); if (ntpSync()) nexusSetTime(clockNow()); }
  }
  alarmPoll();
  if (millis() - lastSample >= SAMPLE_PERIOD_S * 1000UL) { lastSample = millis(); sample(); }
}
