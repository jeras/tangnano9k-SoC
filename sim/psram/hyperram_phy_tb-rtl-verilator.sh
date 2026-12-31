#!/usr/bin/env sh

TOP=hyperram_phy_tb

verilator --binary --timing --fourstate +1800-2023ext+sv \
-o ${TOP} \
-top ${TOP} \
-v /opt/Gowin/Gowin_V1.9.12.04_linux/IDE/simlib/gw1n/prim_sim.v \
../../hdl/rtl/psram/hyperram_cnt_tmr.sv \
../../hdl/rtl/psram/hyperram_phy_pkg.sv \
../../hdl/rtl/psram/hyperram_phy.sv \
../../hdl/tbn/psram/s27kl0642.v \
../../hdl/tbn/psram/hyperram_phy_tb.sv \

${TOP}

#../../hdl/tbn/psram/s27kl0642.v \
#../../hdl/tbn/psram/w955d8mbya_die.sv \
