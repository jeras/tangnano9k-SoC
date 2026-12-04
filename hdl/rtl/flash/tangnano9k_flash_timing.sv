///////////////////////////////////////////////////////////////////////////////
// Tang Nano 9k timing check for the embedded flash controller
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

module tangnano9k_flash_timing #(
    // oscillator frequency
    parameter  longint FREQUENCY = 27_000_000  // 27MHz
)(
    input  logic       XTAL_IN,
    input  logic [2:1] S,
    output logic [6:1] LED
);

    // byte address width
    localparam int unsigned ADDR_WIDTH = 17;
    // data width (based on flash data bus width)
    localparam int unsigned DATA_WIDTH = 32;

    // local system signals
    logic clk;
    logic rst;

    // FSM table
    localparam int unsigned TABLE_LENGTH = 16;

    logic [$clog2(TABLE_LENGTH)-1:0] fsm_index;

    logic [ADDR_WIDTH-1:0] fsm_table [0:TABLE_LENGTH-1] = '{
        //     876543210 43210 10
        0: 17'b000000000_00000_00,  // 17'{9'd255, 5'd63, 2'd0} first
        1: 17'b100101111_11111_00,  // 17'{9'd303, 5'd63, 2'd0} last
        2: 17'b011111111_11111_00,  // 17'{9'd255, 5'd63, 2'd0} mostly ones
        3: 17'b100000000_00000_00,  // 17'{9'd256, 5'd00, 2'd0} mostly zeros
        default: '0
    };

    // Flash interface
    logic                  flash_req_transfer;

    logic                  flash_req_valid;
    logic [ADDR_WIDTH-1:0] flash_req_addr ;
    logic                  flash_req_ready;
    logic [DATA_WIDTH-1:0] flash_rdt_data ;

///////////////////////////////////////////////////////////////////////////////
// system signals
///////////////////////////////////////////////////////////////////////////////

    // global set/reset (active low)
    GSR GSR (1'b1);

    // system clock
    assign clk = XTAL_IN;

    // system reset
    assign rst = ~S[1];  // buttons are active low

    // LED-s
    assign LED[1] = ~rst;              // reset signal
    assign LED[2] = ~flash_req_ready;  // start button
    assign LED[5] = ~^flash_rdt_data;  // flash read data XOR

///////////////////////////////////////////////////////////////////////////////
// test FSM
///////////////////////////////////////////////////////////////////////////////

    always_ff @(posedge clk, posedge rst)
    if (rst) begin
        // system bus
        flash_req_valid <= 1'b0;
        // table index
        fsm_index <= 'd0;
    end else begin
        // system bus
        flash_req_valid <= 1'b1;
        // table index
        if (flash_req_transfer) begin
            fsm_index <= fsm_index + 'd1;
        end
    end

    assign flash_req_addr = fsm_table[fsm_index];

    assign flash_req_transfer = flash_req_valid & flash_req_ready;

///////////////////////////////////////////////////////////////////////////////
// embedded flash controller instance
///////////////////////////////////////////////////////////////////////////////

    embedded_flash_controller #(
`ifndef YOSYS_SLANG
        .PROTOCOL_CYCLES   (1),
        .PROTOCOL_REGISTER (1'b0)
`endif
    ) flash_ctrl (
        // system signals
        .clk  (clk),
        .rst  (rst),
        // system bus
        .bus_req_valid  (flash_req_valid),
        .bus_req_addr   (flash_req_addr ),
        .bus_req_ready  (flash_req_ready),
        .bus_rdt_data   (flash_rdt_data )
    );

endmodule: tangnano9k_flash_timing
