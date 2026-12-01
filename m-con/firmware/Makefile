# m-con firmware build. Every node is an AVR for now, so one Makefile builds them all:
#   make NODE=core APP=blink        (here)          just build core blink        (from the repository root)
# make only compiles and links; flashing, fuses and consoles are just recipes (../justfile).
# generated_by: claude-fable-5-1 (D-61)
#
# NODE   which controller. nodes/<node>.mk sets MCU, F_CPU and the default BOARD.     (default: core)
# APP    application directory under apps/<node>/                                     (default: blink)
# BOARD  board header under boards/, without the .h                                   (default: from the node file)
# F_CPU  CPU clock in Hz, from the node file. Change it only together with the clock fuses (MC-07).
#
# An app that needs drivers or services lists them in apps/<node>/<app>/app.mk:
#   EXTRA_SRCS += drivers/ds3231.c services/protocol/frame.c

NODE ?= core
APP  ?= blink
include nodes/$(NODE).mk

CC      = avr-gcc
OBJCOPY = avr-objcopy
OBJDUMP = avr-objdump
SIZE    = avr-size

APPDIR  = apps/$(NODE)/$(APP)
BUILD   = build/$(NODE)/$(APP)
TARGET  = $(BUILD)/$(APP)

-include $(APPDIR)/app.mk
SRCS    = $(wildcard $(APPDIR)/*.c) $(wildcard platform/*.c) $(EXTRA_SRCS)
OBJS    = $(addprefix $(BUILD)/,$(SRCS:.c=.o))
DEPS    = $(OBJS:.o=.d)

CPPFLAGS = -DF_CPU=$(F_CPU) -DBOARD_H='"$(BOARD).h"' -I. -Iboards -Iplatform -Idrivers -Iservices -I$(APPDIR)
CFLAGS   = -mmcu=$(MCU) -std=gnu11 -Os -g \
           -Wall -Wextra -Wstrict-prototypes -Wundef -Wshadow \
           -funsigned-char -funsigned-bitfields -fshort-enums -fno-common \
           -ffunction-sections -fdata-sections -MMD -MP
# --no-warn-search-mismatch: the nixpkgs gcc wrapper lists every avr-libc multilib directory, and ld would
# otherwise report each library it skips before finding the right one for the MCU's architecture.
LDFLAGS  = -mmcu=$(MCU) -Wl,--gc-sections -Wl,--no-warn-search-mismatch -Wl,-Map=$(TARGET).map,--cref

.PHONY: all hex eep lst size clean

all: hex size

hex: $(TARGET).hex
eep: $(TARGET).eep
lst: $(TARGET).lst

$(BUILD)/%.o: %.c
	@mkdir -p $(dir $@)
	$(CC) $(CPPFLAGS) $(CFLAGS) -c -o $@ $<

$(TARGET).elf: $(OBJS)
	$(CC) $(LDFLAGS) -o $@ $^

$(TARGET).hex: $(TARGET).elf
	$(OBJCOPY) -O ihex -R .eeprom -R .fuse -R .lock -R .signature $< $@

# EEPROM image. objcopy exits non-zero when the app has no .eeprom section, hence the leading dash.
$(TARGET).eep: $(TARGET).elf
	-$(OBJCOPY) -O ihex -j .eeprom --set-section-flags=.eeprom=alloc,load --no-change-warnings --change-section-lma .eeprom=0 $< $@

$(TARGET).lst: $(TARGET).elf
	$(OBJDUMP) -h -S $< > $@

size: $(TARGET).elf
	$(SIZE) $<

clean:
	rm -rf build

-include $(DEPS)
