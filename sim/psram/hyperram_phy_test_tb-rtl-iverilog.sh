#!/usr/bin/env sh

TOP=hyperram_phy_test_tb

iverilog -g2023 -DIVERILOG \
-o ${TOP} \
-s ${TOP} \
-l /opt/Gowin/Gowin_V1.9.12.04_linux/IDE/simlib/gw1n/prim_sim.v \
../../hdl/rtl/psram/hyperram_cnt_tmr.sv \
../../hdl/rtl/psram/hyperram_phy_pkg.sv \
../../hdl/rtl/psram/hyperram_phy.sv \
../../hdl/rtl/psram/hyperram_phy_test.sv \
../../hdl/tbn/psram/s27kl0642.v \
../../hdl/tbn/psram/hyperram_phy_test_tb.sv \

vvp ${TOP}

#../../hdl/tbn/psram/s27kl0642.v \
#../../hdl/tbn/psram/w955d8mbya_die.sv \
