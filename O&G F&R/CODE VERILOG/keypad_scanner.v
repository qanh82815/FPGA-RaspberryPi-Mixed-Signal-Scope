/*
 * Module: keypad_scanner (FIXED STUCK & LAG)
 */
module keypad_scanner (
    input  wire       clk,
    input  wire       reset_n,
    input  wire [3:0] row,
    output reg  [2:0] col,
    output reg  [7:0] key_ascii,
    output reg        key_valid
);
    // Giảm Debounce xuống 20ms (1.000.000 cycles @ 50MHz) là đủ
    // Nếu vẫn lag, giảm xuống 500.000
    localparam SCAN_LIMIT = 50000;   // 1ms quét cột
    localparam DEBOUNCE   = 1000000; // 20ms chống rung
    
    reg [19:0] timer;
    reg [1:0]  col_idx;
    reg [2:0]  state;
    reg [3:0]  row_lock;

    localparam S_SCAN=0, S_DEBOUNCE=1, S_SEND=2, S_RELEASE=3;

    // Hàm map phím
    function [7:0] map_key;
        input [2:0] c; input [3:0] r;
        case ({c, r})
            7'b110_1110: map_key = "1"; 7'b110_1101: map_key = "4"; 7'b110_1011: map_key = "7"; 7'b110_0111: map_key = "*";
            7'b101_1110: map_key = "2"; 7'b101_1101: map_key = "5"; 7'b101_1011: map_key = "8"; 7'b101_0111: map_key = "0";
            7'b011_1110: map_key = "3"; 7'b011_1101: map_key = "6"; 7'b011_1011: map_key = "9"; 7'b011_0111: map_key = "#";
            default: map_key = 0;
        endcase
    endfunction

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= S_SCAN;
            col <= 3'b110; 
            key_valid <= 0; 
            col_idx <= 0;
            timer <= 0;
        end else begin
            key_valid <= 0; // Mặc định tắt xung
            
            case (state)
                // 1. Quét cột
                S_SCAN: begin
                    if (row != 4'b1111) begin // Phát hiện nhấn (Row xuống mức 0)
                        row_lock <= row;      // Lưu lại hàng nào được nhấn
                        timer <= 0;           // Reset bộ đếm
                        state <= S_DEBOUNCE;
                    end else begin
                        // Chuyển cột liên tục
                        if (timer < SCAN_LIMIT) timer <= timer + 1;
                        else begin
                            timer <= 0;
                            col_idx <= (col_idx == 2) ? 0 : col_idx + 1;
                            case (col_idx)
                                0: col <= 3'b110; 
                                1: col <= 3'b101; 
                                2: col <= 3'b011;
                            endcase
                        end
                    end
                end

                // 2. Chống rung (Debounce nhấn)
                S_DEBOUNCE: begin
                    if (timer < DEBOUNCE) timer <= timer + 1;
                    else begin
                        // Sau 20ms, nếu phím vẫn được giữ (row == row_lock) -> Hợp lệ
                        // Nếu nhiễu (row khác row_lock hoặc đã nhả) -> Quay lại quét
                        if (row == row_lock) state <= S_SEND;
                        else state <= S_SCAN;
                    end
                end

                // 3. Gửi dữ liệu
                S_SEND: begin
                    key_ascii <= map_key(col, row_lock);
                    if (map_key(col, row_lock) != 0) key_valid <= 1; // Kích hoạt 1 xung
                    
                    timer <= 0; // [QUAN TRỌNG] Reset timer để dùng cho pha nhả phím
                    state <= S_RELEASE;
                end

                // 4. Chờ nhả phím (Debounce nhả)
                S_RELEASE: begin
                    // Chỉ khi nào row quay về 1111 (nhả hoàn toàn) thì mới đếm giờ
                    if (row == 4'b1111) begin
                        if (timer < DEBOUNCE) timer <= timer + 1;
                        else begin
                            timer <= 0;
                            state <= S_SCAN; // Đã nhả thật sự -> Cho phép quét tiếp
                        end
                    end else begin
                        // Nếu vẫn còn nhấn hoặc nhiễu -> Reset bộ đếm, chờ tiếp
                        timer <= 0;
                    end
                end
            endcase
        end
    end
endmodule