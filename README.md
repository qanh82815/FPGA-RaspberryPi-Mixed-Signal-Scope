# Mixed-Signal Oscilloscope & Waveform Generator (FPGA + Raspberry Pi)

## 1. Project Overview
This project implements a fully functional digital oscilloscope and waveform generator using **Altera Cyclone II FPGA** (for high-speed signal processing) and **Raspberry Pi Zero W** (for GUI and control).

**Key Features:**
*   **Sampling Rate:** 50 kS/s (Limited by SPI, optimizable).
*   **Architecture:** Ping-Pong Buffer mechanism to handle Clock Domain Crossing (CDC) and prevent data tearing.
*   **Protocols:** SPI (Master/Slave), UART.
*   **Software:** Python-based GUI on Linux (Raspberry Pi).

## 2. System Architecture
![block_diagram](https://github.com/user-attachments/assets/c13341e3-4e24-49e8-8aa3-678c821574cc)
## 3. Key Technical Modules
### FPGA (Verilog)
*   **Ping-Pong Buffer:** Synchronizes data between ADC (continuous write) and RPi (burst read). Logic handles bank switching seamlessly
*   **DDS Core:** Generates Sine, Square, Triangle waves using 32-bit Phase Accumulator and LUT 

### Raspberry Pi (Python)
*   **Multithreading:** Separates SPI data acquisition thread from UI rendering thread to ensure real-time performance 

## 4. Results
![WAVE_](https://github.com/user-attachments/assets/6031c9f2-84f8-4455-a968-bf6e74e6c8d8)
![hardware_setup](https://github.com/user-attachments/assets/50914535-03ba-43eb-bb0f-f4f0619fab33)

## 5. Future Improvements
*   Replace SPI with Parallel Interface or AMBA bus for higher bandwidth.
*   Implement UVM testbench for rigorous verification.
