// Loader writes on the bridge -> cheat_codes -> CODES, with unrelated clocks.
`timescale 1ns/1ps
module cheat_codes_tb;
reg clk_74a = 0, clk = 0;
always #6.734 clk_74a = ~clk_74a;
always #23.28 clk = ~clk;

reg         wr = 0;
reg  [31:0] waddr = 0, wdata = 0;
wire        gg_reset, enabled, available, ovr;
wire [128:0] gg_code;
wire [7:0]  value;
reg  [15:0] addr = 0;
reg  [7:0]  data = 0;

cheat_codes dut (.clk_74a(clk_74a), .bridge_wr(wr), .bridge_addr(waddr), .bridge_wr_data(wdata),
                 .clk(clk), .gg_reset(gg_reset), .gg_code(gg_code), .enabled(enabled));
CODES_RAM codes (.clk(clk), .reset(gg_reset), .enable(enabled), .available(available),
                 .addr_in(addr), .data_in(data), .code(gg_code), .genie_ovr(ovr), .genie_data(value));

// Bridge writes are at least 32 SPI bits on four lines apart, twice (address and data).
task write(input [31:0] a, input [31:0] d);
    begin
        @(posedge clk_74a); waddr <= a; wdata <= d; wr <= 1;
        @(posedge clk_74a); wr <= 0;
        repeat (16) @(posedge clk_74a);
        // The loader opens and searches the file after the clear.
        if (a == 32'h400) repeat (270) @(posedge clk);
    end
endtask
task add(input [31:0] a, input [31:0] b); begin write(32'h404, a); write(32'h408, b); end endtask
task look(input [15:0] a, input [7:0] d, input hit, input [7:0] v);
    begin
        repeat (6) @(posedge clk);
        addr = a; data = d; repeat (2) @(posedge clk); #1;
        if (ovr !== hit || (hit && value !== v))
            $fatal(1, "read %04h=%02h: hit %0b value %02h, expected %0b %02h", a, d, ovr, value, hit, v);
    end
endtask
// MiSTer's module as the reference: the same codes and reads must agree.
wire ref_ovr, ref_available;
wire [7:0] ref_value;
CODES #(.MAX_CODES(16)) reference (.clk(clk), .reset(gg_reset), .enable(enabled), .available(ref_available),
                 .addr_in(addr), .data_in(data), .code(gg_code), .genie_ovr(ref_ovr), .genie_data(ref_value));
reg [15:0] pool [0:7];
integer hits = 0, reads = 0;
task compare_random;
    integer n, k, at;
    integer used [0:7];
    begin
        // Addresses that share bytes, and few values. At most two codes for an
        // address: with more, only the last two count, unlike in CODES.
        for (k = 0; k < 8; k = k + 1) begin pool[k] = {8'(k[1:0] * 77), 8'(k[2] * 85)}; used[k] = 0; end
        write(32'h400, 0);
        n = $urandom_range(0, 18);
        for (k = 0; k < n; k = k + 1) begin
            at = $urandom_range(0, 7);
            while (used[at] == 2 && k < 16) at = $urandom_range(0, 7);
            used[at] = used[at] + 1;
            add({$urandom_range(0, 1) == 1 ? 16'h8000 : 16'h0000, pool[at]},
                {16'd0, 8'($urandom_range(0, 3)), 8'($urandom)});
        end
        repeat (8) @(posedge clk);
        write(32'h40C, 1);
        repeat (6) @(posedge clk);
        for (k = 0; k < 400; k = k + 1) begin
            addr = $urandom_range(0, 3) == 0 ? 16'($urandom) : pool[$urandom_range(0, 7)];
            data = 8'($urandom_range(0, 4));
            repeat (2) @(posedge clk); #1;
            if (ovr !== ref_ovr || (ovr && value !== ref_value) || available !== ref_available)
                $fatal(1, "differs from CODES: %04h=%02h: %0b %02h, CODES %0b %02h", addr, data, ovr, value, ref_ovr, ref_value);
            // The data can change late in the cycle
            data = 8'($urandom_range(0, 4)); #1;
            if (ovr !== ref_ovr || (ovr && value !== ref_value)) $fatal(1, "differs from CODES after a data change");
            reads = reads + 2; hits = hits + ovr;
        end
    end
endtask

integer i;
initial begin
    repeat (10) @(posedge clk);
    look(16'h0000, 8'h00, 0, 0);                       // power-up: nothing
    write(32'h400, 0);
    add(32'h0000001F, 32'h03);                         // RAM
    add(32'h80008123, 32'hA942);                       // Game Genie with compare
    add(32'h0000C000, 32'hEA);
    look(16'h001F, 8'h00, 0, 0);                       // not on yet
    write(32'h40C, 1);
    look(16'h001F, 8'h55, 1, 8'h03);
    look(16'h8123, 8'hA9, 1, 8'h42);
    look(16'h8123, 8'hA8, 0, 0);                       // another bank
    look(16'hC000, 8'h00, 1, 8'hEA);
    look(16'hC001, 8'h00, 0, 0);
    // Writes to other registers and unusable codes change nothing
    write(32'h304, 1); write(32'h10000400, 0); write(32'h10000404, 32'h20);
    add(32'h30000040, 32'hFF01); add(32'h20000041, 1); add(32'h00010042, 1);
    look(16'h0040, 0, 0, 0); look(16'h0041, 0, 0, 0); look(16'h0042, 0, 0, 0);
    look(16'hC000, 8'h00, 1, 8'hEA);
    // Room for 16, and more do no harm
    write(32'h400, 0);
    look(16'h001F, 8'h55, 0, 0);
    for (i = 0; i < 20; i = i + 1) add(32'h0300 + i, 32'h40 + i);
    write(32'h40C, 1);
    for (i = 0; i < 20; i = i + 1) look(16'h0300 + i, 8'h00, i < 16, 8'h40 + i);
    look(16'h001F, 8'h55, 0, 0);                       // the old codes are gone
    look(16'h8123, 8'hA9, 0, 0);
    write(32'h400, 0);
    look(16'h0300, 8'h00, 0, 0);
    write(32'h40C, 1);
    look(16'h0000, 8'h00, 0, 0);                       // on without codes
    // Three codes for one address: the last two count
    write(32'h400, 0);
    add(32'h80009000, 32'h0111); add(32'h80009000, 32'h0222); add(32'h80009000, 32'h0333);
    write(32'h40C, 1);
    look(16'h9000, 8'h01, 0, 0); look(16'h9000, 8'h02, 1, 8'h22); look(16'h9000, 8'h03, 1, 8'h33);
    look(16'h9000, 8'h04, 0, 0);
    for (i = 0; i < 500; i = i + 1) compare_random;
    if (hits < 10000) $fatal(1, "only %0d hits", hits);
    $display("ok   same as CODES: %0d reads, %0d hits", reads, hits);
    $display("PASS cheat codes");
    $finish;
end
endmodule
