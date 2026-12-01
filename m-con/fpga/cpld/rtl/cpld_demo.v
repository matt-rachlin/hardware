// cpld_demo.v -- CoolRunner-II XC2C64A bring-up demo for the Dangerous Prototypes CPLD breakout.
//
// Purely COMBINATIONAL on purpose: the breakout has no oscillator (the crystal pads are empty and
// CoolRunner-II has no on-chip oscillator), so a first-flash test must not need a clock. This drives
// four LED outputs from one button so the chip can be verified with nothing but eyes:
//   led0 = !btn   led1 = btn    (exactly one of the pair lights; the pair flips when the button moves)
//   led2 = 1      led3 = 0      (a static-high and a static-low output, to prove both drive levels)
// Programming the JEDEC/XSVF writes the whole fuse array, so this validates the toolchain and the chip
// regardless of which package pins the LEDs/button land on. Map the real pins in cpld_demo.ucf.
// generated_by: claude-opus-4-8 (D-61)
`default_nettype none

module cpld_demo (
    input  wire       btn,        // on-board push button (level, not a clock)
    output wire [3:0] led
);
    assign led[0] = ~btn;
    assign led[1] =  btn;
    assign led[2] = 1'b1;
    assign led[3] = 1'b0;
endmodule

`default_nettype wire
