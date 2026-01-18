module sine_wave_gen #(
    parameter CLK_FREQ  = 50_000_000
)(
    input  wire        clk, reset_n, btn_in,
    input  wire [3:0]  row, output wire [2:0] col, output wire uart_tx_pin,
    output wire        spi_cs_n_dac, spi_sck_dac, spi_sdi_dac,
    output wire        spi_cs_n_adc, spi_sck_adc, spi_mosi_adc, input wire spi_miso_adc,
    input  wire        spi_cs_n_rpi, spi_sck_rpi, output wire spi_miso_rpi
);
    // 1. Keypad & UART
    wire [7:0] key_ascii; wire key_valid;
    keypad_scanner u_key (.clk(clk), .reset_n(reset_n), .row(row), .col(col), .key_ascii(key_ascii), .key_valid(key_valid));
    uart_tx u_uart (.clk(clk), .reset_n(reset_n), .send_trig(key_valid), .data(key_ascii), .tx(uart_tx_pin));

    // 2. DDS & Frequency
    reg [31:0] input_freq, active_freq;
    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin input_freq<=0; active_freq<=100; end
        else if(key_valid) begin
            if(key_ascii>="0" && key_ascii<="9") begin if(input_freq<20000) input_freq<=input_freq*10+(key_ascii-"0"); end
            else if(key_ascii=="*") input_freq<=0;
            else if(key_ascii=="#") begin if(input_freq>0) active_freq<=input_freq; input_freq<=0; end
        end
    end

    reg [31:0] phase;
    always @(posedge clk or negedge reset_n) if(!reset_n) phase<=0; else phase<=phase + (active_freq*86);
    
    wire btn_tick; reg [1:0] wave_sel;
    button_debouncer u_btn (.clk(clk), .reset_n(reset_n), .btn_in(btn_in), .tick(btn_tick));
    always @(posedge clk or negedge reset_n) if(!reset_n) wave_sel<=0; else if(btn_tick) wave_sel<=wave_sel+1;

    reg [11:0] data_dac; wire [11:0] data_sine;
    sine_rom_256x12 u_rom (.addr(phase[31:24]), .data(data_sine));
    always @(*) case(wave_sel)
        0: data_dac = data_sine;
        1: data_dac = (phase[31]==0) ? 12'hFFF : 0;
        2: data_dac = (phase[31]==0) ? phase[30:19] : ~phase[30:19];
        3: data_dac = phase[31:20];
    endcase

    // 3. Master Loop: 50 kS/s
    reg [11:0] loop_tmr; wire trig = (loop_tmr==1000); 
    always @(posedge clk) if(trig) loop_tmr<=0; else loop_tmr<=loop_tmr+1;
    
    reg [2:0] state; 
    reg start_dac, start_adc, pp_wr; 
    wire busy_dac, busy_adc; 
    wire [11:0] adc_raw, pp_data_out;
    wire next_word_sig, frame_done_sig;

    always @(posedge clk or negedge reset_n) begin
        if(!reset_n) begin state<=0; start_dac<=0; start_adc<=0; pp_wr<=0; end
        else begin
            start_dac<=0; start_adc<=0; pp_wr<=0;
            case(state)
                0: if(trig) begin start_dac<=1; state<=1; end 
                1: if(!busy_dac) state<=2;
                2: begin start_adc<=1; state<=3; end          
                3: if(!busy_adc) begin pp_wr <= 1; state <= 0; end
            endcase
        end
    end

    // --- MODULES ---
    spi_master_mcp4921 u_dac (.clk(clk), .reset_n(reset_n), .start_transfer(start_dac), .data_in({4'b0011, data_dac}), .transfer_busy(busy_dac), .spi_cs_n(spi_cs_n_dac), .spi_sck(spi_sck_dac), .spi_sdi(spi_sdi_dac));
    spi_master_mcp3202 u_adc (.clk(clk), .reset_n(reset_n), .start_read(start_adc), .data_out(adc_raw), .transfer_busy(busy_adc), .spi_cs_n_adc(spi_cs_n_adc), .spi_sck_adc(spi_sck_adc), .spi_mosi_adc(spi_mosi_adc), .spi_miso_adc(spi_miso_adc));
    
    // [FIX] Ping-Pong Buffer: Đã bỏ cổng spi_cs_active thừa
    ping_pong_buffer u_pp_buf (
        .clk(clk), .reset_n(reset_n),
        .wr_en(pp_wr), .data_in(adc_raw),
        .next_word_en(next_word_sig), 
        .frame_done(frame_done_sig),   // Dùng tín hiệu này để reset con trỏ đọc
        .data_out(pp_data_out)
    );

    spi_slave_tx u_rpi (
        .clk(clk), .reset_n(reset_n), 
        .buffer_data(pp_data_out), 
        .next_word(next_word_sig),
        .frame_done(frame_done_sig),
        .spi_cs_n_rpi(spi_cs_n_rpi), .spi_sck_rpi(spi_sck_rpi), .spi_miso_rpi(spi_miso_rpi)
    );
endmodule