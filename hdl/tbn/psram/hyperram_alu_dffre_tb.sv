///////////////////////////////////////////////////////////////////////////////
// HyperRAM counter/timer testbench
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

module hyperram_alu_dffre_tb #(
    parameter int unsigned WIDTH = 8
);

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

    hyperram_cnt_tmr #(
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

///////////////////////////////////////////////////////////////////////////////
// DUT test sequence
///////////////////////////////////////////////////////////////////////////////

    // clock
    initial CLK = 1'b1;
    always #5ns CLK = ~CLK;

    // test sequence
    initial begin
        // reset sequence
        RESET <= 1'b1;
        @(posedge CLK);
        RESET <= 1'b0;

        // load initial value
        
    end

endmodule: hyperram_alu_dffre_tb
