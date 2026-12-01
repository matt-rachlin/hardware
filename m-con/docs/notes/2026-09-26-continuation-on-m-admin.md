---
title: Continuation on m-admin: the checkout, the toolchain, the serial rule
date: 2026-09-26
generated_by: claude-fable-5-1
---

# 2026-09-26 continuation on m-admin

The kickoff session ran on m-desk and ended by pushing this repository so the work could move to m-admin, where
the family keeps bench hardware. This note records what happened when it arrived. Nothing has been flashed yet.

## Done
- Cloned to `~/projects/m-con` on m-admin from `matt-rachlin/m-con`. `gh repo clone` failed: it uses SSH and `ops`
  has no GitHub key. The clone went over HTTPS with `gh` as git's credential helper, and that helper is set in this
  checkout's config (`credential.helper = !gh auth git-credential`), so pulls and pushes from here work without a key.
- The devShell instantiates from the binary cache: avr-gcc 15.3.0, avr-libc 2.2.1, avrdude 8.1, just 1.51.0, picocom,
  arduino-cli 1.4.1. direnv is on m-admin, so `direnv allow` once in the checkout is enough.
- `just check` passes on m-admin with the same sizes the kickoff recorded, so the build is reproducible across the
  two machines:

| Target | Size |
|---|---|
| core `blink` (ATmega2561) | 574 bytes text |
| nano `isp` (ATmega328P) | 3472 bytes text, 282 bytes bss |
| net `blink` (ATmega328P) | 468 bytes text |
| host test `test_stk500v1` | 53 checks, 0 failures |
| `shellcheck tools/*.sh` | clean |

- The Nano is on m-admin at `/dev/ttyUSB0`, by-id `usb-FTDI_FT232R_USB_UART_AQ01L2PI-if00-port0`, so `.envrc` is
  right here unchanged. It sits at USB path `1-3.1.1.2`, three hubs deep, on the same tree as the Siglent bench
  instruments. `ops` carries the groups `users` and `wheel` only, and the seat session is active (Wayland, seat0),
  which is what `uaccess` needs.
- The serial-access rule from `docs/runbooks/programming.md` section 1 is prepared in m-sys as **D-199** (spec 1.43):
  the one rule matched on the FTDI ids and the chip serial, in `hosts/m-admin/default.nix` next to the Mojo rule,
  covered by `bench-udev-retrigger`. m-sys's `just check` passes and `just build m-admin` realizes the new toplevel
  with the rule in it. Not deployed: the owner deploys m-admin.

## Next
1. Owner, from the m-sys checkout on m-admin: `just deploy m-admin` (or `sudo nixos-rebuild switch --flake .#m-admin`),
   then `ls -l /dev/nano /dev/ttyUSB0` for the symlink and the `+` on the permissions. `bench-udev-retrigger`
   re-applies the rules on a rule change, so a replug is the fallback, not the first step.
2. `just probe nano`, at 57600 first and then `NANO_BAUD=115200`, to learn the chip and bootloader; record them in
   `inventory/parts.csv` and, if the baud differs, in `.envrc`.
3. `just flash nano isp`; wire per `docs/runbooks/nano-as-isp.md` section 3 with SCK and MOSI shifted to 3.3 V
   (MC-14); fit the 10 uF reset capacitor; `just probe core` for signature 0x1e9802. That closes M1.

generated_by: claude-fable-5-1
