///////////////////////////////////////////////////////////////////////////////
// embedded flash controller
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

module embedded_flash_controller #(
    // flash size/width parameters
    parameter  int unsigned SIZE = 608_000 / 32,
    parameter  int unsigned DATA_WIDTH = 32,
    parameter  int unsigned XADR_WIDTH = 9,
    parameter  int unsigned YADR_WIDTH = 6,
    parameter  int unsigned ADDR_WIDTH = XADR_WIDTH + YADR_WIDTH + $clog2(DATA_WIDTH/8),
    // flash protocol parameters
    parameter  int unsigned PROTOCOL_CYCLES   = 1,    // number of cycles (high clock rates are not supported yet)
    parameter  bit          PROTOCOL_REGISTER = 1'b0  // read data register
)(
    // system signals
    input  logic clk,
    input  logic rst,
    // system bus
    input  logic                  bus_req_valid,
    input  logic [ADDR_WIDTH-1:0] bus_req_addr ,  // byte address
    output logic                  bus_req_ready,
    output logic [DATA_WIDTH-1:0] bus_rdt_data    // read data
);

///////////////////////////////////////////////////////////////////////////////
// system bus logic
///////////////////////////////////////////////////////////////////////////////

    logic bus_req_transfer = bus_req_valid & bus_req_ready;

///////////////////////////////////////////////////////////////////////////////
// embedded flash signals and instance
///////////////////////////////////////////////////////////////////////////////

    // embedded flash controller interface signals
    logic [DATA_WIDTH-1:0] flash_dout;
    logic [DATA_WIDTH-1:0] flash_din;
    logic [XADR_WIDTH-1:0] flash_xadr/*synthesis syn_preserve = 1*/;
    logic [YADR_WIDTH-1:0] flash_yadr/*synthesis syn_preserve = 1*/;
    logic                  flash_xe/*synthesis syn_preserve = 1*/;
    logic                  flash_ye/*synthesis syn_preserve = 1*/;
    logic                  flash_se/*synthesis syn_preserve = 1*/;
    logic                  flash_prog  = 1'b0;
    logic                  flash_erase = 1'b0;
    logic                  flash_nvstr = 1'b0;

    // embedded flash interface instance
    (* keep *)
    FLASH608K flash (
        .XADR  (flash_xadr),
        .YADR  (flash_yadr),
        .XE    (flash_xe),
        .YE    (flash_ye),
        .SE    (flash_se),
        .ERASE (flash_erase),
        .PROG  (flash_prog),
        .NVSTR (flash_nvstr),
        .DIN   (flash_din),
        .DOUT  (flash_dout)
    );

///////////////////////////////////////////////////////////////////////////////
// address and address enable registers
///////////////////////////////////////////////////////////////////////////////

    // XADR registers
    DFFE #(
        .INIT (1'b0)
    ) embedded_flash_controller_xadr [XADR_WIDTH-1:0] (
        .D   (bus_req_addr[$clog2(DATA_WIDTH/8)+YADR_WIDTH+:XADR_WIDTH]),
        .CLK (clk),
        .CE  (bus_req_valid),
        .Q   (flash_xadr)
    );

    // YADR registers
    DFFE #(
        .INIT (1'b0)
    ) embedded_flash_controller_yadr [YADR_WIDTH-1:0] (
        .D   (bus_req_addr[$clog2(DATA_WIDTH/8)           +:YADR_WIDTH]),
        .CLK (clk),
        .CE  (bus_req_valid),
        .Q   (flash_yadr)
    );

    logic flash_enable;

    // flash address enable
    DFFR #(
        .INIT (1'b0)
    ) embedded_flash_controller_enable (
        .D     (bus_req_valid),
        .CLK   (clk),
        .RESET (rst),
        .Q     (flash_enable)
    );

    // both XE/YE are driven by flash_enable
    assign flash_xe = flash_enable;
    assign flash_ye = flash_enable;

