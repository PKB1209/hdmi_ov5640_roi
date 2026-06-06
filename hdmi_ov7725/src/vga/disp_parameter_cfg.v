/*--------Cấu hình phần cứng cho driver hiển thị--------*/
/*
Khi sử dụng, chỉ cần chọn (enable) một vài tham số đã định nghĩa sẵn tùy theo nhu cầu.

- MODE_RGB888 và MODE_RGB565: chọn 1 trong 2 để quyết định chế độ màu 24-bit hay 16-bit.
  Với các thiết bị hiển thị thường dùng:
    + Màn hình TFT 4.3": dùng RGB565 (16-bit)
    + Màn hình TFT 5":   dùng RGB565 (16-bit)
    + Module GM7123:     dùng RGB888 (24-bit)

- Resolution_xxxx: chọn độ phân giải hiển thị.
  Ví dụ:
    + TFT 4.3": Resolution_480x272
    + TFT 5":   Resolution_800x480

- Một số độ phân giải VGA/HDMI phổ biến:
    Resolution_640x480
    Resolution_800x600
    Resolution_1024x768
    Resolution_1280x720
    Resolution_1920x1080
*/
`define HW_VGA

// Tùy chế độ màu đang dùng, bật 1 cái và comment cái còn lại
`define MODE_RGB888
//`define MODE_RGB565

// Tùy độ phân giải đang dùng, bật 1 cái và comment các cái còn lại
`ifdef HW_TFT43     // Dùng màn hình TFT 4.3" độ phân giải 480x272
	`define Resolution_480x272 1	// Pixel clock ~9MHz
	
`elsif HW_TFT50	    // Dùng màn hình TFT 5" độ phân giải 800x480
	`define Resolution_800x480 1	// Pixel clock ~33MHz
	
`elsif HW_VGA		// Dùng màn hình VGA/HDMI (mặc định 640x480, có thể chọn độ phân giải khác)
	//`define Resolution_640x480 1	    // Pixel clock ~25.175MHz
	//`define Resolution_800x480 1	    // Pixel clock ~33MHz
	//`define Resolution_800x600 1	    // Pixel clock ~40MHz
	//`define Resolution_1024x600 1     // Pixel clock ~51MHz
	//`define Resolution_1024x768 1	    // Pixel clock ~65MHz
	`define Resolution_1280x720 1	    // Pixel clock ~74.25MHz
	//`define Resolution_1920x1080 1	// Pixel clock ~148.5MHz
`endif

// Định nghĩa số bit cho mỗi kênh màu theo chế độ màu
`ifdef MODE_RGB888
	`define Red_Bits 8
	`define Green_Bits 8
	`define Blue_Bits 8
	
`elsif MODE_RGB565
	`define Red_Bits 5
	`define Green_Bits 6
	`define Blue_Bits 5
`endif

// Định nghĩa tham số timing cho từng độ phân giải (Total/Sync/FrontPorch/BackPorch/Border)
`ifdef Resolution_480x272
	`define H_Total_Time  12'd525
	`define H_Right_Border  12'd0
	`define H_Front_Porch  12'd2
	`define H_Sync_Time  12'd41
	`define H_Back_Porch  12'd2
	`define H_Left_Border  12'd0

	`define V_Total_Time  12'd286
	`define V_Bottom_Border  12'd0
	`define V_Front_Porch  12'd2
	`define V_Sync_Time  12'd10
	`define V_Back_Porch  12'd2
	`define V_Top_Border  12'd0
	
`elsif Resolution_640x480
	`define H_Total_Time  12'd800
	`define H_Right_Border  12'd8
	`define H_Front_Porch  12'd8
	`define H_Sync_Time  12'd96
	`define H_Back_Porch  12'd40
	`define H_Left_Border  12'd8

	`define V_Total_Time  12'd525
	`define V_Bottom_Border  12'd8
	`define V_Front_Porch  12'd2
	`define V_Sync_Time  12'd2
	`define V_Back_Porch  12'd25
	`define V_Top_Border  12'd8

`elsif Resolution_800x480
	`define H_Total_Time 12'd1056
	`define H_Right_Border 12'd0
	`define H_Front_Porch 12'd40
	`define H_Sync_Time 12'd128
	`define H_Back_Porch 12'd88
	`define H_Left_Border 12'd0

	`define V_Total_Time 12'd525
	`define V_Bottom_Border 12'd8
	`define V_Front_Porch 12'd2
	`define V_Sync_Time 12'd2
	`define V_Back_Porch 12'd25
	`define V_Top_Border 12'd8

`elsif Resolution_800x600
	`define H_Total_Time 12'd1056
	`define H_Right_Border 12'd0
	`define H_Front_Porch 12'd40
	`define H_Sync_Time 12'd128
	`define H_Back_Porch 12'd88
	`define H_Left_Border 12'd0

	`define V_Total_Time 12'd628
	`define V_Bottom_Border 12'd0
	`define V_Front_Porch 12'd1
	`define V_Sync_Time 12'd4
	`define V_Back_Porch 12'd23
	`define V_Top_Border 12'd0

`elsif Resolution_1024x600
	`define H_Total_Time 12'd1344
	`define H_Right_Border 12'd0
	`define H_Front_Porch 12'd24
	`define H_Sync_Time 12'd136
	`define H_Back_Porch 12'd160
	`define H_Left_Border 12'd0

	`define V_Total_Time 12'd628
	`define V_Bottom_Border 12'd0
	`define V_Front_Porch 12'd1
	`define V_Sync_Time 12'd4
	`define V_Back_Porch 12'd23
	`define V_Top_Border 12'd0

`elsif Resolution_1024x768
	`define H_Total_Time 12'd1344
	`define H_Right_Border 12'd0
	`define H_Front_Porch 12'd24
	`define H_Sync_Time 12'd136
	`define H_Back_Porch 12'd160
	`define H_Left_Border 12'd0

	`define V_Total_Time 12'd806
	`define V_Bottom_Border 12'd0
	`define V_Front_Porch 12'd3
	`define V_Sync_Time 12'd6
	`define V_Back_Porch 12'd29
	`define V_Top_Border 12'd0

`elsif Resolution_1280x720
	`define H_Total_Time 12'd1650
	`define H_Right_Border 12'd0
	`define H_Front_Porch 12'd110
	`define H_Sync_Time 12'd40
	`define H_Back_Porch 12'd220
	`define H_Left_Border 12'd0

	`define V_Total_Time 12'd750
	`define V_Bottom_Border 12'd0
	`define V_Front_Porch 12'd5
	`define V_Sync_Time 12'd5
	`define V_Back_Porch 12'd20
	`define V_Top_Border 12'd0
	
`elsif Resolution_1920x1080
	`define H_Total_Time 12'd2200
	`define H_Right_Border 12'd0
	`define H_Front_Porch 12'd88
	`define H_Sync_Time 12'd44
	`define H_Back_Porch 12'd148
	`define H_Left_Border 12'd0

	`define V_Total_Time 12'd1125
	`define V_Bottom_Border 12'd0
	`define V_Front_Porch 12'd4
	`define V_Sync_Time 12'd5
	`define V_Back_Porch 12'd36
	`define V_Top_Border 12'd0	
	
`endif