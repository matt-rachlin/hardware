---
title: m-con message protocol
status: proposal, v0, MC-12
generated_by: claude-fable-5-1
---

# m-con message protocol

One framing and one message vocabulary for every link between nodes, so that a node written later (a CPLD behind a small MCU, an FPGA with a soft core) joins by speaking the same bytes.

## Goals
Small enough for a 2 KB SRAM node (the Uno). Resynchronises after noise or a reset. Detects corruption. Carries source and destination so a multi-drop bus works later. Simple to implement in C in an afternoon and to decode by eye from a logic analyser capture.

## Framing (proposal)
Bytes on the wire: a COBS-encoded frame terminated by a single 0x00. COBS removes every zero from the payload, so 0x00 is always a frame boundary and a receiver resynchronises at the next zero.

Inside the frame, before encoding:

| Field | Size | Meaning |
|---|---|---|
| `dst` | 1 | destination node id; 0xFF broadcast |
| `src` | 1 | source node id |
| `seq` | 1 | sequence number per source, for acknowledgements and duplicate detection |
| `type` | 1 | message type (table below) |
| `len` | 1 | payload length, 0 to 64 |
| `payload` | `len` | message-specific |
| `crc` | 2 | CRC-16/CCITT-FALSE over everything above, big-endian |

Maximum frame: 71 bytes before encoding, 73 on the wire. Node ids: `core` 0x01, `net` 0x02, others assigned in `docs/decisions.md`.

## Message types (first set)

| Type | Name | Direction | Payload |
|---|---|---|---|
| 0x01 | PING | any | none; answered by PONG with the same seq |
| 0x02 | PONG | any | none |
| 0x03 | ACK | any | seq acknowledged |
| 0x04 | NAK | any | seq, reason |
| 0x10 | TIME_GET | to core | none; answered by TIME |
| 0x11 | TIME | from core, or to core to set it | unix time, 4 bytes; flags |
| 0x20 | EVENT | any | event id, 1 byte; data |
| 0x21 | LOG | to core or to net | level, 1 byte; text |
| 0x30 | NET_RX | net to core | bytes that arrived from the network, with a channel id |
| 0x31 | NET_TX | core to net | bytes to send to the network, with a channel id |
| 0x40 | STATUS_GET | any | none |
| 0x41 | STATUS | any | node-specific |

Open: whether `net` forwards raw network payloads (NET_RX/NET_TX, dumb gateway) or parses them into EVENT and command messages (smart gateway). Raw first is the simplest and keeps `net` generic.

## Implementation plan
`firmware/services/protocol/`: `cobs.c` (encode and decode), `crc16.c`, `frame.c` (build, parse, a byte-at-a-time receiver state machine that a UART interrupt feeds), `messages.h` (ids and structs). Host tests in `firmware/tests/` for cobs, crc and the parser before any hardware.

generated_by: claude-fable-5-1
