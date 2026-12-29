module hyperram_cnt_tmr #(
    parameter int unsigned WIDTH = 8
) (
    input  logic             clk,
    input  logic             rst,
    input  logic             load,
    input  logic [WIDTH-1:0] val,
    input  logic             ena,
    output logic             last,
    output logic [WIDTH-1:0] cnt
);

    logic              cen;
    logic [WIDTH-0:-1] carry;
    logic [WIDTH-0: 0] sum;
    logic [WIDTH-0: 0] tmp;

    assign carry[-1] = 1'b0;
    assign cen       = ena | load;
    assign last      = tmp[WIDTH];
    assign cnt       = tmp[WIDTH-1:0];

    ALU #(
        .ALU_MODE (2)
    ) cnt_alu [WIDTH:0] (
        .I0   (       tmp ),
        .I1   ({1'b0, val}),
        .I3   (load),
        .CIN  (carry[WIDTH-1:-1]),
        .COUT (carry[WIDTH-0: 0]),
        .SUM  (       sum )
    );

    DFFRE #(
        .INIT  (1'b0)
    ) cnt_ff [WIDTH:0] (
        .D     (sum),
        .CLK   (clk),
        .CE    (cen),
        .RESET (rst),
        .Q     (tmp)
    );

endmodule: hyperram_cnt_tmr
