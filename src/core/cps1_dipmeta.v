// SPDX-License-Identifier: GPL-3.0-or-later
// cps1_dipmeta - turns the per-game metadata trailer of a .cps1 container (docs/CONTAINER.md) and the OSD settings
// into the three CPS1 DIP bytes and the service / test inputs of jtcps1.
//
// Trailer bytes used here (offsets inside the 64-byte trailer):
//   10..12 DSWA, DSWB, DSWC defaults (MRA <switches default=..>)      13 players, 14 buttons (not used here)
//   16 free play dip, 17 flip dip, 23 test dip : [7] valid, [6:5] DSW byte (0 A,1 B,2 C), [4:2] bit, [0] bit value that means "ON"
//   18 difficulty dip : [7] valid, [6:5] DSW byte, [4:2] shift, [1:0] width-1
//   19..22 difficulty field values for the OSD levels Easiest, Easy, Hard, Hardest (Normal = the game default, no override)
// When the container carries no valid trailer, the Final Fight values are used (old containers keep working).
module cps1_dipmeta(
    input         meta_ok,                       // trailer found and version 1
    input  [7:0]  m_dswa, m_dswb, m_dswc,        // trailer bytes 10..12
    input  [7:0]  m_fp, m_flip, m_diff, m_test,  // trailer bytes 16, 17, 18, 23
    input  [7:0]  m_d1, m_d2, m_d3, m_d4,        // trailer bytes 19..22
    input         osd_freeplay, osd_flip,        // OSD: 1 = switch ON
    input  [2:0]  osd_diff,                      // 0 game default, 1 Easiest, 2 Easy, 3 Hard, 4 Hardest
    input         osd_service, osd_test,         // OSD: 1 = ON
    output [23:0] dsw,                           // {DSWC, DSWB, DSWA}
    output        service_n, test_n              // active low inputs of the core
);
// Final Fight fallback: DSW ff,f4,9f; free play DSWC bit 2 (ON = 0); flip DSWC bit 4 (ON = 0); test DSWC bit 7 (Test = 0);
// difficulty DSWB bits 2:0 (Easiest 7, Easy 5, Hard 2, Hardest 0)
wire [7:0] a   = meta_ok ? m_dswa : 8'hff,  b = meta_ok ? m_dswb : 8'hf4,  c = meta_ok ? m_dswc : 8'h9f;
wire [7:0] fp  = meta_ok ? m_fp   : 8'hC8,  fl = meta_ok ? m_flip : 8'hD0,  ts = meta_ok ? m_test : 8'hDC;
wire [7:0] df  = meta_ok ? m_diff : 8'hA2;
wire [7:0] d1  = meta_ok ? m_d1 : 8'd7, d2 = meta_ok ? m_d2 : 8'd5, d3 = meta_ok ? m_d3 : 8'd2, d4 = meta_ok ? m_d4 : 8'd0;

function [23:0] setbit(input [23:0] v, input [7:0] enc, input on);
    reg [4:0] pos;
    reg val;
    begin
        pos = {enc[6:5], 3'b000} + {2'b00, enc[4:2]};   // byte*8 + bit (byte 0..2 -> 0..23)
        val = on ? enc[0] : ~enc[0];
        setbit = v;
        if (enc[7] && enc[6:5] != 2'd3) setbit[pos] = val;
    end
endfunction

function [23:0] setdiff(input [23:0] v, input [7:0] enc, input [7:0] val);
    reg [4:0] pos;
    reg [3:0] width;
    integer i;
    begin
        pos = {enc[6:5], 3'b000} + {2'b00, enc[4:2]};
        width = {2'b00, enc[1:0]} + 4'd1;
        setdiff = v;
        if (enc[7] && enc[6:5] != 2'd3)
            for (i = 0; i < 4; i = i + 1)
                if (i < width && (pos + i) < 24) setdiff[pos + i] = val[i];
    end
endfunction

wire [23:0] base = {c, b, a};
wire [7:0]  dval = osd_diff == 3'd1 ? d1 : osd_diff == 3'd2 ? d2 : osd_diff == 3'd3 ? d3 : d4;
wire [23:0] s0 = setbit(base, fp, osd_freeplay);
wire [23:0] s1 = setbit(s0, fl, osd_flip);
wire [23:0] s2 = osd_test ? setbit(s1, ts, 1'b1) : s1;      // test dip is only forced ON, otherwise the game default stays
assign dsw = (osd_diff != 3'd0 && osd_diff <= 3'd4) ? setdiff(s2, df, dval) : s2;
assign service_n = ~osd_service;
assign test_n    = ~osd_test;
endmodule
