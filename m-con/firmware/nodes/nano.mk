# Node "nano": the Arduino Nano used as the ISP programmer for node core (apps/nano/isp). A tool, not part of
# the system, but built and loaded the same way as everything else.
# generated_by: claude-fable-5-1 (D-61)
# MCU=atmega168 on the command line or in the environment for a Nano v2 with the smaller chip.
MCU ?= atmega328p
# The board's 16 MHz crystal.
F_CPU ?= 16000000UL
BOARD ?= nano
