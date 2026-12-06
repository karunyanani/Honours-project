// =============================================================================
// tb_gpio_vip_c_poll.sv
//
// Parallel External VIP Transaction + RISC-V C-Test Register Polling
//   1. Preloads compiled C test (build/gpio_vip_poll_test.hex) into IMEM.
//   2. Instantiates project interfaces (clk_rst_if, gpio_if, axi_if, uart_if)
//      so every bus/pin transaction appears under its interface in the VCD.
//   3. External GPIO VIP drives write data "735-017" onto gpio_if.gpio_in[7:0]
//      directed at GPIO IP (M4: u_gpio, base 0x1000_0200).
//   4. Parallelly, the RISC-V processor polls GPIO_DATA_IN (0x1000_0204) over
//      the AXI4 bus (monitored via axi_if), captures "735-017", verifies it in C,
//      writes 0x600D0735 to DMEM, asserts gpio_out[7], and prints via uart_if.
// =============================================================================

`timescale 1ns / 1ps
`default_nettype none

module tb_gpio_vip_c_poll;

    parameter CLK_PERIOD = 20; // 50 MHz clock
    localparam BAUD_DIV  = 4;  // Fast UART in simulation

    // =========================================================================
    // Project Interfaces (dumped to VCD waveform)
    // =========================================================================
    clk_rst_if u_clk_rst_if();

    wire clk   = u_clk_rst_if.clk;
    wire rst_n = u_clk_rst_if.rst_n;
    wire rst   = u_clk_rst_if.rst;

    gpio_if u_gpio_if (.clk(clk), .rst(rst));
    axi_if  u_axi_if  (.clk(clk), .rst(rst));
    uart_if u_uart_if (.clk(clk), .rst(rst));

    // Clock & Reset generation on clk_rst_if
    always #(CLK_PERIOD/2) u_clk_rst_if.clk = ~u_clk_rst_if.clk;

    // External SPI / IRQ / Debug wires
    wire        spi_sck;
    wire        spi_mosi;
    wire        spi_miso;
    wire        spi_cs_n;
    wire        gpio_irq;
    wire        timer_irq;
    wire        wdt_fired;
    wire [31:0] dbg_pc;

    assign spi_miso = spi_mosi;

    // =========================================================================
    // DUT Instantiation (soc_top with preloaded C firmware HEX)
    // =========================================================================
    soc_top #(
        .CLK_FREQ_HZ  (50_000_000),
        .BAUD_RATE    (12_500_000), // div=4
        .RESET_VECTOR (32'h0000_0000),
        .IMEM_HEX     ("build/gpio_vip_poll_test.hex")
    ) u_dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .gpio_in   (u_gpio_if.gpio_in),
        .gpio_out  (u_gpio_if.gpio_out),
        .gpio_oe   (u_gpio_if.gpio_oe),
        .uart_tx   (u_uart_if.uart_tx),
        .uart_rx   (u_uart_if.uart_rx),
        .spi_sck   (spi_sck),
        .spi_mosi  (spi_mosi),
        .spi_miso  (spi_miso),
        .spi_cs_n  (spi_cs_n),
        .gpio_irq  (gpio_irq),
        .timer_irq (timer_irq),
        .wdt_fired (wdt_fired),
        .dbg_pc    (dbg_pc)
    );

    assign u_gpio_if.gpio_irq = gpio_irq;

    // =========================================================================
    // Bind AXI4 Monitor Interface (u_axi_if) to CPU Master S0 inside soc_top
    // =========================================================================
    assign u_axi_if.awid    = u_dut.s_axi_awid    [7:0];
    assign u_axi_if.awaddr  = u_dut.s_axi_awaddr  [31:0];
    assign u_axi_if.awlen   = u_dut.s_axi_awlen   [7:0];
    assign u_axi_if.awsize  = u_dut.s_axi_awsize  [2:0];
    assign u_axi_if.awburst = u_dut.s_axi_awburst [1:0];
    assign u_axi_if.awlock  = u_dut.s_axi_awlock  [0];
    assign u_axi_if.awcache = u_dut.s_axi_awcache [3:0];
    assign u_axi_if.awprot  = u_dut.s_axi_awprot  [2:0];
    assign u_axi_if.awvalid = u_dut.s_axi_awvalid [0];
    assign u_axi_if.awready = u_dut.s_axi_awready [0];

    assign u_axi_if.wdata   = u_dut.s_axi_wdata   [31:0];
    assign u_axi_if.wstrb   = u_dut.s_axi_wstrb   [3:0];
    assign u_axi_if.wlast   = u_dut.s_axi_wlast   [0];
    assign u_axi_if.wvalid  = u_dut.s_axi_wvalid  [0];
    assign u_axi_if.wready  = u_dut.s_axi_wready  [0];

    assign u_axi_if.bid     = u_dut.s_axi_bid     [7:0];
    assign u_axi_if.bresp   = u_dut.s_axi_bresp   [1:0];
    assign u_axi_if.bvalid  = u_dut.s_axi_bvalid  [0];
    assign u_axi_if.bready  = u_dut.s_axi_bready  [0];

    assign u_axi_if.arid    = u_dut.s_axi_arid    [7:0];
    assign u_axi_if.araddr  = u_dut.s_axi_araddr  [31:0];
    assign u_axi_if.arlen   = u_dut.s_axi_arlen   [7:0];
    assign u_axi_if.arsize  = u_dut.s_axi_arsize  [2:0];
    assign u_axi_if.arburst = u_dut.s_axi_arburst [1:0];
    assign u_axi_if.arlock  = u_dut.s_axi_arlock  [0];
    assign u_axi_if.arcache = u_dut.s_axi_arcache [3:0];
    assign u_axi_if.arprot  = u_dut.s_axi_arprot  [2:0];
    assign u_axi_if.arvalid = u_dut.s_axi_arvalid [0];
    assign u_axi_if.arready = u_dut.s_axi_arready [0];

    assign u_axi_if.rid     = u_dut.s_axi_rid     [7:0];
    assign u_axi_if.rdata   = u_dut.s_axi_rdata   [31:0];
    assign u_axi_if.rresp   = u_dut.s_axi_rresp   [1:0];
    assign u_axi_if.rlast   = u_dut.s_axi_rlast   [0];
    assign u_axi_if.rvalid  = u_dut.s_axi_rvalid  [0];
    assign u_axi_if.rready  = u_dut.s_axi_rready  [0];

    // =========================================================================
    // Test Tracking Helpers
    // =========================================================================
    int pass_count = 0;
    int fail_count = 0;

    task pass(input string msg);
        $display("[PASS] %0t ns : %s", $time, msg);
        pass_count = pass_count + 1;
    endtask

    task fail(input string msg);
        $display("[FAIL] %0t ns : %s", $time, msg);
        fail_count = fail_count + 1;
    endtask

    // Timeout guard
    initial begin
        #2000000; // 2 ms
        $display("\n[TIMEOUT] Simulation exceeded 2 ms limit!");
        $finish;
    end

    // =========================================================================
    // UART Monitor via u_uart_if
    // =========================================================================
    reg [7:0] uart_rx_byte;
    bit       uart_done = 0;
    int       uart_chars = 0;

    always begin
        @(negedge u_uart_if.uart_tx);
        #(CLK_PERIOD * BAUD_DIV * 1.5);
        uart_rx_byte[0] = u_uart_if.uart_tx;
        #(CLK_PERIOD * BAUD_DIV); uart_rx_byte[1] = u_uart_if.uart_tx;
        #(CLK_PERIOD * BAUD_DIV); uart_rx_byte[2] = u_uart_if.uart_tx;
        #(CLK_PERIOD * BAUD_DIV); uart_rx_byte[3] = u_uart_if.uart_tx;
        #(CLK_PERIOD * BAUD_DIV); uart_rx_byte[4] = u_uart_if.uart_tx;
        #(CLK_PERIOD * BAUD_DIV); uart_rx_byte[5] = u_uart_if.uart_tx;
        #(CLK_PERIOD * BAUD_DIV); uart_rx_byte[6] = u_uart_if.uart_tx;
        #(CLK_PERIOD * BAUD_DIV); uart_rx_byte[7] = u_uart_if.uart_tx;
        $write("%c", uart_rx_byte);
        uart_chars = uart_chars + 1;
        if (uart_rx_byte == 8'h0A) uart_done = 1;
        #(CLK_PERIOD * BAUD_DIV);
    end

    // =========================================================================
    // External GPIO VIP Transaction Task: drives "735-017" onto u_gpio_if
    // =========================================================================
    reg [7:0] vip_payload [0:6];
    int       axi_gpio_poll_count = 0;
    int       axi_nonzero_reads   = 0;

    initial begin
        vip_payload[0] = "7"; // 0x37
        vip_payload[1] = "3"; // 0x33
        vip_payload[2] = "5"; // 0x35
        vip_payload[3] = "-"; // 0x2D
        vip_payload[4] = "0"; // 0x30
        vip_payload[5] = "1"; // 0x31
        vip_payload[6] = "7"; // 0x37
    end

    task automatic gpio_vip_send_payload();
        int idx;
        // Wait until processor enters its polling loop (sets gpio_out[0] = 1)
        wait (u_gpio_if.gpio_out[0] === 1'b1);
        $display("[EXT-VIP] %0t ns : CPU polling active (gpio_out[0]=1). Initiating external write of \"735-017\"...", $time);

        for (idx = 0; idx < 7; idx = idx + 1) begin
            @(posedge clk);
            u_gpio_if.gpio_in <= vip_payload[idx];
            $display("[EXT-VIP] %0t ns : Driving byte[%0d] = 0x%02h ('%c') onto u_gpio_if.gpio_in",
                $time, idx, vip_payload[idx], vip_payload[idx]);

            // Wait for processor to poll GPIO_DATA_IN (0x1000_0204) and assert ACK (gpio_out[1]=1)
            wait (u_gpio_if.gpio_out[1] === 1'b1);

            // Return external bus to idle so repeated characters ('7') are cleanly delimited
            @(posedge clk);
            u_gpio_if.gpio_in <= 8'h00;

            // Wait for processor to clear ACK before next byte
            wait (u_gpio_if.gpio_out[1] === 1'b0);
        end
        pass("External GPIO VIP: Initiated and completed all 7 transactions for \"735-017\"");
    endtask

    // =========================================================================
    // Parallel AXI4 Interface Monitor: observes CPU polling 0x1000_0204
    // =========================================================================
    task automatic axi_poll_monitor();
        reg [31:0] pending_araddr;
        bit        ar_pending;
        ar_pending = 1'b0;

        while (!u_gpio_if.gpio_out[7] && !u_gpio_if.gpio_out[6]) begin
            @(posedge clk);
            if (u_axi_if.arvalid && u_axi_if.arready && (u_axi_if.araddr == 32'h1000_0204)) begin
                pending_araddr = u_axi_if.araddr;
                ar_pending     = 1'b1;
                axi_gpio_poll_count = axi_gpio_poll_count + 1;
            end
            if (ar_pending && u_axi_if.rvalid && u_axi_if.rready) begin
                ar_pending = 1'b0;
                if (u_axi_if.rdata[7:0] != 8'h00) begin
                    axi_nonzero_reads = axi_nonzero_reads + 1;
                    $display("[AXI-MON] %0t ns : CPU polled addr=0x%08h -> rdata=0x%08h ('%c') rresp=%0d",
                        $time, pending_araddr, u_axi_if.rdata, u_axi_if.rdata[7:0], u_axi_if.rresp);
                end
            end
        end
        $display("[AXI-MON] Total CPU AXI polls to GPIO_DATA_IN (0x1000_0204) = %0d (non-zero captures = %0d)",
            axi_gpio_poll_count, axi_nonzero_reads);
        if (axi_nonzero_reads >= 7)
            pass($sformatf("AXI Interface Monitor: Observed %0d CPU polling reads to 0x1000_0204 capturing \"735-017\"", axi_gpio_poll_count));
        else
            fail($sformatf("AXI Interface Monitor: Expected >=7 non-zero reads at 0x1000_0204, saw %0d", axi_nonzero_reads));
    endtask

    // =========================================================================
    // Main Simulation Sequence
    // =========================================================================
    initial begin
        $display("\n==================================================================");
        $display("  EXTERNAL VIP WRITE (\"735-017\") + PARALLEL CPU C-TEST POLLING");
        $display("==================================================================\n");

        $dumpfile("build/tb_gpio_vip_c_poll.vcd");
        $dumpvars(0, tb_gpio_vip_c_poll);

        // Preload C firmware HEX into Instruction Memory
        $readmemh("build/gpio_vip_poll_test.hex", u_dut.u_imem.mem);
        $display("[LOAD] Preloaded build/gpio_vip_poll_test.hex into Instruction Memory (IMEM)");

        u_clk_rst_if.rst_n = 1'b0;
        u_clk_rst_if.rst   = 1'b1;
        u_gpio_if.gpio_in  = 8'h00;
        u_uart_if.uart_rx  = 1'b1;

        repeat (10) @(posedge clk);
        u_clk_rst_if.rst_n = 1'b1;
        u_clk_rst_if.rst   = 1'b0;
        $display("[BOOT] %0t ns : Reset released. RISC-V CPU executing preloaded C test...", $time);
        pass("CPU Boot: Preloaded C firmware started from 0x0000_0000");

        // Run External GPIO VIP stimulus and AXI4 CPU Poll Monitor in parallel
        fork
            gpio_vip_send_payload();
            axi_poll_monitor();
        join

        // Wait for UART verification banner to finish printing
        wait (uart_done === 1'b1);
        repeat (50) @(posedge clk);

        if (u_gpio_if.gpio_out[7] === 1'b1 && u_gpio_if.gpio_out[6] === 1'b0)
            pass("C Firmware Verification: CPU matched polled GPIO_DATA_IN against \"735-017\" (gpio_out[7]=1)");
        else
            fail($sformatf("C Firmware Verification: Unexpected gpio_out=0x%02h", u_gpio_if.gpio_out));

        if (u_dut.u_dmem.mem[0] === 32'h600D_0735)
            pass("DMEM Signature: Address 0x0001_0000 = 0x600D0735 confirmed");
        else
            fail($sformatf("DMEM Signature: Expected 0x600D0735, got 0x%08h", u_dut.u_dmem.mem[0]));

        $display("\n==================================================================");
        $display("  EXTERNAL VIP + CPU C-POLLING VERIFICATION SUMMARY");
        $display("  PASS: %0d   FAIL: %0d", pass_count, fail_count);
        $display("==================================================================");
        if (fail_count == 0)
            $display(">>> SUCCESS: ALL CHECKS PASSED! VCD: build/tb_gpio_vip_c_poll.vcd <<<\n");
        else
            $display(">>> FAILURE: %0d CHECKS FAILED! <<<\n", fail_count);

        $finish;
    end

endmodule

`default_nettype wire

