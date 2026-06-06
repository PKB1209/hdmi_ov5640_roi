`timescale 1ns/1ps

module roi_osd_box_4_tb;

  // =========================
  // Tham số mô phỏng nhỏ cho nhanh
  // (dùng integer/localparam kiểu Verilog)
  // =========================
  parameter W = 64;
  parameter H = 48;

  parameter LEFT_MARGIN   = 4;
  parameter RIGHT_MARGIN  = 4;
  parameter TOP_MARGIN    = 4;
  parameter BOTTOM_MARGIN = 4;

  parameter CENTER_GAP_X  = 2;
  parameter CENTER_GAP_Y  = 2;

  parameter CX = W/2;
  parameter CY = H/2;

  parameter ROI1_X_MIN = LEFT_MARGIN;
  parameter ROI1_X_MAX = CX - CENTER_GAP_X;
  parameter ROI1_Y_MIN = TOP_MARGIN;
  parameter ROI1_Y_MAX = CY - CENTER_GAP_Y;

  parameter ROI2_X_MIN = CX + CENTER_GAP_X;
  parameter ROI2_X_MAX = W - RIGHT_MARGIN;
  parameter ROI2_Y_MIN = TOP_MARGIN;
  parameter ROI2_Y_MAX = CY - CENTER_GAP_Y;

  parameter ROI3_X_MIN = LEFT_MARGIN;
  parameter ROI3_X_MAX = CX - CENTER_GAP_X;
  parameter ROI3_Y_MIN = CY + CENTER_GAP_Y;
  parameter ROI3_Y_MAX = H - BOTTOM_MARGIN;

  parameter ROI4_X_MIN = CX + CENTER_GAP_X;
  parameter ROI4_X_MAX = W - RIGHT_MARGIN;
  parameter ROI4_Y_MIN = CY + CENTER_GAP_Y;
  parameter ROI4_Y_MAX = H - BOTTOM_MARGIN;

  // =========================
  // DUT signals (reg/wire)
  // =========================
  reg clk;
  reg rst_n;

  reg [11:0] x, y;
  reg        de_in;
  reg [7:0]  r_in, g_in, b_in;
  reg        frame_begin;
  reg        bg_reset;
  reg [3:0]  room_light;

  wire [7:0] r_out, g_out, b_out;
  wire roi1_present, roi2_present, roi3_present, roi4_present;

  // =========================
  // Instantiate DUT
  // =========================
  roi_osd_box_4 #(
    .IMAGE_WIDTH(W),
    .IMAGE_HEIGHT(H),

    .LEFT_MARGIN(LEFT_MARGIN),
    .RIGHT_MARGIN(RIGHT_MARGIN),
    .TOP_MARGIN(TOP_MARGIN),
    .BOTTOM_MARGIN(BOTTOM_MARGIN),
    .CENTER_GAP_X(CENTER_GAP_X),
    .CENTER_GAP_Y(CENTER_GAP_Y),

    .ROI1_X_MIN(ROI1_X_MIN), .ROI1_X_MAX(ROI1_X_MAX),
    .ROI1_Y_MIN(ROI1_Y_MIN), .ROI1_Y_MAX(ROI1_Y_MAX),

    .ROI2_X_MIN(ROI2_X_MIN), .ROI2_X_MAX(ROI2_X_MAX),
    .ROI2_Y_MIN(ROI2_Y_MIN), .ROI2_Y_MAX(ROI2_Y_MAX),

    .ROI3_X_MIN(ROI3_X_MIN), .ROI3_X_MAX(ROI3_X_MAX),
    .ROI3_Y_MIN(ROI3_Y_MIN), .ROI3_Y_MAX(ROI3_Y_MAX),

    .ROI4_X_MIN(ROI4_X_MIN), .ROI4_X_MAX(ROI4_X_MAX),
    .ROI4_Y_MIN(ROI4_Y_MIN), .ROI4_Y_MAX(ROI4_Y_MAX),

    .BOX_THICK(2),

    // giữ sum thresh như bạn dùng, nhưng giảm delta để dễ thấy trong mô phỏng nhỏ
    .SUM_BRIGHT_THRESH(10'd640),
    .PIX_BG_DELTA(20'd20)
  ) dut (
    .clk(clk),
    .rst_n(rst_n),
    .x(x),
    .y(y),
    .de_in(de_in),
    .r_in(r_in),
    .g_in(g_in),
    .b_in(b_in),
    .frame_begin(frame_begin),
    .bg_reset(bg_reset),
    .room_light(room_light),
    .r_out(r_out),
    .g_out(g_out),
    .b_out(b_out),
    .roi1_present(roi1_present),
    .roi2_present(roi2_present),
    .roi3_present(roi3_present),
    .roi4_present(roi4_present)
  );

  // =========================
  // Clock 50MHz giả lập (20ns period)
  // =========================
  initial clk = 1'b0;
  always #10 clk = ~clk;

  // =========================
  // Function: in ROI1?
  // Verilog function phải trả về 1 bit reg
  // =========================
  function in_roi1;
    input integer xx;
    input integer yy;
    begin
      in_roi1 = (xx >= ROI1_X_MIN) && (xx < ROI1_X_MAX) &&
                (yy >= ROI1_Y_MIN) && (yy < ROI1_Y_MAX);
    end
  endfunction

  // =========================
  // Task: drive one frame
  // object_roi1 = 1 -> tạo vật sáng trong ROI1
  // =========================
  task drive_one_frame;
    input object_roi1;
    integer xx;
    integer yy;
    begin
      // pulse frame_begin 1 clk
      frame_begin = 1'b1;
      @(posedge clk);
      frame_begin = 1'b0;

      for (yy = 0; yy < H; yy = yy + 1) begin
        for (xx = 0; xx < W; xx = xx + 1) begin
          x     = xx[11:0];
          y     = yy[11:0];
          de_in = 1'b1;

          // nền tối
          r_in = 8'd80;
          g_in = 8'd80;
          b_in = 8'd80;

          // vật sáng trong ROI1
          if (object_roi1 && in_roi1(xx, yy)) begin
            r_in = 8'd255;
            g_in = 8'd255;
            b_in = 8'd255;
          end

          @(posedge clk);
        end

        // blanking 1clk
        de_in = 1'b0;
        @(posedge clk);
      end
    end
  endtask

  // =========================
  // Task: check ROI1 status box color theo room_light[0]
  // Status box: x=ROI1_X_MIN+4.. +4+15, y=ROI1_Y_MIN+4.. +4+7
  // =========================
  task check_roi1_status_color;
    integer sx;
    integer sy;
    begin
      sx = ROI1_X_MIN + 4;
      sy = ROI1_Y_MIN + 4;

      x = sx[11:0];
      y = sy[11:0];
      de_in = 1'b1;

      r_in = 8'd10; g_in = 8'd10; b_in = 8'd10;
      @(posedge clk);

      if (room_light[0]) begin
        if (!(r_out==8'd255 && g_out==8'd255 && b_out==8'd0))
          $display("[WARN] ROI1 status expected YELLOW but got R=%0d G=%0d B=%0d", r_out,g_out,b_out);
      end else begin
        if (!(r_out==8'd64 && g_out==8'd64 && b_out==8'd64))
          $display("[WARN] ROI1 status expected DARK GRAY but got R=%0d G=%0d B=%0d", r_out,g_out,b_out);
      end
    end
  endtask

  // =========================
  // Main
  // =========================
  initial begin
    $dumpfile("roi_osd_box_4_tb.vcd");
    $dumpvars(0, roi_osd_box_4_tb);

    rst_n = 1'b0;
    x = 0; y = 0;
    de_in = 0;
    r_in = 0; g_in = 0; b_in = 0;
    frame_begin = 0;
    bg_reset = 0;
    room_light = 4'b0000;

    repeat (5) @(posedge clk);
    rst_n = 1'b1;

    // Frame0: nền
    drive_one_frame(1'b0);

    // Frame1: chụp background từ Frame0 (bật bg_reset trước frame1)
    bg_reset = 1'b1;
    drive_one_frame(1'b1);  // Frame1 có vật ROI1
    bg_reset = 1'b0;

    // Frame2: update roi_present ở frame_begin của Frame2
    drive_one_frame(1'b0);
    $display("After Frame2 begin: roi1_present=%0d (expect 1)", roi1_present);

    // Frame3: nền tiếp -> roi1_present về 0
    drive_one_frame(1'b0);
    $display("After Frame3 begin: roi1_present=%0d (expect 0)", roi1_present);

    // test status box
    room_light = 4'b0001;
    check_roi1_status_color();

    room_light = 4'b0000;
    check_roi1_status_color();

    $display("TB done.");
    #200;
    $finish;
  end

endmodule
