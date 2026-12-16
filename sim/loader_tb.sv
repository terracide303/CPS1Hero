// SPDX-License-Identifier: GPL-3.0-or-later
// Testbench for rom_loader_sd: sends two images in a row (second game after the first) and checks the trailer handling.
// run: iverilog -g2012 -o loader_tb sim/loader_tb.sv src/ecp5/companion/rom_loader_sd.sv && vvp loader_tb
`timescale 1ns/1ps
module tb;
reg clk48 = 0, clk96 = 0, resetn = 0;
always #10 clk48 = ~clk48;
always #5 clk96 = ~clk96;
reg sel_strobe = 0; reg [31:0] img_size = 0; reg [7:0] mem [0:8191]; integer rp = 0; reg avail = 0; reg [7:0] data = 0;
wire accepted, data_strobe, loading, loaded, meta_ok, ioctl_downl, ioctl_wr; wire [191:0] meta; wire [7:0] ioctl_index, ioctl_dout; wire [26:0] ioctl_addr;
rom_loader_sd dut(.clk48(clk48), .clk96(clk96), .resetn(resetn), .sel_strobe(sel_strobe), .sel_index(3'd1), .img_size(img_size),
	.accepted(accepted), .data_avail(avail), .data(data), .data_strobe(data_strobe), .fast(1'b0), .wr_busy(1'b0), .abort(1'b0), .loading(loading), .loaded(loaded),
	.meta(meta), .meta_ok(meta_ok), .ioctl_downl(ioctl_downl), .ioctl_index(ioctl_index), .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout));
// data source: byte available whenever not exhausted
always @(posedge clk48) begin
	if (data_strobe) rp <= rp + 1;
	data <= mem[rp + (data_strobe ? 1 : 0)];
	avail <= 1;
end
integer nwr = 0, bad = 0, i, k;
always @(posedge clk96) if (ioctl_wr) begin
	nwr <= nwr + 1;
	if (ioctl_dout !== mem[ioctl_addr]) bad <= bad + 1;
end
task load(input [31:0] size, input [7:0] dswa, input trailer);
begin
	for (i = 0; i < size; i = i + 1) mem[i] = (i * 7 + dswa) & 8'hff;
	if (trailer) begin
		for (i = 0; i < 64; i = i + 1) mem[size - 64 + i] = 0;
		mem[size-64+0]="C"; mem[size-64+1]="P"; mem[size-64+2]="S"; mem[size-64+3]="1"; mem[size-64+4]="M"; mem[size-64+5]="E"; mem[size-64+6]="T"; mem[size-64+7]="A";
		mem[size-64+8]=1; mem[size-64+10]=dswa; mem[size-64+11]=8'h11; mem[size-64+12]=8'h22;
	end
	rp = 0; nwr = 0; bad = 0;
	@(posedge clk48); img_size = size; sel_strobe = 1; @(posedge clk48); sel_strobe = 0;
	wait (!loaded); wait (loaded); #2000;
end endtask
initial begin
	#100 resetn = 1; #100;
	load(32'd6000, 8'h5a, 1);
	$display("game1: writes=%0d (exp 5936) bad=%0d meta_ok=%b dswa=%h dswb=%h dswc=%h", nwr, bad, meta_ok, meta[80+:8], meta[88+:8], meta[96+:8]);
	// loaded must drop on a new selection, then come back
	#3000000;
	load(32'd5000, 8'h33, 1);
	$display("game2: writes=%0d (exp 4936) bad=%0d meta_ok=%b dswa=%h", nwr, bad, meta_ok, meta[80+:8]);
	#3000000;
	load(32'd5000, 8'h44, 0);
	$display("old container (no trailer): writes=%0d (exp 4936; last 64 bytes lost) meta_ok=%b (exp 0)", nwr, meta_ok);
	$finish;
end
initial begin #2000000000; $display("TIMEOUT"); $finish; end
endmodule
