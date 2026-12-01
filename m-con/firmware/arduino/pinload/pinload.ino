/* generated_by: claude-fable-5-1 (D-61)
 * pinload: which Uno pins carry the SD shield's resistor dividers (1.8k series + 3.3k to GND, about 5.1k).
 * Each pin is set INPUT_PULLUP and read: a loaded pin reads LOW, a free pin reads HIGH. No SPI traffic. */
void setup() {
  Serial.begin(115200);
  const uint8_t pins[] = {2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13};
  Serial.println(F("pinload: INPUT_PULLUP read, LOW = loaded to GND (SD shield divider)"));
  for (uint8_t i = 0; i < sizeof pins; i++) { pinMode(pins[i], INPUT_PULLUP); }
  delay(5);
  for (uint8_t i = 0; i < sizeof pins; i++) {
    Serial.print(F("D")); Serial.print(pins[i]); Serial.print(F(": "));
    Serial.println(digitalRead(pins[i]) ? F("high (free)") : F("LOW (loaded)"));
  }
  // MISO idle level with every chip select high: the W5100 drives D12 even when deselected.
  pinMode(10, OUTPUT); digitalWrite(10, HIGH); pinMode(9, OUTPUT); digitalWrite(9, HIGH); pinMode(4, OUTPUT); digitalWrite(4, HIGH);
  pinMode(12, INPUT); delay(5);
  Serial.print(F("D12 idle, no pull-up, all CS high: ")); Serial.println(digitalRead(12));
  pinMode(12, INPUT_PULLUP); delay(5);
  Serial.print(F("D12 idle, pull-up, all CS high: ")); Serial.println(digitalRead(12));
}
void loop() {}
