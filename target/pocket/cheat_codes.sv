//
// cheat_codes.sv: cheat codes from the Chip32 loader to MiSTer's CODES module
//
// The loader reads the file of Cheat Manager and writes, before the game starts:
//   400h  any value: remove all codes and turn cheats off
//   404h  first word of a code:  [31:28] type, [27:0] CPU address
//   408h  second word, which adds the code: [7:0] value, [15:8] compare
//   40Ch  bit 0: turn cheats on
// Type 0 replaces the byte at the address. Type 8 does so only where the game
// would read the compare value. Other types and addresses above FFFFh are left out.
//
`default_nettype none

module cheat_codes (
    input  wire         clk_74a,
    input  wire         bridge_wr,
    input  wire [31:0]  bridge_addr,
    input  wire [31:0]  bridge_wr_data,

    input  wire         clk,          // clock of the CODES module
    output reg          gg_reset = 1'b0,
    output reg  [128:0] gg_code = 129'd0,
    output wire         enabled
);

// clk_74a side: hold one code and flip a toggle. The loader needs two bridge
// writes per code, which is far longer than the crossing takes.
reg [31:0] first = 32'd0;
reg [32:0] held = 33'd0;              // {compare flag, address, compare, value}
reg        clear_t = 1'b0, add_t = 1'b0, enable = 1'b0;

wire       type_ok = (first[31:28] == 4'h0 || first[31:28] == 4'h8) && first[27:16] == 12'd0;

always @(posedge clk_74a) if (bridge_wr) begin
    case (bridge_addr)
    32'h400: begin
        clear_t <= ~clear_t;
        enable  <= 1'b0;
    end
    32'h404: first <= bridge_wr_data;
    32'h408: if (type_ok) begin
        held  <= {first[31], first[15:0], bridge_wr_data[15:0]};
        add_t <= ~add_t;
    end
    32'h40C: enable <= bridge_wr_data[0];
    default: ;
    endcase
end

// clk side
reg [2:0] clear_s = 3'd0, add_s = 3'd0;
reg [1:0] enable_s = 2'd0;
assign enabled = enable_s[1];

always @(posedge clk) begin
    clear_s  <= {clear_s[1:0], clear_t};
    add_s    <= {add_s[1:0], add_t};
    enable_s <= {enable_s[0], enable};
    gg_reset <= clear_s[2] ^ clear_s[1];
    // CODES takes a code at the rising edge of bit 128.
    gg_code[128] <= add_s[2] ^ add_s[1];
    if (add_s[2] ^ add_s[1])
        gg_code[127:0] <= {31'd0, held[32], 16'd0, held[31:16], 24'd0, held[15:8], 24'd0, held[7:0]};
end

endmodule

`default_nettype wire
