`timescale 1ns/1ps

module hyperram_phy_tb #(
    // controller configuration
    parameter  int unsigned CHANNELS             = 2,           // number of HyperRAM channels (1 or 2)
//  parameter  int unsigned FREQUENCY            = 83_000_000,
    parameter  int unsigned FREQUENCY            = 81_000_000,  // system clock frequency (integer Hz units)
    // HyperRAM configuration (parameter defaults are also HyperRAM device defaults)
`ifdef IVERILOG
    parameter               DRIVE_STRENGTH       = "34ohm",
`else
    parameter  string       DRIVE_STRENGTH       = "34ohm",
`endif
    parameter  int unsigned INITIAL_LATENCY      = 5,
    parameter  bit          FIXED_LATENCY_ENABLE = 1'b1,
    parameter  bit          HYBRID_BURST_ENABLE  = 1'b1,
    parameter  int unsigned BURST_LENGTH         = 32,
    parameter  bit          MASTER_CLOCK_TYPE    = 1'b1,
    // PYH interface parameters
    parameter  int unsigned SIZE_WIDTH           = $clog2(BURST_LENGTH),  // can be larger
    parameter  int unsigned ADDR_WIDTH           = 32,
    parameter  int unsigned DATA_WIDTH           = 16,
    localparam int unsigned BYTE_WIDTH           = DATA_WIDTH/8
);

    // write waveform file
    initial
    begin
`ifdef QUESTA
        $dumpfile("hyperram_phy_tb.vcd");
        $dumpvars(0);
`else
        $dumpfile("hyperram_phy_tb.fst");
        $dumpvars(0);
