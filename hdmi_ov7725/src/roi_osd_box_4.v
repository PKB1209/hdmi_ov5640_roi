module roi_osd_box_4 #(
    parameter IMAGE_WIDTH  = 1280,
    parameter IMAGE_HEIGHT = 720,

    //--- các margin tính theo mô hình 30x17 cm ---
    parameter LEFT_MARGIN   = 80,
    parameter RIGHT_MARGIN  = 80,
    parameter TOP_MARGIN    = 60,
    parameter BOTTOM_MARGIN = 60,
    parameter CENTER_GAP_X  = 40,   // cách đường dọc ở giữa
    parameter CENTER_GAP_Y  = 40,   // cách đường ngang ở giữa

    // Tâm ảnh (chia 4 vùng)
    parameter CX = IMAGE_WIDTH/2,
    parameter CY = IMAGE_HEIGHT/2,

    // ROI 1: góc trên bên trái (mặc định – sẽ bị override từ top)
    parameter ROI1_X_MIN = LEFT_MARGIN,
    parameter ROI1_X_MAX = CX - CENTER_GAP_X,
    parameter ROI1_Y_MIN = TOP_MARGIN,
    parameter ROI1_Y_MAX = CY - CENTER_GAP_Y,

    // ROI 2: góc trên bên phải
    parameter ROI2_X_MIN = CX + CENTER_GAP_X,
    parameter ROI2_X_MAX = IMAGE_WIDTH - RIGHT_MARGIN,
    parameter ROI2_Y_MIN = TOP_MARGIN,
    parameter ROI2_Y_MAX = CY - CENTER_GAP_Y,

    // ROI 3: góc dưới bên trái
    parameter ROI3_X_MIN = LEFT_MARGIN,
    parameter ROI3_X_MAX = CX - CENTER_GAP_X,
    parameter ROI3_Y_MIN = CY + CENTER_GAP_Y,
    parameter ROI3_Y_MAX = IMAGE_HEIGHT - BOTTOM_MARGIN,

    // ROI 4: góc dưới bên phải
    parameter ROI4_X_MIN = CX + CENTER_GAP_X,
    parameter ROI4_X_MAX = IMAGE_WIDTH - RIGHT_MARGIN,
    parameter ROI4_Y_MIN = CY + CENTER_GAP_Y,
    parameter ROI4_Y_MAX = IMAGE_HEIGHT - BOTTOM_MARGIN,

    // Độ dày khung
    parameter BOX_THICK  = 3,

    // Ngưỡng độ sáng tổng để coi pixel là "sáng hơn nền"
    parameter [9:0] SUM_BRIGHT_THRESH = 10'd600,

    // Ngưỡng **chênh lệch** số pixel sáng so với background để coi là "có người mới"
    parameter [19:0] PIX_BG_DELTA     = 20'd40
)(
    input              clk,
    input              rst_n,
    input      [11:0]  x,
    input      [11:0]  y,
    input              de_in,
    input      [7:0]   r_in,
    input      [7:0]   g_in,
    input      [7:0]   b_in,
    input              frame_begin,      // xung 1 chu kỳ đầu mỗi frame (Disp_Driver.Frame_Begin)
    input              bg_reset,         // NÚT chụp lại background (btn_bg_reset)
    input      [3:0]   room_light,       // trạng thái đèn 4 phòng (room_auto_ctrl)

    output reg [7:0]   r_out,
    output reg [7:0]   g_out,
    output reg [7:0]   b_out,

    output reg         roi1_present,
    output reg         roi2_present,
    output reg         roi3_present,
    output reg         roi4_present
);

// Màu khung: Xanh = không vật, Đỏ = có vật
localparam [7:0] ROI_GREEN_R = 8'd0;
localparam [7:0] ROI_GREEN_G = 8'd255;
localparam [7:0] ROI_GREEN_B = 8'd0;

localparam [7:0] ROI_RED_R   = 8'd255;
localparam [7:0] ROI_RED_G   = 8'd0;
localparam [7:0] ROI_RED_B   = 8'd0;

// Ô trạng thái phòng bên trong ROI
localparam integer STATUS_W = 16;
localparam integer STATUS_H = 8;
localparam integer STATUS_MARGIN_X = 4;
localparam integer STATUS_MARGIN_Y = 4;

// Màu ON (vàng)
localparam [7:0] STATUS_ON_R  = 8'd255;
localparam [7:0] STATUS_ON_G  = 8'd255;
localparam [7:0] STATUS_ON_B  = 8'd0;

