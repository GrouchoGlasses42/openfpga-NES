// Tilt aim: centring, directions, clamping, recentre, sensitivity, off.
`timescale 1ns/1ps
module tilt_aim_tb;

reg        clk = 1'b0;
reg  [7:0] percent = 8'd0;
reg        valid = 1'b0;
reg [11:0] tilt_x = 12'h3C0, tilt_y = 12'h340;
reg        recenter = 1'b0;
reg        frame = 1'b0;
reg        up = 1'b0, down = 1'b0, left = 1'b0, right = 1'b0;
wire       active;
wire [7:0] aim_x, aim_y;
integer    errors = 0;

always #5 clk = ~clk;

// A filter tick every 4 clocks keeps the run short. The slack lets
// the reticle rest up to 3 dots from the target, plus 1 for rounding.
tilt_aim #(.TICK_CYCLES(4)) dut (
    .clk(clk), .percent(percent), .valid(valid), .tilt_x(tilt_x), .tilt_y(tilt_y),
    .recenter(recenter), .frame(frame), .dpad_up(up), .dpad_down(down),
    .dpad_left(left), .dpad_right(right), .dpad_speed(8'd3),
    .active(active), .aim_x(aim_x), .aim_y(aim_y)
);

// The Zapper takes the position once per frame. The stick rests at 0, as on
// the Pocket itself.
reg        zap_reset = 1'b1;
wire [7:0] zap_x;
wire [8:0] zap_y;
zapper zap (
    .clk(clk), .reset(zap_reset), .dpad_up(up), .dpad_down(down), .dpad_left(left),
    .dpad_right(right), .dpad_aim_speed(8'd3), .analog(16'd0), .analog_trigger(1'b0),
    .tilt_active(active), .tilt_x(aim_x), .tilt_y(aim_y), .cycle(9'd0), .scanline(9'd0),
    .vde(~frame), .color(6'd0), .reticle(), .light(), .trigger(), .aim_x(zap_x), .aim_y(zap_y)
);

task frames(input integer count);
    repeat (count) begin
        repeat (10) @(posedge clk); frame <= 1'b1;
        repeat (10) @(posedge clk); frame <= 1'b0;
    end
endtask

task expect_exact(input [7:0] x, input [7:0] y, input [8*40-1:0] what);
    begin
        repeat (4) @(posedge clk);
        if (aim_x !== x || aim_y !== y || zap_x !== x || zap_y !== {1'b0, y}) begin
            $display("FAIL %0s: aim %0d,%0d zapper %0d,%0d, expected %0d,%0d",
                     what, aim_x, aim_y, zap_x, zap_y, x, y);
            errors = errors + 1;
        end else
            $display("ok   %0s: %0d,%0d", what, aim_x, aim_y);
    end
endtask

task press_recenter;
    begin
        recenter = 1'b1; repeat (4) @(posedge clk);
        recenter = 1'b0; repeat (4) @(posedge clk);
    end
endtask

// Let the filter settle (time constant 2 x 64 ticks).
task settle; begin repeat (4 * 1500) @(posedge clk); end endtask

function automatic integer gap(input [7:0] a, input [7:0] b);
    gap = a > b ? a - b : b - a;
endfunction

task expect_aim(input [7:0] x, input [7:0] y, input [8*40-1:0] what);
    begin
        if ($isunknown({aim_x, aim_y}) || gap(aim_x, x) > 4 || gap(aim_y, y) > 4) begin
            $display("FAIL %0s: aim %0d,%0d, expected %0d,%0d", what, aim_x, aim_y, x, y);
            errors = errors + 1;
        end else
            $display("ok   %0s: %0d,%0d", what, aim_x, aim_y);
    end
endtask

task expect_active(input a, input [8*40-1:0] what);
    begin
        if (active !== a) begin
            $display("FAIL %0s: active %0b", what, active);
            errors = errors + 1;
        end else
            $display("ok   %0s: active %0b", what, active);
    end
endtask

integer n, k, lo, hi;
task tremor(input [7:0] m, input [8*40-1:0] what);
    begin
        percent = m; tilt_x = 12'h3F0; tilt_y = 12'h300; settle;
        lo = 255; hi = 0;
        for (n = 0; n < 40; n = n + 1) begin
            tilt_x = (n % 2) ? 12'h3F5 : 12'h3EB;
            for (k = 0; k < 4 * 50; k = k + 1) begin
                @(posedge clk);
                if (n >= 10 && aim_x < lo) lo = aim_x;
                if (n >= 10 && aim_x > hi) hi = aim_x;
            end
        end
        if (hi - lo > 1) begin
            $display("FAIL %0s: reticle moved %0d dots", what, hi - lo);
            errors = errors + 1;
        end else
            $display("ok   %0s: reticle moved %0d dots", what, hi - lo);
    end
endtask

initial begin
    // Off: never active, even with samples
    valid = 1'b1;
    settle;
    expect_active(1'b0, "off with samples");

    // The first sample aims at the centre
    percent = 8'd100;
    settle;
    expect_active(1'b1, "100%");
    expect_aim(8'd128, 8'd120, "start centred");

    // 100% is 2 px per count. Roll right lowers X: 20 counts = 40 px right.
    tilt_x = 12'h3C0 - 12'd20; settle;
    expect_aim(8'd168, 8'd120, "roll right");
    tilt_x = 12'h3C0 + 12'd20; settle;
    expect_aim(8'd88, 8'd120, "roll left");
    tilt_x = 12'h3C0;

    // Top toward you lowers Y: reticle down. Top away raises Y: reticle up.
    tilt_y = 12'h340 - 12'd30; settle;
    expect_aim(8'd128, 8'd180, "top toward you");
    tilt_y = 12'h340 + 12'd30; settle;
    expect_aim(8'd128, 8'd60, "top away");

    // Clamping at the edges
    tilt_x = 12'h3C0 - 12'd200; tilt_y = 12'h340 - 12'd200; settle;
    expect_aim(8'd255, 8'd239, "clamp right/bottom");
    tilt_x = 12'h3C0 + 12'd200; tilt_y = 12'h340 + 12'd200; settle;
    expect_aim(8'd0, 8'd0, "clamp left/top");

    // Recentre at a new position
    tilt_x = 12'h400; tilt_y = 12'h300; settle;
    recenter = 1'b1; repeat (3) @(posedge clk); recenter = 1'b0; repeat (3) @(posedge clk);
    expect_aim(8'd128, 8'd120, "recentre");
    tilt_x = 12'h400 - 12'd10; settle;
    expect_aim(8'd148, 8'd120, "after recentre");

    // Sensitivity: percent / 50 px per count (16 counts)
    tilt_x = 12'h400 - 12'd16; tilt_y = 12'h300;
    percent = 8'd5; settle;
    expect_aim(8'd130, 8'd120, "5%");
    percent = 8'd50; settle;
    expect_aim(8'd144, 8'd120, "50%");
    percent = 8'd200; settle;
    expect_aim(8'd192, 8'd120, "200%");
    tilt_x = 12'h400 + 12'd16; settle;
    expect_aim(8'd64, 8'd120, "200% left");
    // The largest swing the sensor can report stays at the edge
    tilt_x = 12'h001; tilt_y = 12'hFFE; settle;
    expect_aim(8'd255, 8'd0, "200% full swing");
    tilt_x = 12'hFFE; tilt_y = 12'h001; settle;
    expect_aim(8'd0, 8'd239, "200% full swing back");

    // Shaking hands: +-5 counts at 10 Hz (10 dots each way at 100%, 20 at 200%) must
    // not move the reticle by more than one dot once it has settled.
    tremor(8'd100, "tremor, 100%");
    tremor(8'd200, "tremor, 200%");

    // A turn of 40 counts (80 dots) is mostly done after 240 ms
    percent = 8'd100; tilt_x = 12'h3F0; settle;
    tilt_x = 12'h3F0 - 12'd40;
    repeat (4 * 240) @(posedge clk);
    if (aim_x < 8'd215) begin
        $display("FAIL quick turn: reticle at %0d after 240 ms", aim_x);
        errors = errors + 1;
    end else
        $display("ok   quick turn: reticle at %0d after 240 ms", aim_x);

    // The slack must not keep the aim from reaching the edge of the screen
    tilt_x = 12'h400 - 12'd70; settle;
    if (aim_x !== 8'd255) begin
        $display("FAIL edge: %0d", aim_x);
        errors = errors + 1;
    end

    // Off again, then on: starts centred at the current tilt
    percent = 8'd0; repeat (8) @(posedge clk);
    expect_active(1'b0, "off");
    percent = 8'd100; settle;
    expect_aim(8'd128, 8'd120, "on again: centred");

    // Lost samples (cart gone): inactive, then centred when they return
    valid = 1'b0; repeat (8) @(posedge clk);
    expect_active(1'b0, "cart gone");
    tilt_x = 12'h380; valid = 1'b1; settle;
    expect_aim(8'd128, 8'd120, "cart back: centred");

    // Start while the Pocket is still being picked up: the aim waits, then
    // the steady position is the centre.
    valid = 1'b0; repeat (8) @(posedge clk);
    tilt_x = 12'h3A0; tilt_y = 12'h3A0; valid = 1'b1;
    repeat (4 * 500) @(posedge clk);
    expect_active(1'b0, "waits for a steady hold");
    for (n = 0; n < 127; n = n + 1) begin
        tilt_y = tilt_y - 12'd1; repeat (4 * 8) @(posedge clk);
    end
    expect_active(1'b0, "waits while it is picked up");
    settle;
    expect_active(1'b1, "starts when it is held");
    expect_aim(8'd128, 8'd120, "picked up: centred");
    // Never steady: starts after 4 s. R starts at once.
    valid = 1'b0; repeat (8) @(posedge clk); valid = 1'b1;
    for (n = 0; n < 45; n = n + 1) begin
        if (n == 38) expect_active(1'b0, "moving, before 4 s");
        tilt_x = n[2] ? 12'h380 : 12'h3C0; repeat (4 * 100) @(posedge clk);
    end
    expect_active(1'b1, "moving, after 4 s");
    tilt_x = 12'h380; tilt_y = 12'h321;
    valid = 1'b0; repeat (8) @(posedge clk); valid = 1'b1;
    repeat (4 * 50) @(posedge clk);
    expect_active(1'b0, "before R");
    press_recenter;
    expect_active(1'b1, "R starts at once");
    expect_aim(8'd128, 8'd120, "R: centred");

    // Tilt and D-pad together, 3 dots per frame
    zap_reset = 1'b0;
    frames(2);
    expect_exact(8'd128, 8'd120, "both: start");
    right = 1'b1; up = 1'b1; frames(10); right = 1'b0; up = 1'b0; frames(2);
    expect_exact(8'd158, 8'd90, "both: D-pad right and up");
    frames(20);
    expect_exact(8'd158, 8'd90, "both: shift stays");
    tilt_x = 12'h380 - 12'd20; settle; frames(2);         // 40 dots, 3 of slack
    expect_exact(8'd195, 8'd90, "both: tilt adds to the shift");
    left = 1'b1; frames(5); left = 1'b0; frames(2);
    expect_exact(8'd180, 8'd90, "both: D-pad while tilted");
    left = 1'b1; right = 1'b1; frames(5); left = 1'b0; right = 1'b0; frames(2);
    expect_exact(8'd180, 8'd90, "both: left and right cancel");
    // Tilted far off the right edge: the D-pad still moves the reticle at once
    tilt_x = 12'h380 - 12'd200; settle; frames(2);
    expect_exact(8'd255, 8'd90, "both: at the right edge");
    left = 1'b1; frames(4); left = 1'b0; frames(2);
    expect_exact(8'd243, 8'd90, "both: D-pad leaves the edge");
    // Pushing against an edge does not build up
    up = 1'b1; frames(60); up = 1'b0; frames(2);
    expect_exact(8'd243, 8'd0, "both: at the top edge");
    down = 1'b1; frames(4); down = 1'b0; frames(2);
    expect_exact(8'd243, 8'd12, "both: down from the top");
    // A game reset keeps the aim
    zap_reset = 1'b1; repeat (8) @(posedge clk); zap_reset = 1'b0; frames(2);
    expect_exact(8'd243, 8'd12, "both: after a game reset");
    press_recenter; frames(2);
    expect_exact(8'd128, 8'd120, "both: recentre clears the shift");
    // The sensor stops: the reticle stays and the D-pad goes on alone
    right = 1'b1; frames(10); right = 1'b0; frames(2);
    percent = 8'd0; frames(3);
    if (zap_x !== 8'd158 || zap_y !== 9'd120) begin
        $display("FAIL sensor off: zapper %0d,%0d", zap_x, zap_y); errors = errors + 1;
    end else $display("ok   sensor off: reticle stays");
    down = 1'b1; frames(5); down = 1'b0; frames(2);
    if (zap_x !== 8'd158 || zap_y !== 9'd135) begin
        $display("FAIL D-pad alone: zapper %0d,%0d", zap_x, zap_y); errors = errors + 1;
    end else $display("ok   D-pad alone: %0d,%0d", zap_x, zap_y);

    if (errors == 0) $display("PASS tilt_aim");
    else $display("FAILED tilt_aim: %0d errors", errors);
    $finish;
end

endmodule
