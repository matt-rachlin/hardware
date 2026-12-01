/* SPI link to the Mojo nexus (fpga/rtl/net_link.v), second slave on the shield bus, select on D9.
 * Register map (net_link v2): 0x00 ID 'N'; 0x01 FLAGS, 0x02..05 IP, 0x06..07 requests (written by net);
 * 0x10..0x17 nexus RTC sec/min/hour/date/month/year/status/temp (read-only, from the FPGA);
 * 0x20..0x25 set time sec/min/hour/date/month/year (binary, UTC), 0x26 write 1 = set now (written by net
 * after each good NTP sync; the FPGA loads its DS3231).
 * generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>

struct NexusRtc { uint8_t sec, min, hour, date, month, year, status; int8_t tempC; };

void nexusBegin();
bool nexusOk();                      // ID register answered 'N' at the last check
void nexusPushStatus(uint8_t flags, const uint8_t ip[4], uint16_t requests);
bool nexusReadRtc(NexusRtc &r);      // false when the link is down
void nexusSetTime(uint32_t unixNow);
