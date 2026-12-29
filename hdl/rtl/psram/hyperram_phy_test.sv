///////////////////////////////////////////////////////////////////////////////
// HyperRAM PHY test controller
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

///////////////////////////////////////////////////////////////////////////////
// | address range   | description |
// |-----------------|-------------|
// | `0x0000:0x0fff` | Data buffer. |
// | `0x1000:0x1fff` | Test control registers. |
// | `0x1800:0x18ff` | PHY control interface. |
///////////////////////////////////////////////////////////////////////////////

module hyperram_phy_test #(
    parameter  int unsigned FREQUENCY = 81_000_000,  // PHY clock frequency (integer Hz units)
    // TCB parameters
    parameter  int unsigned ADR = 13,    // address width
    parameter  int unsigned DAT = 32,    // data width
    localparam int unsigned BYT = DAT/8  // byte enable width
)(
    // system clock/reset
    input  logic           clk,          // SDR clock
    input  logic           rst,          // SDR reset
    // TCB interface: request
    input  logic           tcb_req_vld,  // handshake valid
    output logic           tcb_req_rdy,  // handshake ready
    input  logic           tcb_req_wen,  // write enable (1: write, 0: read)
    input  logic [ADR-1:0] tcb_req_adr,  // address
    input  logic [BYT-1:0] tcb_req_byt,  // byte enable
    input  logic [DAT-1:0] tcb_req_wdt,  // write data
    // TCB interface: response
    output logic [DAT-1:0] tcb_rsp_rdt,  // read data
    // PHY clock/reset
    input  logic              phy_clk,
    input  logic              phy_rst,
    // HyperRAM physical interface
    output logic [2-1:0]       O_psram_reset_n,
    output logic [2-1:0]       O_psram_ck,
    output logic [2-1:0]       O_psram_ck_n,
    output logic [2-1:0]       O_psram_cs_n,
    inout  logic [2-1:0]      IO_psram_rwds,
    inout  logic [2-1:0][7:0] IO_psram_dq
);

    // PYH interface parameters
    localparam int unsigned SIZE_LENGTH = 1024;
    localparam int unsigned SIZE_WIDTH  = $clog2(SIZE_LENGTH);
    localparam int unsigned ADDR_WIDTH  = 32;
    localparam int unsigned DATA_WIDTH  = 16;
    localparam int unsigned BYTE_WIDTH  = DATA_WIDTH/8;

///////////////////////////////////////////////////////////////////////////////
// local signals
///////////////////////////////////////////////////////////////////////////////

    // TCB signals
    logic [ADR-1:0] tcb_rsp_adr_reg;
    logic [DAT-1:0] tcb_rsp_rdt_reg;

    // control interface (separate clock domain)
    logic          ctl_valid;
    logic          ctl_ready;
    logic          ctl_write;
    logic  [6-1:0] ctl_addr ;
    logic [16-1:0] ctl_wdata;
    logic [16-1:0] ctl_rdata;

    logic          req_toggle;
    logic          cdc_toggle0;
    logic          cdc_toggle1;
    logic          cdc_toggle2;
    logic          cdc_request;

    logic                  req_brst;
    logic                  req_read;
    logic [SIZE_WIDTH-1:0] req_size;
    logic [ADDR_WIDTH-1:0] req_addr;

    // PHY interface: request
    logic [2-1:0]                 inf_req_strb ;
    logic [2-1:0]                 inf_req_done ;
    logic [2-1:0]                 inf_req_brst ;
    logic [2-1:0]                 inf_req_read ;
    logic [2-1:0][SIZE_WIDTH-1:0] inf_req_size ;
    logic [2-1:0][ADDR_WIDTH-1:0] inf_req_addr ;
    // memory PHY interface: write data
    logic [2-1:0]                 inf_wdt_strb;
    logic [2-1:0]                 inf_wdt_ena;
    logic [2-1:0]                 inf_wdt_last ;
    logic [2-1:0][BYTE_WIDTH-1:0] inf_wdt_byte ;
    logic [2-1:0][DATA_WIDTH-1:0] inf_wdt_data ;
    // memory PHY interface: read data
    logic [2-1:0]                 inf_rdt_pause;
    logic [2-1:0]                 inf_rdt_strb ;
    logic [2-1:0]                 inf_rdt_last ;
    logic [2-1:0][SIZE_WIDTH-1:0] inf_rdt_cnt  ;
    logic [2-1:0][DATA_WIDTH-1:0] inf_rdt_data ;

    // dual port buffer: system side port
    logic [2-1:0]                 buf_sys_ena;
    logic [2-1:0]                 buf_sys_wen;
    logic [2-1:0][SIZE_WIDTH-1:0] buf_sys_adr;
    logic [2-1:0][BYTE_WIDTH-1:0] buf_sys_wbt;
    logic [2-1:0][DATA_WIDTH-1:0] buf_sys_wdt;
    logic [2-1:0][DATA_WIDTH-1:0] buf_sys_rdt;
    logic [2-1:0][BYTE_WIDTH-1:0] buf_sys_rbt;

    // dual port buffer: PHY side port
    logic [2-1:0]                 buf_phy_ena;
    logic [2-1:0]                 buf_phy_wen;
    logic [2-1:0][SIZE_WIDTH-1:0] buf_phy_adr;
    logic [2-1:0][BYTE_WIDTH-1:0] buf_phy_wbt;
    logic [2-1:0][DATA_WIDTH-1:0] buf_phy_wdt;
    logic [2-1:0][DATA_WIDTH-1:0] buf_phy_rdt;
    logic [2-1:0][BYTE_WIDTH-1:0] buf_phy_rbt;

