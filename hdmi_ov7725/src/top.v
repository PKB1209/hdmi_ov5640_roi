module top(
    //System clock reset
    input       clk50M        ,
    input       reset_n       ,
    input       btn_bg        ,
    input       btn_cam       ,

    //camera interface
    output      camera_sclk   ,
    inout       camera_sdat   ,
    input       camera_vsync  ,
    input       camera_href   ,
    input       camera_pclk   ,
    output      camera_xclk   ,
    input  [7:0]camera_data   ,
    output      camera_rst_n  ,
    output      camera_pwdn   ,
    //led
    output [3:0]led           ,

    // ==== PINOUT của đèn, quạt ====
    output       L0,
    output       L1,
    output       L2,
    output       L3,
    output       F0,
    output       F1,
    output       F2,
    output       F3,

    // ==== Relay đèn cho camera ====
    output       cam_led_relay,

    //hdmi output
    output        tmds_clk_p ,
    output        tmds_clk_n ,
    output  [2:0] tmds_data_p,      //rgb
    output  [2:0] tmds_data_n,      //rgb

    //ddr
    output [13:0] O_ddr_addr        ,
    output [2:0] O_ddr_ba           ,
    output O_ddr_cs_n               ,
    output O_ddr_ras_n              ,
    output O_ddr_cas_n              ,
    output O_ddr_we_n               ,
    output O_ddr_clk                ,
    output O_ddr_clk_n              ,
    output O_ddr_cke                ,
    output O_ddr_odt                ,
    output O_ddr_reset_n            ,
    output [1:0] O_ddr_dqm          ,
    inout [15:0] IO_ddr_dq          ,
    inout [1:0] IO_ddr_dqs          ,
    inout [1:0] IO_ddr_dqs_n
);

//Set IMAGE Size
parameter IMAGE_WIDTH  = 1280;
parameter IMAGE_HEIGHT = 720;

wire          loc_clk24m;
wire          g_rst_p;
wire          clk_200M;
wire          pll_lock;
wire          loc_clk50m;

//camera
wire          camera_init_done;
wire          pclk_bufg_o;

//ddr
wire fifo_aclr;
wire fifo_wrreq;
wire [15:0] fifo_wrdata;
wire init_calib_complete;

//hdmi
wire clk_vga;//74.25m
wire clk_vgax5;//371.25m
wire hdmi_pll_lock;

wire [11:0] hcount;
wire [11:0] vcount;
wire [23:0] disp_data;

wire video_hs;
wire video_vs;
wire video_de;
wire [7:0] video_r;
wire [7:0] video_g;
wire [7:0] video_b;

wire [7:0]  cam_r;
wire [7:0]  cam_g;
wire [7:0]  cam_b;

wire        frame_begin;
wire        roi1_present, roi2_present, roi3_present, roi4_present;

wire bg_level;        // mức giữ, nhấn = 1
wire bg_pulse;        // xung 1 clock khi nhấn

// nút cam
wire cam_btn_level;
wire cam_btn_pulse;

wire [3:0] room_light;   // đèn
wire [3:0] room_fan;     // quạt

assign  g_rst_p = ~pll_lock;

//==================== LED debug ====================
//assign led = {~g_rst_p,camera_init_done,init_calib_complete,pll_lock};
assign led = {roi4_present, roi3_present, roi2_present, roi1_present};

//==================== RELAY OUT ====================
wire system_ready = reset_n & pll_lock & init_calib_complete & camera_init_done;

// relay ACTIVE-LOW: OFF = 1
assign L0 = system_ready ? ~room_light[0] : 1'b1;
assign L1 = system_ready ? ~room_light[1] : 1'b1;
assign L2 = system_ready ? ~room_light[2] : 1'b1;
assign L3 = system_ready ? ~room_light[3] : 1'b1;

assign F0 = system_ready ? ~room_fan[0] : 1'b1;
assign F1 = system_ready ? ~room_fan[1] : 1'b1;
assign F2 = system_ready ? ~room_fan[2] : 1'b1;
assign F3 = system_ready ? ~room_fan[3] : 1'b1;

//==================== NÚT BẬT/TẮT ĐÈN CAMERA ====================
// Toggle theo mỗi lần nhấn btn_cam (ACTIVE-LOW)
reg cam_led_on;

btn_debounce #(
    .CNT_WIDTH(20)
) u_btn_cam (
    .clk       (clk_vga),
    .rst_n     (reset_n),
    .btn_n     (btn_cam),
    .btn_level (cam_btn_level),
    .btn_pulse (cam_btn_pulse)
);

always @(posedge clk_vga or negedge reset_n) 
begin
    if(!reset_n)
        cam_led_on <= 1'b0;        // mặc định tắt
    else if(cam_btn_pulse)
        cam_led_on <= ~cam_led_on; // nhấn -> đảo trạng thái
end

