///////////////////////////////////////////////////////////////////////////////
// ALU/DFFRE array instance
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

module lib_alu_dffre #(
    parameter int unsigned    WIDTH = 8,
    parameter int             MODE [WIDTH-1:0] = '{default: 2},
    parameter bit [WIDTH-1:0] INIT = '0
)(
    // ALU (mode 2 ADD/SUB) I/O ports
    input  logic [WIDTH-1:0] I0,     // operant 0
    input  logic [WIDTH-1:0] I1,     // operand 1
    input  logic [WIDTH-1:0] I3,     //
    input  logic             CIN,
    output logic             COUT,
    output logic [WIDTH-1:0] SUM,
    // DFFRE I/O ports
    input  logic             CLK,    // clock
    input  logic             RESET,  // synchronous reset
    input  logic [WIDTH-1:0] D,
    input  logic             CE,
    output logic [WIDTH-1:0] Q
);

    logic [WIDTH:0] carry;

    assign carry[0] = CIN;
    assign COUT = carry[WIDTH];

    ALU #(
//        .ALU_MODE (MODE)
        .ALU_MODE (2)
    ) alu [WIDTH-1:0] (
        .I0   (I0),
        .I1   (I1),
        .I3   (I3),
        .CIN  (carry[WIDTH-1:0]),
        .COUT (carry[WIDTH-0:1]),
        .SUM  (SUM)
    );

    DFFRE #(
        .INIT  (INIT)
    ) dffre [WIDTH-1:0] (
        .D     (D),
        .CLK   (CLK),
        .CE    (CE),
        .RESET (RESET),
        .Q     (Q)
    );

endmodule: lib_alu_dffre
