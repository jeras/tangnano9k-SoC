///////////////////////////////////////////////////////////////////////////////
// Tang Nano 9k demo for the embedded flash controller testbench
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

`timescale 1ns/1ps

module tangnano9k_flash_timing_tb #(
    parameter int unsigned FREQUENCY = 27_000_000
);

    logic       XTAL_IN;
    logic [2:1] S = 2'b11;
    wire  [6:1] LED;

    localparam realtime XTAL_PERIOD = 1s / FREQUENCY;

    // clock source
    initial                  XTAL_IN = 1'b0;
    always #(XTAL_PERIOD/2)  XTAL_IN = ~XTAL_IN;

    // button press
    initial begin
        S = 2'b11;

        // short "reset" button press
        repeat(4)  @(posedge XTAL_IN);
        S[1] <= 1'b0;
        repeat(4)  @(posedge XTAL_IN);
        S[1] <= 1'b1;

        // end simulation
        repeat(32)  @(posedge XTAL_IN);
        $finish();
    end

    // waveform dump
    initial begin
`ifdef QUESTA
        $dumpfile("tangnano9k_flash_timing_tb.vcd");
        $dumpvars(0, tangnano9k_flash_timing_tb);
`else
        $dumpfile("tangnano9k_flash_timing_tb.fst");
        $dumpvars(0, tangnano9k_flash_timing_tb);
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
                demo.flash_ctrl.flash.MEM_DATA[x[9:0]][y[5:0]] = data;
            end
        end
        $fclose(flash_file);
    end

    initial begin
        $sdf_annotate("../../fpga/gowin_ide/flash/impl/pnr/tangnano9k_flash_timing.sdf", demo);
    end

    // test RTL instance
    tangnano9k_flash_timing #(
        .FREQUENCY (FREQUENCY)
    ) demo (
        .XTAL_IN (XTAL_IN),
        .S       (S      ),
        .LED     (LED    ),
        .FPGA_RX (FPGA_RX),
        .FPGA_TX (FPGA_TX)
    );

endmodule: tangnano9k_flash_timing_tb
