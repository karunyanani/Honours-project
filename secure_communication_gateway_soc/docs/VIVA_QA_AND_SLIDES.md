# Honours Project Viva Defense: Slide Deck & Examiner Q&A Guide

**Project Title:** Design and Verification of a RISC-V Based Secure Communication Gateway SoC with Hardware AES-128 Encryption and Watchdog-Based Scoped Fault Recovery  
**Student:** M Karunya Reddy  
**Roll Number:** `1602-23-735-017`  
**Institution:** Vasavi College of Engineering  
**Repository:** [https://github.com/karunyanani/Honours-project](https://github.com/karunyanani/Honours-project)

---

## PART A: 10-Slide Presentation Outline

### Slide 1: Title & Problem Statement
- **Title:** RISC-V Secure Communication Gateway SoC with Hardware AES-128 & Watchdog Scoped Recovery
- **Student:** M Karunya Reddy (`1602-23-735-017`), Vasavi College of Engineering
- **Core Problems Solved:**
  1. Software AES saturates embedded CPUs on continuous sensor streams.
  2. Conventional cold watchdogs wipe CPU state, SRAM, and session keys on peripheral stalls.
  3. Unconstrained DMA masters can overwrite boot memory or bypass security/watchdog registers.

### Slide 2: System Architecture (`soc_top.v`)
- **2 AXI4 Masters (S-Side):**
  - `S0`: CHIPS Alliance VeeR EL2 RISC-V Core via `veer_el2_wrapper.v` + `cpu_axi_adapter.v`
  - `S1`: Dual-Mode Autonomous DMA Controller (`dma.v`)
- **9 AXI4-Lite Slaves (M-Side via 2x9 `verilog-axi` Interconnect):**
  - `M0` IMEM (`64 KB`), `M1` DMEM (`64 KB`), `M2` UART (`256 B`), `M3` Timer (`256 B`), `M4` GPIO (`256 B`), `M5` AES-128 (`256 B`), `M6` DMA Config (`256 B`), `M7` SPI (`256 B`), `M8` Watchdog (`256 B`).

### Slide 3: CPU Subsystem & 64-to-32 AXI4 Adapter (`cpu_axi_adapter.v`)
- Unmodified third-party VeeR EL2 (`RV32IMC` IP) exposes separate `64-bit` `IFU` (read-only) and `LSU` (read/write) AXI4 ports (`4-bit` IDs).
- `cpu_axi_adapter.v` arbitrates `LSU > IFU` (prevents data-hazard stalls behind instruction fetches), splits/selects 64-bit transactions down to 32-bit `S0`, honors sub-word byte strobes (`wstrb`), and translates `4-bit` IDs to `8-bit` tags (`bit[6:4]=000` IFU, `001` LSU) for clean response routing.

### Slide 4: AXI4 2x9 Interconnect & Hardware Security Firewall
- Single-source-of-truth generated from `config/address_map.yaml` -> `soc_defines.vh` & `soc_axi_interconnect_wrap_2x9.v`.
- **Priority Policy:** `ARB_LSB_HIGH_PRIORITY = 1` (`S0` CPU wins over `S1` DMA under equal contention).
- **Access Control Matrix (`M_CONNECT = 18'h1DD7D`):**
  - CPU (`S0`): Access to all 9 slaves (`M0`–`M8`).
  - DMA (`S1`): Permitted ONLY on `DMEM` (`M1`), `UART` (`M2`), `AES` (`M5`), `SPI` (`M7`). Illegal DMA accesses to `IMEM`, `Timer`, `GPIO`, `DMA_CFG`, or `WDT` return **`DECERR` (`2'b11`)**.

### Slide 5: Autonomous Gateway Pipeline (`SPI -> DMA0 -> AES -> DMA1 -> UART`)
- **Ingestion:** `spi.v` captures sensor telemetry into a `16-byte` RX FIFO and asserts `spi_rx_dma_req`.
- **DMA MODE 0:** `dma.v` reads `16` bytes from `SPI_RX_DATA` (`0x1000_0504`), writes `AES_DATA_IN0..3` (`0x1000_0318..0324`), and sets `AES_CTRL` (`START | KEY_VALID`).
- **AES-128 Engine (`aes.v`):** 11-cycle pipeline (`1` input + `10` AES rounds), dual-mode **ECB** (NIST FIPS-197 KAT) & **CTR** (auto-incrementing 128-bit IV).
- **DMA MODE 1:** Streams `AES_DATA_OUT0..3` (`0x1000_0328..0334`) byte-by-byte to `UART_TX_DATA` (`0x1000_0000`) gated by `uart_tx_dma_req` (`!fifo_full && tx_en`).

### Slide 6: Watchdog Scoped Fault Recovery (`watchdog.v`)
- `32-bit` down-counter (`0xDEADFEED` feed magic word, `~336 ms` default @ `50 MHz`).
- On stall expiration:
  1. Enters **8-cycle quiescent AXI drain (`DRAIN_CYCLES = 8`)** so in-flight bus beats settle cleanly.
  2. Fires 1-cycle scoped reset pulses ONLY to `wdt_reset_dma`, `wdt_reset_aes`, `wdt_reset_spi`.
  3. **Retains:** RISC-V CPU state, `IMEM`/`DMEM`, `AES_KEY0..3`, `DMA` config (`SRC`/`DST`/`LEN`), and `WDT_RESET_CAUSE` (`W1C`).

### Slide 7: Bare-Metal RISC-V C Firmware Stack (`sw/`)
- Toolchain: `riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -Os` + `soc.ld` (`64 KB` IMEM + `64 KB` DMEM with `4 KB` stack) + `bin2hex.py`.
- Applications:
  - `main.c`: Full end-to-end gateway pipeline + WDT recovery (`tb_soc_firmware.sv`).
  - `basic_test.c`: ALU, recursion (`fib(10)=55`), DMEM byte/half/word strobes, GPIO, Timer (`tb_basic_c_test.sv`).
  - `uart_c_test.c`: External 8N1 UART vector & ASCII streaming (`tb_uart_c_test.sv`).
  - `gpio_vip_poll_test.c`: Preloaded C polling verification of external `"735-017"` VIP writes (`tb_gpio_vip_c_poll.sv`).

### Slide 8: UVM-1.2 VIP Architecture & Dual-Mode Verification
- **6 Verification IPs (`uvm/agents/`):** AXI4 Master/Slave VIP (`axi_assertions.sv` SVA), SPI Sensor VIP, UART 8N1 VIP, GPIO/Pad VIP, Interrupt/WDT VIP, Clock/Reset VIP.
- **Checks & Closure:** `soc_scoreboard.sv` (FIPS-197 predictor + firewall checker) & `soc_coverage.sv` (Master x Slave x RW & Response crosses).
- **10 UVM System Tests + 4 Block UVMs** ready for Synopsys VCS/Verdi, plus open-source Icarus Verilog v12.0 regressions.

### Slide 9: Live Demo — External VIP `"735-017"` + Parallel CPU C-Test Polling
- **Setup (`tb_gpio_vip_c_poll.sv`):** Preloads `build/gpio_vip_poll_test.hex` into IMEM; instantiates `u_clk_rst_if`, `u_gpio_if`, `u_axi_if`, `u_uart_if`.
- **Parallel Execution (`fork ... join`):** External GPIO VIP writes `"735-017"` (`0x37, 0x33, 0x35, 0x2D, 0x30, 0x31, 0x37`) onto `u_gpio_if.gpio_in` while CPU continuously polls `GPIO_DATA_IN` (`0x1000_0204`) over `u_axi_if`.
- **Result:** All 14 AXI polls (7 data captures + 7 idle checks), `DMEM[0] = 0x600D0735`, `gpio_out[7] = 1`, and UART PASS banner verified (`docs/gpio_vip_c_poll_waveform.png`).

### Slide 10: Consolidated Verification Summary & Conclusion
- **100% Pass Across All 12 Executed Testbenches (`210 / 210` Checks PASS, `0` Failures):**
  - 7 Core RTL/SoC Regression Suites (`run_tests.sh`): **168 / 168 PASS** (`tb_interconnect 52`, `tb_cpu_adapter 23`, `tb_aes 23`, `tb_dma 19`, `tb_watchdog 25`, `tb_soc_top 20`, `tb_soc_firmware 6`)
  - 5 Extended Peripheral, C & VIP Suites: **42 / 42 PASS** (`tb_i2c 5`, `tb_uart 19`, `tb_uart_c_test 10`, `tb_basic_c_test 3 [5/5 C sub-tests]`, `tb_gpio_vip_c_poll 5`)
- Clean, reproducible GitHub repository (`https://github.com/karunyanani/Honours-project`).

---

## PART B: Examiner Viva Questions & Model Answers

**Q1. Why did you use a 2-FF synchronizer (`sync_ff1 -> sync_ff2`) on `gpio_in` in `gpio.v`?**  
**A:** `gpio_in` comes from external asynchronous off-chip signals/VIPs. Sampling an asynchronous signal directly into logic risks metastability. Passing `gpio_in` through two consecutive clock-edge flip-flops (`sync_ff1`, `sync_ff2`) isolates metastability before `GPIO_DATA_IN` (`0x1000_0204`) and the rising/falling edge detector (`sync_ff2` vs `sync_prev`) consume it.

**Q2. How does the preloaded C test work alongside an external VIP in the same simulation?**  
**A:** The C program is cross-compiled with `riscv64-unknown-elf-gcc` into RV32I machine code and converted via `bin2hex.py` into a 32-bit `.hex` file. The SystemVerilog testbench preloads it into `u_dut.u_imem.mem` via `$readmemh` at time `0`. Once reset deasserts, the RISC-V CPU executes instructions from IMEM on `S0` while the testbench's external VIP concurrently drives SoC peripheral pins (`u_gpio_if.gpio_in`), running hardware and software truly in parallel.

**Q3. How is a C firmware test different from a UVM sequence driving the AXI VIP?**  
**A:** Both target the identical physical MMIO register addresses (e.g., `AES` `0x1000_0300`, `GPIO` `0x1000_0204`). In a C test, the RISC-V processor executes `lw`/`sw` instructions through `cpu_axi_adapter` into Port `S0`. In a standalone UVM sequence (`AXI_VIP_MASTER_EN=1`), the CPU is held in reset and `axi_driver` injects constrained-random `axi_seq_item` transactions directly onto Port `S0` for fast protocol/corner-case verification.

**Q4. How does the AXI4 2x9 interconnect prevent the DMA from corrupting code or Watchdog registers?**  
**A:** In `config/address_map.yaml` and `soc_axi_interconnect_wrap_2x9.v`, `M_CONNECT = 18'h1DD7D` encodes a 2-bit master connectivity mask (`bit0=CPU S0`, `bit1=DMA S1`) per slave. Slaves `M0` (`IMEM`), `M3` (`TIMER`), `M4` (`GPIO`), `M6` (`DMA_CFG`), and `M8` (`WDT`) have mask `2'b01` (CPU only). If DMA (`S1`) issues a read/write to those windows or any unmapped address, the interconnect blocks routing and returns AXI `DECERR` (`2'b11`), which sets `DMA_STATUS[2]` (`ERR`).

**Q5. Why does `watchdog.v` wait `DRAIN_CYCLES = 8` before asserting `wdt_reset_dma/aes/spi`?**  
**A:** If a peripheral or DMA FSM is mid-AXI handshake when the watchdog expires, abruptly resetting it could leave `VALID` high without completing `BVALID`/`RVALID`, hanging the AXI interconnect. Waiting 8 clock cycles in `WDT_DRAIN` lets active single-beat AXI transfers finish cleanly before the 1-cycle scoped reset pulses clear the datapath.

**Q6. What survives a Watchdog scoped reset vs. what gets reset?**  
**A:**
- **Reset (1-cycle synchronous pulse):** `dma` FSM, `aes` round pipeline & `BUSY`/`DONE`, `spi` shift engine.
- **Retained:** RISC-V CPU execution state, `IMEM` & `DMEM`, `AES_KEY0..3` & CTR mode config, `DMA` config registers (`SRC_ADDR`, `DST_ADDR`, `LEN`, `CTRL`), `WDT_TIMEOUT`, and `WDT_RESET_CAUSE` (cleared only by software writing 1 — `W1C`).

**Q7. How does hardware backpressure work in the DMA `SPI -> AES -> UART` pipeline?**  
**A:** Two sideband signals eliminate polling overhead and FIFO corruption inside `dma.v`:
- `spi_rx_dma_req = !rx_empty && en_r`: gates DMA **MODE 0** reads from `SPI_RX_DATA` until sensor data is available.
- `uart_tx_dma_req = !fifo_full && tx_en_r`: gates DMA **MODE 1** writes to `UART_TX_DATA` (`16-byte` TX FIFO) so the DMA stalls automatically if the UART TX FIFO fills up.

**Q8. Why does `aes.v` take 11 clock cycles and how did you verify cryptographic correctness?**  
**A:** `aes.v` uses 1 input capture cycle plus 10 pipelined AES-128 cipher rounds (`1 + 10 = 11` clock cycles total). It is verified against NIST **FIPS-197 Appendix B** (Key `2B7E1516...`, Plaintext `3243F6A8...` -> Ciphertext `3925841D_02DC09FB_DC118597_196A0B32`) and **Appendix C.1** (all-zero KAT), plus **CTR** mode auto-incrementing IV checks in `tb_aes.sv`, `tb_soc_firmware.sv`, and `soc_aes_seq.sv`.

**Q9. How does `uart_tx` avoid false start-bit glitches at simulation cycle 0, and how does the external monitor decode 8N1 frames?**  
**A:** In `uart.v`, `tx_out` is initialized to `1'b1` (idle MARK state), preventing cycle-0 low glitches before `rst` settles. The external serial monitor waits for `negedge uart_tx` (start bit), waits `0.5 * BAUD_DIV` clock cycles to confirm the center of the start bit (`0`), samples 8 data bits LSB-first every `BAUD_DIV` cycles, and verifies the stop bit equals `1'b1`.

**Q10. How did you verify that the repeated `'7'` in `"735-017"` is captured accurately without missing or merging characters?**  
**A:** In `gpio_vip_poll_test.c` and `tb_gpio_vip_c_poll.sv`, after each ASCII character (`0x37`, `0x33`, `0x35`, `0x2D`, `0x30`, `0x31`, `0x37`) is read from `GPIO_DATA_IN` (`0x1000_0204`), firmware pulses `gpio_out[1]` (`BYTE_ACK`). The external GPIO VIP returns `gpio_in` to idle `0x00`, and firmware waits for `GPIO_DATA_IN == 0x00` before clearing `gpio_out[1]`. Thus both index `0` (`'7'`) and index `6` (`'7'`) appear as separate, cleanly delimited `0x37` transactions in `u_gpio_if` and `u_axi_if`.
