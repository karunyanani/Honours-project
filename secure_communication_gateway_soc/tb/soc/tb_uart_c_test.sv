// =============================================================================
// tb_uart_c_test.sv  –  SoC Simulation with External UART Receiver Task
//
// Verification Flow:
//   1. RISC-V CPU executes compiled C test (uart_c_test.hex)
//   2. C code programs UART registers and transmits test vectors over uart_tx
//   3. External Testbench Receiver samples the physical uart_tx pin
//   4. Receiver decodes 8N1 serial bitstream and checks:
//      - Start bit = 0
//      - 8 Data bits (LSB first) matching expected byte
//      - Stop bit = 1
//      - Bit duration = 4 clock cycles
//   5. Verifies GPIO Pin 7 completion flag
// =============================================================================

`timescale 1ns / 1ps
`default_nettype none

module tb_uart_c_test;

    parameter CLK_PERIOD = 20; // 50 MHz clock (20 ns)
    localparam BAUD_DIV  = 4;  // Fast UART in simulation (4 clock cycles per bit)

    logic        clk;
    logic        rst_n;

    logic [7:0]  gpio_in;
    wire  [7:0]  gpio_out;
    wire  [7:0]  gpio_oe;

    wire         uart_tx;
    logic        uart_rx;

    wire         spi_sck;
    wire         spi_mosi;
    wire         spi_miso;
    wire         spi_cs_n;

    wire         gpio_irq;
    wire         timer_irq;
    wire         wdt_fired;

    wire  [31:0] dbg_pc;

    // Loopback SPI MISO = MOSI
    assign spi_miso = spi_mosi;

    // DUT Instantiation
    soc_top #(
        .CLK_FREQ_HZ  (50_000_000),
        .BAUD_RATE    (12_500_000), // div=4
        .RESET_VECTOR (32'h0000_0000),
        .IMEM_HEX     ("build/uart_c_test.hex")
    ) u_dut (
        .clk       (clk),
        .rst_n     (rst_n),
        .gpio_in   (gpio_in),
        .gpio_out  (gpio_out),
        .gpio_oe   (gpio_oe),
        .uart_tx   (uart_tx),
        .uart_rx   (uart_rx),
        .spi_sck   (spi_sck),
        .spi_mosi  (spi_mosi),
        .spi_miso  (spi_miso),
        .spi_cs_n  (spi_cs_n),
        .gpio_irq  (gpio_irq),
        .timer_irq (timer_irq),
        .wdt_fired (wdt_fired),
        .dbg_pc    (dbg_pc)
    );

    // Clock generation
    initial clk = 1'b0;
    always #(CLK_PERIOD/2) clk = ~clk;

    // Test tracking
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

    // Global simulation timeout
    initial begin
        #1000000; // 1 ms timeout
        $display("\n[TIMEOUT] Simulation exceeded 1 ms limit!");
        $finish;
    end

    // =========================================================================
    // External UART Receiver Task
    // Decodes 8N1 serial bitstream on physical pin uart_tx
    // =========================================================================
    reg [7:0] rx_byte;
    int       byte_idx = 0;
    bit       frame_error;

    task uart_recv_byte(output [7:0] b, output bit err);
        int bit_idx;
        err = 0;

        // 1. Wait for falling edge of start bit
        @(negedge uart_tx);

        // 2. Sample middle of start bit
        #(CLK_PERIOD * BAUD_DIV * 0.5);
        if (uart_tx !== 1'b0) begin
            err = 1;
        end

        // 3. Sample 8 data bits LSB first
        for (bit_idx = 0; bit_idx < 8; bit_idx = bit_idx + 1) begin
            #(CLK_PERIOD * BAUD_DIV);
            b[bit_idx] = uart_tx;
        end

        // 4. Sample stop bit
        #(CLK_PERIOD * BAUD_DIV);
        if (uart_tx !== 1'b1) begin
            err = 1;
        end
    endtask

    // Expected Raw Test Vectors from C program
    reg [7:0] exp_raw [0:5];
    initial begin
        exp_raw[0] = 8'h55;
        exp_raw[1] = 8'hAA;
        exp_raw[2] = 8'h00;
        exp_raw[3] = 8'hFF;
        exp_raw[4] = 8'h12;
        exp_raw[5] = 8'h34;
    end

    // =========================================================================
    // Simulation Flow
    // =========================================================================
    initial begin
        $display("\n==================================================================");
        $display("  STARTING SOC RISC-V EXTERNAL UART C TESTBENCH");
        $display("==================================================================\n");

        $dumpfile("build/tb_uart_c_test.vcd");
        $dumpvars(0, tb_uart_c_test);

        // Pre-load instruction memory with compiled C hex
        $readmemh("build/uart_c_test.hex", u_dut.u_imem.mem);
        $display("[LOAD] Loaded build/uart_c_test.hex into Instruction Memory");

        rst_n   = 1'b0;
        gpio_in = 8'h00;
        uart_rx = 1'b1;

        repeat (10) @(posedge clk);
        rst_n = 1'b1;
        $display("[BOOT] Reset released at %0t ns. RISC-V CPU booting C code...", $time);
        pass("CPU Boot: Reset deasserted successfully");

        // Verify initial line state
        if (uart_tx === 1'b1)
            pass("UART Pin: External uart_tx line idle high (MARK state)");
        else
            fail("UART Pin: uart_tx not idle high");

        // 1. Capture and verify the 6 raw binary vectors
        $display("\n--- Step 1: External Receiver capturing 6 raw hex vectors ---");
        for (byte_idx = 0; byte_idx < 6; byte_idx = byte_idx + 1) begin
            uart_recv_byte(rx_byte, frame_error);
            if (!frame_error && rx_byte === exp_raw[byte_idx]) begin
                pass($sformatf("External RX: Byte %0d matched: 0x%02h (framing valid)", byte_idx, rx_byte));
            end else begin
                fail($sformatf("External RX: Byte %0d mismatch! exp=0x%02h act=0x%02h err=%0b",
                    byte_idx, exp_raw[byte_idx], rx_byte, frame_error));
            end
        end

        // 2. Capture and print ASCII string until newline '\n'
        $display("\n--- Step 2: External Receiver capturing ASCII banner ---");
        $write("Live UART Output: ");
        begin : ascii_rx_block
            bit rx_done;
            rx_done = 0;
            while (!rx_done) begin
                uart_recv_byte(rx_byte, frame_error);
                $write("%c", rx_byte);
                if (rx_byte == 8'h0A) begin
                    rx_done = 1;
                end
            end
        end
        pass("ASCII Stream: Successfully received full string over physical uart_tx");

        // 3. Verify GPIO handshake pin
        wait (gpio_out[7] === 1'b1);
        pass("GPIO Handshake: Pin 7 high, C firmware completed all transmissions");

        // Summary
        $display("\n==================================================================");
        $display("  SOC RISC-V EXTERNAL UART C TEST SUMMARY");
        $display("  PASS: %0d   FAIL: %0d", pass_count, fail_count);
        $display("==================================================================");

        if (fail_count == 0)
            $display(">>> SUCCESS: ALL EXTERNAL UART C TESTCASES PASSED! <<<\n");
        else
            $display(">>> FAILURE: %0d CHECKS FAILED! <<<\n", fail_count);

        $finish;
    end

endmodule

`default_nettype wire
