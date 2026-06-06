module fifo_ddr3_adapter(
    // Clock và reset
    input           ui_clk              ,    // Clock user của DDR
    input           rst_n               ,    // Reset ngoài (nút nhấn), active-low

    // Tín hiệu liên quan DDR
    input           init_calib_complete ,    // DDR khởi tạo/hiệu chuẩn xong
    input           app_rdy             ,    // DDR IP sẵn sàng nhận lệnh
    input           app_wdf_rdy         ,    // DDR IP sẵn sàng nhận dữ liệu ghi
    input           app_rd_data_valid   ,    // Dữ liệu đọc từ DDR hợp lệ
    input   [127:0] app_rd_data         ,
    output  [27:0]  app_addr            ,    // Địa chỉ DDR3
    output          app_en              ,    // Enable lệnh DDR3
    output          app_wdf_wren        ,    // Enable ghi dữ liệu vào DDR3
    output          app_wdf_end         ,    // Kết thúc burst ghi
    output  [2:0]   app_cmd             ,    // Lệnh DDR3: 0 = write, 1 = read
    output  [127:0] app_wdf_data        ,    // Dữ liệu ghi vào DDR3 (128-bit)

    // Giao diện người dùng
    input           rd_load             ,    // Tín hiệu cập nhật nguồn đọc (đổi frame đọc)
    input           wr_load             ,    // Tín hiệu cập nhật nguồn ghi (đổi frame ghi)
    input   [27:0]  app_addr_rd_min     ,    // Địa chỉ bắt đầu đọc
    input   [27:0]  app_addr_rd_max     ,    // Địa chỉ kết thúc đọc
    input   [7:0]   rd_bust_len         ,    // Độ dài burst đọc
    input   [27:0]  app_addr_wr_min     ,    // Địa chỉ bắt đầu ghi
    input   [27:0]  app_addr_wr_max     ,    // Địa chỉ kết thúc ghi
    input   [7:0]   wr_bust_len         ,    // Độ dài burst ghi

    input           wr_clk              ,    // Clock ghi của wr_fifo
    input           wfifo_wren          ,    // Enable ghi wr_fifo
    input   [15:0]  wfifo_din           ,    // Dữ liệu ghi vào wr_fifo (16-bit)
    input           rd_clk              ,    // Clock đọc của rd_fifo
    input           rfifo_rden          ,    // Enable đọc rd_fifo
    output  [15:0]  rfifo_dout               // Dữ liệu đọc ra từ rd_fifo (16-bit)                                   
);

// Trạng thái FSM
localparam IDLE        = 4'b0001;   // Trạng thái nhàn rỗi
localparam DDR3_DONE   = 4'b0010;   // DDR3 đã init xong, chờ điều kiện đọc/ghi
localparam WRITE       = 4'b0100;   // Trạng thái ghi DDR (đọc từ wr_fifo)
localparam READ        = 4'b1000;   // Trạng thái đọc DDR (ghi vào rd_fifo)

reg [3:0]   state       ;

// Cờ reset theo frame (đồng bộ theo load)
reg         wr_rst      ;          // Cờ reset khung ghi (khi wr_load có cạnh)
reg         wr_load_d0  ;
reg         wr_load_d1  ;
reg         raddr_rst_h ;          // Xung reset địa chỉ đọc theo frame (nguồn hiển thị)
reg         rd_rst      ;          // Cờ reset khung đọc (khi rd_load có cạnh)
reg         rd_load_d0  ;
reg         rd_load_d1  ;
reg [10:0]  raddr_rst_h_cnt;       // Bộ đếm độ rộng xung raddr_rst_h

// Địa chỉ DDR
reg [27:0]  app_addr;             // Địa chỉ đưa vào DDR IP (chọn theo READ/WRITE)
reg [27:0]  app_addr_wr      ;    // Địa chỉ ghi DDR3
reg [27:0]  app_addr_wr_min_a;    // Địa chỉ bắt đầu ghi (đã đồng bộ)
reg [27:0]  app_addr_wr_max_a;    // Địa chỉ kết thúc ghi (đã đồng bộ)
reg [23:0]  wr_addr_cnt      ;    // Bộ đếm burst ghi (theo số lần phát lệnh)
reg [27:0]  app_addr_rd      ;    // Địa chỉ đọc DDR3
reg [23:0]  rd_addr_cnt      ;    // Bộ đếm burst đọc
reg [27:0]  app_addr_rd_min_a;    // Địa chỉ bắt đầu đọc (đã đồng bộ)
reg [27:0]  app_addr_rd_max_a;    // Địa chỉ kết thúc đọc (đã đồng bộ)

