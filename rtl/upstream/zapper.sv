// NES Zapper emulation, by Kitrinx
// Apr, 20 2019

module zapper (
  input        clk,
  input        reset,
  input        dpad_up,
  input        dpad_down,
  input        dpad_left,
  input        dpad_right,
  input [7:0]  dpad_aim_speed,
  input [15:0] analog,
  input        analog_trigger,
  // Pocket: position from a tilt sensor. While active it sets the aim in every
  // frame; it already includes the D-pad.
  input        tilt_active,
  input  [7:0] tilt_x,
  input  [7:0] tilt_y,
  input  [8:0] cycle,
  input  [8:0] scanline,
  input        vde,
  input  [5:0] color,
  output reg  [1:0] reticle,
  output       light,
  output       trigger,
  // Pocket: aim position, for drawing the reticle in the TV Signal modes
  output [7:0] aim_x,
  output [8:0] aim_y
);

assign light = ~light_state;
assign trigger = trigger_state;

wire light_state = light_cnt > 0;

reg [8:0] light_cnt; // timer for 10-25 scanlines worth of "light" activity.
reg [9:0] pos_x, pos_y;
assign aim_x = pos_x[7:0];
assign aim_y = pos_y[8:0];
wire trigger_state = (trigger_cnt > 'd2_100_000);
reg old_msg;
reg [8:0] old_scanline;
reg old_vde;
reg [15:0] old_analog;
reg pressed;

int trigger_cnt;

parameter cross_size = 8'd4;

wire hit_x = ((pos_x >= cycle - cross_size && pos_x <= cycle + cross_size) && scanline == pos_y);
wire hit_y = ((pos_y >= scanline - cross_size && pos_y <= scanline + cross_size) && cycle == pos_x);

wire is_offscreen = ((pos_x >= 254 || pos_x <= 1) || (pos_y >= 224 || pos_y <= 8));
wire light_square = ((pos_x >= cycle - 3'd4 && pos_x <= cycle + 3'd4) && (pos_y >= scanline - 3'd4 && pos_y <= scanline + 3'd4));

wire [7:0] joy_x = analog[7:0];
wire [7:0] joy_y = analog[15:8];

wire trigger_btn = analog_trigger;

always @(posedge clk) begin
  if (reset) begin
    {trigger_cnt, light_cnt} <= 0;
    // Pocket: start at the centre of the screen, where the reticle is
    // visible, instead of the top left corner, which the overscan hides.
    pos_x <= 10'd128;
    pos_y <= 10'd120;
    reticle <= 0;
  end else begin
    old_scanline <= scanline;

    if (trigger_cnt > 0) trigger_cnt <= trigger_cnt - 1'b1;

    // "Drain" the light from the zapper over time
    if (old_scanline != scanline && light_cnt > 0) light_cnt <= light_cnt - 1'b1;

    if (trigger_cnt == 0 && trigger_btn && ~pressed) begin
      trigger_cnt <= 'd830000 + 'd2_100_000;
      pressed <= 1'b1;
    end

    if (~trigger_btn) pressed <= 0;

    old_vde <= vde;
    if(~old_vde & vde) begin
      old_analog <= analog;
      if (tilt_active) begin
        pos_x <= tilt_x;
        pos_y <= tilt_y;
      end else if (old_analog != analog) begin
        pos_x <= joy_x;
        pos_y <= joy_y;
      end else begin
        if(dpad_left) begin
          if (pos_x >= dpad_aim_speed) pos_x <= pos_x - dpad_aim_speed;
          else pos_x <= 0;
        end
        if(dpad_right) begin
          if(pos_x <= 8'd255 - dpad_aim_speed) pos_x <= pos_x + dpad_aim_speed;
          else pos_x <= 8'd255;
        end
        if(dpad_up) begin
          if (pos_y >= dpad_aim_speed) pos_y <= pos_y - dpad_aim_speed;
          else pos_y <= 0;
        end
        if(dpad_down) begin
          if (pos_y < 8'd240 - dpad_aim_speed) pos_y <= pos_y + dpad_aim_speed;
          else pos_y <= 8'd240;
        end
      end
    end

    reticle[0] <= (hit_x || hit_y);
    reticle[1] <= is_offscreen;
    
    // See if we're "pointed" at light
    if (light_square && ~is_offscreen) begin
      if (color == 'h20 || color == 'h30)
        light_cnt <= 'd26;
      else if ((color[5:4] == 3 && color < 'h3E) || color == 'h10)
        if (light_cnt < 'd20) light_cnt <= 'd20;
      else if ((color[5:4] == 2 && color < 'h2E) || color == 'h00)
        if (light_cnt < 'd17) light_cnt <= 'd17;
    end
  end
end

endmodule
module vs_zapper_serializer (
	input  clk,
	input  reset,
	input  enable,
	input  strobe,
	input  read_clock,
	input  light,
	input  trigger,
	output serial_data
);

reg [7:0] report;
reg last_read_clock;

assign serial_data = report[0];

always @(posedge clk) begin
	if (reset || !enable) begin
		report <= 8'd0;
		last_read_clock <= 1'b0;
	end else begin
		// LSB-first read order: 0,0,0,0,1,0,light-detected,trigger.
		if (strobe)
			report <= {trigger, ~light, 1'b0, 1'b1, 4'b0000};
		else if (!read_clock && last_read_clock)
			report <= {1'b0, report[7:1]};

		last_read_clock <= read_clock;
	end
end

endmodule