`endif
    end

///////////////////////////////////////////////////////////////////////////////
// system signals
///////////////////////////////////////////////////////////////////////////////

    localparam realtime SYS_PERIOD = 1s / FREQUENCY;

    logic        sys_clk    = 1'b0;
    logic        sys_rst    = 1'b1;

    // Gowin FPGA global set/reset (active low)
    logic        gsr_rst_n  = 1'b1;

    // system clock
    always #(SYS_PERIOD/2) sys_clk = ~sys_clk;

///////////////////////////////////////////////////////////////////////////////
// control interface
///////////////////////////////////////////////////////////////////////////////

    logic          ctl_clk  ;  // clock (independent from system bus clock)
    logic          ctl_rst  ;  // reset (independent from system bus reset)
    logic          ctl_valid;  // handshake valid
    logic          ctl_ready;  // handshake ready (the interface is always ready)
    logic          ctl_write;  // write enable
    logic  [6-1:0] ctl_addr ;  // write address
    logic [16-1:0] ctl_wdata;  // write data
    logic [16-1:0] ctl_rdata;  // read data

    localparam realtime CTL_PERIOD = 100ns;  // 10MHz

    // control interface clock
    initial                ctl_clk = 0;
    always #(CTL_PERIOD/2) ctl_clk = ~ctl_clk;

    // initialization to reset/idle
    initial begin
        ctl_rst = 1'b1;
        ctl_valid = 1'b0;
    end

    // control interface task
    task ctl_cycle (
        input  logic          write,
        input  logic  [6-1:0] addr ,
        input  logic [16-1:0] wdata,
        output logic [16-1:0] rdata
    );
        // start cycle
        ctl_valid <= 1'b1;
        ctl_write <= write;
        ctl_addr  <= addr ;
        ctl_wdata <= wdata;
        do @(posedge ctl_clk);
        while (~ctl_ready);
        // sample read data
        // TODO: this now works in iverilog, but to me it seems like a simulator bug
        rdata = ctl_rdata;
//        rdata <= ctl_rdata;
        // return to idle
        ctl_valid <= 1'b0;
        ctl_write <= 1'bx;
        ctl_addr  <= 'x;
        ctl_wdata <= 'x;
    endtask: ctl_cycle

    // control interface register addresses
    localparam bit [6-1:0] CTL_STS_DLL     = 6'b10_0000;  // DLL control/status register
    localparam bit [6-1:0] STS_DLY_DQ      = 6'b10_0001;  // IODELAY status register for DQ
    localparam bit [6-1:0] CTL_STS_DLY     = 6'b10_0010;  // IODELAY control/status register
    localparam bit [6-1:0] CTL_STS_CFG_IDN = 6'b10_0011;  // control/status registers for access to configuration/identification registers

///////////////////////////////////////////////////////////////////////////////
// PHY bus
///////////////////////////////////////////////////////////////////////////////

    // PHY interface: request
    logic [CHANNELS-1:0]                 inf_req_strb ;
    logic [CHANNELS-1:0]                 inf_req_done ;
    logic [CHANNELS-1:0]                 inf_req_brst ;
    logic [CHANNELS-1:0]                 inf_req_read ;
    logic [CHANNELS-1:0][SIZE_WIDTH-1:0] inf_req_size ;
    logic [CHANNELS-1:0][ADDR_WIDTH-1:0] inf_req_addr ;
    // memory PHY interface: write data
    logic [CHANNELS-1:0]                 inf_wdt_strb ;
    logic [CHANNELS-1:0]                 inf_wdt_ena  ;
    logic [CHANNELS-1:0]                 inf_wdt_last ;
    logic [CHANNELS-1:0][BYTE_WIDTH-1:0] inf_wdt_byte ;
    logic [CHANNELS-1:0][DATA_WIDTH-1:0] inf_wdt_data ;
    // memory PHY interface: read data
    logic [CHANNELS-1:0]                 inf_rdt_pause;
    logic [CHANNELS-1:0]                 inf_rdt_strb ;
    logic [CHANNELS-1:0]                 inf_rdt_last ;
    logic [CHANNELS-1:0][SIZE_WIDTH-1:0] inf_rdt_cnt  ;
    logic [CHANNELS-1:0][DATA_WIDTH-1:0] inf_rdt_data ;

    // request idle value
    localparam logic INF_REQ_IDLE = 1'b0;

    // initialization to idle
    initial begin
        inf_req_strb  = '0;
        inf_wdt_strb  = '0;
        inf_rdt_pause = '0;
        // request
        inf_req_brst = '{default: {         1{INF_REQ_IDLE}}};
        inf_req_read = '{default: {         1{INF_REQ_IDLE}}};
        inf_req_size = '{default: {SIZE_WIDTH{INF_REQ_IDLE}}};
        inf_req_addr = '{default: {ADDR_WIDTH{INF_REQ_IDLE}}};
        // write data
        inf_wdt_last = '{default: {         1{INF_REQ_IDLE}}};
        inf_wdt_byte = '{default: {BYTE_WIDTH{INF_REQ_IDLE}}};
        inf_wdt_data = '{default: {DATA_WIDTH{INF_REQ_IDLE}}};
    end

    // control interface task (read/write)
    task automatic phy_cycle (
        // channel
        input  int unsigned           chn,
        // interface
        input  logic                  brst,
        input  logic                  read,
        input  logic [SIZE_WIDTH-1:0] size,
        input  logic [ADDR_WIDTH-1:0] addr,
        ref    logic [BYTE_WIDTH-1:0] bytew [],
        ref    logic [DATA_WIDTH-1:0] dataw [],
        ref    logic [DATA_WIDTH-1:0] datar []
    );
        // start strobe
        inf_req_strb [chn] <= 1'b1;
        inf_req_brst [chn] <= brst;
        inf_req_read [chn] <= read;
        inf_req_size [chn] <= size;
        inf_req_addr [chn] <= addr;
        inf_rdt_pause[chn] <= 1'b0;
        @(posedge sys_clk);
        inf_req_strb [chn] <= 1'b0;
        inf_req_brst [chn] <= {         1{INF_REQ_IDLE}};
        inf_req_read [chn] <= {         1{INF_REQ_IDLE}};
//      inf_req_size [chn] <= {SIZE_WIDTH{INF_REQ_IDLE}};
        inf_req_addr [chn] <= {ADDR_WIDTH{INF_REQ_IDLE}};

        // data transfer
        if (read) begin
            // read sequence
            for (int unsigned i=0; i<datar.size(); i++) begin
                // wait for read data strobe
                do  @(posedge sys_clk);
                while (~inf_rdt_strb [chn]);
                datar[i] = inf_rdt_data [chn];
            end
        end else begin
            // wait for write enable
            do  @(posedge sys_clk);
            while (~inf_wdt_ena[chn]);
            // write sequence
            for (int unsigned i=0; i<dataw.size(); i++) begin
                inf_wdt_strb [chn] <= 1'b1;
                inf_wdt_last [chn] <= (i == dataw.size()-1);
                inf_wdt_byte [chn] <= bytew[i];
                inf_wdt_data [chn] <= dataw[i];
                @(posedge sys_clk);
            end
            inf_wdt_strb [chn] <= 1'b1;
            inf_wdt_last [chn] <= 1'b0;
            inf_wdt_byte [chn] <= 2'bxx;
            inf_wdt_data [chn] <= 16'h00_00;
        end

        // wait for done
        do  @(posedge sys_clk);
        while (~inf_req_done[chn]);
    endtask: phy_cycle

///////////////////////////////////////////////////////////////////////////////
// test sequence
///////////////////////////////////////////////////////////////////////////////

    localparam realtime CONFIGURATION_TIME = 150us;

    initial begin: test
        // local configuration signals
        logic [16-1:0] tmp_cfg_wdata;
        logic [16-1:0] tmp_cfg_rdata;

        // local interface signals signals
        int unsigned   size;
        logic  [2-1:0] bytew [];
        logic [16-1:0] dataw [];
        logic [16-1:0] datar [];

        // system reset
        gsr_rst_n = 1'b0;
        // system reset sequence (release)
        repeat(8) @(posedge sys_clk);
        gsr_rst_n = 1'b1;
        repeat(16) @(posedge sys_clk);
        sys_rst = 1'b0;
        repeat(16) @(posedge sys_clk);
        // control reset sequence (release)
        ctl_rst = 1'b0;
        repeat(16) @(posedge ctl_clk);

        // release reset on both PHY instances
        @(posedge ctl_clk);
        ctl_cycle(1'b1, CTL_STS_CFG_IDN, 16'h0003, tmp_cfg_rdata);

        // wait for DLL lock
        do  ctl_cycle(1'b0, CTL_STS_DLL, 'x, tmp_cfg_rdata);
        while (~tmp_cfg_rdata[8]);
        // stop the DLL from updating, so steps can be read out without metastability issues
        tmp_cfg_wdata = '{9: 1'b0, 10: 1'b1, default: '0};
        ctl_cycle(1'b1, CTL_STS_DLL, tmp_cfg_wdata, tmp_cfg_rdata);
        // read DLL steps
        ctl_cycle(1'b0, CTL_STS_DLL, 'x, tmp_cfg_rdata);
        $display("INFO: DLL steps = 8'h%02h = 8'd%d", tmp_cfg_rdata[7:0], tmp_cfg_rdata[7:0]);

        // HyperRAM configuration register write
        #(CONFIGURATION_TIME);
        repeat(2) @(posedge ctl_clk);
        tmp_cfg_wdata = '0;
        tmp_cfg_wdata[ 1: 0] = 2'b11;  // both devices out of reset
        tmp_cfg_wdata[ 3: 2] = 2'b00;  // configuration table index 0 (write CR0)
        tmp_cfg_wdata[ 5: 4] = 2'b11;  // configure both devices simultaneously
        tmp_cfg_wdata[    8] = 1'b1 ;  // request configuration sequence
        tmp_cfg_wdata[11: 9] = INITIAL_LATENCY-1; // HyperRAM initial latency
        ctl_cycle(1'b1, CTL_STS_CFG_IDN, tmp_cfg_wdata, tmp_cfg_rdata);
        do  ctl_cycle(1'b0, CTL_STS_CFG_IDN, 'x, tmp_cfg_rdata);
        while (tmp_cfg_rdata[8]);      // poll for sequence to end
        tmp_cfg_wdata[ 3: 2] = 2'b01;  // configuration table index 0 (write CR1)
        ctl_cycle(1'b1, CTL_STS_CFG_IDN, tmp_cfg_wdata, tmp_cfg_rdata);
        do  ctl_cycle(1'b0, CTL_STS_CFG_IDN, 'x, tmp_cfg_rdata);
        while (tmp_cfg_rdata[8]);      // poll for sequence to end
        repeat(2) @(posedge ctl_clk);

        // write/read access sequence
        repeat(16) @(posedge sys_clk);
        size = 8;
        bytew = new[size];
        dataw = new[size];
        datar = new[size];
        bytew = '{2'b11, 2'b11, 2'b11, 2'b11, 2'b11, 2'b11, 2'b11, 2'b11};
        dataw = '{16'h0100, 16'h0302, 16'h0504, 16'h0706, 16'h0908, 16'h0b0a, 16'h0d0c, 16'h0f0e};
        //      chn, brst, read, size-1,     address, bytew, dataw, datar
        phy_cycle(0, 1'b0, 1'b0, size-1, 22'h00_3210, bytew, dataw, datar);
//        repeat(16) @(posedge sys_clk);
        phy_cycle(0, 1'b0, 1'b1, size-1, 22'h00_3210, bytew, dataw, datar);
        $display("INFO: rdata: %p", datar);
        repeat(16) @(posedge sys_clk);
        $finish();
    end: test

    // timeout
    initial begin: timeout
        repeat(33_600) @(posedge sys_clk);  // DIV_SEL=1'b0, normal lock mode
//        repeat( 2_100) @(posedge sys_clk);  // DIV_SEL=1'b1, fast lock mode
        #(CONFIGURATION_TIME);
        repeat(300) @(posedge sys_clk);
        $finish();
    end: timeout

///////////////////////////////////////////////////////////////////////////////
// DUT instance
///////////////////////////////////////////////////////////////////////////////

    // HyperRAM signals
    wire [CHANNELS-1:0]        psram_cs_n;
    wire [CHANNELS-1:0]        psram_ck;
    wire [CHANNELS-1:0]        psram_ck_n;
    wire [CHANNELS-1:0]        psram_rwds;
    wire [CHANNELS-1:0][8-1:0] psram_dq;
    wire [CHANNELS-1:0]        psram_reset_n;

    hyperram_phy #(
        // controller configuration
        .CHANNELS             (CHANNELS ),
        .FREQUENCY            (FREQUENCY),
        // HyperRAM configuration
        .DRIVE_STRENGTH       (DRIVE_STRENGTH      ),
        .INITIAL_LATENCY      (INITIAL_LATENCY     ),
        .FIXED_LATENCY_ENABLE (FIXED_LATENCY_ENABLE),
        .HYBRID_BURST_ENABLE  (HYBRID_BURST_ENABLE ),
        .BURST_LENGTH         (BURST_LENGTH        ),
        .MASTER_CLOCK_TYPE    (MASTER_CLOCK_TYPE   ),
        // PYH interface parameters
        .SIZE_WIDTH           (SIZE_WIDTH),
        .ADDR_WIDTH           (ADDR_WIDTH),
        .DATA_WIDTH           (DATA_WIDTH)
    ) phy (
        // control interface (independent from system bus clock/reset)
        .ctl_clk         (ctl_clk  ),
        .ctl_rst         (ctl_rst  ),
        .ctl_valid       (ctl_valid),
        .ctl_ready       (ctl_ready),
        .ctl_write       (ctl_write),
        .ctl_addr        (ctl_addr ),
        .ctl_wdata       (ctl_wdata),
        .ctl_rdata       (ctl_rdata),
        // system clock/reset
        .clk             (sys_clk),
        .rst             (sys_rst),
        // PHY interface: request
        .inf_req_strb    (inf_req_strb ),
        .inf_req_done    (inf_req_done ),
        .inf_req_brst    (inf_req_brst ),
        .inf_req_read    (inf_req_read ),
        .inf_req_size    (inf_req_size ),
        .inf_req_addr    (inf_req_addr ),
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
        .O_psram_reset_n (psram_reset_n),
        .O_psram_ck      (psram_ck     ),
        .O_psram_ck_n    (psram_ck_n   ),
        .O_psram_cs_n    (psram_cs_n   ),
        .IO_psram_rwds   (psram_rwds   ),
        .IO_psram_dq     (psram_dq     )
    );

    // Gowin global set/reset (active low)
    GSR GSR (gsr_rst_n);

///////////////////////////////////////////////////////////////////////////////
// HyperRAM (psram) model instance
///////////////////////////////////////////////////////////////////////////////

/*
        W955D8MKY psram [1:0] (
            .resetb (psram_reset_n),
            .clk    (psram_ck     ),
            .clk_n  (psram_ck_n   ),
            .ceb    (psram_cs_n   ),
            .adq    (psram_dq     ),
            .rwds   (psram_rwds   ),
            .VCC    (1'b1),
            .VSS    (1'b0)
        );
*/

/*
        w955d8mbya_die [1:0] #(
            .DIE (0)
        ) psram (
            .ck      (psram_ck     ),
            .ck_n    (psram_ck_n   ),
            .cs_n    (psram_cs_n   ),
            .reset_n (psram_reset_n),
            .dq      (psram_dq     ),
            .rwds    (psram_rwds   )
        );
*/

    generate
    for (genvar chn=0; chn<CHANNELS; chn++) begin: psram

        s27kl0642 psram (
    	    .DQ7      (psram_dq     [chn][7]),
    	    .DQ6      (psram_dq     [chn][6]),
    	    .DQ5      (psram_dq     [chn][5]),
    	    .DQ4      (psram_dq     [chn][4]),
    	    .DQ3      (psram_dq     [chn][3]),
    	    .DQ2      (psram_dq     [chn][2]),
    	    .DQ1      (psram_dq     [chn][1]),
    	    .DQ0      (psram_dq     [chn][0]),
    	    .RWDS     (psram_rwds   [chn]),
    	    .CSNeg    (psram_cs_n   [chn]),
    	    .CK       (psram_ck     [chn]),
    	    .CKn      (psram_ck_n   [chn]),
    	    .RESETNeg (psram_reset_n[chn])
        );

    end: psram
    endgenerate

endmodule: hyperram_phy_tb