// Relay ACTIVE-LOW (IN=0 đóng): cam_led_on=1 => output 0
// Nếu relay bạn là ACTIVE-HIGH thì đổi thành: assign cam_led_relay = cam_led_on;
assign cam_led_relay = ~cam_led_on;

//==================== PLLs ====================
Camera_PLL Camera_PLL(
    .clkout0(clk_vgax5),    //output clkout0
    .clkout1(loc_clk24m),   //output clkout1
    .clkin(loc_clk50m)      //input clkin
);

Gowin_PLL Gowin_PLL(
    .lock(pll_lock),        //output lock
    .clkout0(clk_200M),     //output clkout0
    .clkout1(loc_clk50m),   //output clkout1
    .clkin(clk50M),         //input clkin
    .reset(~reset_n)        //input reset
);

CLKDIV u_clkdiv(
    .RESETN(pll_lock),
    .HCLKIN(clk_vgax5),     //clk  x5
    .CLKOUT(clk_vga),       //clk  x1
    .CALIB (1'b1)
);
defparam u_clkdiv.DIV_MODE="5";

//==================== BTN BG (chụp nền) ====================
btn_debounce #(
    .CNT_WIDTH(20)
) u_btn_bg (
    .clk       (clk_vga),
    .rst_n     (reset_n),
    .btn_n     (btn_bg),
    .btn_level (bg_level),
    .btn_pulse (bg_pulse)
);

// Cờ reset background: giữ = 1 cho tới frame_begin kế tiếp
reg bg_reset_flag;
always @(posedge clk_vga or negedge reset_n) 
begin
    if (!reset_n)
        bg_reset_flag <= 1'b0;
    else if (bg_pulse && system_ready)
        bg_reset_flag <= 1'b1;
    else if (frame_begin)
        bg_reset_flag <= 1'b0;
end

assign camera_xclk = loc_clk24m;

//==================== CAMERA INIT (OV5640) ====================
camera_init#(
    .SYS_CLOCK      ( 50_000_000   ),
    .SCL_CLOCK      ( 400_000      ),
    .CAMERA_TYPE    ( "ov5640"     ),
    .IMAGE_TYPE     ( 0            ),
    .IMAGE_WIDTH    ( IMAGE_WIDTH  ),
    .IMAGE_HEIGHT   ( IMAGE_HEIGHT ),
    .IMAGE_FLIP_EN  ( 0            ),
    .IMAGE_MIRROR_EN( 0            )
)camera_init(
    .Clk         (loc_clk50m       ),
    .Rst_n       (reset_n          ),
    .Init_Done   (camera_init_done ),
    .camera_rst_n(camera_rst_n     ),
    .camera_pwdn (camera_pwdn      ),
    .i2c_sclk    (camera_sclk      ),
    .i2c_sdat    (camera_sdat      )
);

assign pclk_bufg_o = camera_pclk;

wire wr_load;
wire wrfifo_wren;

DVP_Capture DVP_Capture(
    .Rst_n      (reset_n         ),
    .PCLK       (pclk_bufg_o      ),
    .Vsync      (camera_vsync     ),
    .Href       (camera_href      ),
    .Data       (camera_data      ),

    .ImageState (fifo_aclr        ),
    .DataValid  (fifo_wrreq       ),
    .DataPixel  (fifo_wrdata      ),
    .DataHs     (                 ),
    .DataVs     (wr_load          ),
    .Xaddr      (                 ),
    .Yaddr      (                 )
);

wire rdfifo_rden;
wire wrfifo_clr;
wire [15:0] wrfifo_din;
wire wrfifo_clk;
wire rdfifo_clr;
wire rdfifo_clk;
wire [15:0] rdfifo_dout;

