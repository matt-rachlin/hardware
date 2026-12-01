# m-con toolchain. Enter with `direnv allow` (once) or `nix develop`.
# generated_by: claude-fable-5-1 (D-61); ise-fhs added by claude-opus-4-8 (D-61)
{
  description = "m-con: a microcontroller platform built around the ATmega2561";

  # Current stable, like the rest of the ~/projects family (m-sys D-62). flake.lock pins the exact revision.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAll = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      pkgsX = nixpkgs.legacyPackages.x86_64-linux;

      # Xilinx ISE 14.7 FHS environment, for building Spartan-6 bitstreams for the Mojo nexus node.
      # ISE is a 2013 non-redistributable binary and is NOT packaged here: it is installed impurely
      # to ~/opt/Xilinx (~18 GB) once, per docs/runbooks/ise-install.md (m-sys D-152, D-206). This
      # env only supplies the runtime libraries its binaries need, enumerated from their DT_NEEDED:
      #   - libuuid.so.1: the engines (xst/map/par/bitgen) dlopen through it; without it they no-op.
      #   - ncurses5 (libncurses.so.5 via the abi5-compat shim), which ldconfig never caches by that
      #     SONAME, so LD_LIBRARY_PATH must include the system lib dir (set in `profile`).
      # `nix run .#ise-fhs -- -c '<cmd>'` runs a command inside it; `just fpga-bitstream` uses it.
      # generated_by: claude-opus-4-8 (D-61)
      ise-fhs = pkgsX.buildFHSEnv {
        name = "ise-fhs";
        targetPkgs = p: (with p; [
          glibc gcc-unwrapped.lib zlib
          libuuid
          ncurses5
          glib
          fontconfig freetype expat libxml2 libGL
          coreutils bashInteractive which procps gnugrep gnused gawk findutils
          dejavu_fonts
        ]) ++ (with p.xorg; [
          libX11 libXmu libXt libXext libXi libXrender libXft libXpm
          libSM libICE libXtst libXrandr libXcursor libXau libXdmcp
        ]);
        multiPkgs = p: (with p; [ glibc zlib ncurses5 ]);
        runScript = "bash";
        profile = ''
          # ISE binaries link libncurses.so.5 (SONAME libncursesw.so.5 via abi5-compat), which
          # ldconfig never caches under that name, and their RPATH points only at /usr/X11R6; put
          # the FHS system lib dir on the search path so those transitive loads resolve.
          export LD_LIBRARY_PATH="/usr/lib64:/usr/lib''${LD_LIBRARY_PATH:+:''${LD_LIBRARY_PATH}}"
        '';
      };

      # MPLAB X IDE 6.30 FHS environment, for Microchip's proprietary IDE/IPE -- and the reason it is
      # here now: the PICkit 5 "Emergency Boot Firmware Recovery" (it came up in its 03eb:6124 SAM/PKOB4
      # ROM bootloader, firmware not running). MPLAB X is not in nixpkgs and is non-redistributable; its
      # installer is run once into ~/opt/microchip (docs/runbooks/mplabx-pickit.md). This env supplies
      # the runtime libraries the IDE + the USB hardware-tool stack need (incl. 32-bit for the installer
      # and some tool components). generated_by: claude-opus-4-8 (D-61)
      mplabx-fhs = pkgsX.buildFHSEnv {
        name = "mplabx-fhs";
        targetPkgs = p: (with p; [
          glibc gcc-unwrapped.lib zlib ncurses5 ncurses expat
          libusb1                       # PICkit / hardware-tool USB
          fontconfig freetype libGL glib gtk3 nss nspr cairo pango gdk-pixbuf atk
          shared-mime-info hicolor-icon-theme   # so /usr/share/{mime,icons} exist as tmpfs mountpoints
          fakeroot                      # the installer insists on uid 0; userspace install into ~/opt
          coreutils bashInteractive which procps gnugrep gnused gawk findutils gnutar gzip
          dejavu_fonts
        ]) ++ (with p.xorg; [
          libX11 libXmu libXt libXext libXi libXrender libXft libXpm
          libXtst libXrandr libXcursor libXau libXdmcp libSM libICE
        ]);
        multiPkgs = p: (with p; [ glibc zlib ncurses5 gcc-unwrapped.lib expat ])
                       ++ (with p.xorg; [ libX11 libXext ]);
        runScript = "bash";
        # The installer insists on writing desktop/udev integration into read-only system paths
        # (/usr/share/applications, ...) and aborts when it cannot. Give it throwaway tmpfs mounts
        # there so it completes; the IDE itself installs to --installdir (~/opt), which is what we run.
        extraBwrapArgs = [
          "--tmpfs" "/usr/share/applications"
          "--tmpfs" "/usr/share/icons"
          "--tmpfs" "/usr/share/mime"
        ];
      };
    in
    {
      devShells = forAll (pkgs:
        let
          avr = pkgs.pkgsCross.avr;
        in
        {
          # Firmware and programming. Everything `just` and the firmware Makefile need.
          default = pkgs.mkShell {
            packages = [
              avr.buildPackages.gcc      # avr-gcc, wrapped so it finds avr-libc (an AVR-side package, so it is not listed here)
              avr.buildPackages.binutils # avr-objcopy, avr-objdump, avr-size
              pkgs.avrdude               # talks to the AVRISP, or to an Uno running ArduinoISP
              pkgs.gnumake
              pkgs.just
              pkgs.picocom               # serial console: picocom -b 9600 /dev/ttyUSBn
              (pkgs.python3.withPackages (ps: with ps; [ schemdraw ]))  # + schemdraw: code-drawn wiring diagrams (just hw-diagram)
              pkgs.shellcheck
              pkgs.arduino-cli           # only needed to turn the Arduino Uno into an ISP (see docs/runbooks/uno-as-isp.md)
            ];
            shellHook = ''
              export AVR_LIBC=${avr.buildPackages.gcc.libc}   # headers worth reading: $AVR_LIBC/avr/include
              export ARDUINO_DIRECTORIES_DATA="$PWD/.arduino15"   # keep arduino-cli's downloads inside the repo (gitignored)
              echo "m-con: $(avr-gcc --version | head -1), avr-libc ${avr.buildPackages.gcc.libc.version}, avrdude ${pkgs.avrdude.version}"
            '';
          };

          # Board design. KiCad is large, so it lives in its own shell: `nix develop .#kicad`.
          # kicad brings the GUI *and* kicad-cli (headless ERC + SVG/PDF plot); atopile authors
          # boards as code (`.ato`) and compiles them to a KiCad netlist/PCB (MC-39).
          kicad = pkgs.mkShell {
            packages = [ pkgs.kicad pkgs.atopile ];
          };

          # FPGA RTL for the Mojo nexus node: simulate and lint here (`nix develop .#fpga`). The
          # bitstream itself is built with Xilinx ISE through `.#ise-fhs` (`just fpga-bitstream`),
          # since Spartan-6 place-and-route is ISE-only (m-sys D-152); this shell is the open flow.
          fpga = pkgs.mkShell {
            packages = [
              pkgs.iverilog    # Icarus: compile + run the self-checking testbenches
              pkgs.yosys       # synthesis / elaboration lint (catches non-synthesisable RTL)
              pkgs.verilator   # lint --lint-only, and cycle-accurate C++ sim when wanted
              pkgs.just
            ];
            shellHook = ''echo "m-con fpga: $(iverilog -V 2>/dev/null | head -1), $(yosys -V 2>/dev/null)"'';
          };

          # Bus Pirate v4 as the bench programmer/analyzer (`nix develop .#buspirate`). The `bp`
          # dispatcher (scripts/bp) fronts all of these; see docs/runbooks/buspirate.md. The board is
          # a CDC-ACM node whose ACL resets on replug, so `bp grant` (sudo setfacl) is kept close.
          buspirate = pkgs.mkShell {
            packages = [
              pkgs.flashrom      # SPI flash / EEPROM over the BP ("bp spi-*")
              pkgs.avrdude       # AVR MCUs: avrdude -c buspirate ("bp avr")
              pkgs.openocd       # JTAG (BP v3-only fw) / SWD ("bp jtag")
              pkgs.picocom       # the interactive BP terminal ("bp term")
              pkgs.sigrok-cli    # logic-analyzer capture (SUMP mode, experimental)
              (pkgs.python3.withPackages (ps: with ps; [ pyserial ]))
              pkgs.acl           # setfacl, for `bp grant`
              pkgs.just
            ];
            shellHook = ''
              export PATH="$PWD/scripts:$PATH"      # so `bp`, `cpld-prog` are on PATH
              if [[ $- == *i* ]]; then              # banner only for an interactive shell, not `-c` / bp re-exec
                dev=$(bp device 2>/dev/null | awk '{print $1}') || true
                echo "m-con buspirate: flashrom $(flashrom --version 2>/dev/null | head -1 | grep -oE 'v[0-9.]+' || echo '?'), avrdude, openocd, picocom"
                echo "  Bus Pirate: ''${dev:-not found (plug it in)} -- try: bp info | bp term | bp spi-id | bp i2c-scan"
                echo "  no access? run: bp grant"
              fi
            '';
          };
        });

      # Xilinx ISE 14.7 FHS env (x86_64 only; ISE is x86-only). Build bitstreams with it via
      # `just fpga-bitstream`; run an ad-hoc command with `nix run .#ise-fhs -- -c '...'`.
      packages.x86_64-linux.ise-fhs = ise-fhs;
      apps.x86_64-linux.ise-fhs = { type = "app"; program = "${ise-fhs}/bin/ise-fhs"; };
      packages.x86_64-linux.mplabx-fhs = mplabx-fhs;
      apps.x86_64-linux.mplabx-fhs = { type = "app"; program = "${mplabx-fhs}/bin/mplabx-fhs"; };
    };
}
