#!/usr/bin/env sh

qrun -suppress 14408 -suppress 16154 -voptargs=+acc \
-vlog.ext=+.vo \
-top tangnano9k_flash_demo_tb -sv \
-defineall NETLIST \
/opt/Gowin/Gowin_V1.9.12.04_linux/IDE/simlib/gw1n/prim_tsim.v \
../../fpga/gowin_ide/flash/impl/pnr/tangnano9k_flash_demo.vo \
../../TCB/hdl/tbn/dev/uart/uart_model.sv \
../../hdl/tbn/flash/tangnano9k_flash_demo_tb.sv \
-do "run 100ms"

#-gui \
#-do cmd.do
