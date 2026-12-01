/* net-gateway: networked firmware for m-con node `net` (Arduino Uno).
 *
 * Hardware: Arduino Uno R3 + Seeed Ethernet Shield V1.1 (WIZnet W5100 over SPI, CS D10; MC-17).
 * Job: come up on the LAN by DHCP and serve a status page on port 80 -- the M7 gateway. Timekeeping
 * moved to the Mojo nexus (MC-26), so this node no longer carries an RTC; A4/A5 and D2 are free again,
 * and D6/D7 are reserved for the nexus UART link (MC-24).
 *
 * Arduino C++ + the Ethernet library (MC-13/MC-21), built and flashed with arduino-cli; it lives outside
 * the make tree so `just build-all` ignores it.
 *
 * generated_by: claude-fable-5-1 (D-61)
 */
#include <SPI.h>
#include <Ethernet.h>

static byte mac[] = { 0x02, 0x4D, 0x43, 0x6E, 0x65, 0x74 };   /* locally-administered, "MCnet" */

EthernetServer server(80);
static unsigned long requests = 0;

void setup() {
  Serial.begin(9600);
  while (!Serial) { }
  Serial.println(F("\nm-con net-gateway: starting"));

  if (Ethernet.begin(mac) == 0) {
    Serial.println(F("DHCP failed"));
    if (Ethernet.hardwareStatus() == EthernetNoHardware) Serial.println(F("  no W5100 found"));
    else if (Ethernet.linkStatus() == LinkOFF)           Serial.println(F("  Ethernet link down"));
    for (;;) { delay(1000); }
  }
  server.begin();
  Serial.print(F("DHCP ok  ip="));       Serial.println(Ethernet.localIP());
  Serial.print(F("listening: http://")); Serial.print(Ethernet.localIP()); Serial.println(F("/"));
}

void loop() {
  Ethernet.maintain();

  EthernetClient client = server.available();
  if (!client) { return; }

  char firstline[48]; uint8_t fi = 0; bool inFirst = true, blank = true;
  while (client.connected()) {
    if (client.available()) {
      char c = client.read();
      if (inFirst) { if (c == '\r' || c == '\n') inFirst = false; else if (fi < sizeof(firstline) - 1) firstline[fi++] = c; }
      if (c == '\n' && blank) break;
      if (c == '\n') blank = true; else if (c != '\r') blank = false;
    }
  }
  firstline[fi] = '\0';
  requests++;
  Serial.print(F("req #")); Serial.print(requests); Serial.print(F("  ")); Serial.println(firstline);

  client.println(F("HTTP/1.1 200 OK"));
  client.println(F("Content-Type: text/html; charset=utf-8"));
  client.println(F("Connection: close"));
  client.println();
  client.println(F("<!doctype html><html><head><meta charset=utf-8><title>m-con net</title>"));
  client.println(F("<style>body{font:16px system-ui;margin:2rem;max-width:34rem}code{background:#eee;padding:0 .3em}</style>"));
  client.println(F("</head><body>"));
  client.println(F("<h1>m-con &mdash; node <code>net</code></h1>"));
  client.println(F("<p>Arduino Uno R3 + Ethernet Shield V1.1 (W5100). Network gateway; timekeeping is on the nexus (MC-26).</p>"));
  client.print  (F("<p>IP: <code>"));              client.print(Ethernet.localIP());  client.println(F("</code></p>"));
  client.print  (F("<p>Uptime: <code>"));          client.print(millis() / 1000UL);   client.println(F(" s</code></p>"));
  client.print  (F("<p>Requests served: <code>")); client.print(requests);            client.println(F("</code></p>"));
  client.println(F("</body></html>"));
  delay(1);
  client.stop();
}
