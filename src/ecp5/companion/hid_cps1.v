// SPDX-License-Identifier: GPL-3.0-or-later
// hid_cps1.v - HID target (USB gamepads/keyboard via FPGA Companion, DB9 joystick) for the CPS1 core.
// Derived from hid_neo.v of the Neo Geo ECP5 repo. Differences: six fire buttons, start/coin/menu decoded from the
// companion's real gamepad report (extra buttons byte: bit0 L, bit1 R, bit2 Select/Back, bit3 Start, bit4 LT, bit5 RT; joy byte bits 4..7 = buttons 1..4),
// keyboard A/S/D for buttons 4..6.
// Outputs are active high, jtframe order: pN = {btn6,btn5,btn4,btn3,btn2,btn1, up,down,left,right}.
module hid_cps1 (
  input             clk,
  input             reset,
  input             clr,                // OSD visible: the firmware no longer forwards pad/keyboard events, so forget the held state (it would stay stuck)
  input             data_in_strobe,
  input             data_in_start,
  input       [7:0] data_in,
  output reg  [7:0] data_out,
  input       [5:0] db9_port,   // {fire2,fire,up,down,left,right} of the local DB9 joystick (active high)
  output reg        irq,
  input             iack,
  output reg  [9:0] p1,
  output reg  [9:0] p2,
  output            start1, start2, coin1, coin2,
  output            menu_combo          // Select+Start on a pad: opens the OSD
);
reg [3:0] state;
reg [7:0] command;
reg [7:0] device;
reg [7:0] joy0, joy1, ex0, ex1;       // companion gamepad reports: direction/button byte and extra buttons byte
reg [9:0] kp1, kp2;                   // keyboard state in the same layout as p1/p2
reg kstart1, kstart2, kcoin1, kcoin2;
reg [5:0] db9D, db9D2;
reg irq_enable;

wire rel = data_in[7];
wire [6:0] kc = data_in[6:0];

always @(posedge clk) begin
  if (reset) begin
    state <= 0; irq <= 0; irq_enable <= 0;
    joy0 <= 0; joy1 <= 0; ex0 <= 0; ex1 <= 0; kp1 <= 0; kp2 <= 0;
    kstart1 <= 0; kstart2 <= 0; kcoin1 <= 0; kcoin2 <= 0;
  end else begin
    db9D <= db9_port; db9D2 <= db9D;
    if (irq_enable && db9D2 != db9D) begin irq <= 1; irq_enable <= 0; end
    if (iack) irq <= 0;
    if (data_in_strobe) begin
      if (data_in_start) begin state <= 0; command <= data_in; end
      else begin
        if (state != 4'd15) state <= state + 1'd1;
        if (command == 8'd0) begin
          if (state == 0) data_out <= 8'h01;
          if (state == 1) data_out <= 8'h00;
        end
        if (command == 8'd1 && state == 0) begin
          // keyboard (USB HID usage codes): arrows, Z X C / A S D = buttons 1..6, 1/2 start, 5/6 coin
          case (kc)
            7'h52: kp1[3] <= ~rel;  // up
            7'h51: kp1[2] <= ~rel;  // down
            7'h50: kp1[1] <= ~rel;  // left
            7'h4f: kp1[0] <= ~rel;  // right
            7'h1d: kp1[4] <= ~rel;  // Z  button 1
            7'h1b: kp1[5] <= ~rel;  // X  button 2
            7'h06: kp1[6] <= ~rel;  // C  button 3
            7'h04: kp1[7] <= ~rel;  // A  button 4
            7'h16: kp1[8] <= ~rel;  // S  button 5
            7'h07: kp1[9] <= ~rel;  // D  button 6
            7'h1e: kstart1 <= ~rel; // 1  start P1
            7'h1f: kstart2 <= ~rel; // 2  start P2
            7'h0c: kp2[3] <= ~rel;  // I  P2 up
            7'h0e: kp2[2] <= ~rel;  // K  P2 down
            7'h0d: kp2[1] <= ~rel;  // J  P2 left
            7'h0f: kp2[0] <= ~rel;  // L  P2 right
            7'h0a: kp2[4] <= ~rel;  // G  P2 button 1
            7'h0b: kp2[5] <= ~rel;  // H  P2 button 2
            7'h17: kp2[6] <= ~rel;  // T  P2 button 3
            7'h1c: kp2[7] <= ~rel;  // Y  P2 button 4
            7'h18: kp2[8] <= ~rel;  // U  P2 button 5
            7'h12: kp2[9] <= ~rel;  // O  P2 button 6
            7'h22: kcoin1  <= ~rel; // 5  coin 1
            7'h23: kcoin2  <= ~rel; // 6  coin 2
            default: ;
          endcase
        end
        if (command == 8'd3) begin  // joystick: device, joy, ax, ay, extra
          if (state == 0) device <= data_in;
          if (state == 1) begin if (device == 0) joy0 <= data_in; else if (device == 1) joy1 <= data_in; end
          if (state == 4) begin if (device == 0) ex0 <= data_in; else if (device == 1) ex1 <= data_in; end
        end
        if (command == 8'd4) begin
          if (state == 0) irq_enable <= 1;
          data_out <= {2'b00, db9D};
        end
      end
    end
  end
  if (clr && !reset) begin   // OSD visible: pad/keyboard state is stale (the firmware stops forwarding it), start from neutral
    joy0 <= 0; joy1 <= 0; ex0 <= 0; ex1 <= 0; kp1 <= 0; kp2 <= 0;
    kstart1 <= 0; kstart2 <= 0; kcoin1 <= 0; kcoin2 <= 0;
  end
end

// companion joy byte: bit0 right, 1 left, 2 down, 3 up, 4..7 buttons 1..4; extra: bit0 L (button 5), bit1 R (button 6), bit2 Select, bit3 Start
wire [9:0] jp1 = {ex0[1], ex0[0], joy0[7], joy0[6], joy0[5], joy0[4], joy0[3], joy0[2], joy0[1], joy0[0]};
wire [9:0] jp2 = {ex1[1], ex1[0], joy1[7], joy1[6], joy1[5], joy1[4], joy1[3], joy1[2], joy1[1], joy1[0]};
// db9: bit0 right, 1 left, 2 down, 3 up, 4 fire, 5 fire2 -> buttons 1, 2
wire [9:0] dp1 = {4'b0000, db9_port[5], db9_port[4], db9_port[3], db9_port[2], db9_port[1], db9_port[0]};
always @(*) begin
  p1 = jp1 | dp1 | kp1;
  p2 = jp2 | kp2;
end
assign start1 = kstart1 | ex0[3];
assign start2 = kstart2 | ex1[3];
assign coin1  = kcoin1 | ex0[2];
assign coin2  = kcoin2 | ex1[2];
assign menu_combo = (ex0[2] & ex0[3]) | (ex1[2] & ex1[3]);
endmodule
