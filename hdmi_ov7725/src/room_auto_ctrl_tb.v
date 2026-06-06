`timescale 1ns/1ps

module room_auto_ctrl_tb;

  // ===== Clock / Reset =====
  reg clk;
  reg rst_n;

  // ===== DUT I/O =====
  reg        frame_begin;
  reg [3:0]  roi_present;
  wire [3:0] light_on;
  wire [3:0] fan_on;

  // ===== Override tham số để mô phỏng nhanh =====
  localparam [15:0] TB_FAN_OFF_DELAY_FRAMES   = 16'd5;   // thay vì 120
  localparam [15:0] TB_LIGHT_OFF_DELAY_FRAMES = 16'd10;  // thay vì 600
  localparam [3:0]  TB_ON_DEBOUNCE_FRAMES     = 4'd3;    // thay vì 4

  room_auto_ctrl#(
    .FAN_OFF_DELAY_FRAMES   (TB_FAN_OFF_DELAY_FRAMES),
    .LIGHT_OFF_DELAY_FRAMES (TB_LIGHT_OFF_DELAY_FRAMES),
    .ON_DEBOUNCE_FRAMES     (TB_ON_DEBOUNCE_FRAMES)
  ) dut (
    .clk         (clk),
    .rst_n       (rst_n),
    .frame_begin (frame_begin),
    .roi_present (roi_present),
    .light_on    (light_on),
    .fan_on      (fan_on)
  );

  // ===== Clock 100MHz (10ns period) =====
  initial begin
    clk = 1'b0;
    forever #5 clk = ~clk;
  end

  // ===== Task: tạo 1 xung frame_begin (1 chu kỳ clk) =====
  task pulse_frame;
  begin
    @(negedge clk);
    frame_begin = 1'b1;
    @(negedge clk);
    frame_begin = 1'b0;
  end
  endtask

  // ===== Helpers: kiểm tra kỳ vọng =====
  task expect_bit;
    input [255:0] name;
    input actual;
    input expect;
  begin
    if (actual !== expect) begin
      $display("❌ FAIL: %s  actual=%b expect=%b  time=%0t", name, actual, expect, $time);
      $stop;
    end else begin
      $display("✅ PASS: %s = %b  time=%0t", name, actual, $time);
    end
  end
  endtask

  integer k;

  initial begin
    // ===== Init =====
    frame_begin  = 1'b0;
    roi_present  = 4'b0000;

    rst_n = 1'b0;
    repeat(5) @(negedge clk);
    rst_n = 1'b1;

    $display("=== TEST 0: Sau reset, tất cả OFF ===");
    pulse_frame;
    expect_bit("light_on[0]", light_on[0], 1'b0);
    expect_bit("fan_on[0]"  , fan_on[0]  , 1'b0);

    // =========================================================
    // TEST 1: Bounce < debounce => KHÔNG được bật
    // =========================================================
    $display("=== TEST 1: roi_present[0]=1 trong 2 frame (<debounce=3) => không bật ===");
    roi_present[0] = 1'b1;

    pulse_frame; // frame 1 có người
    pulse_frame; // frame 2 có người

    // vẫn chưa đủ debounce => vẫn OFF
    expect_bit("light_on[0] (chưa đủ debounce)", light_on[0], 1'b0);
    expect_bit("fan_on[0]   (chưa đủ debounce)", fan_on[0],   1'b0);

    // bỏ người
    roi_present[0] = 1'b0;
    pulse_frame;

    expect_bit("light_on[0] (sau bounce)", light_on[0], 1'b0);
    expect_bit("fan_on[0]   (sau bounce)", fan_on[0],   1'b0);

    // =========================================================
    // TEST 2: Có người ổn định đủ debounce => bật đèn+quạt
    // =========================================================
    $display("=== TEST 2: roi_present[0]=1 đủ 3 frame => bật ===");
    roi_present[0] = 1'b1;

    // 3 frame liên tiếp
    pulse_frame; // 1
    pulse_frame; // 2
    pulse_frame; // 3 => bắt đầu bật

    expect_bit("fan_on[0] sau debounce",   fan_on[0],   1'b1);
    expect_bit("light_on[0] sau debounce", light_on[0], 1'b1);

    // giữ thêm vài frame vẫn bật
    pulse_frame;
    pulse_frame;
    expect_bit("fan_on[0] giữ người",   fan_on[0],   1'b1);
    expect_bit("light_on[0] giữ người", light_on[0], 1'b1);

    // =========================================================
    // TEST 3: Bỏ người => quạt tắt trước, đèn tắt sau
    // =========================================================
    $display("=== TEST 3: roi_present[0]=0 => quạt tắt trước, đèn tắt sau ===");
    roi_present[0] = 1'b0;

    // Trong các frame đầu, cả quạt+đèn vẫn ON
    for (k = 1; k <= TB_FAN_OFF_DELAY_FRAMES-1; k = k + 1) begin
      pulse_frame;
      if (fan_on[0] !== 1'b1) begin
        $display("❌ FAIL: fan_on[0] bị tắt quá sớm ở frame off #%0d", k);
        $stop;
      end
      if (light_on[0] !== 1'b1) begin
        $display("❌ FAIL: light_on[0] bị tắt quá sớm ở frame off #%0d", k);
        $stop;
      end
    end

    // Frame đạt ngưỡng FAN_OFF_DELAY_FRAMES => fan_off phải về 0, đèn vẫn 1
    pulse_frame;
    expect_bit("fan_on[0] tại ngưỡng fan_off_delay", fan_on[0], 1'b0);
    expect_bit("light_on[0] tại ngưỡng fan_off_delay", light_on[0], 1'b1);

    // Tiếp tục cho tới trước khi đèn tắt
    for (k = TB_FAN_OFF_DELAY_FRAMES+1; k <= TB_LIGHT_OFF_DELAY_FRAMES-1; k = k + 1) begin
      pulse_frame;
      if (light_on[0] !== 1'b1) begin
        $display("❌ FAIL: light_on[0] bị tắt quá sớm ở frame off #%0d", k);
        $stop;
      end
    end

    // Frame đạt ngưỡng LIGHT_OFF_DELAY_FRAMES => đèn tắt
    pulse_frame;
    expect_bit("light_on[0] tại ngưỡng light_off_delay", light_on[0], 1'b0);
    expect_bit("fan_on[0] tại ngưỡng light_off_delay",   fan_on[0],   1'b0);

    // =========================================================
    // TEST 4: Test thêm phòng 1 độc lập (roi_present[1])
    // =========================================================
    $display("=== TEST 4: Phòng 2 (bit1) hoạt động độc lập ===");
    roi_present = 4'b0010; // chỉ phòng 2 có người

    pulse_frame;
    pulse_frame;
    pulse_frame; // đủ debounce

    expect_bit("fan_on[1] sau debounce",   fan_on[1],   1'b1);
    expect_bit("light_on[1] sau debounce", light_on[1], 1'b1);

    // phòng 1 (bit0) vẫn OFF
    expect_bit("fan_on[0] vẫn OFF",   fan_on[0],   1'b0);
    expect_bit("light_on[0] vẫn OFF", light_on[0], 1'b0);

    $display("🎉 ALL TESTS PASSED!");
    $stop;
  end

endmodule
