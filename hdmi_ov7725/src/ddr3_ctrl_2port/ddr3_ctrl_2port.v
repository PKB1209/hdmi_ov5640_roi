module ddr3_ctrl_2port(
    input           clk                 ,      // Clock hệ thống 50 MHz
    input           pll_lock            ,      // Cờ PLL lock (clock ổn định)
    input           clk_200m            ,      // Clock tham chiếu DDR3 200 MHz
    input           sys_rst_n           ,      // Reset ngoài (active-low)
    output          init_calib_complete ,      // Cờ DDR3 khởi tạo/hiệu chuẩn xong

    // Giao diện người dùng (cấu hình vùng đọc/ghi và burst)
    input           rd_load             ,      // Tín hiệu cập nhật nguồn đọc (đồng bộ/đổi frame đọc)
    input           wr_load             ,      // Tín hiệu cập nhật nguồn ghi (đồng bộ/đổi frame ghi)
    input   [27:0]  app_addr_rd_min     ,      // Địa chỉ bắt đầu đọc DDR3
    input   [27:0]  app_addr_rd_max     ,      // Địa chỉ kết thúc đọc DDR3
    input   [7:0]   rd_bust_len         ,      // Độ dài burst khi đọc DDR3
    input   [27:0]  app_addr_wr_min     ,      // Địa chỉ bắt đầu ghi DDR3
    input   [27:0]  app_addr_wr_max     ,      // Địa chỉ kết thúc ghi DDR3
    input   [7:0]   wr_bust_len         ,      // Độ dài burst khi ghi DDR3

    // Giao diện FIFO phía ghi (camera/pipeline ghi)
    input           wr_clk              ,      // Clock ghi cho wr_fifo
    input           wfifo_wren          ,      // Write enable cho wr_fifo
    input   [15:0]  wfifo_din           ,      // Dữ liệu ghi vào wr_fifo (16-bit)

    // Giao diện FIFO phía đọc (hiển thị/pipeline đọc)
    input           rd_clk              ,      // Clock đọc cho rd_fifo
    input           rfifo_rden          ,      // Read enable cho rd_fifo
    output  [15:0]  rfifo_dout          ,      // Dữ liệu đọc ra từ rd_fifo (16-bit)

    // DDR3 phần cứng (bus vật lý)
    inout   [15:0]     ddr3_dq             ,   // Bus dữ liệu DDR3
    inout   [1:0]      ddr3_dqs_n          ,   // DQS âm
    inout   [1:0]      ddr3_dqs_p          ,   // DQS dương
    output  [13:0]     ddr3_addr           ,   // Địa chỉ DDR3
    output  [2:0]      ddr3_ba             ,   // Chọn bank
    output             ddr3_ras_n          ,   // RAS (chọn hàng)
    output             ddr3_cas_n          ,   // CAS (chọn cột)
    output             ddr3_we_n           ,   // WE (đọc/ghi)
    output             ddr3_reset_n        ,   // Reset DDR3
    output  [0:0]      ddr3_ck_p           ,   // Clock DDR3 (+)
    output  [0:0]      ddr3_ck_n           ,   // Clock DDR3 (-)
    output  [0:0]      ddr3_cke            ,   // Clock enable
    output  [0:0]      ddr3_cs_n           ,   // Chip select
    output  [1:0]      ddr3_dm             ,   // Data mask
    output  [0:0]      ddr3_odt                // On-die termination
);
   
wire    ui_clk;                 // Clock user từ DDR3 IP
wire    ui_clk_sync_rst;        // Reset đồng bộ theo ui_clk
wire    app_rdy;                // DDR3 IP sẵn sàng nhận lệnh
wire    app_wdf_rdy;            // DDR3 IP sẵn sàng nhận dữ liệu ghi
wire    app_rd_data_valid;      // Dữ liệu đọc từ DDR3 hợp lệ
wire [127:0] app_rd_data;       // Bus dữ liệu đọc 128-bit từ DDR3 IP
wire [27:0] app_addr;           // Địa chỉ cho DDR3 IP
wire app_en;                    // Enable lệnh DDR3
wire app_wdf_wren;              // Enable dữ liệu ghi (write data FIFO)
wire app_wdf_end;               // Kết thúc burst ghi
wire [2:0] app_cmd;             // Lệnh DDR3: 0=write, 1=read (tuỳ IP)
wire [127:0] app_wdf_data;      // Dữ liệu ghi 128-bit vào DDR3

