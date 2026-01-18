import spidev
import pygame
import sys
import time
import threading
import serial
import numpy as np
from gpiozero import RotaryEncoder, Button
# ==========================================
# 1. CẤU HÌNH & HẰNG SỐ
# ==========================================
SCREEN_WIDTH = 800
SCREEN_HEIGHT = 480
V_REF = 3.3
SOFTWARE_GAIN = 1.0
FPGA_SAMPLE_RATE = 50000.0
# GPIO PIN
PIN_E1_A, PIN_E1_B, PIN_E1_SW = 22, 27, 17 # Encoder 1
PIN_E2_A, PIN_E2_B, PIN_E2_SW = 24, 25, 23 # Encoder 2
SERIAL_PORT = '/dev/ttyS0'
SPI_SPEED = 8000000
VOLT_SCALES = [0.1, 0.2, 0.5, 1.0, 2.0]
COLOR_BG = (10, 10, 10)
COLOR_GRID = (40, 40, 40)
COLOR_WAVE = (0, 255, 128)
COLOR_TEXT = (220, 220, 220)
COLOR_INFO_BG = (0, 0, 0, 180)
# ==========================================
# 2. STATE MANAGER
# ==========================================
class ScopeState:
def __init__(self):
self.v_idx = 2
# SAMPLES_IN_VIEW: Quyết định ta nhìn thấy bao nhiêu dữ liệu 1 lúc
# - Muốn nhìn 22kHz: Cần khoảng 50 mẫu (Zoom In)
# - Muốn nhìn 1Hz: Cần khoảng 100.000 mẫu (Zoom Out)
self.samples_in_view = 1000.0
self.running = True
self.paused = False
self.clean_view = False
# TĂNG BUFFER LÊN 200K (4 giây dữ liệu) để chứa đủ sóng 1Hz
self.buffer_size = 200000
self.raw_buffer = np.zeros(self.buffer_size, dtype=np.float32)
self.write_idx = 0
self.freq_meas = 0.0
self.freq_set = "100"
self.input_str = ""
self.show_box = False
self.lock = threading.Lock()
state = ScopeState()
# ==========================================
# 3. XỬ LÝ SỐ HỌC (NUMPY)
# ==========================================
def calculate_frequency(data_chunk):
# Lấy tối đa 50k mẫu để tính tần số cho nhanh
limit = min(len(data_chunk), 50000)
if limit < 100: return 0.0
data = data_chunk[-limit:]
avg = np.mean(data)
# Zero Crossing Detection
zero_crossings = np.where(np.diff(np.sign(data - avg)) > 0)[0]
if len(zero_crossings) < 2: return 0.0
num_samples = zero_crossings[-1] - zero_crossings[0]
num_cycles = len(zero_crossings) - 1
if num_samples == 0: return 0.0
return (num_cycles / num_samples) * FPGA_SAMPLE_RATE
# ==========================================
# 4. SPI THREAD (BACKGROUND)
# ==========================================
def spi_thread_rolling():
try:
spi = spidev.SpiDev()
spi.open(0, 0)
spi.max_speed_hz = SPI_SPEED
spi.mode = 0
CHUNK_SIZE = 4096
print("[SYSTEM] SPI Started. Buffer: 200k samples (4s history)")
last_calc = time.time()
while state.running:
if state.paused:
time.sleep(0.05)
continue
try:
raw = spi.xfer2([0x00]*CHUNK_SIZE)
except:
continue
# Xử lý nhanh
arr_raw = np.array(raw, dtype=np.uint8)
val_12bit = ((arr_raw[0::2] & 0x0F).astype(np.uint16) << 8) | arr_raw[1::2].astype(np.uint16)
volt_chunk = (val_12bit / 4095.0) * V_REF * SOFTWARE_GAIN
count = len(volt_chunk)
with state.lock:
end_idx = state.write_idx + count
if end_idx <= state.buffer_size:
state.raw_buffer[state.write_idx:end_idx] = volt_chunk
else:
part1 = state.buffer_size - state.write_idx
state.raw_buffer[state.write_idx:] = volt_chunk[:part1]
state.raw_buffer[:(count - part1)] = volt_chunk[part1:]
state.write_idx = (state.write_idx + count) % state.buffer_size
# Tính tần số mỗi 0.5s
if time.time() - last_calc > 0.5:
if state.write_idx >= 50000:
view = state.raw_buffer[state.write_idx-50000:state.write_idx]
else:
view = state.raw_buffer[:state.write_idx]
state.freq_meas = calculate_frequency(view)
last_calc = time.time()
time.sleep(0.001)
except Exception as e: print(f"SPI Error: {e}")
finally:
try: spi.close()
except: pass
# ==========================================
# 5. INPUT CONTROLS (ZOOM LOGIC CẢI TIẾN)
# ==========================================
def uart_worker():
try: ser = serial.Serial(SERIAL_PORT, 9600, timeout=0.1)
except: return
while state.running:
try:
if ser.in_waiting:
c = ser.read().decode('utf-8','ignore')
if c.isdigit():
state.show_box = True
state.input_str = (state.input_str + c)[-5:]
elif c=='*': state.input_str=""; state.show_box=True
elif c=='#':
if state.input_str: state.freq_set=state.input_str
state.input_str=""; state.show_box=False
else: time.sleep(0.05)
except: pass
# --- ENCODER LOGIC ---
def e1_cw(): state.v_idx = min(len(VOLT_SCALES)-1, state.v_idx + 1)
def e1_ccw(): state.v_idx = max(0, state.v_idx - 1)
def e1_sw():
# RESET VIEW: Đưa về trạng thái trung bình
state.samples_in_view = 1000
state.v_idx = 2
state.clean_view = False
def e2_sw(): state.paused = not state.paused
# ZOOM THÔNG MINH (DYNAMIC STEP)
def e2_cw(): # Zoom Out (Nhìn nhiều hơn -> Xem 1Hz)
curr = state.samples_in_view
if curr < 1000: step = 50
elif curr < 10000: step = 500
else: step = 5000 # Bước nhảy lớn khi zoom xa
state.samples_in_view = min(190000, curr + step) # Max gần 200k
def e2_ccw(): # Zoom In (Nhìn ít hơn -> Xem 22kHz)
curr = state.samples_in_view
if curr > 10000: step = 5000
elif curr > 1000: step = 500
else: step = 10 # Bước nhảy nhỏ để tinh chỉnh
state.samples_in_view = max(20, curr - step) # Min 20 mẫu
# ==========================================
# 6. MAIN GUI
# ==========================================
def main():
# SETUP GPIO (Giữ biến để không bị Garbage Collection)
try:
btn_e1 = Button(PIN_E1_SW, pull_up=True, bounce_time=0.1)
btn_e1.when_pressed = e1_sw
btn_e2 = Button(PIN_E2_SW, pull_up=True, bounce_time=0.1)
btn_e2.when_pressed = e2_sw
enc_e1 = RotaryEncoder(PIN_E1_A, PIN_E1_B, wrap=False)
enc_e1.when_rotated_clockwise = e1_cw
enc_e1.when_rotated_counter_clockwise = e1_ccw
enc_e2 = RotaryEncoder(PIN_E2_A, PIN_E2_B, wrap=False)
enc_e2.when_rotated_clockwise = e2_cw
enc_e2.when_rotated_counter_clockwise = e2_ccw
except Exception as e: print(f"GPIO Error: {e}")
pygame.init()
pygame.mouse.set_visible(False)
screen = pygame.display.set_mode((SCREEN_WIDTH, SCREEN_HEIGHT))
font = pygame.font.Font(None, 24)
font_lg = pygame.font.Font(None, 60)
clock = pygame.time.Clock()
t1 = threading.Thread(target=spi_thread_rolling, daemon=True)
t2 = threading.Thread(target=uart_worker, daemon=True)
t1.start(); t2.start()
print("--> SYSTEM READY: 1Hz - 22kHz Range Covered.")
while state.running:
for event in pygame.event.get():
if event.type == pygame.QUIT: state.running = False
screen.fill(COLOR_BG)
# Grid
if not state.clean_view:
for i in range(1, 10):
x = i * (SCREEN_WIDTH // 10)
pygame.draw.line(screen, COLOR_GRID, (x, 0), (x, SCREEN_HEIGHT))
for i in range(1, 8):
y = i * (SCREEN_HEIGHT // 8)
pygame.draw.line(screen, COLOR_GRID, (0, y), (SCREEN_WIDTH, y))
# --- DATA PROCESSING ---
with state.lock:
w_ptr = state.write_idx
n_samples = int(state.samples_in_view)
# Lấy dữ liệu an toàn từ buffer tròn
if w_ptr >= n_samples:
view = state.raw_buffer[w_ptr - n_samples : w_ptr]
else:
part1 = state.raw_buffer[w_ptr - n_samples:]
part2 = state.raw_buffer[:w_ptr]
view = np.concatenate((part1, part2))
curr_freq = state.freq_meas
curr_volt = view[-1] if len(view)>0 else 0
# --- RENDERING ENGINE ---
v_div = VOLT_SCALES[state.v_idx]
h_scale = 8.0 * v_div
if len(view) > 0:
y_raw = SCREEN_HEIGHT - (view / h_scale) * SCREEN_HEIGHT
y_raw = np.clip(y_raw, 0, SCREEN_HEIGHT).astype(int)
# CHẾ ĐỘ 1: STRETCH (Cho tần số cao > 10kHz)
# Khi số mẫu ít hơn chiều rộng màn hình, ta phải giãn ra
if n_samples < SCREEN_WIDTH:
x_stretch = np.linspace(0, SCREEN_WIDTH, n_samples)
points = np.column_stack((x_stretch, y_raw))
if len(points) > 1:
pygame.draw.lines(screen, COLOR_WAVE, False, points, 2)
# Vẽ điểm tròn để thấy rõ mẫu rời rạc (ZOH)
if n_samples < 80:
for p in points:
pygame.draw.circle(screen, (255, 255, 0), (int(p[0]), int(p[1])), 3)
# CHẾ ĐỘ 2: COMPRESS / ENVELOPE (Cho tần số thấp < 100Hz)
# Khi số mẫu nhiều hơn màn hình, dùng Polygon để tô đặc
else:
trim = len(y_raw) - (len(y_raw) % SCREEN_WIDTH)
y_trimmed = y_raw[:trim]
reshaped = y_trimmed.reshape(SCREEN_WIDTH, -1)
y_mins = np.min(reshaped, axis=1)
y_maxs = np.max(reshaped, axis=1)
x_coords = np.arange(SCREEN_WIDTH)
points_top = np.column_stack((x_coords, y_maxs))
points_bot = np.column_stack((x_coords[::-1], y_mins[::-1]))
poly = np.concatenate((points_top, points_bot))
pygame.draw.polygon(screen, COLOR_WAVE, poly)
pygame.draw.lines(screen, (100, 200, 150), False, points_top, 1)
# --- HUD ---
if not state.clean_view:
time_per_sample = 1.0 / FPGA_SAMPLE_RATE
total_time = n_samples * time_per_sample
div_time = total_time / 10.0
if div_time < 0.001: t_str = f"{div_time*1e6:.0f} us"
elif div_time < 1.0: t_str = f"{div_time*1000:.1f} ms"
else: t_str = f"{div_time:.2f} s"
# Background Box
hud_bg = pygame.Surface((240, 100), pygame.SRCALPHA)
hud_bg.fill(COLOR_INFO_BG)
screen.blit(hud_bg, (SCREEN_WIDTH-240, 0))
screen.blit(hud_bg, (0, 0))
# Left Info
screen.blit(font.render(f"Volt: {VOLT_SCALES[state.v_idx]} V/div", True, COLOR_TEXT), (10, 10))
screen.blit(font.render(f"Time: {t_str}/div", True, COLOR_TEXT), (10, 35))
screen.blit(font.render(f"View: {n_samples} pts", True, (255, 200, 0)), (10, 60))
# Right Info
try:
set_f = float(state.freq_set)
diff = abs(curr_freq - set_f)
c_meas = (0,255,0) if diff < set_f*0.1 else (255,100,100)
except: c_meas = (255,255,255)
screen.blit(font.render(f"Set: {state.freq_set} Hz", True, (0,255,255)), (SCREEN_WIDTH-220, 10))
screen.blit(font.render(f"Meas: {curr_freq:.1f} Hz", True, c_meas), (SCREEN_WIDTH-220, 35))
screen.blit(font.render(f"V(inst): {curr_volt:.2f} V", True, (0,255,0)), (SCREEN_WIDTH-220, 60))
if state.paused:
txt = font_lg.render("PAUSED", True, (255, 50, 50))
r = txt.get_rect(center=(SCREEN_WIDTH//2, SCREEN_HEIGHT//2))
pygame.draw.rect(screen, (0,0,0), r.inflate(20,10)); pygame.draw.rect(screen, (255,0,0), r.inflate(20,10), 2)
screen.blit(txt, r)
if state.show_box:
r = pygame.Rect(200,150,400,100)
pygame.draw.rect(screen,(0,50,150),r); pygame.draw.rect(screen,(255,255,255),r,2)
screen.blit(font.render("INPUT FREQ:",True,(200,200,200)),(220,160))
screen.blit(font_lg.render(state.input_str+"_",True,(255,255,0)),(220,190))
pygame.display.flip()
clock.tick(30)
state.running = False
pygame.quit(); sys.exit()
if __name__ == "__main__": main()