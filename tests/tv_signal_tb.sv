`timescale 1ns/1ps
// TV Signal modes, end to end: the actual PPU renders four colour bars with
// rendering enabled, the motherboard model shapes its composite signal, and
// the production Pocket output wiring decodes it. No ROM or BIOS is needed.
// Checks: Pocket protocol, picture size, scaler slot, decoder lock, plausible
// colours, and the shimmer itself: the odd-frame dot skip makes consecutive
// frames differ while frames two apart repeat. A second pattern checks that
// the crop keeps exactly NES dots 1-256 and the expected lines.
module tv_signal_tb;
  reg clk = 0;                 // master clock
  always #5 clk = ~clk;
  reg vclk = 1;                // twice the master clock, edges aligned
  always #2.5 vclk = ~vclk;
  reg pclk = 0;                // 5.37 MHz, idle RGB path
  initial begin #5 pclk = 1; forever #20 pclk = ~pclk; end

  reg reset = 1;
  reg [1:0] div = 0;
  wire ce = (div == 2'd3);
  always @(posedge clk) div <= div + 2'd1;

  reg cs = 0, write = 0;
  reg [2:0] ain = 0;
  reg [7:0] din = 0;
  wire [13:0] vram_addr;
  reg [7:0] vram_data;
  wire signed [23:0] pin_a, pin_b, comp_a, comp_b;

  // Nametable: tile (column / 8) mod 4, so four 64-dot bars; attributes 0.
  // Pattern tile N fills its bit planes with N, giving colour N of palette 0.
  // The edge pattern uses tile 1 in the first and last tile columns and in
  // tile rows 1 and 28 (lines 8-15 and 224-231), tile 0 elsewhere.
  reg edge_pattern = 0;
  wire [4:0] tile_col = vram_addr[4:0], tile_row = vram_addr[9:5];
  wire edge_tile = tile_col == 0 || tile_col == 31 || tile_row == 1 || tile_row == 28;
  always @* begin
    if (vram_addr[13]) vram_data = (vram_addr[9:0] >= 10'h3c0) ? 8'h00 :
                                   edge_pattern ? {7'd0, edge_tile} : {6'd0, vram_addr[4:3]};
    else vram_data = (vram_addr[11:4] == 8'd3 || vram_addr[11:4] == {7'd0, vram_addr[3] ? 1'b0 : 1'b1} ||
                      vram_addr[11:4] == {6'd0, vram_addr[3], 1'b0}) && vram_addr[11:4] != 0 ? 8'hff : 8'h00;
  end

  PPU ppu (
    .clk(clk), .cs(cs), .RWn(~write), .rst_behavior(1'b0), .ce(ce), .debug_dots(1'b0),
    .reset(reset), .cold_reset(reset), .sys_type(2'b00), .vs_ppu_type(4'd0),
    .color(), .din(din), .dout(), .ain(ain), .read(1'b0), .write(write), .nmi(),
    .vram_r(), .vram_r_ex(), .vram_w(), .vram_addr(vram_addr), .vram_a_ex(),
    .vram_dbus_in(vram_data), .vram_dout(), .scanline(), .cycle(), .emphasis(),
    .hsync(), .vsync(), .hblank(), .vblank(), .short_frame(), .extra_sprites(1'b0),
    .mask(2'b00), .render_ena_out(), .evenframe(),
    .composite_a(pin_a), .composite_b(pin_b),
    .SaveStateBus_Din(64'd0), .SaveStateBus_Adr(10'd0), .SaveStateBus_wren(1'b0),
    .SaveStateBus_rst(1'b0), .SaveStateBus_load(1'b0), .SaveStateBus_Dout(),
    .Savestate_OAMAddr(8'd0), .Savestate_OAMRdEn(1'b0), .Savestate_OAMWrEn(1'b0),
    .Savestate_OAMWriteData(8'd0), .Savestate_OAMReadData()
  );
  composite_board board (.clk(clk), .reset(reset), .pin_a(pin_a), .pin_b(pin_b),
                         .rca_a(comp_a), .rca_b(comp_b));

  reg tv = 0, premium = 0, hide = 0, square = 0;
  reg zap = 0;
  reg [7:0] zap_x = 8'd128;
  reg [8:0] zap_y = 9'd120;
  wire de, hs, vs, skip;
  wire [23:0] rgb;
  pocket_video_ports out (
    .clk_video_5_37(pclk), .clk_vid_42_95(vclk), .clk_vid_42_95_90deg(~vclk),
    .clk_ppu_21_47(clk), .pll_core_locked(~reset),
    .composite_blend_mode(4'd0), .tv_signal_mode(tv), .tv_signal_vid({tv, premium}),
    .composite_a(comp_a), .composite_b(comp_b),
    .h_blank(1'b1), .v_blank(1'b1), .video_hs_nes(1'b0), .video_vs_nes(1'b0),
    .video_rgb_nes(24'd0), .hide_overscan_with_region(hide), .square_pixels_s(square),
    .zapper_shown(zap), .zapper_x(zap_x), .zapper_y(zap_y),
    .video_rgb_clock(), .video_rgb_clock_90(),
    .video_de(de), .video_hs(hs), .video_vs(vs), .video_skip(skip), .video_rgb(rgb)
  );

  // One CPU write, in the master clock cycle that carries the PPU enable.
  task automatic ppu_write(input [2:0] a, input [7:0] d);
    begin
      @(negedge clk); while (div != 2'd2) @(negedge clk);
      @(negedge clk); cs = 1; write = 1; ain = a; din = d;
      @(negedge clk); cs = 0; write = 0;
      repeat (40) @(negedge clk);
    end
  endtask

  // Pocket protocol on every cycle.
  reg pde = 0, phs = 0, pvs = 0;
  integer since_vs = 100;
  always @(posedge vclk) begin
    #1;
    if (skip && !de) $fatal(1, "SKIP outside DE");
    if (!de && !pde && rgb != 0) $fatal(1, "RGB outside DE: %06h", rgb);
    if ((hs && phs) || (vs && pvs)) $fatal(1, "HS or VS longer than one cycle");
    if (hs && since_vs < 3) $fatal(1, "HS %0d cycles after VS", since_vs);
    if (hs && (de || pde)) $fatal(1, "HS adjacent to DE");
    since_vs = vs ? 0 : since_vs + 1;
    pde = de; phs = hs; pvs = vs;
  end

  // Frame capture from latched pixels only.
  reg [23:0] frame [0:2][0:239][0:511];
  integer slot = 0, x = 0, y = 0, frames = 0, width_errors = 0, last_slot = -1;
  reg capture = 0;
  reg cde = 0;
  always @(posedge vclk) begin
    #1;
    if (vs) begin
      if (capture && frames < 3 && y != (hide ? 224 : 240))
        $fatal(1, "TV frame height %0d, expected %0d", y, hide ? 224 : 240);
      if (capture) frames = frames + 1;
      y = 0;
    end
    if (de && !skip) begin
      if (capture && frames < 3 && y < 240 && x < 512) frame[frames][y][x] = rgb;
      x = x + 1;
    end
    if (!de && cde) begin
      if (x != 512) width_errors = width_errors + 1;
      last_slot = rgb[23:13];
      x = 0;
      y = y + 1;
    end
    cde = de;
  end

  function automatic integer channel_diff(input [23:0] a, input [23:0] b);
    integer i, d, m;
    begin
      m = 0;
      for (i = 0; i < 3; i = i + 1) begin
        d = a[8*i +: 8] - b[8*i +: 8];
        if (d < 0) d = -d;
        if (d > m) m = d;
      end
      channel_diff = m;
    end
  endfunction

  integer i, j, d12, d13, r, g, b;
  task automatic run(input bit p, input bit h, input bit s, input bit expect_shimmer);
    begin
      premium = p; hide = h; square = s;
      // Let the setting take effect and the decoder lock.
      capture = 0;
      repeat (4) @(posedge vs);
      @(posedge vclk); #2;
      width_errors = 0; frames = 0; capture = 1;
      wait (frames == 3);
      capture = 0;
      if (width_errors != 0) $fatal(1, "%0d TV lines were not 512 pixels", width_errors);
      if (last_slot != 4 + 2 * h + s) $fatal(1, "Scaler slot %0d, expected %0d", last_slot, 4 + 2 * h + s);
      // Bar centres on the middle line: backdrop $21, then $16, $2A, $12.
      for (i = 0; i < 4; i = i + 1) begin
        r = frame[0][100][64 + 128 * i][23:16];
        g = frame[0][100][64 + 128 * i][15:8];
        b = frame[0][100][64 + 128 * i][7:0];
        $display("  bar %0d: R=%0d G=%0d B=%0d", i, r, g, b);
        if ((i == 0 && !(b > r + 40)) || (i == 1 && !(r > g + 40 && r > b + 40)) ||
            (i == 2 && !(g > r + 20 && g > b + 20)) || (i == 3 && !(b > r + 40 && b > g + 40)))
          $fatal(1, "Implausible colour for bar %0d", i);
      end
      d12 = 0; d13 = 0;
      for (i = 0; i < (h ? 224 : 240); i = i + 1)
        for (j = 0; j < 512; j = j + 1) begin
          if (channel_diff(frame[0][i][j], frame[1][i][j]) > 8) d12 = d12 + 1;
          if (channel_diff(frame[0][i][j], frame[2][i][j]) > 8) d13 = d13 + 1;
        end
      $display("  pixels changed: next frame %0d, two frames later %0d", d12, d13);
      if (expect_shimmer && !(d12 > 2000 && d13 * 20 < d12)) $fatal(1, "No two-frame shimmer");
      $display("PASS %s hide=%0d square=%0d: 512x%0d, slot %0d", p ? "Premium" : "Budget", h, s,
               h ? 224 : 240, 4 + 2 * h + s);
    end
  endtask

  // Green channel; white decodes to about 250 and black to 0.
  function automatic integer level(input integer f, input integer y, input integer x);
    level = frame[f][y][x][15:8];
  endfunction

  task automatic run_edges(input bit h);
    integer top, bottom;
    begin
      premium = 0; hide = h; square = 0;
      capture = 0;
      repeat (4) @(posedge vs);
      @(posedge vclk); #2;
      frames = 0; capture = 1;
      wait (frames == 1);
      capture = 0;
      // Middle line: dot 1 starts the left strip, dot 249 starts the right one.
      $display("  left %0d %0d %0d, right %0d %0d %0d %0d", level(0,100,0), level(0,100,1), level(0,100,2),
               level(0,100,495), level(0,100,496), level(0,100,510), level(0,100,511));
      if (!(level(0,100,0) > 125 && level(0,100,1) > 200)) $fatal(1, "Left edge is not at dot 1");
      if (!(level(0,100,495) < 125 && level(0,100,496) > 125 && level(0,100,510) > 125 && level(0,100,511) > 60))
        $fatal(1, "Right edge is not at dot 256");
      // Lines 8-15 and 224-231 are white, in the middle of the picture.
      top = h ? 0 : 8;
      bottom = h ? 216 : 224;
      if (!(level(0,top,256) > 200 && level(0,top+7,256) > 200 && level(0,top+8,256) < 50 &&
            (h || level(0,top-1,256) < 50) && level(0,bottom,256) > 200 && level(0,bottom+7,256) > 200 &&
            level(0,bottom-1,256) < 50 && (h || level(0,bottom+8,256) < 50)))
        $fatal(1, "Lines misplaced, hide=%0d", h);
      $display("PASS edges hide=%0d: dots 1-256, lines %0d-%0d", h, h ? 8 : 0, h ? 231 : 239);
    end
  endtask

  // Zapper reticle: a 9-dot cross centred on output pixels 2*(x-1) and
  // 2*(x-1)+1 of line y, in colour 15h, or 21h when the aim is off screen.
  task automatic run_reticle(input [7:0] rx, input [8:0] ry, input [23:0] colour);
    integer k, cx, hits;
    begin
      zap = 1; zap_x = rx; zap_y = ry; premium = 0; hide = 0; square = 0;
      capture = 0;
      repeat (4) @(posedge vs);
      @(posedge vclk); #2;
      frames = 0; capture = 1;
      wait (frames == 1);
      capture = 0;
      cx = 2 * (rx - 1);
      hits = 0;
      for (k = -4; k <= 4; k = k + 1) begin
        if (cx + 2 * k >= 0 && cx + 2 * k + 1 < 512) begin
          if (frame[0][ry][cx + 2 * k] != colour || frame[0][ry][cx + 2 * k + 1] != colour)
            $fatal(1, "Reticle row missing at dot offset %0d: %06h", k, frame[0][ry][cx + 2 * k]);
          hits = hits + 1;
        end
        if (ry + k >= 0 && ry + k < 240 && frame[0][ry + k][cx] != colour)
          $fatal(1, "Reticle column missing at line offset %0d", k);
      end
      if (cx - 10 >= 0 && frame[0][ry][cx - 10] == colour) $fatal(1, "Reticle row wider than 9 dots");
      if (frame[0][ry][cx + 10] == colour) $fatal(1, "Reticle row wider than 9 dots");
      if (ry >= 5 && frame[0][ry - 5][cx] == colour) $fatal(1, "Reticle column taller than 9 lines");
      if (frame[0][ry + 1][cx + 2] == colour) $fatal(1, "Reticle is not a thin cross");
      $display("PASS reticle at %0d,%0d: colour %06h", rx, ry, colour);
    end
  endtask

  task automatic run_no_reticle;
    integer k, n;
    begin
      zap = 0; zap_x = 8'd128; zap_y = 9'd120;
      capture = 0;
      repeat (4) @(posedge vs);
      @(posedge vclk); #2;
      frames = 0; capture = 1;
      wait (frames == 1);
      capture = 0;
      n = 0;
      for (k = 0; k < 512; k = k + 1)
        if (frame[0][120][k] == 24'h9D285C) n = n + 1;
      if (n != 0) $fatal(1, "Reticle shown with the Zapper off");
      $display("PASS no reticle with the Zapper off");
    end
  endtask

  initial begin
    repeat (20) @(negedge clk);
    reset = 0;
    repeat (2000) @(negedge clk);
    ppu_write(3'd1, 8'h00);
    ppu_write(3'd6, 8'h3f); ppu_write(3'd6, 8'h00);
    ppu_write(3'd7, 8'h21); ppu_write(3'd7, 8'h16); ppu_write(3'd7, 8'h2a); ppu_write(3'd7, 8'h12);
    ppu_write(3'd6, 8'h00); ppu_write(3'd6, 8'h00);
    ppu_write(3'd0, 8'h00); ppu_write(3'd5, 8'h00); ppu_write(3'd5, 8'h00);
    ppu_write(3'd1, 8'h0a);   // show the background, including the left column
    tv = 1;
    run(0, 0, 0, 1);
    run(0, 1, 1, 1);
    run(1, 0, 1, 1);
    run(1, 1, 0, 1);
    // Black backdrop, white colour 1, edge pattern.
    ppu_write(3'd1, 8'h00);
    ppu_write(3'd6, 8'h3f); ppu_write(3'd6, 8'h00);
    ppu_write(3'd7, 8'h0f); ppu_write(3'd7, 8'h30);
    ppu_write(3'd6, 8'h00); ppu_write(3'd6, 8'h00);
    ppu_write(3'd5, 8'h00); ppu_write(3'd5, 8'h00);
    edge_pattern = 1;
    ppu_write(3'd1, 8'h0a);
    run_edges(0);
    run_edges(1);
    run_reticle(8'd128, 9'd120, 24'h9D285C);
    run_reticle(8'd60, 9'd30, 24'h9D285C);
    run_reticle(8'd1, 9'd120, 24'h68A6FF);   // off screen
    run_no_reticle;
    $display("PASS: TV Signal modes");
    $finish;
  end
  initial begin
    repeat (600) #1_000_000;   // 600 ms; one long delay would overflow
    $fatal(1, "TV Signal test timed out");
  end
endmodule
