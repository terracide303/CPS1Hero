// cps1_mix.v - audio mixer of the CPS1 port (beta4): FM (YM2151, 16 bit stereo) + PCM (OKI, 14 bit mono, x2) with their own gains, then a main gain.
// Gains are 0..32 with 16 = unity (x1), 32 = x2. At unity (16,16,16) the output is the plain saturated sum of FM and PCM x2, as before beta4.
// Three register stages at clk (80 MHz): per-source gain, sum, main gain; every stage saturates to 16 bit. 5 multipliers (18x18).
module cps1_mix (
    input                clk,
    input  signed [15:0] fm_l, fm_r,
    input  signed [13:0] pcm,
    input         [5:0]  vol_main, vol_fm, vol_oki,
    output signed [15:0] snd_l, snd_r
);
function signed [15:0] sat(input signed [19:0] v);
    sat = (v > 20'sd32767) ? 16'sh7fff : (v < -20'sd32768) ? 16'sh8000 : v[15:0];
endfunction
wire signed [6:0]  g_fm   = {1'b0, vol_fm};
wire signed [6:0]  g_oki  = {1'b0, vol_oki};
wire signed [6:0]  g_main = {1'b0, vol_main};
wire signed [22:0] p_fl = fm_l * g_fm, p_fr = fm_r * g_fm;
wire signed [14:0] pcm2 = {pcm, 1'b0};
wire signed [21:0] p_pc = pcm2 * g_oki;
reg signed [15:0] s_fl, s_fr, s_pc;
always @(posedge clk) begin
    s_fl <= sat(p_fl >>> 4);
    s_fr <= sat(p_fr >>> 4);
    s_pc <= sat(p_pc >>> 4);
end
reg signed [16:0] m_l, m_r;
always @(posedge clk) begin
    m_l <= {s_fl[15], s_fl} + {s_pc[15], s_pc};
    m_r <= {s_fr[15], s_fr} + {s_pc[15], s_pc};
end
wire signed [23:0] p_ml = m_l * g_main, p_mr = m_r * g_main;
reg signed [15:0] o_l, o_r;
always @(posedge clk) begin
    o_l <= sat(p_ml >>> 4);
    o_r <= sat(p_mr >>> 4);
end
assign snd_l = o_l;
assign snd_r = o_r;
endmodule
