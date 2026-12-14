// SPDX-License-Identifier: GPL-3.0-or-later
// Equivalent of the module jtframe generates from hdl/inc/header.v for jtcps1
// (registers documented in the MRA comments: 39[7] pang3, 40[1:0] joymode).
module jtcps1_header(
    input            clk,
                     header, prog_we,
    output reg [1:0] joymode=0,
    output reg       pang3=0,
    input      [5:0] prog_addr,
    input      [7:0] prog_data
);
always @(posedge clk) begin
    if( header && prog_addr==6'd39 && prog_we ) pang3    <= prog_data[7];
    if( header && prog_addr==6'd40 && prog_we ) joymode  <= prog_data[1:0];
end
endmodule
