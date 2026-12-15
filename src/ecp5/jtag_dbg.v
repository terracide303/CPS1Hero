// JTAG debug register (ECP5 JTAGG ER1, instruction 0x32). Read with tools/icepi_jtag.py style script.
module jtag_dbg #(parameter W = 384) (input [W-1:0] data);
    wire jtck, jtdi, jshift, jce1, jrstn, jupdate, jrti1, jtdo1;
    (* keep *) reg [W-1:0] sr;
    (* keep *) JTAGG #(.ER1("ENABLED"), .ER2("DISABLED")) jtag (.JTCK(jtck), .JTDI(jtdi), .JSHIFT(jshift), .JUPDATE(jupdate), .JRSTN(jrstn), .JCE1(jce1), .JRTI1(jrti1), .JTDO1(jtdo1));
    always @(posedge jtck) begin
        if (jce1 && !jshift) sr <= data;
        else if (jce1 && jshift) sr <= {jtdi, sr[W-1:1]};
    end
    assign jtdo1 = sr[0];
endmodule
