// 27.0 MHz on board XTAL
create_clock -name XTAL_IN -period 37.037 [get_ports {XTAL_IN}]

set_false_path -from [get_pins {soc/DUT/phy/dll/STEP[*]}] -through [get_nets {soc/DUT/*ctl_rdata*}] 
set_false_path -through [get_pins {*dll/STEP[*]}]
