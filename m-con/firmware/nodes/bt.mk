# Node "bt": an Arduino Uno carrying the Seeed Bluetooth Shield (SPP serial), the wireless gateway (MC-27,
# the Bluetooth sibling of net). Its real firmware is the Arduino sketch firmware/arduino/bt-gateway; this
# make-node builds a bare-C blink for first-light, as net does. Same MCU and board as net, a different Uno.
# generated_by: claude-fable-5-1 (D-61)
MCU ?= atmega328p
# The board's 16 MHz crystal.
F_CPU ?= 16000000UL
BOARD ?= uno
