// 27.0 MHz on board XTAL
create_clock -name clk_sys -period 37.037 [get_ports {XTAL_IN}]

//create_generated_clock -name clk_psram_ck -source [get_pins {*/hyperram_dlldly*/CLKIN}] -phase 90 [get_pins {*/hyperram_dlldly*/CLKOUT}]

//set_false_path -from [get_pins {soc/DUT/phy/dll/STEP[*]}] -through [get_nets {soc/DUT/*ctl_rdata*}] 
set_false_path -through [get_pins {*dll/STEP[*]}]
set_false_path -to [get_pins {*ctl_rsp_tgl0_s0/D}]
set_false_path -to [get_pins {*phy_rst_r0*/D}]

// PHY configuration signals CDC
set_false_path -to   [get_pins {*/ctl_req_tgl0*/D}]
set_false_path -from [get_pins {*/ctl_cfg_index*/Q}]
set_false_path -from [get_pins {*/ctl_tmg_latency*/Q}]
set_false_path -from [get_pins {*/ctl_cfg_select*/Q}]

// PHY interface request CDC
set_false_path -to   [get_pins {*/cdc_toggle0*/D}]
set_false_path -to   [get_pins {*/inf_req_brst*/D}]
set_false_path -to   [get_pins {*/inf_req_read*/D}]
set_false_path -to   [get_pins {*/inf_req_size*/D}]
set_false_path -to   [get_pins {*/inf_req_addr*/D}]
