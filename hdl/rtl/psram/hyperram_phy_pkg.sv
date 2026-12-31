///////////////////////////////////////////////////////////////////////////////
// HyperRAM package (configuration register definitions)
//
// Copyright 2026 Iztok Jeras <iztok.jeras@gmail.com>
//
// Licensed under CERN-OHL-P v2 or later
///////////////////////////////////////////////////////////////////////////////

package hyperram_phy_pkg;

///////////////////////////////////////////////////////////////////////////////
// Winbond W955D8MBYA configuration registers
///////////////////////////////////////////////////////////////////////////////

/*  Configuration register 0
  
    | CR0 Bit | Function               | Settings (Binary) |
    |---------|------------------------|-------------------|
    |    [15] | Deep Power Down Enable | `1'b0`: Writing 0 to CR0[15] causes the device to enter Deep Power Down (DPD)
    |         |                        | `1'b1`: Normal operation (default)
    |         |                        | HyperRAM will automatically set the value of CR0[15] to `1'b1` after exit DPD.
    | [14:12] | Drive Strength         | `3'b000`: 50 ohms (default)
    |         |                        | `3'b001`: 35 ohms
    |         |                        | `3'b010`: 100 ohms
    |         |                        | `3'b011`: 200 ohms
    |         |                        | `others`: Reserved
    | [11: 8] | Reserved               | `4'b1111`: Reserved (default)
    |         |                        | Reserved for Future Use.
    |         |                        | When writing this register, these bits should be set to 1 for future compatibility.
    | [ 7: 4] | Initial Latency        | `4'b0000`: 5 Clock Latency for clock rate ≤ 133MHz
    |         |                        | `4'b0001`: 6 Clock Latency for clock rate ≤ 166MHz (default)
    |         |                        | `4'b1110`: 3 Clock Latency for clock rate ≤ 83MHz
    |         |                        | `4'b1111`: 4 Clock Latency for clock rate ≤ 104MHz
    |         |                        | `others: Reserved
    |    [ 3] | Fixed Latency Enable   | `1'b0`: Variable Initial Latency – 1 or 2 times Initial Latency depending on RWDS during CA cycles.
    |         |                        | `1'b1`: Fixed 2 times Initial Latency (default)
    |    [ 2] | Burst Type             | `1'b0`: Reserved
    |         |                        | `1'b1`: Wrapped burst sequences in legacy wrapped burst manner (default)
    | [ 1: 0] | Burst Length           | `2'b00`: 128 bytes
    |         |                        | `2'b01`: 64 bytes
    |         |                        | `2'b10`: 16 bytes
    |         |                        | `2'b11`: 32 bytes (default)
*/

    localparam logic [16-1:0] W955D8MBYA_CR0_DEFAULT = {
        1'b1,     //    [15] Deep Power Down Enable
        3'b000,   // [14:12] Drive Strength
        4'b1111,  // [11: 8] Reserved
        4'b0001,  // [ 7: 4] Initial Latency
        1'b1,     //    [ 3] Fixed Latency Enable
        1'b1,     //    [ 2] Burst Type
        2'b11     // [ 1: 0] Burst Length
    };

/*  Configuration register 1
  
    | CR1 Bit | Function               | Settings (Binary) |
    |---------|------------------------|-------------------|
    | [15: 7] | Reserved               | `9'b0000_0000_0`: Reserved (default)
    |         |                        | When writing this register, these bits should keep `9'b000000000` for future compatibility.
    |    [ 6] | Refresh Rate           | `1'b0`: The HyperRAM refresh the internal cell array using faster rate
    |         |                        | `1'b1`: The HyperRAM refresh the internal cell array using normal rate
    |         |                        | Read only. Write operation will not affect this bit.
    |    [ 5] | Hybrid Sleep           | `1'b0`: Normal operation (default)
    |         |                        | `1'b1`: Writing 1 to CR1[5] causes the device to enter Hybrid Sleep (HS) State
    | [ 4: 3] | Reserved               | `2'b00`: Reserved
    |         |                        | When writing this register, these bits should keep 00b
    | [ 2: 0] | Partial Array Refresh  | `3'b000`: Full Array (default)
    |         |                        | `3'b001`: Bottom 1/2 Array
    |         |                        | `3'b010`: Bottom 1/4 Array
    |         |                        | `3'b011`: Bottom 1/8 Array
    |         |                        | `3'b100`: None
    |         |                        | `3'b101`: Top 1/2 Array
    |         |                        | `3'b110`: Top 1/4 Array
    |         |                        | `3'b111`: Top 1/8 Array
    |         |                        | The array means default 32Mb density.
*/

    localparam logic [16-1:0] W955D8MBYA_CR1_DEFAULT = {
        9'b000000000,  // [15: 7] Reserved
        1'b1,          //    [ 6] Refresh Rate
        1'b0,          //    [ 5] Hybrid Sleep
        2'b00,         // [ 4: 3] Reserved
        3'b000         // [ 2: 0] Partial Array Refresh
    };

///////////////////////////////////////////////////////////////////////////////
// register space write/read sequence array
///////////////////////////////////////////////////////////////////////////////

    // configuration request sequence memory (containing 4 sequences) default initialization value
    localparam logic [16-1:0] CFG_REQ_MEM_DEFAULT [0:16-1] = '{
    //  CA[47:32], CA[31:16], CA[15:00], CR[0/1]
        16'h60_00, 16'h01_00, 16'h00_00, W955D8MBYA_CR0_DEFAULT,  // CR0 Write (default)
        16'h60_00, 16'h01_00, 16'h00_01, W955D8MBYA_CR1_DEFAULT,  // CR1 Write (default)
        16'h60_00, 16'h01_00, 16'h00_00, W955D8MBYA_CR0_DEFAULT & 16'b0_111_1111_1111_1_1_11,  // CR0 Write (default, deep power down)
        16'h60_00, 16'h01_00, 16'h00_01, W955D8MBYA_CR1_DEFAULT | 16'b000000000_0_1_00_000     // CR1 Write (default, hybrid sleep)
    };

endpackage: hyperram_phy_pkg