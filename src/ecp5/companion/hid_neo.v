// hid_neo.v - HID target (USB gamepads/keyboard via FPGA Companion) for the Neo Geo core.
// Outputs P1/P2 control bits in Neo Geo order {select,start,F,E,B,A,right,left,down,up} plus coin buttons.
module hid_neo (
  input             clk,
  input             reset,
  input             data_in_strobe,
  input             data_in_start,
  input       [7:0] data_in,
  output reg  [7:0] data_out,
  input       [5:0] db9_port,   // local db9 joystick 0 {fire2,fire,up,down,left,right}-ish
  output reg        irq,
  input             iack,
  output reg  [9:0] p1,         // {select,start,F,E,B,A,R,L,D,U}
  output reg  [9:0] p2,
  output            coin1,
  output            coin2
);
reg [3:0] state;
reg [7:0] command;
reg [7:0] device;
reg [7:0] joy0, joy1, joy_ex0, joy_ex1;
reg [7:0] kjoy;        // keyboard-derived P1: {C?,..}
reg [9:0] kp1, kp2;
reg kcoin1, kcoin2;
reg [5:0] db9D, db9D2;
reg irq_enable;

// USB HID usage -> key matrix (code in data_in[6:0], release flag in data_in[7])
wire rel = data_in[7];
wire [6:0] kc = data_in[6:0];

always @(posedge clk) begin
  if (reset) begin
    state <= 0; irq <= 0; irq_enable <= 0;
    joy0 <= 0; joy1 <= 0; joy_ex0 <= 0; joy_ex1 <= 0; kp1 <= 0; kp2 <= 0; kcoin1 <= 0; kcoin2 <= 0;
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
          // keyboard: arrows = P1 dpad, Z/X/C/V = A/B/C/D, Enter = start, RShift=select, 1/2 = start P1/P2? , 5/6 coin
          case (kc)
            7'h52: kp1[0] <= ~rel;  // up
            7'h51: kp1[1] <= ~rel;  // down
            7'h50: kp1[2] <= ~rel;  // left
            7'h4f: kp1[3] <= ~rel;  // right
            7'h1d: kp1[4] <= ~rel;  // Z = A
            7'h1b: kp1[5] <= ~rel;  // X = B
            7'h06: kp1[6] <= ~rel;  // C = C (E)
            7'h19: kp1[7] <= ~rel;  // V = D (F)
            7'h1e: kp1[8] <= ~rel;  // 1 = start
            7'h2b: kp1[9] <= ~rel;  // Tab = select
            7'h1f: kp2[8] <= ~rel;  // 2 = start P2
            7'h20: kp2[9] <= ~rel;  // 3 = select P2
            7'h22: kcoin1 <= ~rel;  // 5 = coin 1
            7'h23: kcoin2 <= ~rel;  // 6 = coin 2
            default: ;
          endcase
        end
        if (command == 8'd3) begin  // joystick: device, joy, ax, ay, extra
          if (state == 0) device <= data_in;
          if (state == 1) begin if (device == 0) joy0 <= data_in; else if (device == 1) joy1 <= data_in; end
          if (state == 4) begin if (device == 0) joy_ex0 <= data_in; else if (device == 1) joy_ex1 <= data_in; end
        end
        if (command == 8'd4) begin
          if (state == 0) irq_enable <= 1;
          data_out <= {2'b00, db9D};
        end
      end
    end
  end
end

// joy byte: bit0 R,1 L,2 D,3 U,4..7 buttons 1-4; extra bit0 = button 5 ... -> start/select
wire [9:0] jp1 = {joy_ex0[1], joy_ex0[0], 2'b00, joy0[5], joy0[4], joy0[0], joy0[1], joy0[2], joy0[3]};
wire [9:0] jp2 = {joy_ex1[1], joy_ex1[0], 2'b00, joy1[5], joy1[4], joy1[0], joy1[1], joy1[2], joy1[3]};
// db9: {fire2,up?...} as wired on the MiSTle carrier: db9[0]=right,1=left,2=down,3=up,4=fire,5=fire2
wire [9:0] dp1 = {2'b00, 2'b00, db9_port[5], db9_port[4], db9_port[0], db9_port[1], db9_port[2], db9_port[3]};
// P_IN order is {select,start,F,E,B,A,right,left,down,up}: bits [3:0] = {right,left,down,up}
always @(*) begin
  p1 = jp1 | dp1 | {kp1[9], kp1[8], kp1[7], kp1[6], kp1[5], kp1[4], kp1[3], kp1[2], kp1[1], kp1[0]};
  p2 = jp2 | kp2;
end
assign coin1 = kcoin1 | joy_ex0[2];
assign coin2 = kcoin2 | joy_ex1[2];
endmodule