// Lõi adapter: giao tiếp kiểu FIFO ở 2 phía + tự điều phối burst đọc/ghi DDR3
fifo_ddr3_adapter fifo_ddr3_adapter(
    .ui_clk(ui_clk)                         , // Clock user DDR3
    .rst_n(sys_rst_n)                        , // Reset ngoài (active-low)
    .init_calib_complete(init_calib_complete), // DDR3 init xong
    .app_rdy(app_rdy)                        , // DDR3 IP rảnh (nhận lệnh)
    .app_wdf_rdy(app_wdf_rdy)                , // DDR3 IP rảnh (nhận data ghi)
    .app_rd_data_valid(app_rd_data_valid)    , // Dữ liệu đọc hợp lệ
    .app_rd_data(app_rd_data)                ,
    .app_addr(app_addr)                      , // Địa chỉ DDR3
    .app_en(app_en)                          , // Enable lệnh/data
    .app_wdf_wren(app_wdf_wren)              , // Write enable
    .app_wdf_end(app_wdf_end)                , // End burst
    .app_cmd(app_cmd)                        , // Lệnh DDR3
    .app_wdf_data(app_wdf_data)              , // Data ghi vào DDR3

    .rd_load(rd_load)                        , // Cập nhật nguồn đọc
    .wr_load(wr_load)                        , // Cập nhật nguồn ghi
    .app_addr_rd_min(app_addr_rd_min)        , // Min addr đọc
    .app_addr_rd_max(app_addr_rd_max)        , // Max addr đọc
    .rd_bust_len(rd_bust_len)                , // Burst đọc
    .app_addr_wr_min(app_addr_wr_min)        , // Min addr ghi
    .app_addr_wr_max(app_addr_wr_max)        , // Max addr ghi
    .wr_bust_len(wr_bust_len)                , // Burst ghi

    .wr_clk(wr_clk)                          , // Clock ghi wr_fifo
    .wfifo_wren(wfifo_wren)                  , // Enable ghi wr_fifo
    .wfifo_din(wfifo_din)                    , // Data vào wr_fifo
    .rd_clk(rd_clk)                          , // Clock đọc rd_fifo
    .rfifo_rden(rfifo_rden)                  , // Enable đọc rd_fifo
    .rfifo_dout(rfifo_dout)                    // Data ra rd_fifo
);

// IP DDR3 (Memory Interface) của hãng
DDR3_Memory_Interface_Top your_instance_name(
    .clk(clk),                         // Clock hệ thống
    .pll_stop(),                       // (không dùng)
    .memory_clk(clk_200m),             // Clock DDR3 tham chiếu
    .pll_lock(pll_lock),               // PLL lock
    .rst_n(sys_rst_n),                 // Reset (active-low)

    .cmd_ready(app_rdy),               // IP sẵn sàng nhận lệnh
    .cmd(app_cmd),                     // Lệnh đọc/ghi
    .cmd_en(app_en),                   // Enable lệnh
    .addr(app_addr),                   // Địa chỉ

    .wr_data_rdy(app_wdf_rdy),         // IP sẵn sàng nhận dữ liệu ghi
    .wr_data(app_wdf_data),            // Dữ liệu ghi 128-bit
    .wr_data_en(app_wdf_wren),         // Enable dữ liệu ghi
    .wr_data_end(app_wdf_end),         // Kết thúc burst ghi
    .wr_data_mask(16'b0),              // Mask dữ liệu (không mask)

    .rd_data(app_rd_data),             // Dữ liệu đọc 128-bit
    .rd_data_valid(app_rd_data_valid), // Dữ liệu đọc hợp lệ
    .rd_data_end(app_rd_data_end),     // Kết thúc burst đọc

    .sr_req(1'b0), .ref_req(1'b0),     // Self-refresh/Refresh request (không dùng)
    .sr_ack(app_sr_active),            // Ack self-refresh
    .ref_ack(app_ref_ack),             // Ack refresh

    .init_calib_complete(init_calib_complete), // DDR3 init/calib xong
    .clk_out(ui_clk),                  // Clock user xuất ra
    .ddr_rst(ui_clk_sync_rst),         // Reset đồng bộ theo ui_clk
    .burst(1),                         // Burst mode

    // Kết nối DDR3 vật lý
    .O_ddr_addr(ddr3_addr),
    .O_ddr_ba(ddr3_ba),
    .O_ddr_cs_n(ddr3_cs_n),
    .O_ddr_ras_n(ddr3_ras_n),
    .O_ddr_cas_n(ddr3_cas_n),
    .O_ddr_we_n(ddr3_we_n),
    .O_ddr_clk(ddr3_ck_p),
    .O_ddr_clk_n(ddr3_ck_n),
    .O_ddr_cke(ddr3_cke),
    .O_ddr_odt(ddr3_odt),
    .O_ddr_reset_n(ddr3_reset_n),
    .O_ddr_dqm(ddr3_dm),
    .IO_ddr_dq(ddr3_dq),
    .IO_ddr_dqs(ddr3_dqs_p),
    .IO_ddr_dqs_n(ddr3_dqs_n)
);
endmodule 