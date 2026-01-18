
module sync_fifo #(
    parameter WIDTH = 12,
    parameter DEPTH = 4096  
    input  wire clk, reset_n,
    input  wire wr_en,
    input  wire [WIDTH-1:0] data_in,
    input  wire rd_en,
    output reg [WIDTH-1:0] data_out,
    output wire full, empty
);
    // Khai báo RAM
    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [$clog2(DEPTH)-1:0] wr_ptr, rd_ptr;
    reg [$clog2(DEPTH):0] count;

    assign full  = (count == DEPTH);
    assign empty = (count == 0);

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            wr_ptr <= 0; rd_ptr <= 0; count <= 0; data_out <= 0;
        end else begin
            // Ghi (khi chưa đầy)
            if (wr_en && !full) begin
                mem[wr_ptr] <= data_in;
                wr_ptr <= wr_ptr + 1;
            end
            
            // Đọc (khi có dữ liệu)
            if (rd_en && !empty) begin
                data_out <= mem[rd_ptr];
                rd_ptr <= rd_ptr + 1;
            end
            
            // Cập nhật số lượng
            if (wr_en && !full && !(rd_en && !empty)) count <= count + 1;
            else if (rd_en && !empty && !(wr_en && !full)) count <= count - 1;
        end
    end
endmodule