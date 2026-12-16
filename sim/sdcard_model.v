// SD card model for the CPS1 direct loader testbench: SDHC, 4-bit data, CMD0/8/55/ACMD41/2/3/7/ACMD6/16/17 as sd_rw.v issues them.
// The data of block b is supplied by the testbench through the function card_byte(abs_sector, offset) of the parent module
// (hierarchical call tb.card_byte). LAT_CLK = sd clocks between the end of the CMD17 response and the start bit (card access time).
module sdcard_model (
	input  sdclk,
	input  host_cmd_oe, host_cmd_o, output reg cmd_i,
	input  host_dat_oe, input [3:0] host_dat_o, output reg [3:0] dat_i
);
integer LAT_CLK = 0;
integer n_blocks = 0;
reg [63:0] sh; integer i, k; reg [5:0] idx; reg [31:0] arg; reg [31:0] blk;
wire host_cmd_line = host_cmd_oe ? host_cmd_o : 1'b1;
reg [7:0] cb;
task send_resp(input [5:0] cmd, input [31:0] a, input long);
	reg [47:0] r; integer j;
	begin
		r = {2'b00, cmd, a, 7'h7f, 1'b1};
		for (j = 47; j >= 0; j = j - 1) begin cmd_i = r[j]; @(negedge sdclk); end
		if (long) for (j = 0; j < 88; j = j + 1) begin cmd_i = (j == 87); @(negedge sdclk); end
		cmd_i = 1'b1;
	end
endtask
initial begin cmd_i = 1'b1; dat_i = 4'hf; end
initial begin : main
	forever begin
		@(posedge sdclk);
		if (host_cmd_line == 1'b0) begin
			sh = 64'd1; sh[0] = 1'b0;
			for (i = 1; i < 48; i = i + 1) begin @(posedge sdclk); sh = {sh[62:0], host_cmd_line}; end
			sh = {16'h0, sh[47:0]};
			// sh[47:0] = start(0) trans(1) cmd(6) arg(32) crc(7) stop; bit 47 = first sampled
			idx = sh[45:40]; arg = sh[39:8];
			repeat (2) @(negedge sdclk);
			case (idx)
				6'd0: ;
				6'd8: send_resp(6'd8, 32'h000001aa, 0);
				6'd55: send_resp(6'd55, 32'h00000120, 0);
				6'd41: send_resp(6'h3f, 32'hc0ff8000, 0);
				6'd2:  send_resp(6'h3f, 32'h00112233, 1);
				6'd3:  send_resp(6'd3, 32'h12340500, 0);
				6'd7:  send_resp(6'd7, 32'h00000700, 0);
				6'd6:  send_resp(6'd6, 32'h00000920, 0);
				6'd16: send_resp(6'd16, 32'h00000900, 0);
				6'd17: begin
					send_resp(6'd17, 32'h00000900, 0);
					repeat (LAT_CLK) @(negedge sdclk);
					blk = arg; n_blocks = n_blocks + 1;
					dat_i = 4'h0; @(negedge sdclk);
					for (k = 0; k < 512; k = k + 1) begin
						cb = tb.card_byte(blk, k);
						dat_i = cb[7:4]; @(negedge sdclk);
						dat_i = cb[3:0]; @(negedge sdclk);
					end
					for (k = 0; k < 16; k = k + 1) begin dat_i = 4'h0; @(negedge sdclk); end
					dat_i = 4'hf; @(negedge sdclk);
				end
				default: send_resp(idx, 32'h0, 0);
			endcase
		end
	end
end
endmodule
