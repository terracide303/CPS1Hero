// SPDX-License-Identifier: GPL-3.0-or-later
// Tag RAM for jtframe_romrq_lcache (TAG_RAM=1) built from LUT RAM instead of block RAM: the block RAM output
// delay (5.8 ns clk-to-q in nextpnr) was the limit of the ROM cache path at 80 MHz. Same ports as jtframe_dual_ram.
module cps1_tagram #(parameter DW=8, AW=8)(
    input               clk0, input [DW-1:0] data0, input [AW-1:0] addr0, input we0, output reg [DW-1:0] q0,
    input               clk1, input [DW-1:0] data1, input [AW-1:0] addr1, input we1, output reg [DW-1:0] q1
);
(* syn_ramstyle = "distributed" *) reg [DW-1:0] mem[0:(1<<AW)-1];
always @(posedge clk1) begin
    if( we1 ) mem[addr1] <= data1;
end
always @(posedge clk0) q0 <= mem[addr0];
always @(posedge clk1) q1 <= mem[addr1];
endmodule
