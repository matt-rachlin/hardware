/* net-monitor configuration: feature flags, pins, limits. Compile-time only; the SD card's CONFIG.TXT
 * (see storage.cpp) sets the run-time values (addresses, probe targets, thresholds).
 * generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <stdint.h>

// ---- features (1 = compiled in). Flash is the constraint; `just net-build` prints the sizes. ----
#ifndef FEAT_SD
#define FEAT_SD        1     // config file, static site, CSV samples, event log on the SD card
#endif
#ifndef FEAT_HEARTBEAT
#define FEAT_HEARTBEAT 1     // UDP heartbeat receiver: hosts push one line a minute
#endif
#ifndef FEAT_PROBES
#define FEAT_PROBES    1     // TCP connect probes of configured host:port targets
#endif
#ifndef FEAT_INVENTORY
#define FEAT_INVENTORY 1     // passive LAN inventory from broadcast frames (W5100 socket 0 in MACRAW)
#endif
#ifndef FEAT_NEXUS
#define FEAT_NEXUS     1     // SPI link to the Mojo nexus on D9 (net_link.v)
#endif
#ifndef FEAT_NTP
#define FEAT_NTP       1     // wall-clock time from an NTP server, hourly
#endif
#ifndef FEAT_ALARM
#define FEAT_ALARM     1     // LED + buzzer when a heartbeat or probe is down
#endif
#ifndef FEAT_DHCP
#define FEAT_DHCP      0     // DHCP fallback when CONFIG.TXT sets no ip= (costs ~4 KB flash; a monitor wants a fixed address anyway)
#endif
#ifndef FEAT_WOL
#define FEAT_WOL       0     // Wake-on-LAN endpoint (a control action; off until decided, see the runbook)
#endif

// ---- pins (Arduino Uno numbering) ----
#define PIN_W5100_CS   10    // Seeed Ethernet Shield V1.1, W5100 chip select (MC-17)
#define PIN_NEXUS_CS    9    // Mojo nexus SPI slave select (net_link.v)
#define PIN_SD_CS       4    // SD card select. The Seeed SD Card Shield V3.x wires it to D10, the W5100's pin; its CS trace
                             // must be cut and run to D4 (reference/vendor-boards/seeed-sd-card-shield-v3/CONTEXT.md)
#define PIN_W5100_SEN  -1    // optional: Uno pin wired to the W5100 SEN net (shield JP1 pad). The W5100 drives MISO even when
                             // deselected (WIZnet SPI app note p.3); pulling SEN low while the SD card or the nexus talks
                             // releases the line. -1 = not wired (then MISO is contended and the SD card may misread)
#define PIN_ALARM_LED   8
#define PIN_BUZZER      5    // tone() output; PWM pin
// D6/D7 stay reserved for the nexus UART (MC-24). D2/D3 free.

// ---- table sizes (SRAM is 2 KB; every entry here is paid for) ----
#define HB_MAX          4    // heartbeat hosts
#define HB_NAME_LEN    12
#define HB_LINE_LEN    36    // "up=33d ld=1.8 m=37 d=44 g=12 ol=ok" is 34
#define PROBE_MAX       4    // TCP probe targets
#define INV_MAX         5    // inventory entries
#define INV_NAME_LEN    8    // DHCP hostname, truncated

// ---- timing defaults (seconds; CONFIG.TXT overrides some) ----
#define HB_STALE_S        180
#define PROBE_PERIOD_S     10   // one target per period, round robin
#define PROBE_TIMEOUT_MS 1500
#define PROBE_FAIL_DOWN     2   // consecutive failures before "down"
#define SAMPLE_PERIOD_S    60   // CSV row and nexus push
#define NTP_PERIOD_S     3600
#define INV_EXPIRE_MIN   1440   // drop an inventory entry not seen for a day

// ---- network defaults ----
#define DEFAULT_IP     192, 168, 1, 250   // used when there is no card and FEAT_DHCP is 0; set ip= in CONFIG.TXT
#define HTTP_PORT        80
#define HB_PORT        9999    // UDP heartbeat / syslog-style line receiver
#define NTP_PORT        123
#define NTP_LOCAL_PORT 8888

// Run-time configuration, filled from defaults then from CONFIG.TXT.
struct Config {
  uint8_t  ip[4], gw[4], mask[4], dns[4], ntp[4];   // all zero = use DHCP / the DHCP values
  uint16_t hbPort;
  uint16_t hbStaleS;
  int16_t  tempCal;        // ADC reading of the temperature channel at 0 C (default 324)
  uint8_t  alarmOn;
#if FEAT_WOL
  char     wolToken[12];
#endif
};
extern Config cfg;
