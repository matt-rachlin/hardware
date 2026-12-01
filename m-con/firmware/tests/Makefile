# Host-side tests: `make -C firmware/tests` (or `just test`) builds every test_*.c with the host compiler and runs it.
# Each test names the units it covers in its own rule below.
# generated_by: claude-fable-5-1 (D-61)

CC     ?= cc
CFLAGS ?= -std=gnu11 -O1 -g -Wall -Wextra -Wshadow -Wstrict-prototypes -I.. -I../services

TESTS := $(patsubst %.c,build/%,$(wildcard test_*.c))

.PHONY: all clean

all: $(TESTS)
	@for t in $(TESTS); do echo "== $$t"; ./$$t || exit 1; done

build/test_stk500v1: test_stk500v1.c ../services/stk500v1/stk500v1.c ../services/stk500v1/stk500v1.h
	@mkdir -p build
	$(CC) $(CFLAGS) -o $@ test_stk500v1.c ../services/stk500v1/stk500v1.c

clean:
	rm -rf build
