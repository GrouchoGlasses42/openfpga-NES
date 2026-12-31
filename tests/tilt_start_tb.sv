// Start and restart of the tilt sensor: tilt_supervisor and edgba_bridge
// against the EverDrive model. One simulated millisecond is 100 clocks.
`timescale 1ns/1ps
module tilt_start_tb;

reg clk = 0;
always #6.7 clk = ~clk;

reg  want = 0, direct = 0;       // direct: the bridge without the supervisor
wire sup_enable, good;
wire enable = direct ? want : sup_enable;
wire tilt_valid, tilt_update, ready;
wire [11:0] tilt_x, tilt_y;
wire [15:0] ad_out; wire ad_oe; wire [7:0] ahi_out; wire ahi_oe;
wire cs_n, rd_n, wr_n, cs2_n;
reg  floating = 1;               // what an undriven bus reads as

reg  [15:0] cart_ad;  reg cart_ad_en = 0;
reg  [7:0]  cart_dq;  reg cart_dq_en = 0;
wire [15:0] ad_bus  = ad_oe  ? ad_out  : cart_ad_en ? cart_ad : {16{floating}};
wire [7:0]  ahi_bus = ahi_oe ? ahi_out : cart_dq_en ? cart_dq : {8{floating}};

tilt_supervisor #(.CLK_HZ(100_000)) supervisor (
    .clk(clk), .want(want && !direct), .update(tilt_update), .x(tilt_x), .y(tilt_y),
    .enable(sup_enable), .good(good));

edgba_bridge #(.CLK_HZ(100_000), .T(4)) bridge (
    .clk(clk), .enable(enable), .auto_setup(1'b1), .cfg_tilt(1'b1), .cfg_gyro(1'b0), .diag(1'b0),
    .host_req(1'b0), .host_rnw(1'b1), .host_addr(8'h00), .host_wdata(16'h0000),
    .host_ack(), .host_rdata(), .ready(ready), .gave_up(), .gpio_fwd(),
    .tilt_x(tilt_x), .tilt_y(tilt_y), .tilt_valid(tilt_valid), .tilt_update(tilt_update),
    .ad_out(ad_out), .ad_oe(ad_oe), .ad_in(ad_bus), .ahi_out(ahi_out), .ahi_oe(ahi_oe),
    .ahi_in(ahi_bus), .cs_n(cs_n), .rd_n(rd_n), .wr_n(wr_n), .cs2_n(cs2_n), .phi());

`include "everdrive_model.svh"

integer now = 0, div = 0, fails = 0, last_good = -1, n;
always @(posedge clk) begin
    div = div + 1;
    if (div == 100) begin div = 0; now = now + 1; end
    if (good && tilt_x == 12'h3A5 && tilt_y == 12'h39B) last_good = now;
    if (good && !(tilt_x == 12'h3A5 && tilt_y == 12'h39B)) begin
        fails = fails + 1; $display("FAIL: wrong sample passed on: %h %h", tilt_x, tilt_y);
    end
end
task ms(input integer count); repeat (count * 100) @(posedge clk); endtask
task check(input cond, input [8*64-1:0] what);
    if (cond) $display("ok: %0s", what);
    else begin fails = fails + 1; $display("FAIL: %0s", what); end
endtask

// Power comes `delay` ms after the setting; gives the time from power to the
// first sample, or -1 after `limit` ms.
integer t0, took;
task start(input integer delay, input integer limit);
    begin
        want = 0; powered = 0; ms(50);
        last_good = -1;
        want = 1; ms(delay); powered = 1; t0 = now;
        while (last_good < 0 && now - t0 < limit) @(posedge clk);
        took = last_good < 0 ? -1 : last_good - t0;
    end
endtask

initial begin
    direct = 1;
    start(300, 40000);
    $display("bridge alone, power 300 ms after the setting: %0d ms", took);
    check(took > 15000, "the bridge alone needs a long time (the reported fault)");
    direct = 0;
    for (n = 0; n < 4; n = n + 1) begin
        floating = n[0];
        start(n * 1300, 10000);
        $display("supervisor, power %0d ms after the setting: %0d ms", n * 1300, took);
        check(took >= 0 && took < 7000, "sensor works within 7 s of power");
    end
    // Power lost and back, as in sleep, with both kinds of idle bus
    for (n = 0; n < 2; n = n + 1) begin
        floating = n[0];
        powered = 0; ms(3000); powered = 1; t0 = now; last_good = -1;
        while (last_good < 0 && now - t0 < 10000) @(posedge clk);
        $display("power lost for 3 s: back after %0d ms", last_good < 0 ? -1 : last_good - t0);
        check(last_good >= 0 && last_good - t0 < 7000, "sensor works again after a power loss");
    end
    // Steady operation: no restarts
    n = boot_keys; ms(8000);
    check(boot_keys == n && now - last_good < 20, "no restart while samples arrive");
    // No cart: stop, release the slot, and try again after the setting changes
    want = 0; ms(20); powered = 0; want = 1; ms(62000);
    check(!sup_enable && last_good >= 0, "slot released after ten attempts");
    ms(3000);
    check(!sup_enable, "slot stays released");
    powered = 1; want = 0; ms(20); last_good = -1; want = 1; ms(3000);
    check(last_good >= 0, "starts again after the setting changes");
    want = 0; ms(2);
    check(!sup_enable, "off releases the slot");
    if (fails == 0) $display("PASS tilt start");
    $finish;
end
endmodule
