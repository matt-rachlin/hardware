# Node "core": the ATmega2561 board. Display, storage, RTC and scheduler, physical UI, hub of the message links.
# generated_by: claude-fable-5-1 (D-61)
MCU = atmega2561
# Factory fuses give 1 MHz (MC-07); becomes 8000000UL once the clock fuses are set (3.3 V board, MC-14: 8 MHz at most).
F_CPU ?= 1000000UL
BOARD ?= core-dev