reg [7:0]   rd_bust_len_a    ;    // Burst đọc (đã đồng bộ)
reg [7:0]   wr_bust_len_a    ;    // Burst ghi (đã đồng bộ)

// FIFO
wire [9:0]  wfifo_rcount;         // Số lượng data còn trong wr_fifo (theo cổng đọc)
wire [9:0]  rfifo_wcount;         // Số lượng data đang có trong rd_fifo (theo cổng ghi)
wire        rfifo_wren  ;         // Enable ghi rd_fifo

reg  [15:0]  rd_load_d         ;  // Dịch tín hiệu rd_load để tạo reset FIFO
reg  [15:0]  wr_load_d         ;  // Dịch tín hiệu wr_load để tạo reset FIFO
reg          wrfifo_load_d0    ;
reg          rdfifo_load_d0    ;
reg          rdfifo_rst_h      ;  // Reset rd_fifo (active-high)
reg          wfifo_rst_h       ;  // Reset wr_fifo (active-high)

wire         wfifo_rden        ;  // Enable đọc wr_fifo khi đang ghi DDR
wire [127:0] wfifo_dout        ;  // Data 128-bit đọc từ wr_fifo để ghi DDR
wire [127:0] rfifo_din         ;  // Data 128-bit ghi vào rd_fifo (đọc từ DDR)

// app_en: chỉ bật khi đủ điều kiện để phát lệnh (WRITE cần app_rdy & app_wdf_rdy; READ cần app_rdy)
assign app_en = ((state == WRITE && (app_rdy && app_wdf_rdy))
                ||(state == READ && app_rdy)) ? 1'b1:1'b0;

// app_wdf_wren: chỉ bật khi đang WRITE và DDR IP sẵn sàng nhận dữ liệu
assign app_wdf_wren = (state == WRITE && (app_rdy && app_wdf_rdy)) ? 1'b1:1'b0;

// Do chọn tỉ lệ clock 4:1 và burst=8 nên end trùng với wren
assign app_wdf_end = app_wdf_wren; 

// Lệnh DDR: READ=1, còn lại WRITE=0
assign app_cmd = (state == READ) ? 3'd1 :3'd0; 

// Đồng bộ tín hiệu cập nhật nguồn (rd_load, wr_load) sang ui_clk
always @(posedge ui_clk or negedge rst_n)  
begin
    if(~rst_n)
    begin
        rd_load_d0 <= 0;
        rd_load_d1 <= 0; 
        wr_load_d0 <= 0; 
        wr_load_d1 <= 0;               
    end   
    else 
    begin
        rd_load_d0 <= rd_load;
        rd_load_d1 <= rd_load_d0;  
        wr_load_d0 <= wr_load; 
        wr_load_d1 <= wr_load_d0;                
    end    
end 

// Đồng bộ các tham số cấu hình (địa chỉ, burst) sang ui_clk (tránh tín hiệu bất đồng bộ)
always @(posedge ui_clk or negedge rst_n)  
begin
    if(~rst_n)
    begin
        app_addr_rd_min_a <= 0;
        app_addr_rd_max_a <= 0; 
        rd_bust_len_a <= 0; 
        app_addr_wr_min_a <= 0;  
        app_addr_wr_max_a <= 0; 
        wr_bust_len_a <= 0;                            
    end   
    else 
    begin
        app_addr_rd_min_a <= app_addr_rd_min;
        app_addr_rd_max_a <= app_addr_rd_max; 
        rd_bust_len_a <= rd_bust_len; 
        app_addr_wr_min_a <= app_addr_wr_min;  
        app_addr_wr_max_a <= app_addr_wr_max; 
        wr_bust_len_a <= wr_bust_len;                    
    end    
end


// Cờ reset cho nguồn ghi: bắt cạnh lên của wr_load
always@(posedge ui_clk or negedge rst_n) 
begin
    if(~rst_n)
        wr_rst <= 0;
    else if(wr_load_d0 && !wr_load_d1)
        wr_rst <= 1;
    else
        wr_rst <=0;
end

// Cờ reset cho nguồn đọc: bắt cạnh lên của rd_load
always @(posedge ui_clk or negedge rst_n)  
begin
    if(~rst_n)
        rd_rst <= 0;                
    else if(rd_load_d0 && !rd_load_d1)
        rd_rst <= 1;               
    else
        rd_rst <= 0;           
