---
title: MPLAB X on NixOS, PICkit 5 recovery, and flashing the Bus Pirate's PIC24
generated_by: claude-opus-4-8 (D-61)
---

# MPLAB X on NixOS, PICkit 5 recovery, and flashing the Bus Pirate's PIC24

Three linked jobs, learned the hard way (MC-41): get Microchip's **MPLAB X IDE** running on NixOS,
use it to **un-brick a PICkit 5**, then use the recovered PICkit to **reflash the Bus Pirate v4's
PIC24FJ256GB106** from the ancient `v6.0-a3` alpha to **Community Firmware v7.0**. The Bus Pirate update
is a two-stage flash: the **bootloader** goes on over ICSP with the PICkit, the **firmware** over USB
with `pirate-loader`.

Everything runs through the flake's **`mplabx-fhs`** environment (MPLAB X is proprietary, not in
nixpkgs, installed impurely to `~/opt/microchip` like ISE at `~/opt/Xilinx`).

## 1. Install MPLAB X into the FHS env

MPLAB X fights NixOS: the installer wants root and writes read-only system paths. The `mplabx-fhs`
env (flake.nix) supplies the runtime libs incl. 32-bit and GTK; the install is done under `fakeroot`
with tmpfs over the paths the installer insists on writing.

```bash
# download the 1.1 GB installer (ww1.microchip.com 403s HEAD but serves GET with a browser UA)
mkdir -p ~/opt/microchip && cd ~/opt/microchip
python3 -c 'import urllib.request as u; r=u.urlopen(u.Request("https://ww1.microchip.com/downloads/aemDocuments/documents/DEV/ProductDocuments/SoftwareTools/MPLABX-v6.30-linux-installer.tar", headers={"User-Agent":"Mozilla/5.0","Referer":"https://www.microchip.com/"})); open("mplabx.tar","wb").write(r.read())'
tar -xf mplabx.tar && chmod +x MPLABX-v6.30-linux-installer.sh

cd ~/projects/m-con
nix run .#mplabx-fhs -- -c "fakeroot ~/opt/microchip/MPLABX-v6.30-linux-installer.sh -- \
  --mode unattended --unattendedmodeui none --installdir ~/opt/microchip/mplabx/v6.30"
```

Two post-install fixes the installer leaves behind:

```bash
# (a) MPLABCOMM (USB hardware-tool comms) installs to a hardcoded /opt and aborts on a /usr/lib symlink.
#     Point it at ~/opt; the symlink still fails but LD_LIBRARY_PATH covers it at run time.
nix run .#mplabx-fhs -- -c "fakeroot ~/opt/microchip/mplabx/v6.30/MPLABCOMM-*-linux-installer.run -- \
  --mode unattended --unattendedmodeui none --installdir ~/opt/microchip/mplabcomm"
# (b) ipecmd/common-vars.sh keeps an unsubstituted ##jdkhome## placeholder -- point it at the bundled JRE.
JRE=~/opt/microchip/mplabx/v6.30/sys/java/zulu8.86.0.25-ca-fx-jre8.0.452-linux_x64/
sed -i "s|##jdkhome##|$JRE|g" ~/opt/microchip/mplabx/v6.30/mplab_platform/bin/common-vars.sh
```

Gotchas, in case the version moves and it breaks again:
- The FHS env (`mplabx-fhs`) mounts tmpfs at `/usr/share/{applications,icons,mime}` so the installer's
  desktop-integration writes succeed; `shared-mime-info`+`hicolor-icon-theme` make those mountpoints
  exist. The `/etc/udev` writes are skipped (we do udev ourselves, below).
