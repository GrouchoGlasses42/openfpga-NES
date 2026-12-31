//
// tilt_supervisor.sv: starts edgba_bridge at the right time, and again when needed
//
// The bridge sends the cart's boot command once at the start of an attempt. If
// the slot has no power yet, the command is lost and the bridge needs more than
// 20 seconds before its next attempt. Pocket writes the saved settings before it
// powers the slot, so:
// - wait until the core runs, then SETTLE_MS for the cart to power up;
// - if no sample arrives within START_MS, start again (a usual start
//   takes 0.7 s, and the cart may need up to 5 s to load its menu);
// - if samples stop for LOST_MS, for example because the slot lost power, start again;
// - after TRIES attempts without a sample, release the slot until `want` goes low.
// An empty or unpowered slot can read as all ones or all zeros, which a real
// sensor never gives on both axes, so such samples do not count.
//
`default_nettype none

module tilt_supervisor #(
    parameter integer CLK_HZ    = 74_250_000,
    parameter integer SETTLE_MS = 500,
    parameter integer START_MS  = 6000,
    parameter integer LOST_MS   = 1000,
    parameter integer TRIES     = 10
) (
    input  wire        clk,
    input  wire        want,          // tilt aim is on and the core runs
    input  wire        update,        // new sample from the bridge
    input  wire [11:0] x,
    input  wire [11:0] y,
    output reg         enable = 1'b0, // to the bridge, and slot ownership
    output wire        good           // the new sample is plausible
);

localparam integer MS_DIV = CLK_HZ / 1000;

reg [16:0] div = 17'd0;
reg [12:0] ms = 13'd0;
reg  [3:0] tries = 4'd0;
reg        alive = 1'b0;              // this attempt has given samples
wire       tick = div == 17'(MS_DIV - 1);

assign good = update && !(&{x, y}) && |{x, y};

always @(posedge clk) begin
    div <= tick ? 17'd0 : div + 17'd1;
    if (tick) ms <= ms + 13'd1;

    if (!want) begin
        enable <= 1'b0;
        alive  <= 1'b0;
        tries  <= 4'd0;
        ms     <= 13'd0;
    end else if (!enable) begin
        // The first attempt waits for the cart to power up, later ones only
        // long enough to reset the bridge.
        if (tries != 4'(TRIES) && ms >= (tries == 4'd0 ? 13'(SETTLE_MS) : 13'd20)) begin
            enable <= 1'b1;
            alive  <= 1'b0;
            tries  <= tries + 4'd1;
            ms     <= 13'd0;
        end else if (tries == 4'(TRIES)) begin
            ms <= 13'd0;
        end
    end else if (good) begin
        alive <= 1'b1;
        tries <= 4'd1;
        ms    <= 13'd0;
    end else if (ms >= (alive ? 13'(LOST_MS) : 13'(START_MS))) begin
        enable <= 1'b0;
        ms     <= 13'd0;
    end
end

endmodule

`default_nettype wire
