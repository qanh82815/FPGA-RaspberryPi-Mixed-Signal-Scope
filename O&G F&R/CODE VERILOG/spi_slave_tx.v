module spi_slave_tx (
    input  wire        clk, reset_n,
    input  wire [11:0] buffer_data,
    output reg         next_word,   
    output reg         frame_done,  
    input  wire        spi_cs_n_rpi,
    input  wire        spi_sck_rpi,
    output reg         spi_miso_rpi
);
    // Sync
    reg [1:0] cs_sync, sck_sync;
    always @(posedge clk) begin
        cs_sync  <= {cs_sync[0], spi_cs_n_rpi};
        sck_sync <= {sck_sync[0], spi_sck_rpi};
    end
    
    wire cs_active = !cs_sync[1]; 
    wire sck_fall  = (sck_sync == 2'b10); 
    wire cs_rise   = (cs_sync == 2'b01); // RPi nhả CS -> Swap

    reg [15:0] shift_reg;
    reg [3:0]  bit_cnt;

    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            shift_reg <= 0; spi_miso_rpi <= 0; bit_cnt <= 0; 
            next_word <= 0; frame_done <= 0;
        end else begin
            next_word <= 0; 
            frame_done <= 0;

            if (cs_rise) frame_done <= 1; // Báo hiệu xong frame

            if (!cs_active) begin
                shift_reg <= {4'b0000, buffer_data};
                spi_miso_rpi <= 1'b0;
                bit_cnt <= 0;
            end else begin
                if (sck_fall) begin
                    if (bit_cnt == 15) begin
                        next_word <= 1; // Lấy mẫu kế tiếp
                        shift_reg <= {4'b0000, buffer_data}; 
                        spi_miso_rpi <= 1'b0;
                        bit_cnt <= 0;
                    end else begin
                        spi_miso_rpi <= shift_reg[14]; 
                        shift_reg <= {shift_reg[14:0], 1'b0};
                        bit_cnt <= bit_cnt + 1;
                    end
                end
            end
        end
    end
endmodule