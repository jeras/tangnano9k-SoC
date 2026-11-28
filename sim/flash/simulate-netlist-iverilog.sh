#!/usr/bin/env sh

echo "==============================================================================="
echo "= compile with iverilog"
echo "==============================================================================="

iverilog -g2023 -gspecify -Ttyp -DNETLIST \
-o tangnano9k_flash_demo_tb \
-s tangnano9k_flash_demo_tb \
-l /opt/Gowin/Gowin_V1.9.12.04_linux/IDE/simlib/gw1n/prim_tsim.v \
../../fpga/gowin_ide/flash/impl/pnr/tangnano9k_flash_demo.vo \
../../TCB/hdl/tbn/dev/uart/uart_model.sv \
../../hdl/tbn/flash/tangnano9k_flash_demo_tb.sv

echo "==============================================================================="
echo "= run simulation with vvp"
echo "==============================================================================="

vvp tangnano9k_flash_demo_tb
