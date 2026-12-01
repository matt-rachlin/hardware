/* bt-gateway: Bluetooth firmware for m-con node `bt` (Arduino Uno). The wireless sibling of net-gateway.
 *
 * Hardware: Arduino Uno R3 + Seeed Bluetooth Shield (BoluTek SPP module, moved here from `net` after MC-23).
 * Job: be a discoverable Bluetooth serial gateway -- a phone or PC pairs over SPP and gets an m-con status
 * reply for any line it sends, the Bluetooth analog of net-gateway serving a status page over Ethernet.
 * Node id 0x03 on the m-con protocol (MC-27); the nexus link is reserved, not yet bridged (as on net).
 *
 * The Seeed module is NOT discoverable out of the box: it must be put in slave mode and made inquirable
 * with the vendor AT sequence (+STWMOD=0 ... +INQ=1), from the demo Slave_led.ino. Without it the module
 * sits ready-but-hidden and emits +BTSTATE status lines. This sketch runs that init at startup (MC-27).
 *
 * Wiring (Seeed BT shield jumpers, MC-27): module TX -> Arduino D2 (RX), module RX -> Arduino D3 (TX), a
 * software serial at the module's default 38400 8N1; status line PIO1 -> A1. D6/D7 stay reserved for the
 * nexus UART link (MC-24). D0/D1 stay the USB console. It pairs as "SeeedBTSlave", PIN 0000.
 *
 * Arduino C++ (MC-13/MC-21) built with arduino-cli; lives outside the make tree so `just build-all`
 * ignores it. Build: `just ino-build bt-gateway`  Flash: `just ino-flash bt-gateway <bt Uno port>`.
 *
 * generated_by: claude-fable-5-1 (D-61)
 */
#include <SoftwareSerial.h>

static const uint8_t BT_RX = 2;     /* module TX -> here */
static const uint8_t BT_TX = 3;     /* -> module RX */
static const uint8_t BT_STATE = A1; /* PIO1: HIGH while a link is up */

SoftwareSerial bt(BT_RX, BT_TX);

static unsigned long requests = 0;
static char line[64];
static uint8_t li = 0;
static bool wasConnected = false;

static void sendStatus(Print &out) {
  out.print(F("m-con -- node bt (Bluetooth gateway)\r\n"));
  out.print(F("Seeed BT shield, SPP; node id 0x03\r\n"));
  out.print(F("uptime: "));   out.print(millis() / 1000UL); out.print(F(" s\r\n"));
  out.print(F("requests: ")); out.print(requests);          out.print(F("\r\n"));
}

/* Echo whatever the module has said back to the USB console, so its AT responses are visible. */
static void drainBt() {
  while (bt.available()) { Serial.write(bt.read()); }
}

/* Seeed BT shield (BoluTek) slave setup, from the vendor demo Slave_led.ino: slave mode, a name, permit a
 * paired device to connect, no auto-reconnect, then make it inquirable. Only after +INQ=1 is the module
 * discoverable (its LEDs then blink alternately). */
static void setupBluetooth() {
  Serial.println(F("BT: configuring discoverable slave 'SeeedBTSlave' (PIN 0000)"));
  bt.print(F("\r\n+STWMOD=0\r\n"));           /* slave mode */
  bt.print(F("\r\n+STNA=SeeedBTSlave\r\n"));  /* device name */
  bt.print(F("\r\n+STOAUT=1\r\n"));           /* permit a paired device to connect */
  bt.print(F("\r\n+STAUTO=0\r\n"));           /* no auto-reconnect */
  delay(2000);
  drainBt();
  bt.print(F("\r\n+INQ=1\r\n"));              /* make inquirable / discoverable */
  delay(2000);
  drainBt();
  Serial.println(F("BT: inquirable -- 'SeeedBTSlave' should now be discoverable"));
}

void setup() {
  pinMode(BT_STATE, INPUT);
  Serial.begin(9600);
  while (!Serial) { }
  Serial.println(F("\nm-con bt-gateway: starting"));

  bt.begin(38400);   /* Seeed BT shield default: 38400 8N1 */
  setupBluetooth();
  Serial.println(F("nexus link on D6/D7 reserved (MC-24), not yet bridged"));
}

void loop() {
  /* Log the link coming up/down via PIO1, and greet on connect. */
  bool connected = digitalRead(BT_STATE);
  if (connected && !wasConnected) {
    Serial.println(F("BT link up"));
    bt.print(F("m-con bt-gateway: hello\r\n"));
    sendStatus(bt);
  } else if (!connected && wasConnected) {
    Serial.println(F("BT link down"));
  }
  wasConnected = connected;

  /* A complete line from Bluetooth: a real request gets the status block; the module's own +BTSTATE / +...
   * status lines are logged, not answered. Bytes mirror to the USB console for visibility. */
  while (bt.available()) {
    char c = bt.read();
    Serial.write(c);
    if (c == '\n' || c == '\r') {
      if (li > 0) {
        line[li] = '\0';
        if (line[0] == '+') {
          Serial.print(F("\nbt status: ")); Serial.println(line);
        } else {
          requests++;
          Serial.print(F("\nbt req #")); Serial.print(requests);
          Serial.print(F("  "));         Serial.println(line);
          sendStatus(bt);
        }
        li = 0;
      }
    } else if (li < sizeof(line) - 1) {
      line[li++] = c;
    }
  }

  /* Anything typed on the USB console goes out over Bluetooth -- handy for testing from the PC. */
  while (Serial.available()) {
    bt.write(Serial.read());
  }
}
