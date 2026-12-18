///////////////////////////////////////////////////////////////////////////////
// HyperRAM PHY test controller testbench
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

module hyperram_phy_test_tb #(
    parameter  int unsigned SYS_FREQUENCY = 27_000_000,  // system clock frequency (integer Hz units)
//  parameter  int unsigned PHY_FREQUENCY = 83_000_000
    parameter  int unsigned PHY_FREQUENCY = 81_000_000   // PHY clock frequency (integer Hz units)
);

    // write waveform file
    initial
    begin
`ifdef QUESTA
        $dumpfile("hyperram_phy_test_tb.vcd");
        $dumpvars(0);
`else
        $dumpfile("hyperram_phy_test_tb.fst");
        $dumpvars(0);
        for (int unsigned i=0; i<8; i++) $dumpvars(0, DUT.buf_mem[i]);
`endif
    end

///////////////////////////////////////////////////////////////////////////////
// system signals
///////////////////////////////////////////////////////////////////////////////

    localparam int unsigned ADR = 13;     // address width
    localparam int unsigned DAT = 32;     // data width
    localparam int unsigned BYT = DAT/8;  // byte enable width

    // global set/reset
    logic gsr_n = 1'b0;

    // system clock/reset
    logic           clk = 1'b0;
    logic           rst = 1'b1;
    // TCB interface: request
    logic           tcb_req_vld;
    logic           tcb_req_rdy;
    logic           tcb_req_wen;
    logic [ADR-1:0] tcb_req_adr;
    logic [BYT-1:0] tcb_req_byt;
    logic [DAT-1:0] tcb_req_wdt;
    // TCB interface: response
    logic [DAT-1:0] tcb_rsp_rdt;
    // PHY clock/reset
    logic              phy_clk = 1'b0;
    logic              phy_rst = 1'b1;
    // HyperRAM physical interface
    wire  [2-1:0]       O_psram_reset_n;
    wire  [2-1:0]       O_psram_ck;
    wire  [2-1:0]       O_psram_ck_n;
    wire  [2-1:0]       O_psram_cs_n;
    wire  [2-1:0]      IO_psram_rwds;
    wire  [2-1:0][7:0] IO_psram_dq;

///////////////////////////////////////////////////////////////////////////////
// control interface
///////////////////////////////////////////////////////////////////////////////

    localparam realtime SYS_PERIOD = 1s / SYS_FREQUENCY;

    // system clock
    always #(SYS_PERIOD/2) clk = ~clk;

    // initialization
    initial begin
        tcb_req_vld = 1'b0;
    end

    // tcb task
    task tcb_cycle (
        input  logic           write,
        input  logic [ADR-1:0] addr ,
        input  logic [DAT-1:0] wdata,
        output logic [DAT-1:0] rdata
    );
        // start cycle
        tcb_req_vld <= 1'b1;
        tcb_req_wen <= write;
        tcb_req_adr <= addr ;
        tcb_req_byt <= '1;
        tcb_req_wdt <= wdata;
        do @(posedge clk);
        while (~tcb_req_rdy);
        // return to idle
        tcb_req_vld <= 1'b0;
        tcb_req_wen <= 1'bx;
        tcb_req_adr <= 'x;
        tcb_req_byt <= 'x;
        tcb_req_wdt <= 'x;
        // sample read data
        @(posedge clk);
        // TODO: this now works in iverilog, but to me it seems like a simulator bug
        rdata = tcb_rsp_rdt;
//      rdata <= tcb_rsp_rdt;
    endtask: tcb_cycle

    // control interface register addresses
    localparam bit [13-1:0] CTL_STS_DLL     = 13'b1_1000_0010_0000;  // DLL control/status register
    localparam bit [13-1:0] STS_DLY_DQ      = 13'b1_1000_0010_0001;  // IODELAY status register for DQ
    localparam bit [13-1:0] CTL_STS_DLY     = 13'b1_1000_0010_0010;  // IODELAY control/status register
    localparam bit [13-1:0] CTL_STS_CFG_IDN = 13'b1_1000_0010_0011;  // control/status registers for access to configuration/identification registers

    // PHY data transfer command registers
    localparam bit [13-1:0] PHY_ADDR    = 13'b1_0000_0000_0000;  // address
    localparam bit [13-1:0] PHY_SIZE    = 13'b1_0000_0000_0100;  // size
    localparam bit [13-1:0] PHY_TYPE    = 13'b1_0000_0000_1000;  // type (read/write, linear/burst)
    localparam bit [13-1:0] PHY_CTL_STS = 13'b1_0000_0000_1100;  // start/running

///////////////////////////////////////////////////////////////////////////////
// test sequence
///////////////////////////////////////////////////////////////////////////////

    localparam realtime CONFIGURATION_TIME = 150us;

    initial begin
        logic [ 32-1:0] siz;
        logic [ADR-1:0] adr;
        logic [DAT-1:0] wdt;
        logic [DAT-1:0] rdt;

        // reset sequence
        repeat(1) @(posedge clk);
        gsr_n <= 1'b1;
        repeat(4) @(posedge clk);
        rst <= 1'b0;
        repeat(4) @(posedge phy_clk);
        phy_rst <= 1'b0;
        repeat(8) @(posedge clk);

        // release reset on both PHY instances
        @(posedge clk);
        tcb_cycle(1'b1, CTL_STS_CFG_IDN, 16'h0003, rdt);

        // wait for DLL lock
        do  tcb_cycle(1'b0, CTL_STS_DLL, 'x, rdt);
        while (~rdt[8]);
        // stop the DLL from updating, so steps can be read out without metastability issues
        wdt = '{9: 1'b0, 10: 1'b1, default: '0};
        tcb_cycle(1'b1, CTL_STS_DLL, wdt, rdt);
        // read DLL steps
        tcb_cycle(1'b0, CTL_STS_DLL, 'x, rdt);
        $display("INFO: DLL steps = 8'h%02h = 8'd%d", rdt[7:0], rdt[7:0]);

        // HyperRAM configuration register write
        #(CONFIGURATION_TIME);
        repeat(2) @(posedge clk);
        wdt = '0;
        wdt[ 1: 0] = 2'b11;  // both devices out of reset
        wdt[ 3: 2] = 2'b00;  // configuration table index 0 (write CR0)
        wdt[ 5: 4] = 2'b11;  // configure both devices simultaneously
        wdt[    8] = 1'b1 ;  // request configuration sequence
        tcb_cycle(1'b1, CTL_STS_CFG_IDN, wdt, rdt);
        do  tcb_cycle(1'b0, CTL_STS_CFG_IDN, 'x, rdt);
        while (rdt[8]);      // poll for sequence to end
        wdt[ 3: 2] = 2'b01;  // configuration table index 0 (write CR1)
        tcb_cycle(1'b1, CTL_STS_CFG_IDN, wdt, rdt);
        do  tcb_cycle(1'b0, CTL_STS_CFG_IDN, 'x, rdt);
        while (rdt[8]);      // poll for sequence to end
        repeat(2) @(posedge clk);
        $display("INFO: finished writing HyperRAM CR1/CR2.");

        // prepare burst data buffer contents
        repeat(8) @(posedge clk);
        siz = 128;
        for (int unsigned i=0; i<siz; i++) begin
            adr = {1'b0, i[10-1:0], 2'b00};
            wdt = {2{i[15:00]}};
            tcb_cycle(1'b1, adr, wdt, rdt);
        end
        repeat(8) @(posedge clk);

        // write access sequence
        tcb_cycle(1'b1, PHY_ADDR   ,    '0, rdt);  // address = 0x0
        tcb_cycle(1'b1, PHY_SIZE   , siz-1, rdt);  // size
        tcb_cycle(1'b1, PHY_TYPE   , 2'b00, rdt);  // linear read
        tcb_cycle(1'b1, PHY_CTL_STS,  1'b1, rdt);  // start PHY transfer

        repeat(1000) @(posedge clk);
        $finish();
    end

///////////////////////////////////////////////////////////////////////////////
// HyperRAM PHY test instance
///////////////////////////////////////////////////////////////////////////////

    localparam realtime PHY_PERIOD = 1s / PHY_FREQUENCY;

    always #(PHY_PERIOD/2) phy_clk = ~phy_clk;

    hyperram_phy_test #(
        .ADR (ADR),
        .DAT (DAT)
    ) DUT (
        // system clock/reset
        .clk          (clk),
        .rst          (rst),
        // TCB interface: request
        .tcb_req_vld  (tcb_req_vld),
        .tcb_req_rdy  (tcb_req_rdy),
        .tcb_req_wen  (tcb_req_wen),
        .tcb_req_adr  (tcb_req_adr),
        .tcb_req_byt  (tcb_req_byt),
        .tcb_req_wdt  (tcb_req_wdt),
        // TCB interface: response
        .tcb_rsp_rdt  (tcb_rsp_rdt),
        // PHY clock/reset
        .phy_clk      (phy_clk),
        .phy_rst      (phy_rst),
        // HyperRAM physical interface
         .O_psram_reset_n ( O_psram_reset_n),
         .O_psram_ck      ( O_psram_ck     ),
         .O_psram_ck_n    ( O_psram_ck_n   ),
         .O_psram_cs_n    ( O_psram_cs_n   ),
        .IO_psram_rwds    (IO_psram_rwds   ),
        .IO_psram_dq      (IO_psram_dq     )
    );

    // Gowin global set/reset (active low)
    GSR GSR (gsr_n);

///////////////////////////////////////////////////////////////////////////////
// HyperRAM (psram) model instance
///////////////////////////////////////////////////////////////////////////////

    generate
    for (genvar chn=0; chn<2; chn++) begin

/*
        W955D8MKY psram (
            .resetb (psram_reset_n[chn]),
            .clk    (psram_ck     [chn]),
            .clk_n  (psram_ck_n   [chn]),
            .ceb    (psram_cs_n   [chn]),
            .adq    (psram_dq     [chn]),
            .rwds   (psram_rwds   [chn]),
            .VCC    (1'b1),
            .VSS    (1'b0)
        );
*/

/*
        w955d8mbya_die #(
            .DIE (0)
        ) psram (
            .ck      (psram_ck     [chn]),
            .ck_n    (psram_ck_n   [chn]),
            .cs_n    (psram_cs_n   [chn]),
            .reset_n (psram_reset_n[chn]),
            .dq      (psram_dq     [chn]),
            .rwds    (psram_rwds   [chn])
        );
*/

        s27kl0642 psram (
    	    .DQ7      (IO_psram_dq     [chn][7]),
    	    .DQ6      (IO_psram_dq     [chn][6]),
    	    .DQ5      (IO_psram_dq     [chn][5]),
    	    .DQ4      (IO_psram_dq     [chn][4]),
    	    .DQ3      (IO_psram_dq     [chn][3]),
    	    .DQ2      (IO_psram_dq     [chn][2]),
    	    .DQ1      (IO_psram_dq     [chn][1]),
    	    .DQ0      (IO_psram_dq     [chn][0]),
    	    .RWDS     (IO_psram_rwds   [chn]),
    	    .CSNeg    ( O_psram_cs_n   [chn]),
    	    .CK       ( O_psram_ck     [chn]),
    	    .CKn      ( O_psram_ck_n   [chn]),
    	    .RESETNeg ( O_psram_reset_n[chn])
        );

    end
    endgenerate

endmodule: hyperram_phy_test_tb
