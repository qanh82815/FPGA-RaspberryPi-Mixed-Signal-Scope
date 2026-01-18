module uart_tx (
    input wire clk,       // 50MHz
    input wire reset_n,
    input wire send_trig, // Xung kích hoạt gửi
    input wire [7:0] data,// Dữ liệu cần gửi (ASCII)
    output reg tx         // Chân truyền dữ liệu (Nối GPIO RPi)
);
    // Baudrate 9600: 50,000,000 / 9600 = 5208 ticks
    localparam CLK_PER_BIT = 5208;
    
    reg [12:0] clk_cnt;
    reg [3:0]  bit_idx;
    reg [9:0]  shifter; // Start(0) + 8 Data + Stop(1)
    reg        busy;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            tx <= 1; // Idle High
            busy <= 0;
            clk_cnt <= 0;
            bit_idx <= 0;
        end else if (send_trig && !busy) begin
            busy <= 1;
            // Gói tin UART: Start(0) - Data[0..7] - Stop(1)
            shifter <= {1'b1, data, 1'b0}; 
            clk_cnt <= 0;
            bit_idx <= 0;
        end else if (busy) begin
            if (clk_cnt < CLK_PER_BIT) begin
                clk_cnt <= clk_cnt + 1;
                tx <= shifter[0];
            end else begin
                clk_cnt <= 0;
                shifter <= shifter >> 1; // Dịch bit kế tiếp
                if (bit_idx == 9) begin
                    busy <= 0; // Xong 10 bit (Start + 8 Data + Stop)
                    tx <= 1;   // Trả về Idle
                end else begin
                    bit_idx <= bit_idx + 1;
                end
            end
        end
    end
endmodule