module sine_rom_256x12 (
    input  wire [7:0]  addr, 
    output wire [11:0] data
);
    reg [11:0] rom [0:255];
    initial begin
        $readmemh("sine_wave.mem", rom);
    end
    assign data = rom[addr];
endmodule