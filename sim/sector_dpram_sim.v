// Behavioural stand-in for the SCUBA DP16KD netlist src/ecp5/companion/sector_dpram.v (simulation only, same ports):
// 512 x 8 true dual port, registered outputs (read data two clocks after the address, like OUTDATA=REGISTERED).
module sector_dpram (dina, dinb, ada, adb, clka, clkb, cea, ceb, ocea, oceb, wrea, wreb, reseta, resetb, douta, doutb);
	input [7:0] dina, dinb; input [8:0] ada, adb; input clka, clkb, cea, ceb, ocea, oceb, wrea, wreb, reseta, resetb;
	output reg [7:0] douta, doutb;
	reg [7:0] ram [0:511]; reg [7:0] qa, qb;
	always @(posedge clka) begin if (wrea) ram[ada] <= dina; qa <= ram[ada]; douta <= qa; end
	always @(posedge clkb) begin if (wreb) ram[adb] <= dinb; qb <= ram[adb]; doutb <= qb; end
endmodule
