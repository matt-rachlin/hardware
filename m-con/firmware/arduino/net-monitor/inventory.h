/* Passive LAN inventory: W5100 socket 0 in MACRAW mode receives every broadcast and multicast frame that
 * reaches this switch port. ARP, DHCP and mDNS are decoded into a table of hosts seen.
 * generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>
#include "config.h"

enum { INV_ARP = 1, INV_DHCP = 2, INV_DHCPSRV = 4, INV_MDNS = 8, INV_GW = 16 };

struct InvEntry {
  uint8_t  mac[6];
  uint8_t  ip[4];
  uint16_t firstMin, lastMin;   // minutes since boot
  uint8_t  flags;
  char     name[INV_NAME_LEN];  // DHCP option 12 hostname when seen
};
struct InvStats { uint32_t frames, bytes; uint16_t arp, dhcp, mdns, other, dropped; };

extern InvEntry inv[INV_MAX];
extern InvStats invStats;

bool invBegin();      // opens socket 0 in MACRAW; false if the socket was not free
void invPoll();       // drain received frames
bool invActive();
uint8_t invCount();
