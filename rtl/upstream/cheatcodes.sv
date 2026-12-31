// Cheat Code handling by Kitrinx
// Apr 21, 2019

// Code layout:
// {clock bit, 32'bcode flags, 32'b address, 32'b compare, 32'b replace}
//  128        127:96          95:64         63:32         31:0
// Integer values are in BIG endian byte order, so it up to the loader
// or generator of the code to re-arrange them correctly.

module CODES(
	input  clk,        // Best to not make it too high speed for timing reasons
	input  reset,      // This should only be triggered when a new rom is loaded or before new codes load, not warm reset
	input  enable,
	output available,
	input  [ADDR_WIDTH - 1:0] addr_in,
	input  [DATA_WIDTH - 1:0] data_in,
	input  [128:0] code,
	output genie_ovr,
	output [DATA_WIDTH - 1:0] genie_data
);

parameter ADDR_WIDTH   = 16; // Not more than 32
parameter DATA_WIDTH   = 8;  // Not more than 32
parameter MAX_CODES    = 32;

localparam INDEX_SIZE  = $clog2(MAX_CODES-1); // Number of bits for index, must accomodate MAX_CODES

localparam DATA_S      = DATA_WIDTH - 1;
localparam COMP_S      = DATA_S + DATA_WIDTH;
localparam ADDR_S      = COMP_S + ADDR_WIDTH;
localparam COMP_F_S    = ADDR_S + 1;
localparam ENA_F_S     = COMP_F_S + 1;

reg [ENA_F_S:0] codes[MAX_CODES];

wire [ADDR_WIDTH-1: 0] code_addr    = code[64+:ADDR_WIDTH];
wire [DATA_WIDTH-1: 0] code_compare = code[32+:DATA_WIDTH];
wire [DATA_WIDTH-1: 0] code_data    = code[0+:DATA_WIDTH];
wire code_comp_f = code[96];

wire [COMP_F_S:0] code_trimmed = {code_comp_f, code_addr, code_compare, code_data};

reg [INDEX_SIZE:0] index = '0;

assign available = |index;

