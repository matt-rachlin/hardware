/* Event log: one line per state change, to the console and (with FEAT_SD) EVENTS.LOG.
 * generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>
void eventLog(const __FlashStringHelper *kind, const char *detail);
extern uint16_t g_eventCount;
