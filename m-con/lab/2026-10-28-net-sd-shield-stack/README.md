---
title: net with the SD Card Shield stacked, first try
date: 2026-10-28
generated_by: claude-fable-5-1
---

# net: SD Card Shield V3.1 stacked on the Ethernet shield, unmodified

The owner stacked the Seeed SD Card Shield V3.1 with the prepared card (`MCNET`, site and `CONFIG.TXT`)
on the `net` Uno and the Seeed Ethernet Shield. Bench result on 2026-10-28 (UTC evening), USB serial
`<usb-serial>` on `/dev/ttyACM1`:

- **net-monitor boot (commit `5ebe5a8`):** `sd: none`, `eth: down (no W5100 or no lease)`. Before the SD
  shield went on, the same firmware brought the W5100 up at 192.168.1.250 and synced NTP.
- **Pin-load check (`firmware/arduino/pinload`, INPUT_PULLUP read of D2 to D13):**

  | Pin | Reading | Meaning |
  |---|---|---|
  | D10 | LOW (loaded) | the card CS divider is still on D10, the W5100's select |
  | D11, D13 | LOW (loaded) | MOSI and SCK dividers, as the schematic says |
  | D12 | LOW (loaded) | held low by the W5100 (idle `0` with every select high, with and without pull-up) |
  | D4 | high (free) | nothing is wired to the pin `PIN_SD_CS` expects |
  | D2, D3, D5 to D9 | high (free) | |

- **Conclusion:** neither modification in `docs/runbooks/net-monitor.md` (Hardware) has been made. With the
  card CS on D10, every W5100 register access also selects the card, so the W5100 reads back garbage and
  the firmware reports no chip. After the CS trace moves to D4 the W5100 will come back, but the card will
  still read `0x00` until the W5100 is off MISO (buffer or SEN wire).
- **Board left running net-monitor** (reflashed after the check, 29818 bytes).

No fuses were read or written.