// Màu OFF (xám đậm)
localparam [7:0] STATUS_OFF_R = 8'd64;
localparam [7:0] STATUS_OFF_G = 8'd64;
localparam [7:0] STATUS_OFF_B = 8'd64;

// ================== TÍNH VÙNG VIỀN CỦA 4 ROI ==================
// ROI 1
wire roi1_x_range = (x >= ROI1_X_MIN) && (x < ROI1_X_MAX);
wire roi1_y_range = (y >= ROI1_Y_MIN) && (y < ROI1_Y_MAX);

wire roi1_left   = (x >= ROI1_X_MIN) && (x < ROI1_X_MIN + BOX_THICK) && roi1_y_range;
wire roi1_right  = (x >= ROI1_X_MAX - BOX_THICK) && (x < ROI1_X_MAX) && roi1_y_range;
wire roi1_top    = (y >= ROI1_Y_MIN) && (y < ROI1_Y_MIN + BOX_THICK) && roi1_x_range;
wire roi1_bottom = (y >= ROI1_Y_MAX - BOX_THICK) && (y < ROI1_Y_MAX) && roi1_x_range;

wire roi1_border = roi1_left | roi1_right | roi1_top | roi1_bottom;

// ROI 2
wire roi2_x_range = (x >= ROI2_X_MIN) && (x < ROI2_X_MAX);
wire roi2_y_range = (y >= ROI2_Y_MIN) && (y < ROI2_Y_MAX);

wire roi2_left   = (x >= ROI2_X_MIN) && (x < ROI2_X_MIN + BOX_THICK) && roi2_y_range;
wire roi2_right  = (x >= ROI2_X_MAX - BOX_THICK) && (x < ROI2_X_MAX) && roi2_y_range;
wire roi2_top    = (y >= ROI2_Y_MIN) && (y < ROI2_Y_MIN + BOX_THICK) && roi2_x_range;
wire roi2_bottom = (y >= ROI2_Y_MAX - BOX_THICK) && (y < ROI2_Y_MAX) && roi2_x_range;

wire roi2_border = roi2_left | roi2_right | roi2_top | roi2_bottom;

// ROI 3
wire roi3_x_range = (x >= ROI3_X_MIN) && (x < ROI3_X_MAX);
wire roi3_y_range = (y >= ROI3_Y_MIN) && (y < ROI3_Y_MAX);

wire roi3_left   = (x >= ROI3_X_MIN) && (x < ROI3_X_MIN + BOX_THICK) && roi3_y_range;
wire roi3_right  = (x >= ROI3_X_MAX - BOX_THICK) && (x < ROI3_X_MAX) && roi3_y_range;
wire roi3_top    = (y >= ROI3_Y_MIN) && (y < ROI3_Y_MIN + BOX_THICK) && roi3_x_range;
wire roi3_bottom = (y >= ROI3_Y_MAX - BOX_THICK) && (y < ROI3_Y_MAX) && roi3_x_range;

wire roi3_border = roi3_left | roi3_right | roi3_top | roi3_bottom;

// ROI 4
wire roi4_x_range = (x >= ROI4_X_MIN) && (x < ROI4_X_MAX);
wire roi4_y_range = (y >= ROI4_Y_MIN) && (y < ROI4_Y_MAX);

wire roi4_left   = (x >= ROI4_X_MIN) && (x < ROI4_X_MIN + BOX_THICK) && roi4_y_range;
wire roi4_right  = (x >= ROI4_X_MAX - BOX_THICK) && (x < ROI4_X_MAX) && roi4_y_range;
wire roi4_top    = (y >= ROI4_Y_MIN) && (y < ROI4_Y_MIN + BOX_THICK) && roi4_x_range;
wire roi4_bottom = (y >= ROI4_Y_MAX - BOX_THICK) && (y < ROI4_Y_MAX) && roi4_x_range;

wire roi4_border = roi4_left | roi4_right | roi4_top | roi4_bottom;

// ================== VÙNG Ô TRẠNG THÁI TRONG MỖI ROI ==================
wire roi1_status_box = (x >= ROI1_X_MIN + STATUS_MARGIN_X) &&
                       (x <  ROI1_X_MIN + STATUS_MARGIN_X + STATUS_W) &&
                       (y >= ROI1_Y_MIN + STATUS_MARGIN_Y) &&
                       (y <  ROI1_Y_MIN + STATUS_MARGIN_Y + STATUS_H);

wire roi2_status_box = (x >= ROI2_X_MIN + STATUS_MARGIN_X) &&
                       (x <  ROI2_X_MIN + STATUS_MARGIN_X + STATUS_W) &&
                       (y >= ROI2_Y_MIN + STATUS_MARGIN_Y) &&
                       (y <  ROI2_Y_MIN + STATUS_MARGIN_Y + STATUS_H);

