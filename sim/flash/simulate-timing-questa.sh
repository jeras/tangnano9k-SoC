#!/usr/bin/env sh

qrun -suppress 14408 -suppress 16154 -voptargs=+acc \
-vlog.ext=+.vo \
-top tangnano9k_flash_timing_tb -sv \
/opt/Gowin/Gowin_V1.9.12.04_linux/IDE/simlib/gw1n/prim_tsim.v \
../../fpga/gowin_ide/flash/impl/pnr/tangnano9k_flash_timing.vo \
../../hdl/tbn/flash/tangnano9k_flash_timing_tb.sv \
-do "run 1ms"

#-gui \
#-do cmd.do
