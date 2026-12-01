/* NTP client: one request, sets the clock. generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>
bool ntpSync();                 // blocking up to ~1.5 s; true when the clock was set
extern int32_t g_ntpLastOffsetS;  // how far the clock moved at the last sync
