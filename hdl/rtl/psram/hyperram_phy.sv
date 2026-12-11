//
// PSRAM/HyperRAM controller for Tang Nano 9K / Gowin GW1NR-LV9QN88PC6/15.
// Feng Zhou, 2022.8
//
// This is a word or byte based, non-bursting controller for accessing the on-chip HyperRAM.
// - 1:1 clock design. Memory and main logic work under the same clock.
// - Low latency. Under default settings, write latency is 7 cycles (1x) or 10 cycles (2x).
//   Read latency is 12 cycles (1x) or 15 cycles(2x). In my test, 2x latency happens about
//   0.05% of time.

module hyperram_phy #(
    // controller configuration
    parameter  int    FREQUENCY            = 81_000_000,  // system clock frequency (integer Hz units)
    // HyperRAM configuration (parameter defaults are also HyperRAM device defaults)
`ifdef IVERILOG
    parameter         DRIVE_STRENGTH       = "34ohm",
`else
    parameter  string DRIVE_STRENGTH       = "34ohm",
`endif
    parameter  int    INITIAL_LATENCY      = 7,
    parameter  bit    FIXED_LATENCY_ENABLE = 1'b1,
    parameter  bit    HYBRID_BURST_ENABLE  = 1'b1,
    parameter  int    BURST_LENGTH         = 32,
    parameter  bit    MASTER_CLOCK_TYPE    = 1'b1,
    // PYH interface parameters
    parameter  int    SIZE_WIDTH           = $clog2(BURST_LENGTH),  // can be larger
    parameter  int    ADDR_WIDTH           = 32,
    parameter  int    DATA_WIDTH           = 16,
    localparam int    BYTE_WIDTH           = DATA_WIDTH/8
    // NOTE: there are more detailed comments about parameters in the code below
)(
    // control interface (separate clock domain)
    input  logic                  ctl_clk,    // clock (independent from system bus clock)
    input  logic                  ctl_rst,    // reset (independent from system bus reset)
    input  logic                  ctl_valid,  // handshake valid (the interface is always ready)
    input  logic                  ctl_write,  // write enable
    input  logic      [1+4+1-1:0] ctl_addr ,  // address
    input  logic          [8-1:0] ctl_wdata,  // write data
    output logic          [8-1:0] ctl_rdata,  // read data
    // system clock/reset
    input  logic                  clk,        // SDR clock
    input  logic                  rst,        // SDR reset
    // configuration write request/status
    input  logic                  cfg_valid,  // handshake valid (indicates the start of the configuration sequence)
    output logic                  cfg_ready,  // handshake ready (indicates the end of the configuration sequence)
    input  logic          [2-1:0] cfg_index,  // sequence index inside configuration memory 0~3)
    // interface: request
    input  logic                  inf_req_valid,  // request handshake valid
    output logic                  inf_req_ready,  // request handshake ready
    input  logic                  inf_req_brst ,  // burst type 0: wrapped, 1: linear
    input  logic                  inf_req_read ,  // 0: write, 1: read
    input  logic [SIZE_WIDTH-1:0] inf_req_size ,  // read stream size (inf_req_size+1) in 16 bit words
    input  logic [ADDR_WIDTH-1:0] inf_req_addr ,  // word (16-bit) address
    // interface: memory write data
    input  logic                  inf_wdt_valid,  // valid write data is available (active clock stop)
    output logic                  inf_wdt_ready,  // ready to accept write data
    input  logic                  inf_wdt_last ,  // last data word in write stream
    input  logic [BYTE_WIDTH-1:0] inf_wdt_byte ,  // byte enable
    input  logic [DATA_WIDTH-1:0] inf_wdt_data ,  // write data
    // interface: memory read data
    input  logic                  inf_rdt_pause,  // pause data strobes after ODDR delay (active clock stop)
    output logic                  inf_rdt_strb ,  // strobe read data word
    output logic                  inf_rdt_last ,  // marks last data word in the read stream
    output logic [DATA_WIDTH-1:0] inf_rdt_data ,  // read data (byte enable is ignored)
    // HyperRAM physical interface
    output logic        O_psram_reset_n,
    output logic        O_psram_ck,
    output logic        O_psram_ck_n,
    output logic        O_psram_cs_n,
    inout  logic       IO_psram_rwds,
    inout  logic [7:0] IO_psram_dq
);

///////////////////////////////////////////////////////////////////////////////
// HyperRAM configuration/status parameters
///////////////////////////////////////////////////////////////////////////////

    // deep power down enable
    localparam [15:15] CR0_DEEP_PD = 1'b1;  // normal operation (default)

    // drive strength
    localparam [07:04] CR0_DRIVE = DRIVE_STRENGTH ==  "34ohm" ? 3'b000 :  // (default)
                                   DRIVE_STRENGTH == "115ohm" ? 3'b001 :
                                   DRIVE_STRENGTH ==  "67ohm" ? 3'b010 :
                                   DRIVE_STRENGTH ==  "46ohm" ? 3'b011 :
                                   DRIVE_STRENGTH ==  "34ohm" ? 3'b100 :
                                   DRIVE_STRENGTH ==  "27ohm" ? 3'b101 :
                                   DRIVE_STRENGTH ==  "22ohm" ? 3'b110 :
                                   DRIVE_STRENGTH ==  "19ohm" ? 3'b111 :
                                                                3'bxxx;

    // reserved
    localparam [11:08] CR0_RESERVED = 4'b1111;  // (default)

    // initial latency
    localparam [07:04] CR0_LATENCY = INITIAL_LATENCY == 3 ? 4'b1110 :  // CLK <=  83MHz
                                     INITIAL_LATENCY == 4 ? 4'b1111 :  // CLK <= 100MHz
                                     INITIAL_LATENCY == 5 ? 4'b0000 :  // CLK <= 133MHz
                                     INITIAL_LATENCY == 6 ? 4'b0001 :  // CLK <= 166MHz
                                     INITIAL_LATENCY == 7 ? 4'b1110 :  // CLK <= 200MHz (default)
                                                            4'bxxxx;

    // fixed latency enable
    localparam [03:03] CR0_FIXED = FIXED_LATENCY_ENABLE ? 1'b1    // fixed 2 times initial latency (default)
                                                        : 1'b0;   // variable latency

    // hybrid burst enable
    localparam [03:03] CR0_HYBRID = HYBRID_BURST_ENABLE ? 1'b1    // wrapped burst sequences in legacy wrapped burst manner (default)
                                                        : 1'b0;   // wrapped burst sequences to follow hybrid burst sequencing

    // burst length
    localparam [01:00] CR0_BURST = BURST_LENGTH == 128 ? 2'b00 :
                                   BURST_LENGTH ==  64 ? 2'b01 :
                                   BURST_LENGTH ==  16 ? 2'b10 :
                                   BURST_LENGTH ==  32 ? 2'b11 :  // (default)
                                                         2'bxx;

    // reserved
    localparam [15:07] CR1_RESERVED = {8'hFF, 1'b1};  // (default)

    // master clock type
    localparam [06:06] CR1_CLOCK = MASTER_CLOCK_TYPE ? 1'b1   // single ended (default)
                                                     : 1'b0;  // differential

    // hybrid sleep
    localparam [05:05] CR1_SLEEP = 1'b0;  // normal operation (default)

    // partial array refresh
    localparam [04:02] CR1_PARTIAL = 3'b000;  // full array 2 times (default)

    // distributed refresh interval
    localparam [04:02] CR1_DISTRIBUTED = 2'b01;  // 4us (default)

///////////////////////////////////////////////////////////////////////////////
// timing parameters/signals
///////////////////////////////////////////////////////////////////////////////

    // timing that depends on clock frequency
    localparam int unsigned T_RWR_LENGTH = 2;
    localparam int unsigned T_RWR_WIDTH = $clog2(T_RWR_LENGTH);

    // counter for (AC sequence + latency)      AC
    localparam int unsigned AC_LAT_CNT_LENGTH = 3 + 2*INITIAL_LATENCY;
    localparam int unsigned AC_LAT_CNT_WIDTH = $clog2(AC_LAT_CNT_LENGTH);

    //
    logic                   fsm_sdr_cycle;  // active CS cycle
    logic                   fsm_sdr_idle;   // idle again after some clock periods
    logic [T_RWR_WIDTH-1:0] fsm_sdr_rwr_cnt;

///////////////////////////////////////////////////////////////////////////////
// HyperRAM configuration/status interface
///////////////////////////////////////////////////////////////////////////////

// | address    | type | pwr/rst      | description |
// |------------|------|--------------|-------------|
// | 7'h00:7h07 |  RW  | CR0 seq.     | Configuration sequence 0 (intended for HyperRAM configuration register 0 write). |
// | 7'h08:7h0f |  RW  | CR0 seq.     | Configuration sequence 0 (intended for HyperRAM configuration register 1 write). |
// | 7'h10:7h17 |  RW  | undefined    | Configuration sequence 0 (intended for HyperRAM entering power conservation modes). |
// | 7'h18:7h1f |  RW  | undefined    | Configuration sequence 0 (intended for reading HyperRAM configuration registers). |
// | 7'h20      |  RW  | 8'b????_0000 | HyperRAM device Reset/CS register; [1:0] reset (active low), [3:2] CS (active high). |
// | 7'h21      |  RW  | 8'b????_???? | Configuration read/write request; [7:6] sequence index, [5:4] instance enable/status, [5] instance select, [4] start/status. |
// | 7'h22      |  RW  | 8'b????_???? | CK DLL steps. |
// | 7'h23      |  RW  | 8'b????_???? | Delay register. |
// | 7'h40:6h5f |  RW  |              | Configuration register read RWDS. | 
// | 7'h60:6h7f |  RW  |              | Configuration register read DQ. | 


    // configuration sequence memory (only default for configuration register 0/1 are initialized on power-up)
    // TODO: check the burst type bit, Infineon seems to have preferences
    logic [16-1:0] cfg_mem [0:16-1] = '{
        // Configuration Register 0 Write
        {2'd0, 2'd0}: {8'h60, 8'h00},  // CA[47:32]
        {2'd0, 2'd1}: {8'h01, 8'h00},  // CA[31:16]
        {2'd0, 2'd2}: {8'h00, 8'h00},  // CA[15:00]
        {2'd0, 2'd3}: {CR0_DEEP_PD, CR0_DRIVE, CR0_RESERVED, CR0_LATENCY, CR0_FIXED, CR0_HYBRID, CR0_BURST},
        // Configuration Register 1 Write
        {2'd1, 2'd0}: {8'h60, 8'h00},  // CA[47:32]
        {2'd1, 2'd1}: {8'h01, 8'h00},  // CA[31:16]
        {2'd1, 2'd2}: {8'h00, 8'h01},  // CA[15:00]
        {2'd1, 2'd3}: {CR1_RESERVED, CR1_CLOCK, CR1_SLEEP, CR1_PARTIAL, CR1_DISTRIBUTED},
        default: '0
    };

    // NOTE: according to the Verilog simulation models, the delay type selection SDTAP
    //       also acts as an active low reset for the delay (reset to C_STATIC_DLY parameter)

    // NOTE: according to the Verilog simulation models, the delay flag DF
    //       indicates whether the current delay is saturated
    //       at zero (if SETN==1) or max 127 (if SETN==0)

    // IODELAY signals
    logic       cfg_df_rwds;  // an output flag that represents under-flow or overflow in dynamic delay adjustment
    logic [7:0] cfg_df_dq;
    logic       cfg_sdtap;  // delay type selection (0: loads the static delay, 1: uses the dynamic delay)
    logic       cfg_value;  // a falling edge on VALUE performs a dynamic increment/decrement
    logic       cfg_setn;   // sets the direction of dynamic delay adjustment (0: Increases delay, 1: Decreases delay)

    // configuration interface write access
    always_ff @(posedge ctl_clk)
    if (ctl_valid) begin
        if (ctl_addr[6] == 1'b0) begin
            // write to configuration memory (big endian)
            if (ctl_write) begin
                if (ctl_addr[0]) cfg_mem[ctl_addr[5-1:1]][07:00] <= ctl_wdata;
                else             cfg_mem[ctl_addr[5-1:1]][15:08] <= ctl_wdata;
            end
        end else begin
            
        end
    end

    // configuration interface read access
    always_comb begin
        if (ctl_addr[6] == 1'b0) begin
            // read from configuration memory
            if (ctl_addr[0]) ctl_rdata = cfg_mem[ctl_addr[5-1:1]][07:00];
            else             ctl_rdata = cfg_mem[ctl_addr[5-1:1]][15:08];
        end else begin
            
        end
    end
    

    // TODO: state machine for delay adjustment, since the signals are not synchronous, no CDC is required
    assign cfg_sdtap = 1'b0;  // static delay is used
    assign cfg_value = 1'b0;
    assign cfg_setn  = 1'b0;

///////////////////////////////////////////////////////////////////////////////
// clock DLL
///////////////////////////////////////////////////////////////////////////////

    // DLL signals
    logic [7:0] dll_step    ;
    logic       dll_lock    ;
    logic       dll_updncntl;
    logic       dll_stop    ;

    // DLLDLY signals
    logic [7:0] dlldly_step  ;
    logic       dlldly_dir   ;
    logic       dlldly_loadn ;
    logic       dlldly_move  ;
    logic       dlldly_flag  ;
    logic       dlldly_clkout;

    // DLL continuously outputs the measured number of steps
    // NOTE: performing the measurement once and than
    //       latching the output and stopping the measurement
    //       might reduce power and affect stability
    assign dll_updncntl = 1'b0;  // step number output latch enable (active low)
    assign dll_stop     = 1'b0;

    // DLL measures the number of ~25ps steps needed for a 90DEG phase shift
    DLL #(
        .SCAL_EN   ("false"),  // 90DEG phase shift
        .DIV_SEL   (1'b0)      // 1'b0, normal lock mode; 1'b1, fast lock mode
    ) dll (
        .STEP     (dll_step    ),
        .LOCK     (dll_lock    ),
        .UPDNCNTL (dll_updncntl),
        .STOP     (dll_stop    ),
        .CLKIN    (clk),
        .RESET    (rst)
    );

    // use the STEP number from DLL to drive DLLDLY
    assign dlldly_step  = dll_step;

    // DLLDLY does not dynamically adjust the delay (phase shift)
    assign dlldly_loadn = 1'b0;
    assign dlldly_move  = 1'b0;
    assign dlldly_dir   = 1'b0;

    // DLLDLY applies the number of delay steps to the clock output
    DLLDLY #(
        .DLL_INSEL (1'b1),
        .DLY_SIGN  (1'b0),
        .DLY_ADJ   (0)
    ) dlldly (
        .CLKOUT  (dlldly_clkout),
        .FLAG    (dlldly_flag  ),
        .DLLSTEP (dlldly_step  ),
        .LOADN   (dlldly_loadn ),
        .MOVE    (dlldly_move  ),
        .DIR     (dlldly_dir   ),
        .CLKIN   (clk)
    );

    // phase-shifted clock for driving CK/CK#
    logic clk_ck;

    assign clk_ck = dlldly_clkout;

///////////////////////////////////////////////////////////////////////////////
// configuration write request/status FSM
///////////////////////////////////////////////////////////////////////////////

    // configuration write request/status
    logic          cfg_transfer;

    logic          fsm_cfg_cycle;
    logic          fsm_cfg_last;
    logic  [2-1:0] fsm_cfg_cnt;       // cycle counter

    // FSM configuration signals
    logic  [2-1:0] fsm_cfg_index;
    logic [16-1:0] fsm_cfg_dq;

    assign cfg_ready    = ~fsm_cfg_cycle & fsm_sdr_idle;
    assign cfg_transfer = cfg_valid & cfg_ready;

    // copy index on transfer
    always_ff @(posedge clk)
    if (cfg_transfer) begin
        fsm_cfg_index <= cfg_index;
    end

    // configuration FSM
    always_ff @(posedge clk)
    if (rst) begin
        fsm_cfg_cycle <= 1'b0;
        fsm_cfg_cnt   <= 2'd0;
    end else begin
        // IDLE
        if (~fsm_cfg_cycle) begin
            if (cfg_transfer) begin
                fsm_cfg_cycle <= 1'b1;
            end
        end
        // CYCLE
        else begin
            fsm_cfg_cnt <= fsm_cfg_cnt + 2'd1;
            if (fsm_cfg_last) begin
                fsm_cfg_cycle  <= 1'b0;
            end
        end
    end

    assign fsm_cfg_last = (fsm_cfg_cnt == 2'd3);

    // configuration memory readout
    assign fsm_cfg_dq = cfg_mem[{fsm_cfg_index, fsm_cfg_cnt}];

///////////////////////////////////////////////////////////////////////////////
// interface data read/write FSM
///////////////////////////////////////////////////////////////////////////////

    // system bus signals
    wire           inf_req_transfer;

    // FSM signals
    logic          fsm_req_read ;
    logic          fsm_dat_cycle;
    logic          fsm_dat_ac   ;
    logic          fsm_dat_read ;
    logic          fsm_dat_write;
    logic                        fsm_lat_cycle;  // latency cycle
    logic [AC_LAT_CNT_WIDTH-1:0] fsm_lat_cnt  ;  // latency counter
    logic                        fsm_lat_last ;  // latency last
    logic  [8-1:0] fsm_rdt_cnt  ;  // read data counter
    logic  [8-0:0] fsm_rdt_next ;  // read data counter next
    logic          fsm_rdt_last ;  // read data counter last
    logic          fsm_dat_rwds ;
    logic          fsm_dat_extended;

    logic [48-1:0] inf_req_ac_cmb;  // address-control [47:0] combinational
    logic [32-1:0] fsm_req_ac_reg;  // address-control [31:0] shift register

    // Main FSM for HyperRAM read/write
    always_ff @(posedge clk)
    if (rst) begin
        // FSM
        fsm_dat_cycle    <= 1'b0;
        fsm_req_read     <= 1'b0;
        fsm_dat_ac       <= 1'b0;
        fsm_dat_read     <= 1'b0;
        fsm_dat_write    <= 1'b0;
        fsm_lat_cnt      <= 0;
        fsm_rdt_cnt      <= 0;
        fsm_dat_extended <= 1'b0;
        fsm_req_ac_reg   <= '0;
    end else begin
        // sample RWDS to see if additional latency is requested
        if (fsm_lat_cnt == 6)  fsm_dat_extended <= fsm_dat_rwds;

        // IDLE
        if (~fsm_dat_cycle) begin
            if (inf_req_transfer) begin
                // start cycle
                fsm_dat_cycle  <= 1'b1;
                fsm_dat_ac     <= 1'b1;
                fsm_lat_cycle  <= 1'b1;
                fsm_lat_cnt    <=  'd1;
                // copy values from interface request
                fsm_req_read   <= inf_req_read;
                fsm_req_ac_reg <= inf_req_ac_cmb[31:0];
                if (inf_req_read) begin
                    fsm_rdt_cnt    <= inf_req_size;                    
                end
            end
        end
        // CYCLE
        else begin
            if (fsm_lat_last) begin
                fsm_lat_cycle <= 1'b0;
                fsm_lat_cnt <= 0;
            end else begin
                fsm_lat_cnt <= fsm_lat_cnt + fsm_lat_cycle;
            end

            if (fsm_lat_cnt == 2)  fsm_dat_ac <= 1'b0;

            // before read data becomes valid, copy ...
            if (fsm_lat_last) begin
                fsm_dat_write <= ~fsm_req_read;
                fsm_dat_read  <=  fsm_req_read;
            end else begin
                if (fsm_dat_write & inf_wdt_last) begin
                    fsm_dat_write <= 1'b0;
                end
                if (fsm_dat_read  & fsm_rdt_last) begin
                    fsm_dat_read  <= 1'b0;
                end
                if (fsm_req_read) begin
                    if (fsm_rdt_last) begin
                        fsm_dat_cycle <= 1'b0;
                    end
                end else begin
                    if (inf_wdt_last) begin
                        fsm_dat_cycle <= 1'b0;
                    end
                end
                fsm_rdt_cnt <= fsm_rdt_next;
            end

            fsm_req_ac_reg[31:16] <= fsm_req_ac_reg[15:0];
        end
    end

    logic fsm_lat_last1;
    logic fsm_lat_last2;

    assign fsm_lat_last1 = (fsm_lat_cnt == 1+INITIAL_LATENCY*1);
    assign fsm_lat_last2 = (fsm_lat_cnt == 1+INITIAL_LATENCY*2);

    // FSM last
    generate
    if (INITIAL_LATENCY == 4) begin
        always_comb
        begin
            fsm_lat_last = ~fsm_dat_rwds     & fsm_lat_last1
                         |  fsm_dat_extended & fsm_lat_last2;
        end
    end else begin
        always_comb
        begin
            fsm_lat_last = ~fsm_dat_extended & fsm_lat_last1
                         |  fsm_dat_extended & fsm_lat_last2;
        end
    end
    endgenerate

    assign fsm_rdt_next = {1'b0, fsm_rdt_cnt} - fsm_dat_read;
    assign fsm_rdt_last = fsm_rdt_next[8];


    // AC field range:   [47]        , [46], [45]        , [44:16]           , [15:3]  , [2:0]
    // AC field name:    R/W#        , AS  , burst type  , address           , reserved, address
    assign inf_req_ac_cmb = {inf_req_read, 1'b0, inf_req_brst, inf_req_addr[31:3], 13'b0   , inf_req_addr[2:0]};

///////////////////////////////////////////////////////////////////////////////
// SDR (single data rate) FSM (handling clock frequency dependant timing)
///////////////////////////////////////////////////////////////////////////////

    always_ff @(posedge clk, posedge rst)
    if (rst) begin
        fsm_sdr_rwr_cnt <= '0;
    end else begin
        if (fsm_sdr_cycle) begin
            fsm_sdr_rwr_cnt <= T_RWR_LENGTH-1;
        end else if (~fsm_sdr_idle) begin
            fsm_sdr_rwr_cnt <= fsm_sdr_rwr_cnt - 'd1;
        end
    end

    // FSM is active during a fsm_dat_cycle and its start
    assign fsm_sdr_cycle = fsm_cfg_cycle | inf_req_transfer | fsm_dat_cycle;

    assign fsm_sdr_idle = ~|fsm_sdr_rwr_cnt;

///////////////////////////////////////////////////////////////////////////////
// SDR (single data rate) logic
///////////////////////////////////////////////////////////////////////////////

    // DQ path multiplexer
    logic [2-1:0] sdr_mux_dq_s;  // select
    logic [8-1:0] sdr_mux_dq_p [0:4-1];
    logic [8-1:0] sdr_mux_dq_n [0:4-1];

    // DDR input/output signals
    logic         sdr_ck_e;
    logic         sdr_ck_e_dly;
    logic         sdr_cs_n;
    logic         sdr_rwds_t;
    logic         sdr_rwds_o_p;
    logic         sdr_rwds_o_n;
    wire          sdr_rwds_i_p;
    wire          sdr_rwds_i_n;
    logic         sdr_dq_t;
    logic [8-1:0] sdr_dq_o_p;
    logic [8-1:0] sdr_dq_o_n;
    wire  [8-1:0] sdr_dq_i_p;
    wire  [8-1:0] sdr_dq_i_n;

    // RWDS
    assign sdr_rwds_o_p = ~inf_wdt_byte[0] & fsm_dat_write;
    assign sdr_rwds_o_n = ~inf_wdt_byte[1] & fsm_dat_write;

    assign fsm_dat_rwds = sdr_rwds_i_n;

    // DQ multiplexer array
    //                  configuration   , AC (combinational)  , AC (shift register) , write data
    assign sdr_mux_dq_p = '{0: fsm_cfg_dq[15:08], 1: inf_req_ac_cmb[47:40], 2: fsm_req_ac_reg[31:24], 3: inf_wdt_data[07:00]};
    assign sdr_mux_dq_n = '{0: fsm_cfg_dq[07:00], 1: inf_req_ac_cmb[39:32], 2: fsm_req_ac_reg[23:16], 3: inf_wdt_data[15:08]};

    // DQ multiplexer
    assign sdr_dq_o_p = sdr_mux_dq_p[sdr_mux_dq_s];
    assign sdr_dq_o_n = sdr_mux_dq_n[sdr_mux_dq_s];

    // DQ multiplexer select
    always_comb begin
        if      (fsm_cfg_cycle)     sdr_mux_dq_s = 2'd0;  // configuration
        else if (inf_req_transfer)  sdr_mux_dq_s = 2'd1;  // AC (combinational)
        else if (fsm_dat_ac)        sdr_mux_dq_s = 2'd2;  // AC (registered)
        else                        sdr_mux_dq_s = 2'd3;  // write data
    end

    // SDR: CK CS# DQ RWDS
    assign sdr_ck_e   =  fsm_sdr_cycle;
    assign sdr_cs_n   = ~fsm_sdr_cycle;
    assign sdr_dq_t   = ~(fsm_cfg_cycle | inf_req_transfer | fsm_dat_ac | fsm_dat_write);
    assign sdr_rwds_t = ~(~fsm_req_read & fsm_lat_last | fsm_dat_write);

//    // delayed
//    logic         sdr_dq_t_dly;
//    always_ff @(posedge clk)
//    if (rst)  sdr_dq_t_dly <= 1'b0;
//    else      sdr_dq_t_dly <= sdr_dq_t;

    // delayed SDR clock
    // TODO: maybe driving this on the clock negative edge would make sense
//    always_ff @(negedge clk)
    always_ff @(posedge clk)
    if (rst)  sdr_ck_e_dly <= 1'b0;
    else      sdr_ck_e_dly <= sdr_ck_e;

///////////////////////////////////////////////////////////////////////////////
// system bus
///////////////////////////////////////////////////////////////////////////////

    assign inf_req_ready = ~fsm_dat_cycle & fsm_sdr_idle;

    assign inf_req_transfer = inf_req_valid & inf_req_ready;

    assign inf_wdt_ready = fsm_dat_write;

    // system bus read data
    assign inf_rdt_data = {sdr_dq_i_p, sdr_dq_i_n};

    // system bus read data pulse
    assign inf_rdt_strb = fsm_dat_read & (sdr_rwds_i_p ^ sdr_rwds_i_n);

///////////////////////////////////////////////////////////////////////////////
// HyperRAM RESET# output
///////////////////////////////////////////////////////////////////////////////

    logic sdr_reset_n;
    logic ddr_reset_n_o;

    always_ff @(posedge clk, posedge rst)
    if (rst)  sdr_reset_n <= 1'b0;
    else      sdr_reset_n <= 1'b1;

    ODDR oddr_rst (
        .Q0  (ddr_reset_n_o),
        .Q1  (),
        .D0  (sdr_reset_n),
        .D1  (sdr_reset_n),
        .TX  (1'b1),
        .CLK (clk)
    );

    OBUF obuf_reset_n (
        .O   (O_psram_reset_n),
        .I   (ddr_reset_n_o)
    );

///////////////////////////////////////////////////////////////////////////////
// HyperRAM CK/CK# output
///////////////////////////////////////////////////////////////////////////////

    wire ddr_ck_o;    // IO output
    wire ddr_ck_n_o;  // IO output

    // Note: ck uses phase-shifted clock clk_ck
    ODDR #(
        .INIT (1'b0)
    ) oddr_ck (
        .Q0  (ddr_ck_o),
        .Q1  (),
        .D0  (sdr_ck_e_dly),
        .D1  (1'b0),
        .TX  (1'b1),
        .CLK (clk_ck)
    );

    ODDR #(
        .INIT (1'b1)
    ) oddr_ck_n (
        .Q0  (ddr_ck_n_o),
        .Q1  (),
        .D0  (~sdr_ck_e_dly),
        .D1  (1'b1),
        .TX  (1'b1),
        .CLK (clk_ck)
    );

    OBUF obuf_ck (
        .O   (O_psram_ck),
        .I   (ddr_ck_o)
    );

    OBUF obuf_ck_p (
        .O   (O_psram_ck_n),
        .I   (ddr_ck_n_o)
    );

///////////////////////////////////////////////////////////////////////////////
// HyperRAM CS# output
///////////////////////////////////////////////////////////////////////////////

    wire ddr_cs_n_o;  // IO output

    ODDR #(
        .TXCLK_POL (1'b1),
        .INIT (1'b1)
    ) oddr_cs_n (
        .Q0  (ddr_cs_n_o),
        .Q1  (),
        .D0  (sdr_cs_n),
        .D1  (sdr_cs_n),
        .TX  (1'b1),
        .CLK (clk)
    );

    OBUF obuf_cs_n (
        .O   (O_psram_cs_n),
        .I   (ddr_cs_n_o)
    );

///////////////////////////////////////////////////////////////////////////////
// HyperRAM RWDS output/input
///////////////////////////////////////////////////////////////////////////////

    wire ddr_rwds_o;  // IO output
    wire ddr_rwds_t;  // IO tristate
    wire ddr_rwds_i;  // IO input
    wire ddr_rwds_d;  // IO input delay

    ODDR #(
        .TXCLK_POL (1'b0)
    ) oddr_rwds (
        .Q0  (ddr_rwds_o),
        .Q1  (ddr_rwds_t),
        .D0  (sdr_rwds_o_p),
        .D1  (sdr_rwds_o_n),
        .TX  (sdr_rwds_t),
        .CLK (clk)
    );

    IOBUF iobuf_rwds (
        .O   (ddr_rwds_i),
        .IO  (IO_psram_rwds),
        .I   (ddr_rwds_o),
        .OEN (ddr_rwds_t)
    );

    IODELAY #(
        .C_STATIC_DLY (0)
    ) idelay_rwds (
        .DO    (ddr_rwds_d),
        .DF    (cfg_df_rwds),
        .DI    (ddr_rwds_i),
        .SDTAP (cfg_sdtap),
        .VALUE (cfg_value),
        .SETN  (cfg_setn)
    );

    // Tristate DDR input
    IDDR iddr_rwds (
        .Q0  (sdr_rwds_i_p),
        .Q1  (sdr_rwds_i_n),
        .D   (ddr_rwds_d),
        .CLK (clk)
    );

///////////////////////////////////////////////////////////////////////////////
// HyperRAM DQ output/input
///////////////////////////////////////////////////////////////////////////////

    wire [7:0] ddr_dq_o;  // IO output
    wire [7:0] ddr_dq_t;  // IO tristate
    wire [7:0] ddr_dq_i;  // IO input
    wire [7:0] ddr_dq_d;  // IO input delay

    genvar i;
    generate
    for (i=0; i<=7; i++) begin: dq

        ODDR #(
//            .TXCLK_POL (1'b1)
            .TXCLK_POL (1'b0)
        ) oddr_dq (
            .Q0  (ddr_dq_o   [i]),
            .Q1  (ddr_dq_t   [i]),
            .D0  (sdr_dq_o_p [i]),
            .D1  (sdr_dq_o_n [i]),
            .TX  (sdr_dq_t),
            .CLK (clk)
        );

        IOBUF iobuf_dq (
            .O   (ddr_dq_i   [i]),
            .IO  (IO_psram_dq[i]),
            .I   (ddr_dq_o   [i]),
            .OEN (ddr_dq_t   [i])
        );

        IODELAY #(
            .C_STATIC_DLY (0)
        ) idelay_dq (
            .DO    (ddr_dq_d [i]),
            .DF    (cfg_df_dq[i]),
            .DI    (ddr_dq_i [i]),
            .SDTAP (cfg_sdtap),
            .VALUE (cfg_value),
            .SETN  (cfg_setn)
        );

        IDDR iddr_dq (
            .Q0  (sdr_dq_i_p [i]),
            .Q1  (sdr_dq_i_n [i]),
            .D   (ddr_dq_d   [i]),
            .CLK (clk)
        );

    end: dq
    endgenerate

endmodule: hyperram_phy
