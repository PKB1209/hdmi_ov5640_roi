`timescale 1 ps / 1ps
`define D #1

module dvi_encoder(
    input       pixelclk,       // clock pixel (xung pixel)
    input       pixelclk5x,      // clock pixel x5 (dùng để serialize TMDS)
    input       rst_n,           // reset mức thấp
    input[7:0]  blue_din,        // dữ liệu kênh Blue
    input[7:0]  green_din,       // dữ liệu kênh Green
    input[7:0]  red_din,         // dữ liệu kênh Red
    input       hsync,           // HSYNC
    input       vsync,           // VSYNC
    input       de,              // Data Enable (vùng active video)
    output      tmds_clk_p,
    output      tmds_clk_n,
    output[2:0] tmds_data_p,     // 3 lane TMDS (B/G/R)
    output[2:0] tmds_data_n
);

wire [9:0] red;
wire [9:0] green;
wire [9:0] blue;

// Mã hóa TMDS: kênh Blue mang theo control (HS/VS) khi de=0
encode encb(
    .clk(pixelclk),
    .rst_n(rst_n),
    .din(blue_din),
    .c0(hsync),
    .c1(vsync),
    .de(de),
    .dout(blue)
);

// Kênh Green: chỉ dữ liệu video (control = 0)
encode encg(
    .clk(pixelclk),
    .rst_n(rst_n),
    .din(green_din),
    .c0(1'b0),
    .c1(1'b0),
    .de(de),
    .dout(green)
);

// Kênh Red: chỉ dữ liệu video (control = 0)
encode encr(
    .clk(pixelclk),
    .rst_n(rst_n),
    .din(red_din),
    .c0(1'b0),
    .c1(1'b0),
    .de(de),
    .dout(red)
);

// Serialize 10-bit TMDS thành 1-bit DDR (10:1), dùng clock x5
// datain_3 dùng làm lane clock (mẫu cố định)
serdes_4b_10to1 serdes_4b_10to1_inst(
    .clkx5(pixelclk5x),             // 5x clock input
    .datain_0(blue),                // input data for serialisation
    .datain_1(green),               // input data for serialisation
    .datain_2(red),                 // input data for serialisation
    .datain_3(10'b1111100000),      // input data for serialisation
    .dataout_0_p(tmds_data_p[0]),   // out DDR data
    .dataout_0_n(tmds_data_n[0]),   // out DDR data
    .dataout_1_p(tmds_data_p[1]),   // out DDR data
    .dataout_1_n(tmds_data_n[1]),   // out DDR data
    .dataout_2_p(tmds_data_p[2]),   // out DDR data
    .dataout_2_n(tmds_data_n[2]),   // out DDR data
    .dataout_3_p(tmds_clk_p),       // out DDR data
    .dataout_3_n(tmds_clk_n)        // out DDR data
); 
endmodule

module encode(
	clk,
	rst_n,
	din,
	c0,
	c1,
	de,
	dout
);
input            clk;      // xung pixel
input            rst_n;     // reset bất đồng bộ, mức thấp tác động
input      [7:0] din;      // dữ liệu 8-bit đầu vào (cần đăng ký/đồng bộ)
input            c0;       // tín hiệu control 0 (thường là HS)
input            c1;       // tín hiệu control 1 (thường là VS)
input            de;       // data enable: 1 = dữ liệu video, 0 = chu kỳ control
output reg [9:0] dout;     // dữ liệu TMDS 10-bit đầu ra
	
// 4 mã điều khiển TMDS khi de=0 (tương ứng {c1,c0})
parameter CTL0 = 10'b1101010100;
parameter CTL1 = 10'b0010101011;
parameter CTL2 = 10'b0101010100;
parameter CTL3 = 10'b1010101011;
	
reg [3:0] n1d;      // đếm số bit '1' trong din (8-bit)
reg [7:0] din_q;    // đăng ký din để đồng bộ (đếm bit cần 1 chu kỳ)
	
// Đếm số bit 1 trong 8-bit dữ liệu và đồng bộ dữ liệu đầu vào
always @(posedge clk) 
begin
    din_q <= `D din;
    n1d <= `D din[0] + din[1] + din[2] + din[3] + din[4] + din[5] + din[6] + din[7];
end

// Bước 1: 8-bit -> 9-bit (tạo q_m) theo chuẩn DVI/HDMI TMDS
wire decision1;	//0
assign decision1 =(n1d > 4'h4) |((n1d == 4'h4) &(din_q[0] == 1'b0));
	
// q_m[0]=din_q[0]
// Các bit sau dùng XOR hoặc XNOR tùy decision1 để giảm chuyển mức
wire [8:0] q_m;
assign q_m[0] = din_q[0];
assign q_m[1] =(decision1) ? ~(q_m[0] ^ din_q[1]) :(q_m[0] ^ din_q[1]);
assign q_m[2] =(decision1) ? ~(q_m[1] ^ din_q[2]) :(q_m[1] ^ din_q[2]);
assign q_m[3] =(decision1) ? ~(q_m[2] ^ din_q[3]) :(q_m[2] ^ din_q[3]);
assign q_m[4] =(decision1) ? ~(q_m[3] ^ din_q[4]) :(q_m[3] ^ din_q[4]);
assign q_m[5] =(decision1) ? ~(q_m[4] ^ din_q[5]) :(q_m[4] ^ din_q[5]);
assign q_m[6] =(decision1) ? ~(q_m[5] ^ din_q[6]) :(q_m[5] ^ din_q[6]);
assign q_m[7] =(decision1) ? ~(q_m[6] ^ din_q[7]) :(q_m[6] ^ din_q[7]);
assign q_m[8] =(decision1) ? 1'b0 : 1'b1;
	
// Bước 2: 9-bit -> 10-bit (cân bằng DC)
reg [3:0] n1q_m, n0q_m;     // đếm số 1 và số 0 trong q_m[7:0]
always @(posedge clk) 
begin
    n1q_m  <= `D q_m[0] + q_m[1] + q_m[2] + q_m[3] + q_m[4] + q_m[5] + q_m[6] + q_m[7];
    n0q_m  <= `D 4'h8 -(q_m[0] + q_m[1] + q_m[2] + q_m[3] + q_m[4] + q_m[5] + q_m[6] + q_m[7]);
end

reg [4:0] cnt;  // bộ đếm sai lệch (cân bằng số 1/0), cnt[4] là bit dấu
wire decision2, decision3;
assign decision2 =(cnt == 5'h0) |(n1q_m == n0q_m);

// quyết định đảo/không đảo để giảm lệch DC
assign decision3 =(~cnt[4] &(n1q_m > n0q_m)) |(cnt[4] &(n0q_m > n1q_m));

// Căn pipeline cho de/c0/c1 và q_m
reg [1:0] de_reg;
reg [1:0] c0_reg;
reg [1:0] c1_reg;
reg [8:0] q_m_reg;
always @(posedge clk) 
begin
	de_reg  <= `D {de_reg[0], de};
    c0_reg  <= `D {c0_reg[0], c0};
    c1_reg  <= `D {c1_reg[0], c1};
    q_m_reg <= `D q_m;
end

// Xuất 10-bit TMDS
always @(posedge clk or negedge rst_n) 
begin
    if(!rst_n) 
    begin
        dout <= 10'h0;
        cnt <= 5'd0;
    end 
    else 
    begin
        if(de_reg[1]) 
        begin
            // Chu kỳ dữ liệu video
            if(decision2) 
            begin
                dout[9]   <= `D ~q_m_reg[8]; 
                dout[8]   <= `D q_m_reg[8]; 
                dout[7:0] <= `D(q_m_reg[8]) ? q_m_reg[7:0] : ~q_m_reg[7:0];
                cnt <= `D(~q_m_reg[8]) ?(cnt + n0q_m - n1q_m) :(cnt + n1q_m - n0q_m);
            end 
            else 
            begin 
                if(decision3) 
                begin
                    dout[9]   <= `D 1'b1;
                    dout[8]   <= `D q_m_reg[8];
                    dout[7:0] <= `D ~q_m_reg;
                    cnt <= `D cnt + {q_m_reg[8], 1'b0} +(n0q_m - n1q_m);
                end 
                else 
                begin
                    dout[9]   <= `D 1'b0;
                    dout[8]   <= `D q_m_reg[8];
                    dout[7:0] <= `D q_m_reg[7:0];
                    cnt <= `D cnt - {~q_m_reg[8], 1'b0} +(n1q_m - n0q_m);
                end
            end
        end 
        else 
        begin
            // Chu kỳ control (de=0): phát mã CTL theo {c1,c0}
            cnt <=  `D 5'd0;
            case({c1_reg[1], c0_reg[1]})
                2'b00:   dout <= `D CTL0;
                2'b01:   dout <= `D CTL1;
                2'b10:   dout <= `D CTL2;
                default: dout <= `D CTL3;
            endcase
        end
    end
end
  
endmodule

module serdes_4b_10to1(
	input          clkx5,         // 5x clock input
	input [9:0]    datain_0,      // input data for serialisation
	input [9:0]    datain_1,      // input data for serialisation
	input [9:0]    datain_2,      // input data for serialisation
	input [9:0]    datain_3,      // input data for serialisation
	output         dataout_0_p,   // out DDR data
	output         dataout_0_n,   // out DDR data
	output         dataout_1_p,   // out DDR data
	output         dataout_1_n,   // out DDR data
	output         dataout_2_p,   // out DDR data
	output         dataout_2_n,   // out DDR data
	output         dataout_3_p,   // out DDR data
	output         dataout_3_n    // out DDR data
);  
  
reg [2:0] TMDS_mod5 = 0;  // bộ đếm mod-5 (vì DDR -> 2 bit mỗi chu kỳ => 10bit cần 5 chu kỳ)

reg [4:0] TMDS_shift_0h = 0, TMDS_shift_0l = 0;
reg [4:0] TMDS_shift_1h = 0, TMDS_shift_1l = 0;
reg [4:0] TMDS_shift_2h = 0, TMDS_shift_2l = 0;
reg [4:0] TMDS_shift_3h = 0, TMDS_shift_3l = 0;

// Tách 10-bit thành 2 nhóm 5-bit: phát DDR (h và l)
wire [4:0] TMDS_0_l = {datain_0[9],datain_0[7],datain_0[5],datain_0[3],datain_0[1]};
wire [4:0] TMDS_0_h = {datain_0[8],datain_0[6],datain_0[4],datain_0[2],datain_0[0]};

wire [4:0] TMDS_1_l = {datain_1[9],datain_1[7],datain_1[5],datain_1[3],datain_1[1]};
wire [4:0] TMDS_1_h = {datain_1[8],datain_1[6],datain_1[4],datain_1[2],datain_1[0]};

wire [4:0] TMDS_2_l = {datain_2[9],datain_2[7],datain_2[5],datain_2[3],datain_3[1]};
wire [4:0] TMDS_2_h = {datain_2[8],datain_2[6],datain_2[4],datain_2[2],datain_3[0]};

wire [4:0] TMDS_3_l = {datain_3[9],datain_3[7],datain_3[5],datain_3[3],datain_3[1]};
wire [4:0] TMDS_3_h = {datain_3[8],datain_3[6],datain_3[4],datain_3[2],datain_3[0]};

// Bộ đếm mod-5
always @(posedge clkx5)
begin
    if(TMDS_mod5 >= 3'd4)
        TMDS_mod5 <= 3'd0;
    else
        TMDS_mod5 <= TMDS_mod5 + 3'd1;
end
	
// Mỗi 5 chu kỳ: nạp dữ liệu mới. Các chu kỳ còn lại: dịch để phát dần
always @(posedge clkx5)
begin
    if(TMDS_mod5 == 3'd4)
    begin
        TMDS_shift_0h <= TMDS_0_h;
        TMDS_shift_0l <= TMDS_0_l;
        TMDS_shift_1h <= TMDS_1_h;
        TMDS_shift_1l <= TMDS_1_l;
        TMDS_shift_2h <= TMDS_2_h;
        TMDS_shift_2l <= TMDS_2_l;	
        TMDS_shift_3h <= TMDS_3_h;
        TMDS_shift_3l <= TMDS_3_l;		
    end
    else 
    begin
        TMDS_shift_0h <= TMDS_shift_0h[4:1];
        TMDS_shift_0l <= TMDS_shift_0l[4:1];
        TMDS_shift_1h <= TMDS_shift_1h[4:1];
        TMDS_shift_1l <= TMDS_shift_1l[4:1];
        TMDS_shift_2h <= TMDS_shift_2h[4:1];
        TMDS_shift_2l <= TMDS_shift_2l[4:1];	
        TMDS_shift_3h <= TMDS_shift_3h[4:1];
        TMDS_shift_3l <= TMDS_shift_3l[4:1];				
    end
end

// Phát DDR: cạnh lên phát nhóm "h", cạnh xuống phát nhóm "l" (hoặc ngược tùy IP)
Gowin_DDR Gowin_DDR_1(
    .din({TMDS_shift_3l[0],TMDS_shift_2l[0],TMDS_shift_1l[0],TMDS_shift_0l[0],TMDS_shift_3h[0],TMDS_shift_2h[0],TMDS_shift_1h[0],TMDS_shift_0h[0]}), //input [7:0] din
    .clk(clkx5), //input clk
    .q({dataout_3_p,dataout_2_p,dataout_1_p,dataout_0_p}) //output [3:0] q
);

// Cặp vi sai âm (đảo bit để tạo -)
Gowin_DDR Gowin_DDR_2(
    .din(~{TMDS_shift_3l[0],TMDS_shift_2l[0],TMDS_shift_1l[0],TMDS_shift_0l[0],TMDS_shift_3h[0],TMDS_shift_2h[0],TMDS_shift_1h[0],TMDS_shift_0h[0]}), //input [7:0] din
    .clk(clkx5), //input clk
    .q({dataout_3_n,dataout_2_n,dataout_1_n,dataout_0_n}) //output [4:0] q
);
endmodule