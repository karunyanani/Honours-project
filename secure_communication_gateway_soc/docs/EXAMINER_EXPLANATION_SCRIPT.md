# Examiner Presentation Guide & Slide-by-Slide Explanation Script

**Presentation File:** [`Secure_Communication_Gateway_SoC_Presentation.pptx`](file:///c:/Users/KARUNYA/Downloads/honours_project/secure_communication_gateway_soc/docs/Secure_Communication_Gateway_SoC_Presentation.pptx)  
**Presenter:** M Karunya Reddy (`1602-23-735-017`), Vasavi College of Engineering  
**Estimated Delivery Time:** 10–12 minutes (plus 5 minutes Q&A)

> **How to use this file:** While showing each slide of the PowerPoint to the examiner, follow the **"What to Say"**, **"What to Point To on the Slide"**, and **"Key Technical Proof"** notes below.

---

## Slide 1 — Title Slide
* **What to Point To:** The cover silicon/padlock visual, project title, your name (`M Karunya Reddy`), roll number (`1602-23-735-017`), and GitHub release tag (`v1.1-final`).
* **What to Say:**
  > *"Good morning/afternoon. My Honours project is the **Design and Verification of a RISC-V Based Secure Communication Gateway SoC with Hardware AES-128 Encryption and Watchdog-Based Scoped Fault Recovery**. Rather than encrypting sensor telemetry in software on a microcontroller—which stalls the CPU and leaves keys vulnerable—this SoC builds an autonomous hardware datapath over an AXI4 2x9 fabric and verifies it with both bare-metal C firmware and SystemVerilog/UVM Verification IPs."*

---

## Slide 2 — Problem Statement & Engineering Objectives
* **What to Point To:** Left red-header card (3 industrial IoT problems) -> Right green-header card (4 engineering solutions).
* **What to Say:**
  > *"Conventional IoT edge gateways suffer from three architectural bottlenecks. First, software AES saturates the CPU. Second, a conventional watchdog performs a cold full-chip reset on any peripheral hang, wiping RAM and cryptographic keys. Third, an unconstrained DMA master can overwrite boot code or tamper with security registers.*
  > *To solve these, our SoC introduces: (1) a zero-CPU SPI-to-AES-to-UART pipeline driven by a dual-mode DMA controller, (2) a scoped Watchdog that drains active AXI transfers for 8 cycles and resets only the stalled datapath IPs while preserving CPU, SRAM, and AES keys, and (3) a hardware AXI4 firewall generated from a single YAML specification (`config/address_map.yaml`)."*

---

## Slide 3 — Top-Level SoC Architecture (`soc_top.v`)
* **What to Point To:** Top left (`VeeR EL2` + `CPU AXI Adapter` -> `Master S0`), Top right (`DMA Controller` -> `Master S1`), Center bar (`AXI4 2x9 Interconnect`), Bottom row (`M0`–`M8`), and the orange dashed `Scoped Reset` lines from `M8: WDT`.
* **What to Say:**
  > *"This is the complete top-level hardware architecture in `soc_top.v`. On the master side, we have two AXI4 masters: `S0` is the CHIPS Alliance VeeR EL2 RISC-V processor bridged through our custom 64-to-32-bit `cpu_axi_adapter`, and `S1` is our autonomous DMA controller.*
  > *Both masters connect to Alex Forencich's 2x9 `verilog-axi` interconnect, which routes transactions to 9 AXI4-Lite slaves `M0` through `M8`: 64 KB Instruction Memory, 64 KB Data Memory, UART, Timer, GPIO, AES-128, DMA Config Registers, SPI Master, and Watchdog Timer. Notice at the bottom right: the Watchdog's scoped reset pulses feed back strictly to `DMA`, `AES-128`, and `SPI`—leaving the CPU and memories untouched."*

---

## Slide 4 — RISC-V Subsystem & AXI4 Hardware Access-Control Matrix
* **What to Point To:** Left card (`cpu_axi_adapter.v` rules) and the right-hand `M0–M8` table (specifically the green `R/W` vs red `Denied (DECERR)` cells in the `DMA (S1)` column).
* **What to Say:**
  > *"A strict design rule was leaving the third-party VeeR EL2 RTL completely unmodified. Because VeeR EL2 exposes separate 64-bit Instruction Fetch (`IFU`) and Load/Store (`LSU`) AXI4 ports, we wrote `cpu_axi_adapter.v` to arbitrate with fixed `LSU > IFU` priority—preventing data hazards from stalling behind instruction fetches—down-convert 64-bit transfers to 32 bits, and translate 4-bit core IDs into 8-bit interconnect tags.*
  > *On the right is the hardware security firewall encoded by `M_CONNECT = 18'h1DD7D`. The CPU (`S0`) can access all 9 slaves, whereas DMA (`S1`) is strictly permitted only on `DMEM`, `UART`, `AES`, and `SPI`. Any DMA attempt to touch `IMEM`, `Timer`, `GPIO`, its own `DMA_CFG`, or the `Watchdog` is blocked in hardware and receives an AXI `DECERR` (`2'b11`) response."*

---

## Slide 5 — Autonomous Gateway Pipeline
* **What to Point To:** Move left-to-right across the 5 colored blocks (`Sensor -> SPI M7 -> DMA Mode 0 -> AES-128 M5 -> DMA Mode 1 -> UART M2`) and the bottom summary bar.
* **What to Say:**
  > *"Here is how telemetry flows end-to-end with zero CPU polling overhead during data movement:*
  > *1. Raw sensor bytes arrive over SPI into the 16-byte RX FIFO of `M7`, which asserts the hardware sideband `spi_rx_dma_req`.*
  > *2. DMA **Mode 0** reads those 16 bytes from `SPI_RX_DATA`, writes them to `AES_DATA_IN0..3`, and starts encryption.*
  > *3. The AES-128 accelerator (`M5`) runs all 10 rounds in **11 clock cycles** (supporting both ECB FIPS-197 and CTR mode).*
  > *4. DMA **Mode 1** reads `AES_DATA_OUT0..3` and streams the 16 ciphertext bytes to `UART_TX_DATA` (`M2`), automatically throttled by `uart_tx_dma_req` whenever the 16-byte UART TX FIFO becomes full."*

---

## Slide 6 — Custom Synthesizable IP Specifications
* **What to Point To:** Each of the 4 IP quadrants (`AES-128`, `DMA`, `SPI`, `UART & GPIO/Timer`), emphasizing exact numbers.
* **What to Say:**
  > *"Each custom peripheral in `rtl/` is fully synthesizable Verilog-2001:*
  > *- **AES-128 (`aes.v`):** 11-cycle pipeline latency, `KEY_VALID` gating before `START`, read-to-clear `DONE` bit, and retained key/CTR registers across watchdog resets.*
  > *- **DMA (`dma.v`):** Single-beat AXI4 master (`LEN=0`) that preserves `SRC`, `DST`, `LEN`, and `CTRL` across scoped resets.*
  > *- **SPI (`spi.v`):** Supports all 4 `CPOL/CPHA` modes, 8-byte TX / 16-byte RX FIFOs, and `RX_OVF` flag.*
  > *- **UART (`uart.v`):** 8N1 serial transmitter with 16-byte TX FIFO, programmable 16-bit `BAUD_DIV`, and power-on `tx_out = 1'b1` initialization so there is no cycle-0 false start glitch."*

---

## Slide 7 — Watchdog Scoped Fault Recovery & UVM-1.2 VIP Architecture
* **What to Point To:** Left 4-step flow (`Stall -> WDT_DRAIN -> Scoped Reset -> Preserved State`) and right UVM diagram (`soc_top` surrounded by 6 VIPs + `Preloaded C Test` -> `soc_scoreboard` & `soc_coverage`).
* **What to Say:**
  > *"On the left is how our Watchdog (`M8`) recovers from a hung datapath safely. If firmware fails to feed `0xDEADFEED` before timeout, the Watchdog does **not** reset immediately—first it enters `WDT_DRAIN` for **8 clock cycles** so any in-flight AXI transaction completes cleanly without hanging the interconnect. Then it pulses `wdt_reset_dma`, `wdt_reset_aes`, and `wdt_reset_spi` for 1 cycle while keeping the CPU, memories, AES keys, and DMA config intact, and latches `WDT_RESET_CAUSE` (write-1-to-clear).*
  > *On the right is our UVM-1.2 verification architecture combining 6 modular VIP agents, SVA AXI assertions, a FIPS-197 scoreboard, functional cross-coverage, and preloaded RISC-V C firmware execution."*

---

## Slide 8 — Bare-Metal RISC-V C Firmware Stack
* **What to Point To:** Left card (`riscv64-unknown-elf-gcc`, `startup.S`, `soc.ld`, `$readmemh`) and right table showing all 4 C test applications.
* **What to Say:**
  > *"All firmware is compiled with `riscv64-unknown-elf-gcc` (`-march=rv32i -mabi=ilp32 -Os`). `soc.ld` maps `.text` and `.rodata` into the 64 KB IMEM and `.data`, `.bss`, and a 4 KB stack into the 64 KB DMEM. `bin2hex.py` converts the ELF binary into a 32-bit `.hex` file preloaded into IMEM via `$readmemh`.*
  > *We built four C verification applications: `main.c` for the full AES gateway pipeline, `basic_test.c` for CPU ALU/stack/DMEM/Timer sanity, `uart_c_test.c` for external 8N1 UART framing, and `gpio_vip_poll_test.c` for parallel register polling against an external VIP."*

---

## Slide 9 — Dual-Domain Demo: External VIP Write (`"735-017"`) + Parallel C Polling
* **What to Point To:** Left 5-step parallel flow and right timeline metrics (`7.31 us` to `183.67 us`).
* **What to Say:**
  > *"To demonstrate true concurrent hardware-software verification, `tb_gpio_vip_c_poll.sv` preloads `gpio_vip_poll_test.hex` into IMEM and runs two parallel processes via `fork ... join`:*
  > *The RISC-V CPU boots, signals `gpio_out[0]=1`, and continuously polls `GPIO_DATA_IN` at `0x1000_0204` over the AXI4 bus (`u_axi_if`). At the same time, our external GPIO VIP writes the 7 ASCII bytes of `"735-017"` (`0x37, 0x33, 0x35, 0x2D, 0x30, 0x31, 0x37`) onto `u_gpio_if.gpio_in`.*
  > *Because `'7'` appears twice, firmware ACKs each capture on `gpio_out[1]` and waits for idle `0x00` between bytes. After all 7 bytes match `"735-017"`, C firmware writes `0x600D0735` to `DMEM[0]`, sets `gpio_out[7]=1`, and transmits `VERIFY PASS` over UART."*

---

## Slide 10 — Verified VCD Interface Waveforms
* **What to Point To:**
  - **Panel 1 (Top):** `u_gpio_if.gpio_in[7:0]` -> 2 cycles later `u_gpio.sync_ff2` -> yellow/blue spikes on `u_axi_if.araddr == 0x10000204` & `u_axi_if.rdata` -> pink `u_gpio_if.gpio_out` (`0x01` / `0x03`).
  - **Panel 2 (Bottom):** Full timeline from reset release (`0.19 us`) -> `"735-017"` burst -> UART bitstream on `u_uart_if.uart_tx` -> green `0x81 (PASS!)` on `gpio_out[7]` at `~183 us`.
* **What to Say:**
  > *"This waveform is plotted directly from `build/tb_gpio_vip_c_poll.vcd`, with all four SystemVerilog interfaces attached (`u_clk_rst_if`, `u_gpio_if`, `u_axi_if`, and `u_uart_if`).*
  > *In the zoomed top panel between 7 and 39 microseconds, you can literally see the external VIP driving `'7' (0x37)`, `'3' (0x33)`, `'5' (0x35)`, `'-' (0x2D)`, `'0' (0x30)`, `'1' (0x31)`, `'7' (0x37)` onto `u_gpio_if.gpio_in`. Two clock cycles later it propagates into `u_gpio.sync_ff2` (`0x1000_0204`). Right below it, the yellow and cyan bars on `u_axi_if` prove the CPU's AXI4 master is polling `0x1000_0204` and reading back every exact ASCII byte (`14` total polls: `7` data reads + `7` idle delimiters).*
  > *In the full timeline below, once verification succeeds, `u_uart_if.uart_tx` serializes the PASS banner and `gpio_out[7]` turns green (`0x81`)."*

---

## Slide 11 — Consolidated Verification Summary & Conclusion
* **What to Point To:** The 12-row regression table (`210 / 0` Grand Total, `100% PASS`) and the right-hand Takeaways card.
* **What to Say:**
  > *"In conclusion, we ran the complete regression across 12 standalone RTL, peripheral VIP, C-firmware, and dual-domain testbenches using Icarus Verilog v12.0 and RISC-V GCC—achieving **210 out of 210 passing checks with zero failures**.*
  > *In addition, 10 top-level and 4 block-level UVM-1.2 suites are integrated for Synopsys VCS/Verdi coverage closure, and the entire codebase, waveforms, specs PDF, and test scripts are tagged at `v1.1-final` on GitHub. Thank you—I am happy to take any questions."*

---

## Quick Demo Commands (If Examiner Asks to Run Live)
```bash
# 1. Run full 7-suite core RTL & firmware regression (168/168 PASS)
./scripts/run_tests.sh

# 2. Run the External VIP ("735-017") + Parallel CPU C-Polling test (5/5 PASS + VCD)
make sim_gpio_vip_poll

# 3. Open the waveform with all interfaces pre-loaded in GTKWave
gtkwave build/tb_gpio_vip_c_poll.vcd tb/soc/gpio_vip_c_poll.gtkw

# 4. Run Dual-Domain External UART tests (VIP 19/19 PASS + C 10/10 PASS)
make sim_uart
make sim_uart_c
```