reg code_change;
always_ff @(posedge clk) begin
	int x;
	if (reset) begin
		index <= 0;
		code_change <= 0;
		for (x = 0; x < MAX_CODES; x = x + 1) codes[x] <= '0;
	end else begin
		code_change <= code[128];
		if (code[128] && ~code_change && (index < MAX_CODES)) begin // detect posedge
			codes[index] <= {1'b1, code_trimmed};
			index <= index + 1'b1;
		end
	end
end

always_comb begin
	int x;
	genie_ovr = 0;
	genie_data = '0;

	if (enable) begin
		for (x = 0; x < MAX_CODES; x = x + 1) begin
			if (codes[x][ENA_F_S] && codes[x][ADDR_S-:ADDR_WIDTH] == addr_in) begin
				if (!codes[x][COMP_F_S] || (codes[x][COMP_S-:DATA_WIDTH] == data_in)) begin
					genie_ovr = 1;
					genie_data = codes[x][DATA_S-:DATA_WIDTH];
				end
			end
		end
	end
end

endmodule

// Pocket: the function of CODES for 16-bit addresses, 8-bit data and 16 codes,
// with less logic and a short path from data_in to the outputs.
//
// Two 256 x 16 RAMs, addressed by the high and the low byte of the CPU address,
// hold one bit for each code with that byte. Codes whose bits are set in both
// match the address. The two last matching codes are then read and registered,
// so that only their compare values wait for the data. The result follows the
// address by two clocks; the CPU reads the data at the end of a cycle of 12 or
// more clocks, with the address stable for at least three.
//
// Difference from CODES: of more than two codes for one address, only the last
// two count. A reset takes 256 clocks. Add codes before the game starts, at
// least 8 clocks apart.
module CODES_RAM(
	input  clk,
	input  reset,
	input  enable,
	output available,
	input  [15:0] addr_in,
	input  [7:0]  data_in,
	input  [128:0] code,          // as in CODES
	output genie_ovr,
	output [7:0] genie_data
);

(* ramstyle = "M10K, no_rw_check" *) reg [15:0] hi_ram[256];
(* ramstyle = "M10K, no_rw_check" *) reg [15:0] lo_ram[256];
// {has compare, compare, value}, twice for two reads at a time
(* ramstyle = "MLAB, no_rw_check" *) reg [16:0] code_ram_a[16];
(* ramstyle = "MLAB, no_rw_check" *) reg [16:0] code_ram_b[16];

initial begin
	int i;
	for (i = 0; i < 256; i = i + 1) begin
		hi_ram[i] = '0;
		lo_ram[i] = '0;
	end
end

reg [4:0]  count = '0;                 // codes held
reg        clearing = 0;
reg [7:0]  clear_at = '0;
reg        pending = 0;                // a code waits to be added
reg [1:0]  step = '0;
reg [15:0] new_addr = '0;
reg [16:0] new_code = '0;
reg        code_change = 0;

assign available = |count;

// One RAM port: updates take it over, which happens only before a game starts.
wire        busy  = clearing | pending;
wire [7:0]  hi_at = clearing ? clear_at : pending ? new_addr[15:8] : addr_in[15:8];
wire [7:0]  lo_at = clearing ? clear_at : pending ? new_addr[7:0]  : addr_in[7:0];
wire        add   = pending && !clearing && step == 2'd2;
wire [15:0] bit_of_new = 16'd1 << count[3:0];
reg  [15:0] hi_q = '0, lo_q = '0;
reg         ready = 0;                 // hi_q and lo_q are for the CPU's address

always_ff @(posedge clk) begin
	if (clearing | add) hi_ram[hi_at] <= clearing ? 16'd0 : hi_q | bit_of_new;
	hi_q <= hi_ram[hi_at];
end
always_ff @(posedge clk) begin
	if (clearing | add) lo_ram[lo_at] <= clearing ? 16'd0 : lo_q | bit_of_new;
	lo_q <= lo_ram[lo_at];
end
always_ff @(posedge clk) if (add) code_ram_a[count[3:0]] <= new_code;
always_ff @(posedge clk) if (add) code_ram_b[count[3:0]] <= new_code;

always_ff @(posedge clk) begin
	ready       <= ~busy;
	code_change <= code[128];
	if (reset) begin
		clearing <= 1;
		clear_at <= '0;
		count    <= '0;
		pending  <= 0;
		step     <= '0;
	end else begin
		if (clearing) begin
			clear_at <= clear_at + 1'd1;
			if (&clear_at) clearing <= 0;
		end else if (pending) begin
			step <= step + 1'd1;
			if (add) begin
				count   <= count + 1'd1;
				pending <= 0;
				step    <= '0;
			end
		end
		if (code[128] && ~code_change && ~count[4] && ~pending) begin
			pending  <= 1;
			step     <= '0;
			new_addr <= code[64+:16];
			new_code <= {code[96], code[32+:8], code[0+:8]};
		end
	end
end

// First clock: the codes for this address. Second clock: the last two of them.
wire [15:0] found = hi_q & lo_q;
logic [3:0] last, prior;
logic       has_last, has_prior;
always_comb begin
	int i;
	last = '0;
	prior = '0;
	has_last = 0;
	has_prior = 0;
	for (i = 0; i < 16; i = i + 1)
		if (found[i]) begin
			prior = last;
			has_prior = has_last;
			last = i[3:0];
			has_last = 1;
		end
end

reg [16:0] code_a = '0, code_b = '0;
reg        valid_a = 0, valid_b = 0;
always_ff @(posedge clk) begin
	code_a  <= code_ram_a[last];
	code_b  <= code_ram_b[prior];
	valid_a <= enable & ready & has_last;
	valid_b <= enable & ready & has_prior;
end

// As in CODES, the last of several matching codes counts.
wire use_a = valid_a & (~code_a[16] | code_a[15:8] == data_in);
wire use_b = valid_b & (~code_b[16] | code_b[15:8] == data_in);
assign genie_ovr  = use_a | use_b;
assign genie_data = use_a ? code_a[7:0] : code_b[7:0];

endmodule
