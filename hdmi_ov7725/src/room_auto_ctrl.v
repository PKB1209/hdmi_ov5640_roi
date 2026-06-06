module room_auto_ctrl #(
    parameter [15:0] FAN_OFF_DELAY_FRAMES   = 16'd300,  // quạt tắt sau ~5s (120/60)
    parameter [15:0] LIGHT_OFF_DELAY_FRAMES = 16'd600,  // đèn tắt sau ~10s (600/60)
    parameter [3:0]  ON_DEBOUNCE_FRAMES     = 4'd4      // cần roi_present ổn định N frame mới bật
)(
    input  wire       clk,
    input  wire       rst_n,
    input  wire       frame_begin,
    input  wire [3:0] roi_present,     // bit0..3 theo mapping bạn đưa vào
    output reg  [3:0] light_on,
    output reg  [3:0] fan_on
);

reg [3:0]  on_cnt [0:3];          // đếm số frame liên tục có người
reg [15:0] off_cnt[0:3];          // đếm số frame liên tục không có người
integer i;

always @(posedge clk or negedge rst_n) 
begin
    if(!rst_n) 
    begin
        light_on <= 4'b0000;
        fan_on   <= 4'b0000;
        for(i=0;i<4;i=i+1) 
        begin
            on_cnt[i]  <= 4'd0;
            off_cnt[i] <= 16'd0;
        end
    end else if(frame_begin) 
    begin
        for(i=0;i<4;i=i+1) 
        begin
            if(roi_present[i]) 
            begin
                // Có người: reset off timer, debounce trước khi bật
                off_cnt[i] <= 16'd0;

                if(on_cnt[i] < ON_DEBOUNCE_FRAMES)
                    on_cnt[i] <= on_cnt[i] + 4'd1;

                if(on_cnt[i] >= (ON_DEBOUNCE_FRAMES-1)) 
                begin
                    light_on[i] <= 1'b1;
                    fan_on[i]   <= 1'b1;
                end
            end 
            else 
            begin
                // Không có người: reset on counter, bắt đầu off timer
                on_cnt[i] <= 4'd0;

                if(light_on[i] || fan_on[i]) 
                begin
                    if(off_cnt[i] != 16'hFFFF)
                        off_cnt[i] <= off_cnt[i] + 16'd1;

                    // Quạt tắt trước
                    if(off_cnt[i] >= FAN_OFF_DELAY_FRAMES)
                        fan_on[i] <= 1'b0;

                    // Đèn tắt sau
                    if(off_cnt[i] >= LIGHT_OFF_DELAY_FRAMES) 
                    begin
                        light_on[i] <= 1'b0;
                        // (tuỳ chọn) reset off_cnt để tránh overflow
                        // off_cnt[i] <= 16'd0;
                    end
                end 
                else 
                begin
                    off_cnt[i] <= 16'd0;
                end
            end
        end
    end
end
endmodule