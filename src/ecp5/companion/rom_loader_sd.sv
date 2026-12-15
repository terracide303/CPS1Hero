// rom_loader_sd.sv - receives ROM images from the FPGA Companion (via sd_card.v rom_image_* interface)
// and streams them into the core's ioctl_* download interface (same output stage as flash_loader).
//   image 0 : system ROM, exactly 1 MiB (sp1 x4, lo, sfix, sm1 x2)  -> ioctl_index 0
//   image 1 : .neo cartridge                                         -> ioctl_index 1
module rom_loader_sd (
	input         clk48, clk96, resetn,
	// sd_card.v rom image interface (clk48)
	input         sel_strobe,
	input   [2:0] sel_index,
	input  [31:0] img_size,
	output        accepted,
	input         data_avail,
	input   [7:0] data,
	output reg    data_strobe,
	// status
	output        loading,
	output        loaded,
	// ioctl (clk96)
	output reg        ioctl_downl,
	output reg [7:0]  ioctl_index,
	output reg        ioctl_wr,
	output reg [26:0] ioctl_addr,
	output reg [7:0]  ioctl_dout
);
typedef enum logic [1:0] {S_IDLE, S_DATA, S_GAP, S_DONE} st_t;
st_t st;
localparam [31:0] SYS_SIZE = 32'h100000;
wire size_ok = (sel_index == 3'd0) ? (img_size == SYS_SIZE) :
               (sel_index == 3'd1) ? (img_size > 32'd4096 && img_size <= 32'h1F00000) : 1'b0;
assign accepted = sel_strobe && size_ok && (st == S_IDLE);

reg        idx;
reg [31:0] cnt, total;
reg        wr_tog, active, sys_ok, cart_ok;
reg [7:0]  dat;
reg [26:0] adr;
reg [5:0]  gap;
reg [15:0] pgap;

always @(posedge clk48 or negedge resetn) begin
	if (!resetn) begin
		st <= S_IDLE; active <= 0; sys_ok <= 0; cart_ok <= 0; wr_tog <= 0; data_strobe <= 0; cnt <= 0; pgap <= 0; gap <= 0;
	end else begin
		data_strobe <= 0;
		case (st)
		S_IDLE: if (accepted) begin
			idx <= sel_index[0]; total <= img_size; cnt <= 0; pgap <= 0;
			if (sel_index == 3'd0) sys_ok <= 0; else cart_ok <= 0;
			st <= S_GAP; active <= 1;     // short pause so downl is seen before the first byte
		end
		S_GAP: begin
			pgap <= pgap + 1'd1;
			if (&pgap[7:0]) st <= S_DATA;
		end
		S_DATA: begin
			if (cnt == total) begin
				if (idx) cart_ok <= 1; else sys_ok <= 1;
				active <= 0; st <= S_DONE; pgap <= 0;
			end else if (data_avail && gap == 0) begin
				dat <= data; adr <= cnt[26:0]; wr_tog <= ~wr_tog; data_strobe <= 1;
				cnt <= cnt + 1'd1; gap <= 6'd31;   // CPS1 port: 32 clk_lo per byte (was 8): jtframe_dwnld has only a one-byte pending buffer, faster bytes were lost (sim)
			end else if (gap != 0) gap <= gap - 1'd1;
		end
		S_DONE: begin pgap <= pgap + 1'd1; if (&pgap) st <= S_IDLE; end
		endcase
	end
end

// clk96 domain
reg [2:0] tog_s; reg [1:0] act_s, ok_s;
always @(posedge clk96) begin
	tog_s <= {tog_s[1:0], wr_tog};
	act_s <= {act_s[0], active};
	ok_s  <= {ok_s[0], cart_ok};   // CPS1 port: there is no system ROM image (index 0), the game image alone means loaded (was sys_ok & cart_ok)
	ioctl_downl <= act_s[1];
	ioctl_wr <= (tog_s[2] != tog_s[1]);
	if (tog_s[2] != tog_s[1]) begin ioctl_addr <= adr; ioctl_dout <= dat; ioctl_index <= {7'b0, idx}; end
end
assign loading = ioctl_downl;
assign loaded  = ok_s[1];
endmodule
