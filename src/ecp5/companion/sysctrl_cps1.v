// sysctrl_cps1.v - system control target for the Neo Geo core (derived from MiSTle sysctrl.v)
module sysctrl_cps1 (
  input             clk,
  input             reset,
  input             data_in_strobe,
  input             data_in_start,
  input       [7:0] data_in,
  output reg  [7:0] data_out,
  output            int_out_n,
  input       [7:0] int_in,
  output reg  [7:0] int_ack,
  input       [1:0] buttons,
  output reg  [1:0] leds,
  // settings (OSD)
  output            system_reset,
  output reg        system_type,    // 0 AES, 1 MVS
  output reg        system_video,   // 0 NTSC, 1 PAL
  output reg  [3:0] system_dip,     // [0] flip (id D), [1] free play (E), [2] service (Z), [3] test mode (T)
  output reg        system_go,      // id G: set by the Game (.cps1) picker action: a game picked by the user may start
  output reg        system_auto,    // id U: autoload: a game mounted at boot (default.cps1 / cps1.ini) starts without being picked
  output reg        system_aspect,  // id A: 0 fill 16:9, 1 4:3
  output reg  [2:0] system_diff,    // difficulty (id L): 0 game default, 1 easiest .. 4 hardest
  output reg        system_scan,    // id C: 1 = CRT-Lite scanlines
  output reg  [5:0] system_vol_main, system_vol_fm, system_vol_oki,   // ids M, Y, K: mixer gains 0..32, 16 = unity
  output reg        system_swap,    // id W: swap pad 1 / pad 2
  output reg  [1:0] system_turbo,   // id B: 0 off, 1..3 = fire 1..3 turbo
  output reg        system_trate,   // id H: 0 slow, 1 fast
  output reg        system_fix_en,
  output reg        system_spr_en
);
reg [3:0] state;
reg [7:0] command;
reg [7:0] id;
reg coldboot = 1'b1;
reg sys_int = 1'b1;
reg [1:0] buttonsD, buttonsD2;
reg buttons_irq_enable;
assign int_out_n = (int_in != 8'h00 || sys_int) ? 1'b0 : 1'b1;
reg main_reset = 1'b1;
assign system_reset = main_reset;
reg [26:0] main_reset_timeout;

reg [11:0] menu_rom_addr;
reg  [7:0] menu_rom_data;
`ifndef XML_GZIP_LEN
 `define XML_GZIP_LEN 527
`endif
reg [7:0] cps1_xml[`XML_GZIP_LEN];
initial $readmemh("cps1_xml.hex", cps1_xml);
always @(posedge clk) menu_rom_data <= cps1_xml[menu_rom_addr];

always @(posedge clk) begin
  if (reset) begin
    state <= 4'd0; leds <= 2'b00;
    main_reset <= 1'b1; main_reset_timeout <= 27'd100_000_000; // ~2 s @ 48 MHz or until MCU releases
    buttons_irq_enable <= 1'b1; int_ack <= 8'h00; coldboot <= 1'b1; sys_int <= 1'b1;
    system_type <= 1'b0; system_video <= 1'b0; system_dip <= 4'b0010; system_diff <= 3'd0; system_aspect <= 1'b0; system_go <= 1'b0; system_auto <= 1'b0;   // CPS1 port: free play ON by default
    system_fix_en <= 1'b1; system_spr_en <= 1'b1;
    system_scan <= 1'b0; system_vol_main <= 6'd16; system_vol_fm <= 6'd16; system_vol_oki <= 6'd16; system_swap <= 1'b0; system_turbo <= 2'd0; system_trate <= 1'b0;
  end else begin
    buttonsD <= buttons; buttonsD2 <= buttonsD;
    if (main_reset_timeout) begin
      main_reset_timeout <= main_reset_timeout - 27'd1;
      if (main_reset_timeout == 27'd1) main_reset <= 1'b0;
    end
    int_ack <= 8'h00;
    if (int_ack[0]) sys_int <= 1'b0;
    if (buttons_irq_enable && buttonsD2 != buttonsD) begin sys_int <= 1'b1; buttons_irq_enable <= 1'b0; end

    if (data_in_strobe) begin
      if (data_in_start) begin
        state <= 4'd0; command <= data_in; menu_rom_addr <= 12'h000; data_out <= 8'h00;
      end else begin
        if (state != 4'd15) state <= state + 4'd1;
        if (command == 8'd0) begin   // status / core id
          if (state == 4'd0) data_out <= 8'h5c;
          if (state == 4'd1) data_out <= 8'h42;
          if (state == 4'd2) data_out <= 8'h00;
        end
        if (command == 8'd1 && state == 4'd0) leds <= data_in[1:0];
        if (command == 8'd3) begin data_out <= {6'b000000, buttons}; buttons_irq_enable <= 1'b1; end
        if (command == 8'd4) begin   // set value
          if (state == 4'd0) id <= data_in;
          if (state == 4'd1) begin
            if (id == "R") begin main_reset <= data_in[0]; main_reset_timeout <= 27'd0; end
            if (id == "S") system_type   <= data_in[0];
            if (id == "V") system_video  <= data_in[0];
            if (id == "D") system_dip[0] <= data_in[0];
            if (id == "E") system_dip[1] <= data_in[0];
            if (id == "Z") system_dip[2] <= data_in[0];
            if (id == "T") system_dip[3] <= data_in[0];
            if (id == "A") system_aspect <= data_in[0];
            if (id == "G") system_go <= data_in[0];
            if (id == "U") system_auto <= data_in[0];
            if (id == "L") system_diff   <= data_in[2:0];
            if (id == "C") system_scan <= data_in[0];
            if (id == "M") system_vol_main <= (data_in > 8'd32) ? 6'd32 : data_in[5:0];
            if (id == "Y") system_vol_fm   <= (data_in > 8'd32) ? 6'd32 : data_in[5:0];
            if (id == "K") system_vol_oki  <= (data_in > 8'd32) ? 6'd32 : data_in[5:0];
            if (id == "W") system_swap <= data_in[0];
            if (id == "B") system_turbo <= data_in[1:0];
            if (id == "H") system_trate <= data_in[0];
            if (id == "F") system_fix_en <= data_in[0];
            if (id == "P") system_spr_en <= data_in[0];
          end
        end
        if (command == 8'd5) begin
          if (state == 4'd0) int_ack <= data_in;
          data_out <= {int_in[7:1], sys_int};
        end
        if (command == 8'd6) begin
          data_out <= {5'b00000, !buttons_irq_enable, 1'b0, coldboot};
          if (state == 4'd0) coldboot <= 1'b0;
        end
        if (command == 8'd8) begin data_out <= menu_rom_data; menu_rom_addr <= menu_rom_addr + 12'd1; end
      end
    end
  end
end
endmodule
