///////////////////////////////////////////////////////////////////////////////
// ALU/DFFRE array instance testbench
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

module lib_alu_dffre_tb #(
    parameter int unsigned WIDTH = 8
);

    // global set/reset
    logic             gsr = 1'b0;

    // ALU
    logic [WIDTH-1:0] I0   ;
    logic [WIDTH-1:0] I1   ;
    logic [WIDTH-1:0] I3   ;
    logic             CIN  ;
    logic             COUT ;
    logic [WIDTH-1:0] SUM  ;
    // DFFRE
    logic             CLK  ;
    logic             RESET;
    logic [WIDTH-1:0] D    ;
    logic             CE   ;
    logic [WIDTH-1:0] Q    ;

///////////////////////////////////////////////////////////////////////////////
// DUT instance and configuration
///////////////////////////////////////////////////////////////////////////////

    // global set/reset
    GSR GSR(gsr);

    // DUT instance
    lib_alu_dffre #(
        .WIDTH (WIDTH),
        .INIT  ('0)
    ) dut (
        // ALU
        .I0    (I0   ),
        .I1    (I1   ),
        .I3    (I3   ),
        .CIN   (CIN  ),
        .COUT  (COUT ),
        .SUM   (SUM  ),
        // DFFRE
        .CLK   (CLK  ),
        .RESET (RESET),
        .D     (D    ),
        .CE    (CE   ),
        .Q     (Q    )
    );

    // connect ALU.SUM output to DFFRE.D input
    assign D = SUM;

    // connect DFFRE.Q to ALU.I0
    assign I0 = Q;

///////////////////////////////////////////////////////////////////////////////
// DUT test sequence
///////////////////////////////////////////////////////////////////////////////

    // global set/reset
    initial begin
        #5ns;
        gsr <= 1'b1;
    end

    // clock
    initial CLK = 1'b1;
    always #5ns CLK = ~CLK;

    // test sequence
    initial begin
        // idle inputs
        #1ns;
        CE    <= 1'b0;
        I1    <= '0;
        I3    <= '0;
        CIN   <= 1'b0;
        // reset sequence
        RESET <= 1'b1;
        repeat(4) @(posedge CLK);
        RESET <= 1'b0;
        repeat(4) @(posedge CLK);

        // load initial value
        I1 <= 'd33;
        CE <= 1'b1;
        I3 <= '1;
        @(posedge CLK);
        I1 <= '0;
        CE <= 1'b0;
        I3 <= '0;
        repeat(4) @(posedge CLK);

        // end simulation
        $finish();
    end

    // write waveform file
    initial
    begin
`ifdef QUESTA
        $dumpfile("lib_alu_dffre_tb.vcd");
        $dumpvars(0);
`else
        $dumpfile("lib_alu_dffre_tb.fst");
        $dumpvars(0);
`endif
    end

endmodule: lib_alu_dffre_tb
