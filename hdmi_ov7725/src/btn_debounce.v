//============================================================
//  Debounce nút nhấn + tạo xung 1 clock khi NHẤN
//  - Input:  btn_n  : nút nhấn ACTIVE-LOW (nhấn = 0, thả = 1)
//  - Outputs:
//       btn_level : mức đã khử dội, ACTIVE-HIGH (nhấn ổn định = 1)
//       btn_pulse : xung 1 clock khi vừa nhấn (từ 0 -> 1)
//============================================================
module btn_debounce #(
    parameter CNT_WIDTH = 20
)(
    input  wire clk,
    input  wire rst_n,
    input  wire btn_n,       // raw button, active-low

    output wire btn_level,   // debounced level, active-high
    output wire btn_pulse    // one-clock pulse on press
);

    // Đồng bộ nút về domain clk
    reg sync0, sync1;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync0 <= 1'b1;   // mặc định thả nút
            sync1 <= 1'b1;
        end else begin
            sync0 <= btn_n;
            sync1 <= sync0;
        end
    end

    // Chuyển sang active-high: nhấn = 1, thả = 0
    wire btn_raw = ~sync1;

    // Debounce bằng counter
    reg [CNT_WIDTH-1:0] cnt;
    reg                 state;     // mức đã khử dội (active-high)
    reg                 state_d;   // mức trước đó để tạo pulse

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt     <= {CNT_WIDTH{1'b0}};
            state   <= 1'b0;
            state_d <= 1'b0;
        end else begin
            // Nếu input giống với state hiện tại -> reset counter
            if (btn_raw == state) begin
                cnt <= {CNT_WIDTH{1'b0}};
            end else begin
                // Input khác state -> đếm xem có giữ đủ lâu không
                cnt <= cnt + 1'b1;
                // Khi counter tràn -> chấp nhận giá trị mới
                if (&cnt) begin
                    state <= btn_raw;
                    cnt   <= {CNT_WIDTH{1'b0}};
                end
            end

            // Lưu lại state để tạo pulse
            state_d <= state;
        end
    end

    assign btn_level = state;
    assign btn_pulse = state & ~state_d;  // xung 1 clock khi 0 -> 1 (nhấn)

endmodule
