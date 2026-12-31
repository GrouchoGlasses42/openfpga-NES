//
// tilt_aim.sv: Zapper aim from the tilt sensor of an EverDrive GBA PRO
//
// The cart reports tilt like the Yoshi cartridge: 12-bit X and Y, about 222
// counts per g. X follows roll (turning the Pocket like a steering wheel) and
// drops when the right side goes down. Y follows pitch and drops as the top
// of the Pocket comes up toward you. The aim works like a marble maze: roll
// right moves the reticle right, and tipping the top away moves it up.
//
// Once the cart sends samples, the first second in which the Pocket is held
// steady sets the neutral position, which aims at the centre of the screen.
// Until then the aim is not active. After START_MAX_MS it starts even if the
// Pocket still moves. Every press of Recenter sets a new neutral position.
// The position follows the tilt angle, so the reticle stays where it is while
// the Pocket is held still.
//
// The D-pad works at the same time: it shifts the aim by dpad_speed dots per
// frame, and the shift stays until the next Recenter. Use tilt for the large
// movements and the D-pad for corrections, or the D-pad alone.
//
// percent: sensitivity, 0 = off. 100 moves the reticle 2 dots per count.
//
`default_nettype none

module tilt_aim #(
    parameter integer TICK_CYCLES  = 21_477, // 1 kHz at 21.477 MHz
    parameter integer STEADY_MS    = 1000,
    parameter integer START_MAX_MS = 4000
) (
    input  wire        clk,
    input  wire [7:0]  percent,
    input  wire        valid,        // the cart is running and sending samples
    input  wire [11:0] tilt_x,
    input  wire [11:0] tilt_y,
    input  wire        recenter,     // button, level
    input  wire        frame,        // rises once per frame
    input  wire        dpad_up,
    input  wire        dpad_down,
    input  wire        dpad_left,
    input  wire        dpad_right,
    input  wire [7:0]  dpad_speed,   // dots per frame

    output wire        active,
    output reg  [7:0]  aim_x = 8'd128,
    output reg  [7:0]  aim_y = 8'd120
);

// The sensor is an accelerometer, so it also picks up the shaking of the
// hands: 0.02 g is 4 counts, or 9 dots at 100%. Two things steady the aim:
// - two first-order low passes in series, updated at 1 kHz, with a time
//   constant of 64 ms each;
// - slack: the reticle ignores movement within SLACK dots of it and trails
//   anything larger by that distance.
localparam integer FR = 10;                  // fraction bits
localparam integer W  = 13 + FR;
localparam signed [15:0] SLACK = 16'sd3;     // dots

reg  [15:0] tick_cnt = 16'd0;
wire        tick = tick_cnt == 16'(TICK_CYCLES - 1);

// All arithmetic is signed, so the shifts below are arithmetic.
reg  signed [W-1:0] ax = 0, ay = 0;          // first low pass
reg  signed [W-1:0] fx = 0, fy = 0;          // second low pass
reg  signed [W-1:0] cx = 0, cy = 0;          // neutral position
reg                 sampling = 1'b0;         // the filters follow the sensor
reg                 started = 1'b0;          // the neutral position is set
reg                 recenter_r = 1'b0;

// Start: the filtered tilt must stay within STEADY of a reference.
localparam signed [W-1:0] STEADY = 8 * (1 << FR);   // 8 counts, about 2 degrees
reg  signed [W-1:0] hx = 0, hy = 0;          // reference
reg         [12:0]  steady_ms = 13'd0, start_ms = 13'd0;
wire signed [W-1:0] mx = fx - hx;
wire signed [W-1:0] my = fy - hy;
wire                moved = mx > STEADY || mx < -STEADY || my > STEADY || my < -STEADY;

assign active = percent != 8'd0 && started;

wire signed [W-1:0] sx = $signed({1'b0, tilt_x, {FR{1'b0}}});
wire signed [W-1:0] sy = $signed({1'b0, tilt_y, {FR{1'b0}}});

function automatic signed [W-1:0] low_pass(input signed [W-1:0] state,
                                           input signed [W-1:0] in);
    reg signed [W-1:0] e;
    begin
        e = in - state;
        low_pass = state + (e >>> 6);
    end
endfunction

// Dots per count: percent / 50 = percent * 41 / 2048. Held at about 35
// degrees, the Pocket gives about 3.2 counts per degree, so the full width of
// the screen is about 40 degrees of roll at 100% and 20 at 200%.
reg signed [14:0] gain = 15'sd4100;
always @(posedge clk) gain <= $signed({7'd0, percent}) * 15'sd41;

// Offsets from the neutral position. X drops for roll right and Y drops as
// the top comes toward you, so both differences grow toward right and down.
wire signed [W-1:0] dx = cx - fx;
wire signed [W-1:0] dy = cy - fy;
// Five of the fraction bits are enough here and fit the multipliers.
wire signed [17:0] ox = dx[W-1:FR-5];
wire signed [17:0] oy = dy[W-1:FR-5];
wire signed [32:0] px = ox * gain + 33'sd32768;   // rounds to the nearest dot
wire signed [32:0] py = oy * gain + 33'sd32768;
wire signed [32:0] qx = px >>> 16;
wire signed [32:0] qy = py >>> 16;

// Tilt target and position in dots, not limited to the screen
reg  signed [15:0] nx = 16'sd128, ny = 16'sd120;
reg  signed [15:0] rx = 16'sd128, ry = 16'sd120;
reg                centre = 1'b1, centre_r = 1'b1;

// D-pad shift, and the reticle position limited to the screen. The D-pad
// moves the visible reticle, so it responds at once even when the tilt points
// far beyond the edge.
reg  signed [15:0] shift_x = 0, shift_y = 0;
reg                frame_r = 1'b0;
wire signed [15:0] speed = $signed({8'd0, dpad_speed});

function automatic signed [15:0] limit(input signed [15:0] v, input signed [15:0] max);
    limit = v < 0 ? 16'sd0 : v > max ? max : v;
endfunction

wire signed [15:0] bx = limit(rx + shift_x, 16'sd255);
wire signed [15:0] by = limit(ry + shift_y, 16'sd239);

always @(posedge clk) begin
    tick_cnt   <= tick ? 16'd0 : tick_cnt + 16'd1;
    recenter_r <= recenter;
    centre     <= 1'b0;

    if (!valid || percent == 8'd0) begin
        sampling <= 1'b0;
        started  <= 1'b0;
        centre   <= 1'b1;
    end else if (!sampling) begin
        sampling  <= 1'b1;
        centre    <= 1'b1;
        {ax, ay}  <= {sx, sy};
        {fx, fy}  <= {sx, sy};
        {cx, cy}  <= {sx, sy};
        {hx, hy}  <= {sx, sy};
        steady_ms <= 13'd0;
        start_ms  <= 13'd0;
    end else begin
        if (tick) begin
            ax <= low_pass(ax, sx);
            ay <= low_pass(ay, sy);
            fx <= low_pass(fx, ax);
            fy <= low_pass(fy, ay);
        end
        if (!started) begin
            centre   <= 1'b1;
            {cx, cy} <= {fx, fy};
            if (tick) begin
                start_ms  <= start_ms + 13'd1;
                steady_ms <= moved ? 13'd0 : steady_ms + 13'd1;
                if (moved) {hx, hy} <= {fx, fy};
            end
            if (steady_ms == 13'(STEADY_MS) || start_ms == 13'(START_MAX_MS))
                started <= 1'b1;
        end
        if (recenter && !recenter_r) begin
            started  <= 1'b1;
            centre   <= 1'b1;
            {cx, cy} <= {fx, fy};
        end
    end

    nx <= 16'sd128 + qx[15:0];
    ny <= 16'sd120 + qy[15:0];

    // Hold the exact centre until the target has caught up with it.
    centre_r <= centre;
    if (centre || centre_r) begin
        rx <= 16'sd128;
        ry <= 16'sd120;
    end else begin
        if (nx > rx + SLACK)      rx <= nx - SLACK;
        else if (nx < rx - SLACK) rx <= nx + SLACK;
        if (ny > ry + SLACK)      ry <= ny - SLACK;
        else if (ny < ry - SLACK) ry <= ny + SLACK;
    end

    frame_r <= frame;
    if (centre) begin
        shift_x <= 16'sd0;
        shift_y <= 16'sd0;
    end else if (frame && !frame_r) begin
        if (dpad_left ^ dpad_right)
            shift_x <= limit(dpad_right ? bx + speed : bx - speed, 16'sd255) - rx;
        if (dpad_up ^ dpad_down)
            shift_y <= limit(dpad_down ? by + speed : by - speed, 16'sd239) - ry;
    end

    aim_x <= bx[7:0];
    aim_y <= by[7:0];
end

endmodule

`default_nettype wire
