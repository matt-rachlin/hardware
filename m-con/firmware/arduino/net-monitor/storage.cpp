/* generated_by: claude-fable-5-1 (D-61) */
#include "storage.h"
#include "config.h"
#include "hosts.h"
#include <SD.h>
#include "util.h"
#include "sock.h"

#if FEAT_SD
static bool present = false;

bool storageBegin() { spiOthers(true); present = SD.begin(PIN_SD_CS); spiOthers(false); return present; }
bool storagePresent() { return present; }

// One "key=value" line. Keys: ip gw mask dns ntp hbport stale alarm tempcal wol probe (probe=name a.b.c.d port)
static void applyLine(char *line) {
  char *eq = strchr(line, '=');
  if (!eq || line[0] == '#') return;
  *eq = 0; char *v = eq + 1;
  for (char *q = v; *q; q++) if (*q == '\r' || *q == '\n') { *q = 0; break; }
  if      (strcmp_P(line, PSTR("ip"))     == 0) parseIp(v, cfg.ip);
  else if (strcmp_P(line, PSTR("gw"))     == 0) parseIp(v, cfg.gw);
  else if (strcmp_P(line, PSTR("mask"))   == 0) parseIp(v, cfg.mask);
  else if (strcmp_P(line, PSTR("dns"))    == 0) parseIp(v, cfg.dns);
  else if (strcmp_P(line, PSTR("ntp"))    == 0) parseIp(v, cfg.ntp);
  else if (strcmp_P(line, PSTR("hbport")) == 0) { const char *q = v; cfg.hbPort = parseU16(q); }
  else if (strcmp_P(line, PSTR("stale"))  == 0) { const char *q = v; cfg.hbStaleS = parseU16(q); }
  else if (strcmp_P(line, PSTR("alarm"))  == 0) cfg.alarmOn = (v[0] == '1');
  else if (strcmp_P(line, PSTR("tempcal")) == 0) { const char *q = v; cfg.tempCal = (int16_t)parseU16(q); }
#if FEAT_WOL
  else if (strcmp_P(line, PSTR("wol"))    == 0) { strncpy(cfg.wolToken, v, sizeof(cfg.wolToken) - 1); }
#endif
  else if (strcmp_P(line, PSTR("probe"))  == 0) {
    char *sp = strchr(v, ' '); if (!sp) return; *sp = 0;
    char *ips = sp + 1; char *sp2 = strchr(ips, ' '); if (!sp2) return; *sp2 = 0;
    uint8_t ip[4]; if (!parseIp(ips, ip)) return;
    { const char *q = sp2 + 1; probeAdd(v, ip, parseU16(q)); }
  }
}

void storageLoadConfig() {
  if (!present) return;
  spiOthers(true);
  File f = SD.open("CONFIG.TXT");
  if (!f) { spiOthers(false); return; }
  char line[48]; uint8_t n = 0;
  while (f.available()) {
    char c = f.read();
    if (c == '\n' || n == sizeof(line) - 1) { line[n] = 0; applyLine(line); n = 0; if (c != '\n') while (f.available() && f.read() != '\n') {} }
    else line[n++] = c;
  }
  if (n) { line[n] = 0; applyLine(line); }
  f.close();
  spiOthers(false);
}

void storageAppendEvent(const char *line) {
  if (!present) return;
  spiOthers(true);
  File f = SD.open("EVENTS.LOG", FILE_WRITE);
  if (f) { f.println(line); f.close(); }
  spiOthers(false);
}

void storageAppendSample(const char *name, const char *line, const __FlashStringHelper *header) {
  if (!present) return;
  spiOthers(true);
  File f = SD.open(name, FILE_WRITE);                      // root, 8.3: YYYYMMDD.CSV
  if (f) { if (f.size() == 0) f.println(header); f.println(line); f.close(); }
  spiOthers(false);
}

static const __FlashStringHelper *contentType(const char *path) {
  const char *dot = strrchr(path, '.');
  if (!dot) return F("application/octet-stream");
  if (strcasecmp_P(dot, PSTR(".htm")) == 0) return F("text/html; charset=utf-8");
  if (strcasecmp_P(dot, PSTR(".css")) == 0) return F("text/css");
  if (strcasecmp_P(dot, PSTR(".js"))  == 0) return F("application/javascript");
  if (strcasecmp_P(dot, PSTR(".csv")) == 0) return F("text/csv");
  if (strcasecmp_P(dot, PSTR(".log")) == 0 || strcasecmp_P(dot, PSTR(".txt")) == 0) return F("text/plain; charset=utf-8");
  if (strcasecmp_P(dot, PSTR(".svg")) == 0) return F("image/svg+xml");
  if (strcasecmp_P(dot, PSTR(".png")) == 0) return F("image/png");
  if (strcasecmp_P(dot, PSTR(".ico")) == 0) return F("image/x-icon");
  return F("application/octet-stream");
}

bool storageSendFile(Print &c, const char *path) {
  if (!present) return false;
  spiOthers(true);
  File f = SD.open(path);
  if (!f || f.isDirectory()) { if (f) f.close(); spiOthers(false); return false; }
  uint32_t size = f.size();
  spiOthers(false);
  c.print(F("HTTP/1.1 200 OK\r\nContent-Type: ")); c.print(contentType(path));
  c.print(F("\r\nContent-Length: ")); c.print(size);
  c.print(F("\r\nCache-Control: max-age=60\r\nConnection: close\r\n\r\n"));
  c.flush();
  uint8_t buf[64];
  for (;;) {
    spiOthers(true); int n = f.read(buf, sizeof(buf)); spiOthers(false);
    if (n <= 0) break;
    c.write(buf, n); c.flush();
  }
  spiOthers(true); f.close(); spiOthers(false);
  return true;
}

void storagePrintInfo(Print &p) {
  p.print(F("\"sd\":")); p.print(present ? F("true") : F("false"));
}
#else
bool storageBegin() { return false; }
bool storagePresent() { return false; }
void storageLoadConfig() {}
void storageAppendEvent(const char *) {}
void storageAppendSample(const char *, const char *, const __FlashStringHelper *) {}
bool storageSendFile(Print &, const char *) { return false; }
void storagePrintInfo(Print &p) { p.print(F("\"sd\":false")); }
#endif
