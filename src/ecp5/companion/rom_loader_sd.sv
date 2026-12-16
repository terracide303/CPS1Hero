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
	// direct-mode additions (docs/dev/DIRECTLOAD.md). fast=1: the byte source is the FPGA's own SD reader, bytes are paced
	// by 8 clk48 plus the busy flag of jtframe_dwnld (clk96 domain) instead of a fixed 32 clk48. abort: drop the running load.
	input         fast,
	input         wr_busy,
	input         abort,
	// status
	output        loading,
	output        loaded,
	// metadata trailer of the container (last 64 bytes of the image, docs/CONTAINER.md); bytes 0..23 (clk48 domain, static while the game runs)
	output [191:0] meta,
	output reg    meta_ok,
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
reg [1:0]  busy_s;
reg [15:0] pgap;
reg [7:0]  metar [0:23];
reg [31:0] trstart;
wire [31:0] trpos = cnt - trstart;
wire in_tr = idx && (cnt >= trstart);
genvar mi;
generate for (mi = 0; mi < 24; mi = mi + 1) begin : g_meta assign meta[mi*8 +: 8] = metar[mi]; end endgenerate
wire magic = metar[0]==8'h43 && metar[1]==8'h50 && metar[2]==8'h53 && metar[3]==8'h31 && metar[4]==8'h4d && metar[5]==8'h45 && metar[6]==8'h54 && metar[7]==8'h41 && metar[8]==8'h01;

always @(posedge clk48) busy_s <= {busy_s[0], wr_busy};
always @(posedge clk48 or negedge resetn) begin
	if (!resetn) begin
		st <= S_IDLE; active <= 0; sys_ok <= 0; cart_ok <= 0; wr_tog <= 0; data_strobe <= 0; cnt <= 0; pgap <= 0; gap <= 0; meta_ok <= 0; trstart <= 32'hffffffff;
	end else begin
		data_strobe <= 0;
		case (st)
		S_IDLE: if (accepted) begin
			idx <= sel_index[0]; total <= img_size; cnt <= 0; pgap <= 0; trstart <= img_size - 32'd64; meta_ok <= 0;
			if (sel_index == 3'd0) sys_ok <= 0; else cart_ok <= 0;
			st <= S_GAP; active <= 1;     // short pause so downl is seen before the first byte
		end
		S_GAP: begin
			pgap <= pgap + 1'd1;
			if (&pgap[7:0]) st <= S_DATA;
		end
		S_DATA: begin
			if (cnt == total) begin
				if (idx) begin cart_ok <= 1; meta_ok <= magic; end else sys_ok <= 1;
				active <= 0; st <= S_DONE; pgap <= 0;
			end else if (data_avail && gap == 0 && !(fast && busy_s[1])) begin
				dat <= data; adr <= cnt[26:0]; data_strobe <= 1;
				if (in_tr) begin if (trpos < 32'd24) metar[trpos[4:0]] <= data; end   // trailer: captured, not sent to the core
				else wr_tog <= ~wr_tog;
				cnt <= cnt + 1'd1; gap <= fast ? 6'd7 : 6'd31;   // CPS1 port: 32 clk_lo per byte (was 8): jtframe_dwnld has only a one-byte pending buffer, faster bytes were lost (sim)
			end else if (gap != 0) gap <= gap - 1'd1;
		end
		S_DONE: begin pgap <= pgap + 1'd1; if (&pgap) st <= S_IDLE; end
		endcase
		// a new selection while a load runs (direct mode): drop the running load, loaded goes low
		if (abort) begin st <= S_IDLE; active <= 0; cart_ok <= 0; sys_ok <= 0; end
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
