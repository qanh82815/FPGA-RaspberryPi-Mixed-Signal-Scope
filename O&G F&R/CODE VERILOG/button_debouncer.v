/*
 * Module: button_debouncer
 * Mục đích: Lọc nhiễu tín hiệu cơ học từ nút nhấn
 * và tạo ra một xung đơn (single-cycle pulse) khi nút được nhấn.
 */
module button_debouncer #(
    parameter CLK_FREQ_HZ = 50_000_000, // Ví dụ: Clock 50MHz
    parameter DEBOUNCE_MS = 20          // Thời gian chống rung 20ms
)(
    input  wire clk,
    input  wire reset_n,
    input  wire btn_in,     // Tín hiệu thô từ nút nhấn (active-low)
    output wire tick        // Xung đơn, 1-cycle, active-high
);

    localparam COUNTER_MAX = (DEBOUNCE_MS * (CLK_FREQ_HZ / 1000)) - 1;
    
    reg [($clog2(COUNTER_MAX)+1):0] counter;
    reg btn_state;
    reg btn_prev;

    assign tick = (btn_state == 1'b0) && (btn_prev == 1'b1);

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            counter <= 0;
            btn_state <= 1'b1; // Giả sử nút không được nhấn
            btn_prev <= 1'b1;
        end else begin
            // Cập nhật trạng thái trước đó
            btn_prev <= btn_state;

            // FSM chống rung
            if (btn_in == btn_state) begin
                // Tín hiệu ổn định, reset bộ đếm
                counter <= 0;
            end else begin
                // Tín hiệu thay đổi, bắt đầu đếm
                if (counter == COUNTER_MAX) begin
                    // Đã hết thời gian, xác nhận trạng thái mới
                    btn_state <= ~btn_state;
                    counter <= 0;
                end else begin
                    counter <= counter + 1'b1;
                end
            end
        end
    end
endmodule