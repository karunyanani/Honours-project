# Consolidated Verification Regression Report

**Project:** Secure Communication Gateway SoC  
**Student:** M Karunya Reddy (`1602-23-735-017`)  
**Simulator:** Icarus Verilog v12.0 (`iverilog -g2012 -Wall` / `vvp`) + RISC-V GNU GCC (`riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -Os`)  
**Overall Result:** **12 / 12 Testbenches Passed — 210 / 210 Assertions & Checks Passed (100% PASS, 0 FAIL)**

---

## 1. Automated RTL & SoC Regression (`./scripts/run_tests.sh`)

| # | Testbench | Target Module / Subsystem | Pass | Fail | Status |
|---|---|---|---:|---:|:---:|
| 1 | `tb/interconnect/tb_interconnect.sv` | 2x9 AXI4 Interconnect (`S0 > S1` arb, `DECERR`, 9 slaves, `WSTRB`) | 52 | 0 | **PASS** |
| 2 | `tb/cpu/tb_cpu_adapter.sv` | CPU AXI Adapter (`LSU > IFU`, 64-to-32 split, ID translation) | 23 | 0 | **PASS** |
| 3 | `tb/ip/tb_aes.sv` | Dual-Mode AES-128 Engine (FIPS-197 ECB KAT, CTR, `KEY_VALID`, WDT key retention) | 23 | 0 | **PASS** |
| 4 | `tb/ip/tb_dma.sv` | DMA Controller (Mode 0 `SPI->AES`, Mode 1 `AES->UART`, FIFO backpressure) | 19 | 0 | **PASS** |
| 5 | `tb/ip/tb_watchdog.sv` | Watchdog Timer (`DRAIN_CYCLES=8`, scoped reset pulses, `W1C` retention) | 25 | 0 | **PASS** |
| 6 | `tb/soc/tb_soc_top.sv` | Full SoC Top Integration (reset, DMEM, GPIO, AES, Timer, WDT, UART, DMA) | 20 | 0 | **PASS** |
| 7 | `tb/soc/tb_soc_firmware.sv` | Full SoC Preloaded C Pipeline (`main.c`: `SPI->DMA0->AES->DMA1->UART`) | 6 | 0 | **PASS** |
| | **Subtotal (`run_tests.sh`)** | **7 / 7 Core Suites** | **168** | **0** | **100% PASS** |

---

## 2. Peripheral VIP, External C & Dual-Domain Parallel Suites

| # | Testbench / Make Target | Target Module / Verification Focus | Pass | Fail | Status |
|---|---|---|---:|---:|:---:|
| 8 | `tb/ip/tb_i2c.sv` | Standalone I2C Master Controller (START, 7-bit addr, Read/Write ACK, STOP) | 5 | 0 | **PASS** |
| 9 | `tb/ip/tb_uart.sv` (`make sim_uart`) | Standalone UART VIP (8N1 TX, 16-byte FIFO backpressure, dynamic baud 4->8, `0x00`/`0xFF`) | 19 | 0 | **PASS** |
| 10 | `tb/soc/tb_uart_c_test.sv` (`make sim_uart_c`) | SoC External UART C Test (`uart_c_test.c`: `0x55,0xAA,0x00,0xFF,0x12,0x34` + ASCII) | 10 | 0 | **PASS** |
| 11 | `tb/soc/tb_basic_c_test.sv` (`make sim_basic_c`) | Basic RV32I C Suite (`basic_test.c`: 5/5 C sub-tests — ALU, `fib(10)=55`, DMEM, GPIO, Timer) | 3 | 0 | **PASS** |
| 12 | `tb/soc/tb_gpio_vip_c_poll.sv` (`make sim_gpio_vip_poll`) | External GPIO VIP `"735-017"` + Parallel CPU C Polling (`gpio_vip_poll_test.c`, 14 AXI polls, `0x600D0735`) | 5 | 0 | **PASS** |
| | **Subtotal (Extended Suites)** | **5 / 5 Peripheral, C & VIP Suites** | **42** | **0** | **100% PASS** |

---

## 3. Grand Regression Summary

- **Total Executed Testbenches:** `12`
- **Total Passing Checks:** `210`
- **Total Failures:** `0`
- **Key Waveform & Verification Artifacts:**
  - `docs/gpio_vip_c_poll_waveform.png` — Zoomed + full-timeline waveform of `u_gpio_if`, `u_axi_if`, `u_uart_if`, `u_clk_rst_if`, and `u_dut.u_gpio`
  - `tb/soc/gpio_vip_c_poll.gtkw` — Pre-configured GTKWave interface session for `build/tb_gpio_vip_c_poll.vcd`
  - `docs/VIVA_QA_AND_SLIDES.md` — 10-slide Honours defense outline and examiner Q&A guide
  - `docs/Project steps and specs.pdf` — Complete project methodology and hardware/software specifications PDF
