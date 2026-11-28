///////////////////////////////////////////////////////////////////////////////
// Tang Nano 9k demo for the embedded flash controller testbench
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

`timescale 1ns/1ps

module tangnano9k_flash_demo_tb #(
`ifdef DEBUG
    parameter  int unsigned TEST_SIZE = 304*64*4,
    localparam int unsigned DEBOUNCE_LENGTH = 27,
    parameter  longint      BAUDRATE = 3_000_000
`else
    // test the entire FLASH608K
    parameter  int unsigned TEST_SIZE = 304*64*4,
    // debounce counter length (frequency * time)
    localparam int unsigned DEBOUNCE_LENGTH = 270000,  // 27MHz * 10ms
    // UART baudrate
    parameter  longint      BAUDRATE = 115_200
`endif
);

    logic       XTAL_IN;
    logic [2:1] S = 2'b11;
    wire  [6:1] LED;
    wire        FPGA_RX;
    wire        FPGA_TX;

    localparam realtime XTAL_PERIOD = 1s / 27_000_000;

    // clock source
    initial                  XTAL_IN = 1'b0;
    always #(XTAL_PERIOD/2)  XTAL_IN = ~XTAL_IN;

    // button press
    initial begin
        S = 2'b11;

        // short "reset" button press
        repeat(3*DEBOUNCE_LENGTH)  @(posedge XTAL_IN);
        S[1] <= 1'b0;
        repeat(3*DEBOUNCE_LENGTH)  @(posedge XTAL_IN);
        S[1] <= 1'b1;
        repeat(3*DEBOUNCE_LENGTH)  @(posedge XTAL_IN);

        // UART dump enable
        uart.start("", "uart_rx.txt");

        // sent start request over UART
        uart.tx("\n");

//        // short "run" button press
//        repeat(2*DEBOUNCE_LENGTH)  @(posedge XTAL_IN);
//        S[2] <= 1'b0;
//        repeat(2*DEBOUNCE_LENGTH)  @(posedge XTAL_IN);
//        S[2] <= 1'b1;

        // wait for LED to indicate the end of the test
        @(posedge LED[3])
        repeat(4)  @(posedge XTAL_IN);
        // end simulation
        #10ms;
//        $finish();
    end

    // simulation timeout for debugging purposes
    initial begin
`ifdef DEBUG
        repeat(2000)  @(posedge XTAL_IN);
`else
//        #1ms;
        #500ms;
`endif
        $finish();
    end

    // waveform dump
    initial begin
`ifdef QUESTA
        $dumpfile("tangnano9k_flash_demo_tb.vcd");
        $dumpvars(0, tangnano9k_flash_demo_tb);
`else
        $dumpfile("tangnano9k_flash_demo_tb.fst");
        $dumpvars(0, tangnano9k_flash_demo_tb);
`ifdef NETLIST
`else
        for (int i=0; i<4; i++) $dumpvars(0, demo.sram_mem[i]);
`endif
`endif
    end

    // Flash array initialization
    initial begin
        int flash_file;
        int status;  // status[8-1:0] contains a character from the file
        bit [4-1:0][8-1:0] data;
        flash_file = $fopen("incrementing_lines.txt", "rb");
        for (int unsigned x=0; x<304; x++) begin
            for (int unsigned y=0; y<64; y++) begin
                // filling a word from the file (little endian)
                for (int unsigned b=0; b<4; b++) begin
                    status = $fgetc(flash_file);
                    data[b] = status[8-1:0];
                end
                // writing the data word into Flash
`ifdef NETLIST
`else
                demo.flash_ctrl.flash.MEM_DATA[x[9:0]][y[5:0]] = data;
`endif
            end
        end
        $fclose(flash_file);
    end

`ifdef NETLIST
    initial begin
        $sdf_annotate("../../fpga/gowin_ide/flash/impl/pnr/tangnano9k_flash_demo.sdf", demo);
    end

    // test RTL instance
    tangnano9k_flash_demo #(
`else
    // test RTL instance
    tangnano9k_flash_demo #(
        .TEST_SIZE       (TEST_SIZE),
        .BAUDRATE        (BAUDRATE),
        .DEBOUNCE_LENGTH (DEBOUNCE_LENGTH)
`endif
    ) demo (
        .XTAL_IN (XTAL_IN),
        .S       (S      ),
        .LED     (LED    ),
        .FPGA_RX (FPGA_RX),
        .FPGA_TX (FPGA_TX)
    );

    // UART model (receiver)
    uart_model #(
        .BAUDRATE (BAUDRATE)
    ) uart (
        .TXD (FPGA_RX),
        .RXD (FPGA_TX)
    );

endmodule: tangnano9k_flash_demo_tb
