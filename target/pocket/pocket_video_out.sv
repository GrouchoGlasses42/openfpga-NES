// Pocket video output at one clock for every picture source.
//
// Each source presents a complete output word (DE, single cycle HS and VS,
// RGB or the end-of-line word) with a strobe. The strobe cycle latches the
// word. Between strobes HS and VS stay low, DE holds, and SKIP is high while
// DE is high, so Pocket keeps exactly one pixel per strobe. SKIP is never
// asserted outside DE, and RGB is zero outside DE except for the end-of-line
// word, as Pocket requires.
module pocket_video_out (
    input wire clk,
    input wire select_b,

    input wire a_strobe,
    input wire a_de,
    input wire a_hs,
    input wire a_vs,
    input wire [23:0] a_rgb,

    input wire b_strobe,
    input wire b_de,
    input wire b_hs,
    input wire b_vs,
    input wire [23:0] b_rgb,

    output reg de = 1'b0,
    output reg hs = 1'b0,
    output reg vs = 1'b0,
    output reg skip = 1'b0,
    output reg [23:0] rgb = 24'h0
);
  wire strobe = select_b ? b_strobe : a_strobe;

  always @(posedge clk) begin
    hs <= 1'b0;
    vs <= 1'b0;
    if (strobe) begin
      de   <= select_b ? b_de : a_de;
      hs   <= select_b ? b_hs : a_hs;
      vs   <= select_b ? b_vs : a_vs;
      rgb  <= select_b ? b_rgb : a_rgb;
      skip <= 1'b0;
    end else begin
      skip <= de;
      if (!de) rgb <= 24'h0;
    end
  end
endmodule