///////////////////////////////////////////////////////////////////////////////
// protocol FSM
///////////////////////////////////////////////////////////////////////////////

    generate
    case (PROTOCOL_CYCLES)

        // 1 clock period access protocol
        1: begin: cyc_1

            logic flash_detect_pos;
            logic flash_detect_buf;
            logic flash_detect_neg;
            logic flash_detect;

            // flash detect toggling on rising clock edge
            DFFR #(
                .INIT (1'b0)
            ) embedded_flash_controller_pos (
                .D     (bus_req_valid ^ flash_detect_pos),
                .CLK   (clk),
                .RESET (rst),
                .Q     (flash_detect_pos)
            );

            // delay buffer for the rising edge of SE
            LUT4 #(
                .INIT (16'b0000_0000_0000_0010)
            ) embedded_flash_controller_buf (
                .F  (flash_detect_buf),
                .I0 (flash_detect_pos),
                .I1 (1'b0),
                .I2 (1'b0),
                .I3 (1'b0)
            );

            // negedge clocked follower of flash_detect_pos
            DFFNR #(
                .INIT (1'b0)
            ) embedded_flash_controller_neg (
                .D     (flash_detect_buf),
                .CLK   (clk),
                .RESET (rst),
                .Q     (flash_detect_neg)
            );

            // SE is the XOR of posedge/negedge toggling signals
            LUT4 #(
                .INIT (16'b0000_0000_0000_0110)
            ) embedded_flash_controller_xor (
                .F  (flash_detect),
                .I0 (flash_detect_buf),
                .I1 (flash_detect_neg),
                .I2 (1'b0),
                .I3 (1'b0)
            );

            // model LUT propagation delay for simulation
            assign #1 flash_se = flash_detect;

            // single clock period protocol is always ready
            assign bus_req_ready = 1'b1;

        end: cyc_1

        // 2+ clock period access protocol
        default: begin: cyc_n

            logic       fsm_start;  // FSM start
            logic [1:0] fsm_pulse;  // cycle first pulse

            // Flash detect pulse
            DFFR #(
                .INIT (1'b0)
            ) embedded_flash_controller_pls (
                .D     (bus_req_valid & fsm_start),
                .CLK   (clk),
                .RESET (rst),
                .Q     (fsm_pulse[0])
            );

            // Flash SE signal delay buffer
            LUT4 #(
                .INIT (16'b0000_0000_0000_0010)
            ) embedded_flash_controller_buf [1:0] (
                .F  ({flash_se, fsm_pulse[1]}),
                .I0 ({fsm_pulse}),
                .I1 (1'b0),
                .I2 (1'b0),
                .I3 (1'b0)
            );

            // protocol FSM
            if (PROTOCOL_CYCLES == 2) begin: cyc_2

                // FSM start
                assign fsm_start = ~fsm_pulse;

                // system bus READY signal
                assign bus_req_ready = fsm_pulse;

            end: cyc_2
            else begin: cyc_n

                localparam PROTOCOL_CYCLES_LOG = $clog2(PROTOCOL_CYCLES);

                logic [PROTOCOL_CYCLES_LOG-1:0] fsm_counter = 'd0;  // cycle counter

                // FSM start
                assign fsm_start = ~|fsm_counter;

                // cycle counter
                always_ff @(posedge clk, posedge rst)
                if (rst) begin
                    fsm_counter <= 'd0;
                end else begin
                    if (bus_req_valid) begin
                        if (bus_req_ready)  fsm_counter <= 'd0;
                        else                fsm_counter <= fsm_counter + 'd1;
                    end
                end

                // system bus READY signal
                always_ff @(posedge clk, posedge rst)
                if (rst) begin
                    bus_req_ready <= 'd0;
                end else begin
                    bus_req_ready <= bus_req_valid & (fsm_counter == PROTOCOL_CYCLES-2);
                end

            end: cyc_n

        end: cyc_n

    endcase
    endgenerate

///////////////////////////////////////////////////////////////////////////////
// protocol response data registers (optional)
///////////////////////////////////////////////////////////////////////////////

    if (PROTOCOL_REGISTER) begin: registered

        // low segment of read data (used in placement)
        DFFE #(
            .INIT (1'b0)
        ) embedded_flash_controller_dout_l [12:0] (
            .D   (flash_dout[12:0]),
            .CLK (clk),
            .CE  (bus_req_transfer),
            .Q   (bus_rdt_data[12:0])
        );

        // high segment of read data (used in placement)
        DFFE #(
            .INIT (1'b0)
        ) embedded_flash_controller_dout_h [31:13] (
            .D   (flash_dout[31:13]),
            .CLK (clk),
            .CE  (bus_req_transfer),
            .Q   (bus_rdt_data[31:13])
        );

    end: registered
    else begin: combinational

        assign bus_rdt_data = flash_dout;

    end: combinational

endmodule: embedded_flash_controller
