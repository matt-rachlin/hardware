/* Heartbeat receiver and TCP probes: the watchdog tables. generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>
#include "config.h"

struct HbHost {
  char     name[HB_NAME_LEN];
  char     line[HB_LINE_LEN];
  uint32_t seenMs;        // millis() at the last datagram
  uint8_t  used, down;
};
struct Probe {
  char     name[HB_NAME_LEN];
  uint8_t  ip[4];         // 0.0.0.0 = the default gateway
  uint16_t port, rttMs;
  uint8_t  used, ok, fails;
};

extern HbHost hb[HB_MAX];
extern Probe  probes[PROBE_MAX];

void     hbBegin();
void     hbPoll();                  // read waiting datagrams
uint8_t  hbDownCount();
uint32_t hbAgeS(const HbHost &h);

bool     probeAdd(const char *name, const uint8_t ip[4], uint16_t port);
void     probePoll();               // one target per PROBE_PERIOD_S
uint8_t  probeDownCount();
