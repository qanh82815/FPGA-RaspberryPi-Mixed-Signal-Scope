/*
 * Module SPI Master (16-bit) cho MCP4921
 * SPI_CLK_DIV: Clock hệ thống chia cho bao nhiêu để ra SPI SCK
 * (Ví dụ: 50MHz / 8 = 6.25MHz SCK)
 */
module spi_master_mcp4921 #(
    parameter SPI_CLK_DIV = 8 
)(
    input  wire        clk,
    input  wire        reset_n,
    
    // Điều khiển
    input  wire        start_transfer,
    input  wire [15:0] data_in,
    output reg         transfer_busy,
    
    // Chân SPI
    output reg         spi_cs_n,
    output reg         spi_sck,
    output reg         spi_sdi
);

    localparam IDLE  = 2'b00;
    localparam START = 2'b01;
    localparam SHIFT = 2'b10;
    localparam STOP  = 2'b11;
    
    reg [1:0] state;
    
    reg [15:0] data_reg; // Thanh ghi đệm dữ liệu
    reg [4:0]  bit_count; // Đếm 16 bit (0-15)
    reg [$clog2(SPI_CLK_DIV)-1:0] clk_div_count;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            state <= IDLE;
            transfer_busy <= 1'b0;
            spi_cs_n <= 1'b1; // CS mức cao khi rảnh
            spi_sck  <= 1'b0; // SCK mức thấp khi rảnh
            spi_sdi  <= 1'b0;
            bit_count <= 0;
            clk_div_count <= 0;
            data_reg <= 0;
        end else begin
            case (state)
                IDLE: begin
                    spi_cs_n <= 1'b1;
                    spi_sck  <= 1'b0;
                    transfer_busy <= 1'b0;
                    bit_count <= 0;
                    clk_div_count <= 0;
                    
                    if (start_transfer) begin
                        data_reg <= data_in; // Nạp dữ liệu
                        transfer_busy <= 1'b1;
                        state <= START;
                    end
                end
                
                START: begin
                    spi_cs_n <= 0; // Kéo CS xuống thấp
                    state <= SHIFT;
                end
                
                SHIFT: begin
                    // Bộ chia clock SPI
                    if (clk_div_count == SPI_CLK_DIV - 1) begin
                        clk_div_count <= 0;
                        // Hết 1 chu kỳ SCK, tăng bit_count
                        if (bit_count == 15) begin
                            state <= STOP; // Gửi xong 16 bit
                        end else begin
                            bit_count <= bit_count + 1;
                        end
                    end else begin
                        clk_div_count <= clk_div_count + 1;
                    end
                    
                    // Tạo SCK
                    if (clk_div_count == (SPI_CLK_DIV / 2) - 1) begin
                        spi_sck <= 1'b1; // Cạnh lên ở giữa chu kỳ
                    end else if (clk_div_count == SPI_CLK_DIV - 1) begin
                        spi_sck <= 1'b0; // Cạnh xuống
                    end
                    
                    // Xuất dữ liệu (trước cạnh lên của SCK)
                    if (clk_div_count == 0) begin
                        spi_sdi <= data_reg[15 - bit_count];
                    end
                end
                
                STOP: begin
                    spi_cs_n <= 1'b1; // Kéo CS lên cao
                    spi_sck  <= 1'b0;
                    state <= IDLE;
                    transfer_busy <= 1'b0; // Báo hiệu gửi xong
                end
            endcase
        end
    end
    
endmodule