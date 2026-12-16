// SPDX-License-Identifier: GPL-3.0-or-later
// iverilog test of cps1_mix: unity = old sum (saturated), gain scaling, mute, saturation at x2.
module tb;
reg clk = 0; always #1 clk = ~clk;
reg signed [15:0] fl = 0, fr = 0; reg signed [13:0] pcm = 0; reg [5:0] vm = 16, vf = 16, vo = 16;
wire signed [15:0] ol, or_;
cps1_mix dut(.clk(clk), .fm_l(fl), .fm_r(fr), .pcm(pcm), .vol_main(vm), .vol_fm(vf), .vol_oki(vo), .snd_l(ol), .snd_r(or_));
integer errs = 0, n = 0, seed = 1;
function integer satf(input integer v); satf = v > 32767 ? 32767 : v < -32768 ? -32768 : v; endfunction
integer ex_l, ex_r, a, b, c, i, mi, fi, oi, fli, fri, pci;
task chk(input [5:0] m, input [5:0] f, input [5:0] o);
begin
  vm = m; vf = f; vo = o;
  for (i = 0; i < 300; i = i + 1) begin
    fl = $random(seed); fr = $random(seed); pcm = $random(seed);
    repeat (6) @(posedge clk);
    // expected (floor division by 16 = arithmetic shift)
    mi = m; fi = f; oi = o; fli = fl; fri = fr; pci = pcm;
    a = satf((fli * fi) >>> 4); b = satf(((pci * 2) * oi) >>> 4);
    ex_l = satf(((a + b) * mi) >>> 4);
    a = satf((fri * fi) >>> 4);
    ex_r = satf(((a + b) * mi) >>> 4);
    n = n + 1;
    if (ol !== ex_l[15:0] || or_ !== ex_r[15:0]) begin errs = errs + 1; if (errs < 10) $display("ERR m=%0d f=%0d o=%0d fl=%0d fr=%0d pcm=%0d got %0d %0d want %0d %0d", m, f, o, fl, fr, pcm, ol, or_, ex_l, ex_r); end
  end
end
endtask
initial begin
  chk(16,16,16); chk(32,32,32); chk(0,16,16); chk(16,0,16); chk(16,16,0); chk(8,24,12); chk(31,5,29); chk(16,32,7);
  // unity equals the plain sum of the old mixer
  vm = 16; vf = 16; vo = 16; fl = 12000; fr = -9000; pcm = 3000; repeat (8) @(posedge clk);
  if (ol !== 16'sd18000 || or_ !== -16'sd3000) begin errs = errs + 1; $display("UNITY ERR %0d %0d", ol, or_); end
  fl = 30000; pcm = 8000; repeat (8) @(posedge clk);
  if (ol !== 16'sh7fff) begin errs = errs + 1; $display("SAT ERR %0d", ol); end
  $display("mix_tb: %0d random checks, %0d errors", n, errs); $finish;
end
endmodule
