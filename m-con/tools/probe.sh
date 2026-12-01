#!/usr/bin/env bash
# Work out which STK500 protocol the old Atmel AVRISP speaks by trying avrdude programmer ids in turn.
# Usage: tools/probe.sh [port] [baud]      defaults: /dev/ttyUSB0 115200
# Environment: PART (default m2561), BITCLOCK (default 8), PROGRAMMERS (default "avrisp avrispv2")
# generated_by: claude-fable-5-1 (D-61)
set -euo pipefail

port="${1:-/dev/ttyUSB0}"
baud="${2:-115200}"
part="${PART:-m2561}"
bitclock="${BITCLOCK:-8}"
programmers="${PROGRAMMERS:-avrisp avrispv2}"

if [ ! -e "$port" ]; then
  echo "no such port: $port" >&2
  exit 2
fi
if [ ! -r "$port" ] || [ ! -w "$port" ]; then
  echo "cannot open $port: it belongs to group '$(stat -c %G "$port")' and this user is not in it." >&2
  echo "NixOS: users.users.<name>.extraGroups = [ \"dialout\" ]; then rebuild and log in again (docs/runbooks/programming.md)." >&2
  exit 3
fi

for pgm in $programmers; do
  echo "== trying -c $pgm on $port at $baud baud, bitclock ${bitclock} us =="
  out="$(avrdude -p "$part" -c "$pgm" -P "$port" -b "$baud" -B "$bitclock" -n 2>&1 || true)"
  printf '%s\n' "$out"
  if grep -qi "device signature" <<<"$out"; then
    echo
    echo "RESULT: the programmer answers as '$pgm'. Export CORE_PROGRAMMER=$pgm (for example in .envrc) and use the just recipes."
    grep -i "device signature" <<<"$out" | head -1
    exit 0
  fi
done

echo
echo "RESULT: no answer with any of: $programmers." >&2
echo "Check: the serial adapter carries true RS-232 levels, the target is powered (the AVRISP takes its power from the target), the ISP header is wired to PB1 SCK, PB2 MOSI, PB3 MISO, RESET, VCC, GND." >&2
exit 1
