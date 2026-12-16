// SPDX-License-Identifier: GPL-3.0-or-later
module tb;
reg ok=1; reg [7:0] a=8'hff,b=8'hf4,c=8'h9f,fp=8'hC8,fl=8'hD0,df=8'hA2,ts=8'hDC,d1=7,d2=5,d3=2,d4=0;
reg frp=0,flp=0,svc=0,tst=0; reg [2:0] dif=0; wire [23:0] dsw; wire sn,tn;
cps1_dipmeta d(.meta_ok(ok),.m_dswa(a),.m_dswb(b),.m_dswc(c),.m_fp(fp),.m_flip(fl),.m_diff(df),.m_test(ts),.m_d1(d1),.m_d2(d2),.m_d3(d3),.m_d4(d4),.osd_freeplay(frp),.osd_flip(flp),.osd_diff(dif),.osd_service(svc),.osd_test(tst),.dsw(dsw),.service_n(sn),.test_n(tn));
initial begin
 #1 $display("default  %h (exp 9ff4ff)", dsw);
 frp=1; #1 $display("freeplay %h (exp 9bf4ff)", dsw);
 flp=1; #1 $display("+flip    %h (exp 8bf4ff)", dsw);
 frp=0; flp=0; dif=1; #1 $display("easiest  %h (exp 9ff7ff)", dsw);
 dif=2; #1 $display("easy     %h (exp 9ff5ff)", dsw);
 dif=3; #1 $display("hard     %h (exp 9ff2ff)", dsw);
 dif=4; #1 $display("hardest  %h (exp 9ff0ff)", dsw);
 dif=0; tst=1; svc=1; #1 $display("test+svc %h (exp 1ff4ff) sn=%b tn=%b", dsw, sn, tn);
 ok=0; tst=0; svc=0; frp=1; #1 $display("fallback %h (exp 9bf4ff)", dsw);
 ok=1; a=8'hAA; b=8'h55; c=8'hF0; fp=8'hA0|(1<<2)|1; #1 $display("custom fp: byte1 bit1 on=1 %h (exp f055AA | 0x0200 -> f057aa)", dsw);
end
endmodule
