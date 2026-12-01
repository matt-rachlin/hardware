#!/usr/bin/env bash
# Run avrdude with the settings for one node. Usage: tools/pgm.sh <node> [avrdude args...]
#   core  ATmega2561 over ISP. Environment:
#           CORE_PROGRAMMER  arduino_as_isp (default: the Nano running firmware/apps/nano/isp)
#                            avrisp | avrispv2 (the old serial AVRISP, by firmware version)
#           CORE_PORT        serial device of the programmer (default /dev/ttyUSB0)
#           CORE_BAUD        default 19200 for arduino_as_isp, 115200 otherwise
#           CORE_BITCLOCK    ISP clock period in us; only for the AVRISP (default 8). The Arduino firmware's
#                            SCK is fixed at 125 kHz and avrdude ignores -B for it.
#   nano  The Arduino Nano through its own bootloader. Environment:
#           NANO_PORT  default /dev/ttyUSB0   NANO_BAUD  57600 (the older Nano loader); 115200 for a 2018+ Nano with optiboot
#           NANO_PART  m328p (default) or m168 for a Nano v2
#   net   The Arduino Uno (Ethernet + Bluetooth) through its own bootloader. Environment:
#           NET_PORT   default /dev/ttyACM0   NET_BAUD   115200 (optiboot)   NET_PART  m328p
#   bt    The Bluetooth-gateway Arduino Uno through its bootloader. Environment:
#           BT_PORT    default /dev/ttyACM1   BT_BAUD    115200               BT_PART   m328p
# generated_by: claude-fable-5-1 (D-61)
set -euo pipefail

node="${1:?usage: tools/pgm.sh <core|net> [avrdude args...]}"
shift

case "$node" in
  core)
    pgm="${CORE_PROGRAMMER:-arduino_as_isp}"
    case "$pgm" in
      arduino_as_isp) baud="${CORE_BAUD:-19200}";  bitclock="${CORE_BITCLOCK:-}" ;;
      *)              baud="${CORE_BAUD:-115200}"; bitclock="${CORE_BITCLOCK:-8}" ;;
    esac
    # shellcheck disable=SC2086
    exec avrdude -p m2561 -c "$pgm" -P "${CORE_PORT:-/dev/ttyUSB0}" -b "$baud" ${bitclock:+-B "$bitclock"} "$@"
    ;;
  nano)
    # -D: no chip erase; the bootloader erases pages as it writes (what the Arduino IDE does)
    exec avrdude -p "${NANO_PART:-m328p}" -c arduino -P "${NANO_PORT:-/dev/ttyUSB0}" -b "${NANO_BAUD:-57600}" -D "$@"
    ;;
  net)
    exec avrdude -p "${NET_PART:-m328p}" -c arduino -P "${NET_PORT:-/dev/ttyACM0}" -b "${NET_BAUD:-115200}" -D "$@"
    ;;
  bt)
    exec avrdude -p "${BT_PART:-m328p}" -c arduino -P "${BT_PORT:-/dev/ttyACM1}" -b "${BT_BAUD:-115200}" -D "$@"
    ;;
  *)
    echo "unknown node: $node (known: core, nano, net, bt)" >&2
    exit 2
    ;;
esac
