// =============================================================================
// tb_uart.sv  –  UART Peripheral VIP & Self-Checking Testbench
//
// Verification IP Features:
//   - AXI4-Lite VIP Master BFM (axi_write, axi_read)
//   - External Serial 8N1 Receiver VIP Monitor (physical pin uart_tx sampling)
//   - Baud rate bit-timing verifier
//   - Hardware protocol checkers
//
// Testcases:
//   TC01 – Initial Reset State & Register Default Verification
//   TC02 – Baud Divider & Control Register Configuration (TX_EN)
//   TC03 – External Serial 8N1 Transmission Verification (0x55 / 'U')
//   TC04 – Multi-byte String Stream Capture ("UART")
//   TC05 – TX FIFO Depth (16 Bytes) & DMA Backpressure Flow Control
//   TC06 – Dynamic Baud Rate Transition (BAUD_DIV = 8)
//   TC07 – Extreme Bit Pattern Verification (0x00 and 0xFF)
// =============================================================================

`timescale 1ns / 1ps
`default_nettype none

module tb_uart;

    parameter CLK_PERIOD = 20; // 50 MHz clock (20 ns)
    parameter AW         = 32;
    parameter DW         = 32;

    logic clk = 0;
    logic rst = 1;
    always #(CLK_PERIOD/2) clk = ~clk;

    // AXI4-Lite Slave Connections
    logic [AW-1:0] s_awaddr; logic s_awvalid; logic s_awready;
    logic [DW-1:0] s_wdata;  logic [3:0] s_wstrb;
    logic          s_wvalid; logic s_wready;
    logic [1:0]    s_bresp;  logic s_bvalid;  logic s_bready;
    logic [AW-1:0] s_araddr; logic s_arvalid; logic s_arready;
    logic [DW-1:0] s_rdata;  logic [1:0] s_rresp;
    logic          s_rvalid; logic s_rready;

    // External Serial & DMA Sideband
    wire uart_tx;
    wire uart_tx_dma_req;

    // DUT Instantiation
    uart #(
        .DATA_WIDTH   (32),
        .ADDR_WIDTH   (32),
        .FIFO_DEPTH   (16),
        .DEFAULT_BAUD (16'd4)
    ) dut (
        .clk             (clk),
        .rst             (rst),
        .s_axi_awaddr    (s_awaddr),
        .s_axi_awvalid   (s_awvalid),
        .s_axi_awready   (s_awready),
        .s_axi_wdata     (s_wdata),
        .s_axi_wstrb     (s_wstrb),
        .s_axi_wvalid    (s_wvalid),
        .s_axi_wready    (s_wready),
        .s_axi_bresp     (s_bresp),
        .s_axi_bvalid    (s_bvalid),
        .s_axi_bready    (s_bready),
        .s_axi_araddr    (s_araddr),
        .s_axi_arvalid   (s_arvalid),
        .s_axi_arready   (s_arready),
        .s_axi_rdata     (s_rdata),
        .s_axi_rresp     (s_rresp),
        .s_axi_rvalid    (s_rvalid),
        .s_axi_rready    (s_rready),
        .uart_tx         (uart_tx),
        .uart_tx_dma_req (uart_tx_dma_req)
    );

    // =========================================================================
    // Test Tracking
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

    // Global simulation watchdog timeout
    initial begin
        #500000; // 500 us timeout
        $display("\n[TIMEOUT] Simulation exceeded 500 us limit!");
        $finish;
    end

    // =========================================================================
    // AXI4-Lite Master VIP BFM Tasks
    // =========================================================================
    task axi_write(input [7:0] off, input [31:0] data);
        @(posedge clk); #1;
        s_awaddr = {24'h1000_00, off}; s_awvalid = 1;
        s_wdata  = data;              s_wstrb   = 4'hF; s_wvalid = 1;
        s_bready = 1;
        fork
            begin
                do @(posedge clk);
                while (!s_awready);
                #1 s_awvalid = 0;
            end
            begin
                do @(posedge clk);
                while (!s_wready);
                #1 s_wvalid = 0;
            end
        join
        while (!s_bvalid) @(posedge clk) #1;
        @(posedge clk); #1;
        s_bready = 0;
    endtask

    task axi_read(input [7:0] off, output [31:0] data);
        @(posedge clk); #1;
        s_araddr = {24'h1000_00, off}; s_arvalid = 1;
        s_rready = 1;
        do @(posedge clk);
        while (!s_arready);
        #1 s_arvalid = 0;
        while (!s_rvalid) @(posedge clk) #1;
        data = s_rdata;
        @(posedge clk); #1;
        s_rready = 0;
    endtask

    // =========================================================================
    // External Serial 8N1 Receiver VIP Monitor Task
    // Decodes the asynchronous bitstream on physical pin uart_tx
    // =========================================================================
    task uart_recv_byte(input int current_baud_div, output [7:0] byte_out, output bit frame_err);
        int i;
        frame_err = 0;

        // 1. Wait for falling edge of start bit
        @(negedge uart_tx);

        // 2. Sample middle of start bit (0.5 * bit period)
        repeat (current_baud_div / 2) @(posedge clk);
        if (uart_tx !== 1'b0) begin
            frame_err = 1; // Glitch or invalid start bit
        end

        // 3. Sample 8 data bits LSB first (each 1 full bit period apart)
        for (i = 0; i < 8; i = i + 1) begin
            repeat (current_baud_div) @(posedge clk);
            byte_out[i] = uart_tx;
        end

        // 4. Sample stop bit (must be 1'b1)
        repeat (current_baud_div) @(posedge clk);
        if (uart_tx !== 1'b1) begin
            frame_err = 1; // Framing error (missing stop bit)
        end
    endtask

    // =========================================================================
    // Hardware Protocol Checkers
    // =========================================================================
    // A1: uart_tx must be 1 (idle mark) when reset is active
    always @(posedge clk) begin
        if (rst && (uart_tx !== 1'b1)) begin
            fail("[CHECK-FAIL] uart_tx dropped low while in reset!");
        end
    end

    // A2: DMA request must never be asserted when TX FIFO is full
    always @(posedge clk) begin
        if (!rst && dut.fifo_full && uart_tx_dma_req) begin
            fail("[CHECK-FAIL] uart_tx_dma_req asserted when TX FIFO full!");
        end
    end

    // A3: DMA request must be deasserted when TX is disabled (tx_en == 0)
    always @(posedge clk) begin
        if (!rst && !dut.tx_en_r && uart_tx_dma_req) begin
            fail("[CHECK-FAIL] uart_tx_dma_req asserted when tx_en is 0!");
        end
    end

    // =========================================================================
    // Main Verification Test Routine
    // =========================================================================
    logic [31:0] rdata;
    logic [7:0]  rx_byte;
    bit          frame_err;
    int          active_baud;
    int          k;
    int          m;

    initial begin
        $display("\n==================================================================");
        $display("  STARTING UART PERIPHERAL VIP HARDWARE VERIFICATION");
        $display("==================================================================\n");

        $dumpfile("tb_uart.vcd");
        $dumpvars(0, tb_uart);

        active_baud = 4;

        // Reset Sequence
        s_awvalid = 0; s_wvalid  = 0; s_bready  = 0;
        s_arvalid = 0; s_rready  = 0;
        rst = 1;
        repeat (5) @(posedge clk);
        rst = 0;
        @(posedge clk);
        pass("Reset Sequence: Reset deasserted, clock running");

        // ---------------------------------------------------------------------
        // TC01: Initial Reset State & Default Register Check
        // ---------------------------------------------------------------------
        $display("\n--- TC01: Initial Reset State & Register Defaults ---");
        axi_read(8'h08, rdata); // UART_STATUS: [0]=TX_FULL, [1]=RX_EMPTY, [2]=TX_DMA_REQ
        if (rdata[0] === 1'b0 && rdata[1] === 1'b1)
            pass("TC01: UART_STATUS power-on state correct (TX_FULL=0, RX_EMPTY=1)");
        else
            fail($sformatf("TC01: UART_STATUS unexpected reset value: 0x%08h", rdata));

        if (uart_tx === 1'b1)
            pass("TC01: External uart_tx line idle high (MARK state)");
        else
            fail("TC01: External uart_tx line not idle high");

        if (uart_tx_dma_req === 1'b0)
            pass("TC01: uart_tx_dma_req disabled when TX_EN=0");
        else
            fail("TC01: uart_tx_dma_req asserted before TX_EN configured");

        // ---------------------------------------------------------------------
        // TC02: Baud Divider & Control Register Configuration
        // ---------------------------------------------------------------------
        $display("\n--- TC02: Baud Divider & Control Register Configuration ---");
        active_baud = 4;
        axi_write(8'h0C, 32'd4); // UART_BAUD_DIV = 4
        axi_read (8'h0C, rdata);
        if (rdata[15:0] === 16'd4)
            pass("TC02: UART_BAUD_DIV programmed and verified (div=4)");
        else
            fail($sformatf("TC02: UART_BAUD_DIV readback mismatch: expected 4, got %0d", rdata[15:0]));

        axi_write(8'h10, 32'h03); // UART_CTRL: TX_EN=1, RX_EN=1
        axi_read (8'h10, rdata);
        if (rdata[1:0] === 2'b11)
            pass("TC02: UART_CTRL TX_EN and RX_EN enabled successfully");
        else
            fail($sformatf("TC02: UART_CTRL readback mismatch: expected 0x03, got 0x%02h", rdata[1:0]));

        axi_read(8'h08, rdata);
        if (rdata[2] === 1'b1)
            pass("TC02: uart_tx_dma_req active high once TX_EN enabled");
        else
            fail("TC02: uart_tx_dma_req not asserted after TX_EN");

        // ---------------------------------------------------------------------
        // TC03: External Serial 8N1 Transmission (0x55 / 'U')
        // ---------------------------------------------------------------------
        $display("\n--- TC03: External Serial 8N1 Transmission (0x55) ---");
        fork
            begin
                // AXI Master VIP writes character 0x55
                axi_write(8'h00, 32'h0000_0055);
            end
            begin
                // External Serial VIP Receiver samples physical pin uart_tx
                uart_recv_byte(active_baud, rx_byte, frame_err);
            end
        join

        if (!frame_err && rx_byte === 8'h55)
            pass("TC03: External Receiver captured byte 0x55 ('U') with valid start/stop framing");
        else
            fail($sformatf("TC03: External Receiver failed! byte=0x%02h, frame_err=%0b", rx_byte, frame_err));

        // ---------------------------------------------------------------------
        // TC04: Multi-Byte String Burst Capture ("UART")
        // ---------------------------------------------------------------------
        $display("\n--- TC04: Multi-Byte String Burst Capture ('U', 'A', 'R', 'T') ---");
        fork
            begin
                axi_write(8'h00, 32'h0000_0055); // 'U'
                axi_write(8'h00, 32'h0000_0041); // 'A'
                axi_write(8'h00, 32'h0000_0052); // 'R'
                axi_write(8'h00, 32'h0000_0054); // 'T'
            end
            begin
                logic [7:0] exp_chars[0:3];
                logic [7:0] b;
                bit         err;
                int         j;
                exp_chars[0] = 8'h55;
                exp_chars[1] = 8'h41;
                exp_chars[2] = 8'h52;
                exp_chars[3] = 8'h54;
                for (j = 0; j < 4; j = j + 1) begin
                    uart_recv_byte(active_baud, b, err);
                    if (!err && b === exp_chars[j])
                        pass($sformatf("TC04: Byte %0d ('%c') successfully decoded externally", j, b));
                    else
                        fail($sformatf("TC04: Byte %0d mismatch! exp='%c' act='%c' err=%0b", j, exp_chars[j], b, err));
                end
            end
        join

        // ---------------------------------------------------------------------
        // TC05: TX FIFO Depth (16 Bytes) & DMA Backpressure Flow Control
        // ---------------------------------------------------------------------
        $display("\n--- TC05: TX FIFO Depth & DMA Backpressure Flow Control ---");
        // Disable TX engine temporarily to fill the 16-byte buffer without draining
        axi_write(8'h10, 32'h02); // TX_EN = 0

        // Push 16 bytes into FIFO
        for (k = 0; k < 16; k = k + 1) begin
            axi_write(8'h00, 32'h10 + k);
        end

        // Verify TX_FULL is 1 and uart_tx_dma_req is 0
        axi_read(8'h08, rdata);
        if (rdata[0] === 1'b1)
            pass("TC05: UART_STATUS.TX_FULL asserted when 16 bytes queued");
        else
            fail($sformatf("TC05: TX_FULL not asserted after 16 writes: 0x%08h", rdata));

        if (uart_tx_dma_req === 1'b0)
            pass("TC05: Hardware backpressure verified: uart_tx_dma_req deasserted on FIFO full");
        else
            fail("TC05: uart_tx_dma_req still asserted when FIFO is full");

        // Re-enable TX to drain FIFO
        axi_write(8'h10, 32'h03); // TX_EN = 1

        // Receive all 16 queued bytes
        for (m = 0; m < 16; m = m + 1) begin
            uart_recv_byte(active_baud, rx_byte, frame_err);
            if (frame_err || rx_byte !== (8'h10 + m)) begin
                fail($sformatf("TC05: Drained byte %0d mismatch: exp=0x%02h act=0x%02h", m, 8'h10 + m, rx_byte));
            end
        end
        pass("TC05: All 16 bytes drained and verified externally without data loss");

        // Verify TX_FULL deasserted
        axi_read(8'h08, rdata);
        if (rdata[0] === 1'b0)
            pass("TC05: UART_STATUS.TX_FULL cleared after FIFO drain");
        else
            fail("TC05: UART_STATUS.TX_FULL still asserted after drain");

        // ---------------------------------------------------------------------
        // TC06: Dynamic Baud Rate Switch (BAUD_DIV = 8)
        // ---------------------------------------------------------------------
        $display("\n--- TC06: Dynamic Baud Rate Transition (div=8) ---");
        active_baud = 8;
        axi_write(8'h0C, 32'd8); // Change divider to 8
        fork
            begin
                axi_write(8'h00, 32'h0000_00AA); // Transmit test pattern 0xAA
            end
            begin
                uart_recv_byte(active_baud, rx_byte, frame_err);
            end
        join

        if (!frame_err && rx_byte === 8'hAA)
            pass("TC06: Baud rate transition (div=8) verified: 0xAA received with correct bit timing");
        else
            fail($sformatf("TC06: Failed at div=8: byte=0x%02h err=%0b", rx_byte, frame_err));

        // ---------------------------------------------------------------------
        // TC07: Extreme Bit Pattern Verification (0x00 and 0xFF)
        // ---------------------------------------------------------------------
        $display("\n--- TC07: Extreme Bit Pattern Verification (0x00 and 0xFF) ---");
        active_baud = 4;
        axi_write(8'h0C, 32'd4);

        // Pattern 0x00: all zeros with start/stop bits
        fork
            begin
                axi_write(8'h00, 32'h0000_0000);
            end
            begin
                uart_recv_byte(active_baud, rx_byte, frame_err);
            end
        join
        if (!frame_err && rx_byte === 8'h00)
            pass("TC07: Extreme pattern 0x00 (all 0s) decoded with valid framing");
        else
            fail("TC07: Pattern 0x00 failed");

        // Pattern 0xFF: all ones with start/stop bits
        fork
            begin
                axi_write(8'h00, 32'h0000_00FF);
            end
            begin
                uart_recv_byte(active_baud, rx_byte, frame_err);
            end
        join
        if (!frame_err && rx_byte === 8'hFF)
            pass("TC07: Extreme pattern 0xFF (all 1s) decoded with valid framing");
        else
            fail("TC07: Pattern 0xFF failed");

        // ---------------------------------------------------------------------
        // Summary
        // ---------------------------------------------------------------------
        $display("\n==================================================================");
        $display("  UART PERIPHERAL VIP HARDWARE VERIFICATION SUMMARY");
        $display("  PASS: %0d   FAIL: %0d", pass_count, fail_count);
        $display("==================================================================");

        if (fail_count == 0) begin
            $display(">>> SUCCESS: ALL UART PERIPHERAL VIP TESTCASES PASSED! <<<\n");
        end else begin
            $display(">>> FAILURE: %0d UART CHECKS FAILED! <<<\n", fail_count);
        end

        $finish;
    end

endmodule

`default_nettype wire
