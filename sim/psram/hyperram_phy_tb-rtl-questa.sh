#!/usr/bin/env sh

qrun -suppress 14408 -suppress 16154 -voptargs=+acc \
-top hyperram_phy_tb -sv \
-qwavedb=+memory \
-defineall S27KS0642DPBHI \
-wlf hyperram_phy_tb.wlf \
/opt/Gowin/Gowin_V1.9.12.04_linux/IDE/simlib/gw1n/prim_sim.v \
../../hdl/rtl/psram/hyperram_cnt_tmr.sv \
../../hdl/rtl/psram/hyperram_phy_pkg.sv \
../../hdl/rtl/psram/hyperram_phy.sv \
../../hdl/tbn/psram/s27kl0642.v \
../../hdl/tbn/psram/hyperram_phy_tb.sv \
-do hyperram_phy_tb-rtl-questa.do

#../../hdl/tbn/psram/s27kl0642.v \
#../../hdl/tbn/psram/w955d8mbya_die.sv \