assign wrfifo_clr = fifo_aclr;
assign wrfifo_clk = pclk_bufg_o;
assign rdfifo_clr = 0;
assign rdfifo_clk = clk_vga;
assign wrfifo_wren = fifo_wrreq;
assign wrfifo_din = fifo_wrdata;
assign disp_data = {rdfifo_dout[15:11],3'd0,rdfifo_dout[10:5],2'd0,rdfifo_dout[4:0],3'd0};

wire [27:0] app_addr_max = IMAGE_WIDTH * IMAGE_HEIGHT;
wire [7:0] burst_len = IMAGE_WIDTH[10:3];

ddr3_ctrl_2port ddr3_ctrl_2port(
    .clk(loc_clk50m)                            ,
    .pll_lock(pll_lock)                         ,
    .clk_200m(clk_200M)                         ,
    .sys_rst_n(reset_n)                         ,
    .init_calib_complete(init_calib_complete)   ,

    .rd_load(video_vs)                          ,
    .wr_load(wr_load)                           ,
    .app_addr_rd_min(28'd0)                     ,
    .app_addr_rd_max(app_addr_max)              ,
    .rd_bust_len(burst_len)                     ,
    .app_addr_wr_min(28'd0)                     ,
    .app_addr_wr_max(app_addr_max)              ,
    .wr_bust_len(burst_len)                     ,

    .wr_clk(wrfifo_clk)                         ,
    .wfifo_wren(wrfifo_wren)                    ,
    .wfifo_din(wrfifo_din)                      ,
    .rd_clk(rdfifo_clk)                         ,
    .rfifo_rden(rdfifo_rden)                    ,
    .rfifo_dout(rdfifo_dout)                    ,

    .ddr3_dq(IO_ddr_dq)                         ,
    .ddr3_dqs_n(IO_ddr_dqs_n)                   ,
    .ddr3_dqs_p(IO_ddr_dqs)                     ,
    .ddr3_addr(O_ddr_addr)                      ,
    .ddr3_ba(O_ddr_ba)                          ,
    .ddr3_ras_n(O_ddr_ras_n)                    ,
    .ddr3_cas_n(O_ddr_cas_n)                    ,
    .ddr3_we_n(O_ddr_we_n)                      ,
    .ddr3_reset_n(O_ddr_reset_n)                ,
    .ddr3_ck_p(O_ddr_clk)                       ,
    .ddr3_ck_n(O_ddr_clk_n)                     ,
    .ddr3_cke(O_ddr_cke)                        ,
    .ddr3_cs_n(O_ddr_cs_n)                      ,
    .ddr3_dm(O_ddr_dqm)                         ,
    .ddr3_odt(O_ddr_odt)
);

//Man_hinh_HDMI
disp_driver disp_driver(
    .ClkDisp    (clk_vga),
    .Rst_n      (reset_n),
    .Data       (disp_data),
    .DataReq    (rdfifo_rden),
    .H_Addr     (hcount),
    .V_Addr     (vcount),
    .Disp_HS    (video_hs),
    .Disp_VS    (video_vs),
    .Disp_Red   (cam_r),
    .Disp_Green (cam_g),
    .Disp_Blue  (cam_b),
    .Frame_Begin(frame_begin),
    .Disp_DE    (video_de),
    .Disp_PCLK  ()
);

// ROI: vẽ 4 khung phòng trên hình ảnh camera
roi_osd_box_4 #(
    .IMAGE_WIDTH  (IMAGE_WIDTH),
    .IMAGE_HEIGHT (IMAGE_HEIGHT),

    .ROI4_X_MIN (0),
    .ROI4_X_MAX (IMAGE_WIDTH/2),
    .ROI4_Y_MIN (0),
    .ROI4_Y_MAX (IMAGE_HEIGHT/2),

    .ROI1_X_MIN (IMAGE_WIDTH/2),
    .ROI1_X_MAX (IMAGE_WIDTH),
    .ROI1_Y_MIN (0),
    .ROI1_Y_MAX (IMAGE_HEIGHT/2),

    .ROI2_X_MIN (IMAGE_WIDTH/2),
    .ROI2_X_MAX (IMAGE_WIDTH),
    .ROI2_Y_MIN (IMAGE_HEIGHT/2),
    .ROI2_Y_MAX (IMAGE_HEIGHT),

    .ROI3_X_MIN (0),
    .ROI3_X_MAX (IMAGE_WIDTH/2),
    .ROI3_Y_MIN (IMAGE_HEIGHT/2),
    .ROI3_Y_MAX (IMAGE_HEIGHT)
) u_roi_osd_box_4 (
    .clk   (clk_vga),
    .rst_n (reset_n),
    .x     (hcount),
    .y     (vcount),
    .de_in (video_de),
    .r_in  (cam_r),
    .g_in  (cam_g),
    .b_in  (cam_b),
    .frame_begin (frame_begin),
    .bg_reset    (bg_reset_flag),
    .room_light  (room_light),
    .r_out (video_r),
    .g_out (video_g),
    .b_out (video_b),
    .roi1_present (roi1_present),
    .roi2_present (roi2_present),
    .roi3_present (roi3_present),
    .roi4_present (roi4_present)
);

room_auto_ctrl #(
    .FAN_OFF_DELAY_FRAMES(16'd300),    // ~5s
    .LIGHT_OFF_DELAY_FRAMES(16'd600),  // ~10s
    .ON_DEBOUNCE_FRAMES(4'd4)
) u_room_auto_ctrl2 (
    .clk         (clk_vga),
    .rst_n       (reset_n),
    .frame_begin (frame_begin),
    .roi_present ({roi4_present, roi3_present, roi2_present, roi1_present}),
    .light_on    (room_light),
    .fan_on      (room_fan)
    );

dvi_encoder u_dvi_encoder(
    .pixelclk   (clk_vga),
    .pixelclk5x (clk_vgax5),
    .rst_n      (reset_n),
    .blue_din   (video_b),
    .green_din  (video_g),
    .red_din    (video_r),
    .hsync      (video_hs),
    .vsync      (video_vs),
    .de         (video_de),
    .tmds_clk_p (tmds_clk_p),
    .tmds_clk_n (tmds_clk_n),
    .tmds_data_p(tmds_data_p),
    .tmds_data_n(tmds_data_n)
);

endmodule