// 27.0 MHz on board XTAL
create_clock -name XTAL_IN -period 37.037 [get_ports {XTAL_IN}]

set_false_path -from [get_pins {soc/DUT/phy/dll/STEP[*]}] -through [get_nets {soc/DUT/*ctl_rdata*}] 
set_false_path -through [get_pins {*dll/STEP[*]}]
set_false_path -to [get_pins {*ctl_rsp_tgl0_s0/D}]
set_false_path -to [get_pins {*phy_rst_r0*/D}]
set_false_path -from [get_pins {*ctl_cfg_index*/Q}]