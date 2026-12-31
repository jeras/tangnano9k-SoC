# PSRAM/HyperRAM PHY, controller and cache

## Planning

### Needed signals

#### Command/address/data paths

##### Inputs

##### Outputs

#### Control paths

##### Request

* `inf_req_transfer = inf_req_valid & inf_req_ready` 
* `ctl_`
* `fsm_*_lat`

##### Write data

There is a wide range from just after the request through the AC phase to the end of the single latency.
Therefore the write data can go through several pipeline stages, alleviating timing issues.

* `inf_wdt_valid` can be asserted several clock cycles before the PHY is able to accept write data.
  If the signal is not active during the write data phase, 
* `inf_wdt_ready` 
* `inf_wdt_last`
* `inf_wdt_byte`
* `inf_wdt_data`

##### Read data


* `

## References

### Gowin documents

* [Gowin Clock (User Guide)](https://cdn.gowinsemi.com.cn/UG286E.pdf) primitives DLLDLY (DLL documentation is missing)

### PSRAM/HyperRAM

* [PSRAM/HyperRAM controller for Tang Nano 9K](https://github.com/zf3/psram-tang-nano-9k),
* [tang-nano-9k riscv cache-psram](https://github.com/calint/tang-nano-9k--riscv--cache-psram) uses vendor IP,
* [Linux on a Tang Nano 9K](https://github.com/phoenix367/tang_nano_9K_linux) contains
  [hyperram_model.v](https://github.com/phoenix367/tang_nano_9K_linux/blob/main/verif/psram/hyperram_model.v) and
  [w955d8mbya_die.sv](https://github.com/phoenix367/tang_nano_9K_linux/blob/main/verif/psram16/model/w955d8mbya_die.sv)

This discussion details the HyperRAM memory device die used in the GW1NR-9C FPGA device package:
https://www.reddit.com/r/FPGA/comments/xmtvc0/gowin_psram_unusable_on_tang_nano_9k_stuck_in/

The device GW1NR-9C does not contain IEM, so a different approach must be used for calibration.
https://www.reddit.com/r/GowinFPGA/comments/wtjfq8/gw1nr9_vs_gw1nr9c_and_max_pll_clkout_mhz_rate_in/

### Cache

[VexRiscv data cache](https://github.com/SpinalHDL/VexRiscv/blob/master/src/main/scala/vexriscv/plugin/DBusCachedPlugin.scala)

[CVA5 data cache](https://github.com/openhwfoundation/cva5/blob/2acf79fa87a94869eb8650c9b5805f14a7d3d9f8/core/execution_units/load_store_unit/dcache_noinv.sv)
* replacement policy is random (to cycle periodically over all ways)
  https://github.com/openhwfoundation/cva5/blob/2acf79fa87a94869eb8650c9b5805f14a7d3d9f8/docs/FCCM_Presentation/CVA5_FCCM_Workshop.pptx

[Ibex instruction cache](https://github.com/lowRISC/ibex/blob/master/rtl/ibex_icache.sv)
* round robin https://github.com/lowRISC/ibex/blob/master/rtl/ibex_icache.sv#L524-L543

Livestream - Digital Design and Computer Architecture (Spring 2026)
[L23: Cache Design, Management, and Tradeoffs](https://www.youtube.com/watch?v=_CzOaPRjt4Q&list=PL5Q2soXY2Zi-yo9kK-BKrq11ykNKkVEpd&index=39&pp=iAQB0gcJCUEMAYcqIYzv)
[L24: Prefetching](https://www.youtube.com/watch?v=5dzzhFV4IlY&list=PL5Q2soXY2Zi-yo9kK-BKrq11ykNKkVEpd&index=41)
[L13: Precise Exceptions & Interrupts](https://www.youtube.com/watch?v=TH386wzOXvA&list=PL5Q2soXY2Zi-yo9kK-BKrq11ykNKkVEpd&index=21)