wire roi3_status_box = (x >= ROI3_X_MIN + STATUS_MARGIN_X) &&
                       (x <  ROI3_X_MIN + STATUS_MARGIN_X + STATUS_W) &&
                       (y >= ROI3_Y_MIN + STATUS_MARGIN_Y) &&
                       (y <  ROI3_Y_MIN + STATUS_MARGIN_Y + STATUS_H);

wire roi4_status_box = (x >= ROI4_X_MIN + STATUS_MARGIN_X) &&
                       (x <  ROI4_X_MIN + STATUS_MARGIN_X + STATUS_W) &&
                       (y >= ROI4_Y_MIN + STATUS_MARGIN_Y) &&
                       (y <  ROI4_Y_MIN + STATUS_MARGIN_Y + STATUS_H);

// ================== PHÁT HIỆN PIXEL “VẬT THỂ” & ĐẾM TRONG TỪNG ROI ==================
// Tính tổng độ sáng R+G+B (10 bit)
wire [9:0] sum_rgb = {2'b0, r_in} + {2'b0, g_in} + {2'b0, b_in};

// Pixel được coi là "vật" nếu sáng hơn ngưỡng
wire       pixel_obj = (sum_rgb >= SUM_BRIGHT_THRESH);

// Đếm pixel "vật" trong mỗi ROI (frame hiện tại)
reg [19:0] roi1_cnt, roi2_cnt, roi3_cnt, roi4_cnt;

// Lưu background: số pixel "vật" nền trong từng ROI
reg [19:0] roi1_bg_cnt, roi2_bg_cnt, roi3_bg_cnt, roi4_bg_cnt; 

// Đã có nền chưa
reg        bg_valid;

// Độ lệch tuyệt đối so với background
wire [19:0] roi1_diff = (roi1_cnt > roi1_bg_cnt) ? (roi1_cnt - roi1_bg_cnt)
                                                    : (roi1_bg_cnt - roi1_cnt);
wire [19:0] roi2_diff = (roi2_cnt > roi2_bg_cnt) ? (roi2_cnt - roi2_bg_cnt)
                                                    : (roi2_bg_cnt - roi2_cnt);
wire [19:0] roi3_diff = (roi3_cnt > roi3_bg_cnt) ? (roi3_cnt - roi3_bg_cnt)
                                                    : (roi3_bg_cnt - roi3_cnt);
wire [19:0] roi4_diff = (roi4_cnt > roi4_bg_cnt) ? (roi4_cnt - roi4_bg_cnt)
                                                    : (roi4_bg_cnt - roi4_cnt);

always @(posedge clk or negedge rst_n) 
begin
    if (!rst_n) 
    begin
        roi1_cnt     <= 20'd0;
        roi2_cnt     <= 20'd0;
        roi3_cnt     <= 20'd0;
        roi4_cnt     <= 20'd0;

        roi1_bg_cnt  <= 20'd0;
        roi2_bg_cnt  <= 20'd0;
        roi3_bg_cnt  <= 20'd0;
        roi4_bg_cnt  <= 20'd0;

        roi1_present <= 1'b0;
        roi2_present <= 1'b0;
        roi3_present <= 1'b0;
        roi4_present <= 1'b0;

        bg_valid     <= 1'b0;
    end else 
    begin
        if (frame_begin) 
        begin
            // Nếu chưa có nền HOẶC bạn bấm bg_reset → chụp lại background
            if (!bg_valid || bg_reset) 
            begin
                roi1_bg_cnt <= roi1_cnt;
                roi2_bg_cnt <= roi2_cnt;
                roi3_bg_cnt <= roi3_cnt;
                roi4_bg_cnt <= roi4_cnt;
                bg_valid    <= 1'b1;
            end

            // So sánh độ lệch |cnt - bg_cnt|
            if (bg_valid) 
            begin
                roi1_present <= (roi1_diff > PIX_BG_DELTA);
                roi2_present <= (roi2_diff > PIX_BG_DELTA);
                roi3_present <= (roi3_diff > PIX_BG_DELTA);
                roi4_present <= (roi4_diff > PIX_BG_DELTA);
            end else 
            begin
                roi1_present <= 1'b0;
                roi2_present <= 1'b0;
                roi3_present <= 1'b0;
                roi4_present <= 1'b0;
            end

            // Reset counter cho frame mới
            roi1_cnt <= 20'd0;
            roi2_cnt <= 20'd0;
            roi3_cnt <= 20'd0;
            roi4_cnt <= 20'd0;

        end 
        else if (de_in) 
        begin
            if (pixel_obj) 
            begin
                if (roi1_x_range && roi1_y_range)
                    roi1_cnt <= roi1_cnt + 1'b1;
                else if (roi2_x_range && roi2_y_range)
                    roi2_cnt <= roi2_cnt + 1'b1;
                else if (roi3_x_range && roi3_y_range)
                    roi3_cnt <= roi3_cnt + 1'b1;
                else if (roi4_x_range && roi4_y_range)
                    roi4_cnt <= roi4_cnt + 1'b1;
            end
        end
    end
end

// ================== VẼ ẢNH + KHUNG MÀU THEO TỪNG ROI ==================
always @(posedge clk or negedge rst_n) 
begin
    if (!rst_n) 
    begin
        r_out <= 8'd0;
        g_out <= 8'd0;
        b_out <= 8'd0;
    end 
    else 
    begin
        if (!de_in) 
        begin
            r_out <= 8'd0;
            g_out <= 8'd0;
            b_out <= 8'd0;
        end
        else if (roi1_status_box)   // ==== Ô trạng thái ROI1 ====
        begin
            if (room_light[0]) 
            begin
                r_out <= STATUS_ON_R;
                g_out <= STATUS_ON_G;
                b_out <= STATUS_ON_B;
            end 
            else 
            begin
                r_out <= STATUS_OFF_R;
                g_out <= STATUS_OFF_G;
                b_out <= STATUS_OFF_B;
            end
        end
        else if (roi2_status_box)   // ==== Ô trạng thái ROI2 ====
        begin
            if (room_light[1]) 
            begin
                r_out <= STATUS_ON_R;
                g_out <= STATUS_ON_G;
                b_out <= STATUS_ON_B;
            end 
            else 
            begin
                r_out <= STATUS_OFF_R;
                g_out <= STATUS_OFF_G;
                b_out <= STATUS_OFF_B;
            end
        end           
        else if (roi3_status_box)   // ==== Ô trạng thái ROI3 ====
        begin
            if (room_light[2]) 
            begin
                r_out <= STATUS_ON_R;
                g_out <= STATUS_ON_G;
                b_out <= STATUS_ON_B;
            end 
            else 
            begin
                r_out <= STATUS_OFF_R;
                g_out <= STATUS_OFF_G;
                b_out <= STATUS_OFF_B;
            end
        end        
        else if (roi4_status_box)   // ==== Ô trạng thái ROI4 ==== 
        begin
            if (room_light[3]) 
            begin
                r_out <= STATUS_ON_R;
                g_out <= STATUS_ON_G;
                b_out <= STATUS_ON_B;
            end 
            else 
            begin
                r_out <= STATUS_OFF_R;
                g_out <= STATUS_OFF_G;
                b_out <= STATUS_OFF_B;
            end
        end           
        else if (roi1_border)   // ==== VIỀN ROI ==== 
        begin
            if (roi1_present) 
            begin
                r_out <= ROI_RED_R;
                g_out <= ROI_RED_G;
                b_out <= ROI_RED_B;
            end 
            else 
            begin
                r_out <= ROI_GREEN_R;
                g_out <= ROI_GREEN_G;
                b_out <= ROI_GREEN_B;
            end
        end 
        else if (roi2_border) 
        begin
            if (roi2_present) 
            begin
                r_out <= ROI_RED_R;
                g_out <= ROI_RED_G;
                b_out <= ROI_RED_B;
            end 
            else 
            begin
                r_out <= ROI_GREEN_R;
                g_out <= ROI_GREEN_G;
                b_out <= ROI_GREEN_B;
            end
        end 
        else if (roi3_border) 
        begin
            if (roi3_present) 
            begin
                r_out <= ROI_RED_R;
                g_out <= ROI_RED_G;
                b_out <= ROI_RED_B;
            end 
            else 
            begin
                r_out <= ROI_GREEN_R;
                g_out <= ROI_GREEN_G;
                b_out <= ROI_GREEN_B;
            end
        end 
        else if (roi4_border) 
        begin
            if (roi4_present) 
            begin
                r_out <= ROI_RED_R;
                g_out <= ROI_RED_G;
                b_out <= ROI_RED_B;
            end 
            else 
            begin
                r_out <= ROI_GREEN_R;
                g_out <= ROI_GREEN_G;
                b_out <= ROI_GREEN_B;
            end
        end 
        else 
        begin
            // Giữ nguyên ảnh gốc
            r_out <= r_in;
            g_out <= g_in;
            b_out <= b_in;
        end
    end
end
endmodule
