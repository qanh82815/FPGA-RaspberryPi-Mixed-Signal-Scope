/* * Module ADC: Cấu hình Max Speed cho 3.3V 
 * 50MHz / 32 = 1.5625 MHz SCK
 */
module spi_master_mcp3202 #(
    parameter SPI_CLK_DIV = 32 
)(
    input  wire clk, reset_n, start_read,
    output reg [11:0] data_out,
    output reg transfer_busy,
    output reg spi_cs_n_adc, spi_sck_adc, spi_mosi_adc,
    input  wire spi_miso_adc
);
    localparam IDLE=0, START=1, SHIFT=2, STOP=3;
    reg [1:0] state; reg [23:0] tx_reg, rx_reg;
    reg [4:0] bit_count; reg [7:0] clk_cnt;

    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin state<=IDLE; spi_cs_n_adc<=1; end
        else case(state)
            IDLE: begin
                spi_cs_n_adc<=1; spi_sck_adc<=0; transfer_busy<=0;
                if(start_read) begin 
                    tx_reg<=24'h01A000; // Single-Ended CH0
                    transfer_busy<=1; state<=START; 
                end
            end
            START: begin spi_cs_n_adc<=0; bit_count<=0; clk_cnt<=0; state<=SHIFT; end
            SHIFT: begin
                if(clk_cnt==(SPI_CLK_DIV/2)-1) begin spi_sck_adc<=1; rx_reg[23-bit_count]<=spi_miso_adc; end
                else if(clk_cnt==SPI_CLK_DIV-1) spi_sck_adc<=0;
                
                if(clk_cnt==0) spi_mosi_adc<=tx_reg[23-bit_count];
                
                if(clk_cnt==SPI_CLK_DIV-1) begin
                    clk_cnt<=0;
                    if(bit_count==23) state<=STOP; else bit_count<=bit_count+1;
                end else clk_cnt<=clk_cnt+1;
            end
            STOP: begin
                spi_cs_n_adc<=1; transfer_busy<=0; 
                data_out<=rx_reg[11:0]; state<=IDLE;
            end
        endcase
    end
endmodule