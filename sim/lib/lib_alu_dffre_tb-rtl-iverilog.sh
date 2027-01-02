#!/usr/bin/env sh

TOP=lib_alu_dffre_tb

iverilog -g2023 -DIVERILOG \
-o ${TOP} \
-s ${TOP} \
-l /opt/Gowin/Gowin_V1.9.12.04_linux/IDE/simlib/gw1n/prim_sim.v \
../../hdl/rtl/lib/lib_alu_dffre.sv \
../../hdl/tbn/lib/lib_alu_dffre_tb.sv \

vvp ${TOP}