///////////////////////////////////////////////////////////////////////////////
// dual port buffer
///////////////////////////////////////////////////////////////////////////////

    DPX9B #(
        // port A
        .READ_MODE0  (1'b0),
        .READ_MODE1  (1'b1),
        .WRITE_MODE0 (2'b00),
        .WRITE_MODE1 (2'b00),
        .BIT_WIDTH_0 (18),
        .BIT_WIDTH_1 (18),
        .BLK_SEL_0   (3'b000),
        .BLK_SEL_1   (3'b000),
        .RESET_MODE  ("SYNC")
    ) bufffer [2-1:0] (
        // port A
        .CLKA     (clk),
        .RESETA   (rst),
        .BLKSELA  (3'b000),
        .OCEA     (1'b1),
        .CEA      ( buf_sys_ena),
        .WREA     ( buf_sys_wen),
        .ADA      ({buf_sys_adr[1], 4'b0000, buf_sys_adr[0], 4'b0000}),
        .DIA      ({buf_sys_wbt[1], buf_sys_wdt[1], buf_sys_wbt[0], buf_sys_wdt[0]}),
        .DOA      ({buf_sys_rbt[1], buf_sys_rdt[1], buf_sys_rbt[0], buf_sys_rdt[0]}),
        // port B
        .CLKB    (phy_clk),
        .RESETB  (phy_rst),
        .BLKSELB (3'b000),
        .OCEB    (1'b1),
        .CEB     ( buf_phy_ena),
        .WREB    ( buf_phy_wen),
        .ADB     ({buf_phy_adr[1], 4'b0000, buf_phy_adr[0], 4'b0000}),
        .DIB     ({buf_phy_wbt[1], buf_phy_wdt[1], buf_phy_wbt[0], buf_phy_wdt[0]}),
        .DOB     ({buf_phy_rbt[1], buf_phy_rdt[1], buf_phy_rbt[0], buf_phy_rdt[0]})
    );

///////////////////////////////////////////////////////////////////////////////
// TCB interface
///////////////////////////////////////////////////////////////////////////////

    // buffer read/write
    assign buf_sys_ena = tcb_req_vld & tcb_req_rdy & ~tcb_req_adr[12];
    assign buf_sys_wen = tcb_req_wen;
    assign buf_sys_adr = tcb_req_adr[2+:SIZE_WIDTH];
    assign buf_sys_wbt = tcb_req_byt;
    assign buf_sys_wdt = tcb_req_wdt;

    // TCB interface write access
    always_ff @(posedge clk, posedge rst)
    if (rst) begin
        req_brst <= '0;
        req_read <= '0;
        req_size <= '0;
        req_addr <= '0;
        req_toggle <= 1'b0;
    end else begin
        if (tcb_req_vld & tcb_req_rdy & tcb_req_wen) begin
            if (tcb_req_adr[12] & ~tcb_req_adr[11]) begin
                // PHY request registers
                case (tcb_req_adr[3:2])
                    2'b00:       req_addr <= tcb_req_wdt[ADDR_WIDTH-1:0];
                    2'b01:       req_size <= tcb_req_wdt[SIZE_WIDTH-1:0];
                    2'b10: begin req_brst <= tcb_req_wdt[1];
                                 req_read <= tcb_req_wdt[0]; end
                    2'b11: req_toggle <= ~req_toggle;
                endcase
            end
        end
    end

    // TCB interface read access (registered)
    always_ff @(posedge clk)
    begin
        if (tcb_req_vld & tcb_req_rdy) begin
            if (~tcb_req_wen) begin
                // delay request address for response multiplexer
                tcb_rsp_adr_reg <= tcb_req_adr;
                // delay response data
                if (tcb_req_adr[12]) begin
                    if (~tcb_req_adr[11]) begin
                        // PHY request registers
                        case (tcb_req_adr[3:2])
                            2'b00  : tcb_rsp_rdt_reg <= req_addr;
                            2'b01  : tcb_rsp_rdt_reg <= req_size;
                            2'b10  : tcb_rsp_rdt_reg <= {req_brst, req_read};
                            2'b11  : tcb_rsp_rdt_reg <= req_toggle;
                            default: tcb_rsp_rdt_reg <= 'x;
                        endcase
                    end else begin
                        tcb_rsp_rdt_reg <= ctl_rdata;
                    end
                end
            end
        end
    end

    // TCB request ready
    assign tcb_req_rdy = tcb_req_adr[11] ? ctl_ready : 1'b1;

    // TCB interface response (delayed)
    assign tcb_rsp_rdt = tcb_rsp_adr_reg[12] ? tcb_rsp_rdt_reg : buf_sys_rdt;

    // request CDC
    always_ff @(posedge phy_clk, posedge phy_rst)
    if (phy_rst) begin
        cdc_toggle0 <= '0;
        cdc_toggle1 <= '0;
        cdc_toggle2 <= '0;
    end else begin
        cdc_toggle0 <= req_toggle;
        cdc_toggle1 <= cdc_toggle0;
        cdc_toggle2 <= cdc_toggle1;
    end

    assign cdc_request = cdc_toggle1 ^ cdc_toggle2;

    generate
    for (genvar i=0; i<2; i++) begin: phy_req

        always_ff @(posedge phy_clk, posedge phy_rst)
        if (phy_rst) begin
            inf_req_strb [i] <= 1'b0;
            inf_req_brst [i] <= '0;
            inf_req_read [i] <= '0;
            inf_req_size [i] <= '0;
            inf_req_addr [i] <= '0;
        end else begin
            inf_req_strb [i] <= cdc_request | (inf_req_strb[i] & ~inf_req_done[i]);
            inf_req_brst [i] <= req_brst;
            inf_req_read [i] <= req_read;
            inf_req_size [i] <= req_size;
            inf_req_addr [i] <= req_addr;
        end

    end: phy_req
    endgenerate


///////////////////////////////////////////////////////////////////////////////
// PHY data interface
///////////////////////////////////////////////////////////////////////////////

    logic                  phy_clear;

    // PHY interface read/write
    generate
    for (genvar i=0; i<2; i++) begin: buf_phy

        logic [SIZE_WIDTH-1:0] phy_index;
        logic [SIZE_WIDTH-1:0] phy_next ;
        logic                  phy_last ;
        logic                  phy_inc_w;
        logic                  phy_inc_r;

        // buffer read/write
        assign buf_phy_ena[i] = 1'b1;
        assign buf_phy_wen[i] = phy_inc_r;
        assign buf_phy_adr[i] = phy_next;
        assign buf_phy_wdt[i] = inf_rdt_data[i];
        assign buf_phy_wbt[i] = '0;

        always_ff @(posedge phy_clk)
        begin
            inf_wdt_data[i] <= buf_phy_rdt[i];
            inf_wdt_byte[i] <= buf_phy_rbt[i];
        end

        // PHY domain buffer index incrementer
        always_ff @(posedge phy_clk, posedge phy_rst)
        if (phy_rst) begin
            phy_index <= '0;
        end else begin
            if (phy_inc_r | phy_inc_w) begin
                if (phy_last)  phy_index <= '0;
                else           phy_index <= phy_next;
            end
        end

        always_ff @(posedge phy_clk, posedge phy_rst)
        if (phy_rst) begin
            inf_wdt_strb[i] <= 1'b0;
        end else begin
            inf_wdt_last[i] <= phy_last;
            if (inf_wdt_last[i])  inf_wdt_strb[i] <= 1'b0;
            else if (cdc_request) inf_wdt_strb[i] <= 1'b1;
        end

//        assign phy_last = phy_next == req_size;
        assign phy_last = phy_next[6];

        // next index increment
//        assign phy_inc_w = inf_wdt_strb[i] & inf_wdt_ena[i];
        assign phy_inc_w = inf_wdt_ena[i];
        assign phy_inc_r = inf_rdt_strb[i];
        assign phy_next  = phy_index + 1;

        assign inf_rdt_pause[i] = 1'b0;

    end: buf_phy
    endgenerate

    assign phy_clear = cdc_request;

///////////////////////////////////////////////////////////////////////////////
// PHY control interface
///////////////////////////////////////////////////////////////////////////////

    assign ctl_valid = tcb_req_vld & tcb_req_adr[12] & tcb_req_adr[11];
    assign ctl_write = tcb_req_wen;
    assign ctl_addr  = tcb_req_adr[0+:6];
    assign ctl_wdata = tcb_req_wdt[15:00];

///////////////////////////////////////////////////////////////////////////////
// PHY instance
///////////////////////////////////////////////////////////////////////////////

    hyperram_phy #(
        // controller configuration
        .FREQUENCY       (FREQUENCY),
        .SIZE_WIDTH      (SIZE_WIDTH)
    ) phy (
        // control interface (independent from system bus clock/reset)
        .ctl_clk         (clk),
        .ctl_rst         (rst),
        .ctl_valid       (ctl_valid),
        .ctl_ready       (ctl_ready),
        .ctl_write       (ctl_write),
        .ctl_addr        (ctl_addr ),
        .ctl_wdata       (ctl_wdata),
        .ctl_rdata       (ctl_rdata),
        // system clock/reset
        .clk             (phy_clk),
        .rst             (phy_rst),
        // PHY interface: request
        .inf_req_strb    (inf_req_strb ),
        .inf_req_brst    (inf_req_brst ),
        .inf_req_read    (inf_req_read ),
        .inf_req_size    (inf_req_size ),
        .inf_req_addr    (inf_req_addr ),
        .inf_req_done    (inf_req_done ),
        // memory PHY interface: write data
        .inf_wdt_ena     (inf_wdt_ena  ),
        .inf_wdt_strb    (inf_wdt_strb ),
        .inf_wdt_last    (inf_wdt_last ),
        .inf_wdt_byte    (inf_wdt_byte ),
        .inf_wdt_data    (inf_wdt_data ),
        // memory PHY interface: read data
        .inf_rdt_strb    (inf_rdt_strb ),
        .inf_rdt_pause   (inf_rdt_pause),
        .inf_rdt_last    (inf_rdt_last ),
        .inf_rdt_cnt     (inf_rdt_cnt  ),
        .inf_rdt_data    (inf_rdt_data ),
        // HyperRAM
        .O_psram_reset_n (O_psram_reset_n),
        .O_psram_ck      (O_psram_ck     ),
        .O_psram_ck_n    (O_psram_ck_n   ),
        .O_psram_cs_n    (O_psram_cs_n   ),
        .IO_psram_rwds   (IO_psram_rwds  ),
        .IO_psram_dq     (IO_psram_dq    )
    );

endmodule: hyperram_phy_test