end

// Chọn địa chỉ DDR theo trạng thái READ/WRITE
always @(*)  
begin
    if(~rst_n)
        app_addr <= 0;
    else if(state == READ )
        app_addr <= {3'b0,app_addr_rd[24:0]};            
    else
        app_addr <= {3'b0,app_addr_wr[24:0]};        
end

// Tạo xung reset địa chỉ đọc theo frame (khi rd_load có cạnh)
always @(posedge ui_clk or negedge rst_n)  
begin
    if(~rst_n)
        raddr_rst_h <= 1'b0;
    else if(rd_load_d0 && !rd_load_d1)
        raddr_rst_h <= 1'b1;
    else if(app_addr_rd == app_addr_rd_min_a)   
        raddr_rst_h <= 1'b0;
    else
        raddr_rst_h <= raddr_rst_h;              
end 

// Đếm độ rộng xung raddr_rst_h 
always @(posedge ui_clk or negedge rst_n)  
begin
    if(~rst_n)
        raddr_rst_h_cnt <= 11'b0;
    else if(raddr_rst_h)
        raddr_rst_h_cnt <= raddr_rst_h_cnt + 1'b1;
    else
        raddr_rst_h_cnt <= 11'b0;            
    end 

// FSM điều phối đọc/ghi DDR3 theo mức đầy/rỗng FIFO và vùng địa chỉ
// (WRITE khi wr_fifo đủ dữ liệu; READ khi rd_fifo sắp cạn hoặc có reset frame đọc)
always @(posedge ui_clk or negedge rst_n) 
begin
    if(~rst_n) 
    begin
        state <= IDLE;
        wr_addr_cnt <= 24'd0;
        app_addr_wr <= 28'd0;
        app_addr_rd <= 28'd0;
        rd_addr_cnt <= 24'd0;
    end
    else 
    begin
        case(state)
        IDLE:
        begin
            if(init_calib_complete)
                state <= DDR3_DONE;
            else
                state <= IDLE;
        end

        DDR3_DONE:
        begin
            if(wr_rst)
            begin 
                state <= DDR3_DONE;
                wr_addr_cnt <= 24'd0;
                app_addr_wr <= app_addr_wr_min_a;
            end
            else if(app_addr_rd >= app_addr_rd_max_a - 8) 
            begin
                state <= DDR3_DONE;
                rd_addr_cnt <= 24'd0;
                app_addr_rd <= app_addr_rd_min_a;
            end
            else if(app_addr_wr >= app_addr_wr_max_a -8) 
            begin
                state <=DDR3_DONE;
                wr_addr_cnt <= 24'd0;
                app_addr_wr <= app_addr_wr_min_a;
            end
            else if(wfifo_rcount >= wr_bust_len_a) 
            begin
                state <= WRITE;
                wr_addr_cnt <= 24'd0;
                app_addr_wr <= app_addr_wr; 
            end
            else if(raddr_rst_h) 
            begin  
                if(raddr_rst_h_cnt >= 11'd201) 
                begin
                    state <= READ;
                    rd_addr_cnt <= 24'd0;
                    app_addr_rd <= app_addr_rd_min_a;
                end
                else 
                begin
                    state <= READ;
                    rd_addr_cnt <= 24'd0;
                    app_addr_rd <= app_addr_rd;
                end
            end
            else if(rfifo_wcount <= rd_bust_len_a) 
            begin
                state <= READ;
                rd_addr_cnt <= 24'd0;
                app_addr_rd <= app_addr_rd;
            end
            else 
            begin
                state <= state;
                wr_addr_cnt <= 24'd0;
                rd_addr_cnt <= 24'd0;
            end
        end
        WRITE:  
        begin
            if(wr_addr_cnt == (wr_bust_len_a - 1) && app_rdy && app_wdf_rdy) 
            begin
                state <= DDR3_DONE;
                app_addr_wr <= app_addr_wr + 8;
            end
            else if((app_rdy) && app_wdf_rdy) 
            begin
                wr_addr_cnt <= wr_addr_cnt + 1'd1;
                app_addr_wr <= app_addr_wr + 8;
            end
            else 
            begin
                wr_addr_cnt <= wr_addr_cnt;
                app_addr_wr <= app_addr_wr;
            end
        end
        READ: 
        begin
            if(rd_addr_cnt == (rd_bust_len_a - 1) && app_rdy) 
            begin
                state <= DDR3_DONE;
                app_addr_rd <= app_addr_rd + 8;
            end
            else if(app_rdy) 
            begin
                rd_addr_cnt <= rd_addr_cnt + 1'd1;
                app_addr_rd <= app_addr_rd + 8;
            end
            else 
            begin
                rd_addr_cnt <= rd_addr_cnt;
                app_addr_rd <= app_addr_rd;
            end
        end
        default:
        begin
            state <= IDLE;
            wr_addr_cnt <= 24'd0;
            rd_addr_cnt <= 24'd0;
        end
        endcase
    end
end

assign rfifo_wren   = app_rd_data_valid;  // Có data từ DDR -> ghi vào rd_fifo
assign wfifo_rden   = app_wdf_wren;       // Khi ghi DDR -> đọc wr_fifo
assign app_wdf_data = wfifo_dout;         // Data ghi DDR lấy từ wr_fifo
assign rfifo_din    = app_rd_data;        // Data đọc DDR đưa vào rd_fifo

// Dịch rd_load để tạo reset rd_fifo đủ rộng theo timing
always @(posedge ui_clk or negedge rst_n) 
begin
    if(!rst_n) 
    begin
        rd_load_d <= 1'b0;
        rdfifo_load_d0 <= 1'b0;
    end
    else 
    begin
        rd_load_d <= {rd_load_d[14:0],rdfifo_load_d0};  
        rdfifo_load_d0 <= rd_load; 
    end   
end 

// Tạo một đoạn reset (active-high) cho rd_fifo để đảm bảo timing reset FIFO 
always @(posedge ui_clk or negedge rst_n) 
begin
    if(!rst_n)
        rdfifo_rst_h <= 1'b0;
    else if(rd_load_d[0] && !rd_load_d[14])
        rdfifo_rst_h <= 1'b1;   
    else
        rdfifo_rst_h <= 1'b0;              
end  

// Dịch trapping wr_load để tạo reset wr_fifo
always @(posedge wr_clk or negedge rst_n) 
begin
    if(!rst_n)
    begin
        wrfifo_load_d0 <= 1'b0;
        wr_load_d  <= 16'b0;        
    end     
    else 
    begin
        wrfifo_load_d0 <= wr_load;
        wr_load_d <= {wr_load_d[14:0],wrfifo_load_d0};      
    end                 
end  

// Tạo đoạn reset (active-high) cho wr_fifo để đảm bảo timing reset FIFO 
always @(posedge wr_clk or negedge rst_n) 
begin
    if(!rst_n)
        wfifo_rst_h <= 1'b0;          
    else if(wr_load_d[0] && !wr_load_d[15])
        wfifo_rst_h <= 1'b1;       
    else
        wfifo_rst_h <= 1'b0;                      
end   

// rd_data_fifo: ghi theo ui_clk (từ DDR), đọc theo rd_clk (ra pipeline hiển thị)
rd_data_fifo rd_data_fifo(
    .Data(rfifo_din), //input [127:0] Data
    .Reset(~rst_n|rdfifo_rst_h), //input Reset
    .WrClk(ui_clk), //input WrClk
    .RdClk(rd_clk), //input RdClk
    .WrEn(rfifo_wren), //input WrEn
    .RdEn(rfifo_rden), //input RdEn
    .Wnum(rfifo_wcount), //output [9:0] Wnum
    .Rnum(), //output [12:0] Rnum
    .Almost_Empty(), //output Almost_Empty
    .Almost_Full(), //output Almost_Full
    .Q(rfifo_dout), //output [15:0] Q
    .Empty(), //output Empty
    .Full() //output Full
);

// wr_data_fifo: ghi theo wr_clk (từ camera), đọc theo ui_clk (đưa vào DDR)
wr_data_fifo wr_data_fifo(
    .Data(wfifo_din), //input [15:0] Data
    .Reset(~rst_n|wfifo_rst_h), //input Reset
    .WrClk(wr_clk), //input WrClk
    .RdClk(ui_clk), //input RdClk
    .WrEn(wfifo_wren), //input WrEn
    .RdEn(wfifo_rden), //input RdEn
    .Wnum(), //output [12:0] Wnum
    .Rnum(wfifo_rcount), //output [9:0] Rnum
    .Almost_Empty(), //output Almost_Empty
    .Almost_Full(), //output Almost_Full
    .Q(wfifo_dout), //output [127:0] Q
    .Empty(), //output Empty
    .Full() //output Full
);

endmodule