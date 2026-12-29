////////////////////////////////////////////////////////////////////////////////
// Tang Nano 9k SoC for testing the HyperRAM PHY
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

module tangnano9k_hyperram_phy_demo (
    // 27MHz clock
    input  logic       XTAL_IN,
    // buttons
    input  logic [2:1] S,
    // LEDs (orange)
    inout  logic [6:1] LED,
    // UART
    output logic       FPGA_TX,
    input  logic       FPGA_RX,
    // HyperRAM
    output logic  [2-1:0]  O_psram_reset_n,
    output logic  [2-1:0]  O_psram_ck,
    output logic  [2-1:0]  O_psram_ck_n,
    output logic  [2-1:0]  O_psram_cs_n,
    inout  logic  [2-1:0] IO_psram_rwds,
    inout  logic [16-1:0] IO_psram_dq
);

///////////////////////////////////////////////////////////////////////////////
// local parameters
////////////////////////////////////////////////////////////////////////////////

    localparam int unsigned GPIO_DAT = $bits(LED);

///////////////////////////////////////////////////////////////////////////////
// local signals
////////////////////////////////////////////////////////////////////////////////

    // clock/reset
    logic clk;
    logic rst;

    // HyperRAM clock/reset
    logic phy_clk;
    logic phy_rst;

    // GPIO
    logic [GPIO_DAT-1:0] gpio_o;
    logic [GPIO_DAT-1:0] gpio_e;
    logic [GPIO_DAT-1:0] gpio_i;

///////////////////////////////////////////////////////////////////////////////
// PLL
////////////////////////////////////////////////////////////////////////////////

    CLKDIV #(
        .DIV_MODE ("2"),
        .GSREN    ("false")
    ) clkdiv_inst (
        .HCLKIN (XTAL_IN),
        .RESETN (1'b0),
        .CALIB  (1'b0),
        .CLKOUT (clk)
    );

    rPLL #(
        .FCLKIN           ("27"),
        .DYN_IDIV_SEL     ("false"),
        .IDIV_SEL         (6),
        .DYN_FBDIV_SEL    ("false"),
        .FBDIV_SEL        (42),
        .DYN_ODIV_SEL     ("false"),
        .ODIV_SEL         (4),
        .PSDA_SEL         ("0000"),
        .DYN_DA_EN        ("false"),
        .DUTYDA_SEL       ("1000"),
        .CLKOUT_FT_DIR    (1'b1),
        .CLKOUTP_FT_DIR   (1'b1),
        .CLKOUT_DLY_STEP  (0),
        .CLKOUTP_DLY_STEP (0),
        .CLKFB_SEL        ("internal"),
        .CLKOUT_BYPASS    ("false"),
        .CLKOUTP_BYPASS   ("false"),
        .CLKOUTD_BYPASS   ("false"),
        .DYN_SDIV_SEL     (2),
        .CLKOUTD_SRC      ("CLKOUT"),
        .CLKOUTD3_SRC     ("CLKOUT"),
        .DEVICE           ("GW1NR-9C")
    ) hyperram_phy_pll (
        .CLKOUT   (phy_clk),
        .LOCK     (lock),
        .CLKOUTP  (),
        .CLKOUTD  (),
        .CLKOUTD3 (),
        .RESET    (1'b0),
        .RESET_P  (1'b0),
        .CLKIN    (XTAL_IN),
        .CLKFB    (1'b0),
        .FBDSEL   (6'b000000),
        .IDSEL    (6'b000000),
        .ODSEL    (6'b000000),
        .PSDA     (4'b0000),
        .DUTYDA   (4'b0000),
        .FDLY     (4'b0000)
    );

///////////////////////////////////////////////////////////////////////////////
// reset synchronizer
////////////////////////////////////////////////////////////////////////////////

    logic [2:1] S_r0;
    logic [2:1] S_r1;

    always_ff @(posedge XTAL_IN)
    begin
        S_r0 <= S;
        S_r1 <= S_r0;
    end

    // TODO: use proper button debouncing and synchronous release reset
    assign rst = ~S_r1[1];  // buttons are active low

    //logic rst_r;

    //always @(posedge clk, negedge ck_rst)
    //if (~ck_rst)  {rst, rst_r} <= 2'b1;
    //else          {rst, rst_r} <= {rst_r, 1'b0};

////////////////////////////////////////////////////////////////////////////////
// R5P SoC instance
////////////////////////////////////////////////////////////////////////////////

    logic phy_rst_r0;
    logic phy_rst_r1;
    
    always_ff @(posedge phy_clk)
    begin
        phy_rst_r0 <= rst;
        phy_rst_r1 <= phy_rst_r0;
    end

    assign phy_rst = phy_rst_r1;

    tangnano9k_hyperram_phy_demo_top #(
        .GPIO_DAT  (GPIO_DAT),
        .FIFO_SIZ  (16),        // UART FIFO is based on Gowin RAM16SDP4
        .MEM_SIZ   (2**14)      // 16kB
    ) soc (
        // system signals
        .clk       (clk),
        .rst       (rst),
        // GPIO
        .gpio_o    (gpio_o),
        .gpio_e    (gpio_e),
        .gpio_i    (gpio_i),
        // UART
        .uart_txd  (FPGA_TX),
        .uart_rxd  (FPGA_RX),
        // HyperRAM clock/reset
        .phy_clk          (phy_clk),
        .phy_rst          (phy_rst),        
        // HyperRAM
         .O_psram_reset_n ( O_psram_reset_n),
         .O_psram_ck      ( O_psram_ck     ),
         .O_psram_ck_n    ( O_psram_ck_n   ),
         .O_psram_cs_n    ( O_psram_cs_n   ),
        .IO_psram_rwds    (IO_psram_rwds   ),
        .IO_psram_dq      (IO_psram_dq     )
    );

////////////////////////////////////////////////////////////////////////////////
// GPIO
////////////////////////////////////////////////////////////////////////////////

    // GPIO inputs
    assign gpio_i[GPIO_DAT-1:0] = LED;

    // GPIO outputs
    generate
    for (genvar i=0; i<GPIO_DAT; i++) begin
        assign LED[i+1] = gpio_e[i] ? ~gpio_o[i] : 1'bz;
    end
    endgenerate

endmodule: tangnano9k_hyperram_phy_demo
