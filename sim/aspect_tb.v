// SPDX-License-Identifier: GPL-3.0-or-later
// iverilog test of the 4:3 phase accumulator of cps1_video: 597 output pixels from 384 input pixels, every input pixel used, widths 1..2
module tb; reg clk=0; always #1 clk=~clk;
localparam XL=85, XW=597;
reg [9:0] nx=0; reg [8:0] aidx=0; reg [10:0] acc=0; wire [10:0] n=acc+384; wire inw=(nx>=XL)&&(nx<XL+XW);
integer cnt[0:511]; integer i, mx=0, mn=99, maxidx=0;
initial for(i=0;i<512;i=i+1) cnt[i]=0;
always @(posedge clk) begin
  if (nx<XL) begin aidx<=0; acc<=0; end
  else if (inw) begin cnt[aidx]=cnt[aidx]+1; if (aidx>maxidx) maxidx=aidx; if (n>=XW) begin acc<=n-XW; aidx<=aidx+1; end else acc<=n; end
  nx <= (nx==863)?0:nx+1;
end
initial begin #1720; for(i=0;i<=maxidx;i=i+1) begin if(cnt[i]>mx)mx=cnt[i]; if(cnt[i]<mn)mn=cnt[i]; end
  $display("last input index %0d (expect 383), output px per input px min %0d max %0d", maxidx, mn, mx); $finish; end
endmodule
