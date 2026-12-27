module hyperram_cnt_tmr #(
    parameter int unsigned WIDTH = 24
) (
    input  logic             clk,
    input  logic             rst,
    input  logic             ena,
    input  logic             load,
    input  logic [WIDTH-1:0] val,
    output logic             last,
    output logic [WIDTH-1:0] cnt
);

    logic [WIDTH-1:0] alu_sum;
    logic [WIDTH:0]   carry;
    logic             ce;

    assign carry[0]  = 1'b0;
    assign ce        = ena | load;
    assign underflow = ~carry[WIDTH];

    ALU #(
        .ALU_MODE (2)
    ) cnt_alu [WIDTH-1:0] (
        .I0   (count_val),
        .I1   (val),
        .I3   (load),
        .CIN  (carry[WIDTH-1:0]),
        .COUT (carry[WIDTH:1]),
        .SUM  (alu_sum)
    );

    DFFRE #(
        .INIT  (1'b0)
    ) cnt_ff [WIDTH-1:0] (
        .D     (alu_sum),
        .CLK   (clk),
        .CE    (ce),
        .RESET (rst),
        .Q     (count_val)
    );

endmodule: hyperram_cnt_tmr