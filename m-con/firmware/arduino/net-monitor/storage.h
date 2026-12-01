/* SD card: CONFIG.TXT, static files, daily CSV samples under /LOG, EVENTS.LOG. FAT 8.3 names throughout.
 * generated_by: claude-fable-5-1 (D-61) */
#pragma once
#include <Arduino.h>

bool storageBegin();                 // true when a card mounted
bool storagePresent();
void storageLoadConfig();            // parse CONFIG.TXT into cfg and the probe table (defaults first)
void storageAppendEvent(const char *line);
void storageAppendSample(const char *fileName, const char *line, const __FlashStringHelper *header);
bool storageSendFile(Print &c, const char *path);   // HTTP response incl. headers; false if not found
void storagePrintInfo(Print &p);     // card type / size, for status.json
