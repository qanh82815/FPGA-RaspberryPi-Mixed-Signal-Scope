module ping_pong_buffer #(
    parameter WIDTH = 12,
    parameter DEPTH = 4096
)(
    input  wire clk, reset_n,
    input  wire wr_en,
    input  wire [WIDTH-1:0] data_in,
    input  wire frame_done,    // Báo hiệu RPi đã đọc xong -> Swap & Reset Read Ptr
    input  wire next_word_en,  // Tăng con trỏ đọc
    output reg [WIDTH-1:0] data_out
);

    reg [WIDTH-1:0] bank0 [0:DEPTH-1];
    reg [WIDTH-1:0] bank1 [0:DEPTH-1];

    reg active_bank; // 0: Ghi B0 / Đọc B1
    reg [11:0] wr_ptr;
    reg [11:0] rd_ptr;
    
    reg [11:0] limit_bank0; // Giới hạn mẫu thực tế
    reg [11:0] limit_bank1;

    // Logic Ghi (Inferred RAM)
    always @(posedge clk) begin
        if (wr_en) begin
            if (active_bank == 0) bank0[wr_ptr] <= data_in;
            else                  bank1[wr_ptr] <= data_in;
        end
    end

    // Logic Điều khiển
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            active_bank <= 0; wr_ptr <= 0; rd_ptr <= 0;
            limit_bank0 <= 0; limit_bank1 <= 0;
        end else begin
            // Ghi từ ADC
            if (wr_en) begin
                if (wr_ptr < DEPTH-1) wr_ptr <= wr_ptr + 1;
            end

            // Xử lý Swap (Khi RPi ngắt CS)
            if (frame_done) begin
                if (active_bank == 0) limit_bank0 <= wr_ptr;
                else                  limit_bank1 <= wr_ptr;
                
                active_bank <= ~active_bank; // Đảo chiều
                wr_ptr <= 0; // Reset ghi
                rd_ptr <= 0; // Reset đọc
            end 
            // Đọc từ RPi
            else if (next_word_en) begin
                rd_ptr <= rd_ptr + 1;
            end
        end
    end

    // Logic Đọc Output
    reg [11:0] read_limit;
    always @(*) read_limit = (active_bank == 0) ? limit_bank1 : limit_bank0;

    always @(posedge clk) begin
        if (rd_ptr < read_limit) begin
            if (active_bank == 0) data_out <= bank1[rd_ptr];
            else                  data_out <= bank0[rd_ptr];
        end else begin
            data_out <= 12'd0; // Hết dữ liệu thì trả về 0
        end
    end
endmodule