// Simulation model of rtl/upstream/dpram.vhd (altsyncram, registered address,
// unregistered output): one clock of read latency, old data on a same-address
// read from the other port.
module dpram #(
    parameter init_file = " ", parameter widthad_a = 8, parameter width_a = 8,
    parameter outdata_reg_a = "UNREGISTERED", parameter outdata_reg_b = "UNREGISTERED"
) (
    input clock_a, input [widthad_a-1:0] address_a, input [width_a-1:0] data_a,
    input wren_a, input [width_a/8-1:0] byteena_a, output reg [width_a-1:0] q_a,
    input clock_b, input [widthad_a-1:0] address_b, input [width_a-1:0] data_b,
    input wren_b, input [width_a/8-1:0] byteena_b, output reg [width_a-1:0] q_b
);
  reg [width_a-1:0] memory [0:(1<<widthad_a)-1];
  integer i;
  initial for (i = 0; i < (1<<widthad_a); i = i + 1) memory[i] = 0;
  always @(posedge clock_a) begin
    q_a <= memory[address_a];
    if (wren_a) memory[address_a] <= data_a;
  end
  always @(posedge clock_b) begin
    q_b <= memory[address_b];
    if (wren_b) memory[address_b] <= data_b;
  end
endmodule
