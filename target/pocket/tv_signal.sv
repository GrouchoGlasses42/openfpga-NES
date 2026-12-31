// TV Signal modes: decode the console's NTSC composite signal, as a TV does.
// The decoder and its parameters are upstream MiSTer NES's composite receiver
// (Jamie Blanks). This module adapts its output to Pocket.
//
// clk_vid must run at twice clk_ppu, phase aligned, from the same PLL. The
// console hands over two composite samples per master clock; clk_vid takes
// them in turn, exactly as upstream does with CLK_VIDEO.
//
// The decoded picture has two pixels per NES dot: 512 x 240, or 512 x 224
// with Hide Overscan. Outputs change only on pixel cycles. Each pixel cycle
// is followed by one cycle with strobe high, which carries the result in the
// same form as the RGB modes' output registers: a single cycle HS and VS
// pulse, DE, and the end-of-line word on the first pixel after DE falls.
module tv_signal (
    input wire clk_ppu,
    input wire clk_vid,
    input wire reset,
    input wire signed [23:0] composite_a,
    input wire signed [23:0] composite_b,
    input wire premium,          // adaptive comb filter instead of the notch
    input wire hide_overscan,
    input wire [23:0] slot_rgb,  // end-of-line word: scaler slot
    // Zapper reticle (clk_vid domain, changes at most once per frame)
    input wire reticle_shown,
    input wire [7:0] reticle_x,  // NES dot
    input wire [8:0] reticle_y,  // NES line
    output reg strobe = 1'b0,
    output reg de = 1'b0,
    output reg hs = 1'b0,
    output reg vs = 1'b0,
    output reg [23:0] rgb = 24'h0
);
  reg sample_toggle = 1'b0;
  always @(posedge clk_ppu) sample_toggle <= ~sample_toggle;

  reg sample_toggle_d = 1'b0;
  reg signed [23:0] sample = 24'sd0;
  always @(posedge clk_vid) begin
    sample_toggle_d <= sample_toggle;
    sample <= (sample_toggle != sample_toggle_d) ? composite_a : composite_b;
  end

  wire pix, dec_hs, dec_vs, dec_hb, dec_vb;
  wire [7:0] dec_r, dec_g, dec_b;

  composite_decoder #(.SPC(12), .HCNT_W(12), .LUMA_LP(6), .PIX_DIV(4)) decoder (
      .clk(clk_vid),
      .reset(reset),
      .ce(1'b1),
      .comp(sample),
      .sat(8'd128),
      .hue(8'd0),
      .chroma_trail(premium ? 4'd2 : 4'd3),
      .sharpness(4'd0),
      .black_stretch(2'd0),
      .brightness(16'sd0),
      .contrast(16'd2857),
      .comb_mode(premium ? 2'd2 : 2'd0),
      .ce_out(),
      .pix_out(pix),
      .hs_out(dec_hs),
      .vs_out(dec_vs),
      .hb_out(dec_hb),
      .vb_out(dec_vb),
      .r_out(dec_r),
      .g_out(dec_g),
      .b_out(dec_b)
  );

  // Crop to NES dots 1-256 (512 pixels) and lines 0-239, or 8-231 with Hide
  // Overscan, by extending the decoder's blanking. This follows upstream's
  // composite_crop, with the window measured for this output: with the
  // upstream start (pixel 26) the picture edges land 6.4 pixels late, which
  // leaves a dark strip on the left and cuts the right edge. From pixel 33 a
  // sharp edge falls between the first pixel and the one before it, and
  // likewise at the right side. The upstream line window also starts one
  // line late here; decoder line 0 is NES line 0. tests/tv_signal_tb.sv
  // checks both edges and the first and last lines.
  localparam [9:0] CROP_LEFT = 10'd33;
  reg [9:0] crop_px = 10'd0;
  reg [8:0] crop_ln = 9'd0;
  reg crop_hb_d = 1'b1;
  always @(posedge clk_vid) if (pix) begin
    crop_hb_d <= dec_hb;
    crop_px <= dec_hb ? 10'd0 : crop_px + 10'd1;
    if (dec_vb) crop_ln <= 9'd0;
    else if (dec_hb && !crop_hb_d) crop_ln <= crop_ln + 9'd1;
  end
  wire crop_h = crop_px < CROP_LEFT || crop_px > CROP_LEFT + 10'd511;
  wire crop_v = hide_overscan ? (crop_ln < 9'd8 || crop_ln > 9'd231) : (crop_ln > 9'd239);
  wire crop_hb = dec_hb | crop_h;
  wire crop_vb = dec_vb | crop_v;

  // Zapper reticle. The decoded picture does not pass through the RGB path's
  // video module, which draws the reticle into the colour index, so draw the
  // same cross here: 9 dots wide and high, one dot thick, palette colour 15h,
  // or 21h when the aim is off screen. Positions are taken at VS so a frame
  // never shows two halves.
  reg [7:0] ret_x = 8'd128;
  reg [8:0] ret_y = 9'd120;
  reg ret_shown = 1'b0;
  always @(posedge clk_vid) if (pix && ~vs_prev && dec_vs) begin
    ret_x <= reticle_x;
    ret_y <= reticle_y;
    ret_shown <= reticle_shown;
  end
  // Output pixels 0 and 1 show PPU cycle 1, as in the RGB path, which shows
  // cycles 1-256 and draws the cross centre at the cycle equal to the aim.
  wire [9:0] dot_px = crop_px - CROP_LEFT;          // two pixels per dot
  wire [8:0] cyc = {1'b0, dot_px[8:1]} + 9'd1;
  wire [8:0] dx = cyc - {1'b0, ret_x};
  wire [8:0] dy = crop_ln - ret_y;
  wire near_x = dx <= 9'd4 || dx >= 9'h1FC;         // within 4 dots
  wire near_y = dy <= 9'd4 || dy >= 9'h1FC;         // within 4 lines
  wire on_cross = ret_shown && ((dx == 9'd0 && near_y) || (dy == 9'd0 && near_x));
  wire ret_off = ret_x >= 8'd254 || ret_x <= 8'd1 || ret_y >= 9'd224 || ret_y <= 9'd8;
  // Smooth palette colours 15h and 21h
  wire [23:0] ret_rgb = ret_off ? 24'h68A6FF : 24'h9D285C;

  // Same formatting as the RGB path's Pocket output, in output pixels.
  wire active = ~(crop_hb | crop_vb);
  reg active_prev = 1'b0;
  reg hs_prev = 1'b0;
  reg vs_prev = 1'b0;
  reg [2:0] hs_delay = 3'd0;

  always @(posedge clk_vid) begin
    strobe <= pix;
    if (pix) begin
      hs  <= 1'b0;
      de  <= 1'b0;
      rgb <= 24'h0;

      if (active) begin
        de  <= 1'b1;
        rgb <= on_cross ? ret_rgb : {dec_r, dec_g, dec_b};
      end else if (active_prev) begin
        rgb <= slot_rgb;
      end

      if (hs_delay != 3'd0) hs_delay <= hs_delay - 3'd1;
      if (hs_delay == 3'd1) hs <= 1'b1;
      // Delay HS so that it never coincides with VS.
      if (~hs_prev && dec_hs) hs_delay <= 3'd7;

      vs <= ~vs_prev && dec_vs;
      hs_prev <= dec_hs;
      vs_prev <= dec_vs;
      active_prev <= active;
    end
  end
endmodule