- Launch the GUI with `--jdkhome` (the launcher doesn't find the bundled JRE on its own) and
  `LD_LIBRARY_PATH` for MPLABCOMM:
  ```bash
  nix run .#mplabx-fhs -- -c "export DISPLAY=:0 LD_LIBRARY_PATH=~/opt/microchip/mplabcomm/lib; \
    ~/opt/microchip/mplabx/v6.30/mplab_platform/bin/mplab_ide --jdkhome $JRE"
  ```

## 2. The Microchip-tool udev rule

Microchip's debuggers re-enumerate constantly (a per-node `setfacl` can never keep up), and they use
two VIDs: **`03eb`** (the SAM/PKOB4 side, incl. the PICkit's recovery bootloader) and **`04d8`** (the
app side, and the Bus Pirate). Grant both, USB node and tty, on every enumeration. Temporary (gone on
reboot):

```bash
sudo tee /run/udev/rules.d/60-mchp.rules >/dev/null <<'EOF'
SUBSYSTEM=="usb", ATTRS{idVendor}=="03eb", MODE="0666"
SUBSYSTEM=="usb", ATTRS{idVendor}=="04d8", MODE="0666"
SUBSYSTEM=="tty", ATTRS{idVendor}=="03eb", MODE="0666"
SUBSYSTEM=="tty", ATTRS{idVendor}=="04d8", MODE="0666"
EOF
sudo udevadm control --reload-rules && sudo udevadm trigger
```

The permanent form lives in m-sys `hosts/m-admin/default.nix` (`services.udev.extraRules`, MC-41).

## 3. Recover a bricked PICkit 5

A PICkit 5 whose boot firmware is dead comes up in its SAM-BA ROM bootloader: it enumerates as
**`03eb:6124`** with empty product strings (and usually no/odd LED). The only fix is MPLAB X's built-in
recovery (the firmware image lives inside MPLAB X; there is no standalone tool).

1. Plug in the PICkit; confirm `03eb:6124` (`udevadm info -q property -n /dev/ttyACM3 | grep ID_`).
2. Launch MPLAB X (section 1). **Debug ▸ Hardware Tool Emergency Boot Firmware Recovery** → select the
   PICkit 5 → run it. (The udev rule must be in place or the GUI reports access-denied.)
3. **Power-cycle the PICkit** (unplug/replug). It should now enumerate as **`04d8:9035`, "MPLAB PICkit
   5"** with a real serial -- recovered.

## 4. Flash the Bus Pirate v4 (PIC24FJ256GB106)

Two stages. Files are in `reference/firmware/buspirate/` (bootloader + v7.0 firmware + `pirate-loader.c`).
Build the loader once: `gcc -O2 -o pirate-loader reference/firmware/buspirate/pirate-loader.c`.

### Stage 1 -- bootloader over ICSP (PICkit)

Wire the PICkit to the BP's **1×5 ICSP header** by *signal name*, 5 jumper wires (NOT the PICkit's 8-pin
connector straight on -- pins 6-8 overhang the 5-pin header and short against the board):

| PICkit pin | signal | → BP ICSP |
|---|---|---|
| 1 (▲) | MCLR | MCLR |
| 2 | VDD | **the 3.3 V pin** (next to MCLR -- this powers the board; getting it wrong gives "device ID 0x0") |
| 3 | GND | GND |
| 4 | PGD | PGD |
| 5 | PGC | PGC |

**Unplug the BP from USB** and let the PICkit power it (`-W3.3`) -- one supply, no contention (with the
BP also on USB the 3.3 V rail browns out). No PGC↔PGD jumper for this step.

```bash
IPE=~/opt/microchip/mplabx/v6.30/mplab_platform/mplab_ipe
nix run .#mplabx-fhs -- -c "cd $IPE && ./ipecmd.sh -TPPK5 -P24FJ256GB106 \
  -F ~/projects/m-con/reference/firmware/buspirate/bp4-bootloader.hex -M -OL -W3.3"
# success: "Target device PIC24FJ256GB106 found ... Program Succeeded"
```

### Stage 2 -- firmware over USB (pirate-loader)

Remove the PICkit. With only a bootloader and no firmware, the BP won't sit in loader mode on its own,
so hold it there: **jumper PGC↔PGD** on the ICSP header, then plug the BP into USB. It enumerates as
**`04d8:faff` "CDC Test"** (the bootloader). Then:

```bash
dev=$(for t in /dev/ttyACM*; do udevadm info -q property -n "$t" | grep -q 'ID_VENDOR_ID=04d8' && \
  ! udevadm info -q property -n "$t" | grep -q 'ID_MODEL_ID=9036' && echo "$t"; done | head -1)
./pirate-loader --dev="$dev" --hex=reference/firmware/buspirate/bp4.0-fw-7.0.hex
# success: "Firmware updated successfully! :)"  (the bootloader's own region shows "SKIPPED" -- correct)
```

**Remove the PGC↔PGD jumper, replug the BP.** Confirm:

```bash
scripts/bp info     # Bus Pirate v4 / Community Firmware v7.0 ; USB name is now "Bus_Pirate_V4"
```

v7.0 is the latest stable (the v8.0 tag is an older pre-release). To go newer you would reflash the
matched v8.0 bootloader+firmware pair the same way.
