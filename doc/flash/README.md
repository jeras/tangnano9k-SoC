# Embedded flash controller

## Introduction

Features:
* for `FLASH608K` user flash inside Gowin GW1NR-LV9QN88PC6/I5 FPGA devices,
* only read support (erase and write are not supported),
* high throughput (no wasted cycles, all system bus time goes toward meeting Flash access time),
* primitive placement constraints for optimal timing,
* small size (no wasted logic),
* writen in Verilog,
* includes simulation code for cheking the protocol and timing,
* includes and hardware tests for _Tang Nano 9k_.

## Parameters and ports

| parameter           | type  | default | description |
|---------------------|-------|---------|-------------|
| `PROTOCOL_CYCLES`   | `int` |     `1` | Access length in clock periods. |
| `PROTOCOL_REGISTER` | `bit` |  `1'b0` | Enable optional read data register, combinational output by default. |

The `PROTOCOL_CYCLES` parameter defines how long does it take for the handshake
to respond with READY after VALID is asserted thus completing the transfer request.
The `PROTOCOL_REGISTER` allows the choice between combinational (`1'b0`) and registered (`1'b1`) read data signals.
In case of registered signals, read data is delayed one extra clock period compared to the combinational option.
Details (timing diagrams, ...) can be found further in the document.

| port            | direction |  type                    | description |
|-----------------|-----------|--------------------------|-------------|
| `clk`           | `input`   | `logic`                  | System clock. |
| `rst`           | `input`   | `logic`                  | System reset. |
| `bus_req_valid` | `input`   | `logic`                  | Bus request handshake VALID. |
| `bus_req_addr`  | `input`   | `logic [ADDR_WIDTH-1:0]` | Bus request byte address (lowest 2 bits are ignored). |
| `bus_req_ready` | `output`  | `logic`                  | Bus request handshake READY. |
| `bus_rdt_data`  | `output`  | `logic [DATA_WIDTH-1:0]` | Bus response read data. |

## System bus protocol

The system bus protocol is a combination of the VALID/READY handshake
and SRAM access timing, with the exception that write access is not implemented.

The VALID signal indicates a request and the address must be stable
through the entire valid period.

The READY signal would generally be used either by a subordinate
to extend the access to a slow peripheral (in this case),
or the interconnect to indicate when the arbiter
is giving access to the observed manager.

The described Flash controller configurations all follow a similar principle to SRAM (synchronous RAM),
The setup timing for the address is low and
read data is available after the rising edge of the clock (after a clock to output delay).

The low setup timing is achieved by registering the request address signals withing the controller.

In **combinational** mode, similar to SRAM access timing,
the Flash read data is available after a clock to data valid delay.
This delay is small for FPGA BSRAM (_3.46ns_) but large for the embedded flash (_25ns_).

In **registered** mode, there read data signals are registered,
thus delaying the data for another clock cycle in relation to the handshake.
This is similar to enabling the read data register for BSRAM.

## Flash protocol

For all discussed controller implementations the `XADDR`/`YADDR` registered
and at the same clock rising edge `XE`/`YE` are driven high.

The read data signal can be either forwarded combinationaly to the rest of the SoC,
In this case the setup delay within the SoC must be added to the Flash access time (_25ns_)
when calculating the maximum clock frequency.

As an alternative, the read data signals can be registered within the controller.
In this case the controller timing can be calculated manually,
while for the rest of the SoC the timing can be just a simple clock period constraint.

See the APPENDIX to understand the reasoning behind this implementation
compared to other common implementations.

### Single cycle protocol

With `PROTOCOL_CYCLES == 1` the system bus request handshake and the flash access protocol
take a single clock period. The `SE` signal pulse is only half clock period wide.

The single cycle protocol can be used up to about _40MHz_ (_25ns_ access time) clock frequency.
Read the remaining of the documentation to understand all timing considerations.

![Single cycle protocol](protocol_cyc_1.svg)

**WARNING:** A falling clock edge driven Flip-Flop is used for this configuration,
and it seems to consume an entire CFU by itself.
I did not check the Gowin documentation yet, to see whether the clock edge can be selected
with a granularity smaller than the CFU.

### Multi cycle protocol

With `PROTOCOL_CYCLES >= 1` the system bus request handshake and the flash access protocol
take `PROTOCOL_CYCLES` clock periods. The `SE` signal pulse is a single clock period wide.

The multi cycle protocol must be used above about _40MHz_ (_25ns_ access time) clock frequency (_Fclk_).
The `PROTOCOL_CYCLES` parameter can be calculated as _ceil(Fclk/40MHz)_.
Read the remaining of the documentation to understand all timing considerations.

![Multi cycle protocol](protocol_cyc_n.svg)

### Address prediction/prefetch

In case of a registered read data configuration the read data
is delayed 2 clock periods compared to the handshake,
which is not ideal for a tightly coupled system bus.

Since most access patterns are sequential,
a controller can increment the request address and prefetch the next address.
If the next system bus request address matches the prediction the response
can take a single cycle, if the address does not match the prediction,
the request takes another clock cycle.

## APPENDIX: Reasoning behind the protocol

The Flash access protocol in this controller differs significantly from the current common approach.
This appendix provides the reasoning behind the implementation.

### Common approach

The common approach is to handle all protocol timing requirements
using one or more clock periods and to register the read data path.

All timing requirements are fulfilled with one or more clock period states:
* `IDLE`: the address enable signals `XE`/`YE` are low,
  Gowin documentation does not specify a minimum or maximum time.
  _Tnws_` (SE pulse low level time) is just _2ns_,
  so a single clock period is enough for up to a 500MHz clock.
* `ADDR`: at the beginning the `XADDR`/`YADDR` address signals become valid and
  address enable signals `XE`/`YE` become active.
  _Tas_ (time from address and `XE`/`YE` pos-edge to `SE` pose-edge) is just _0.1ns_,
  so a single clock period is always enough.
* `DETECT`: the `SE` pulse must be at least _5ns_ long,
  a single clock period is enough for up to a _200MHz_ clock speed.
* `DATA`: state can be from 0 to many clock cycles depending on the clock frequency.
  The length of `DETECT`+`DATA` states must be at least _Tacc_ (access time).
  In case of a registered read path at least _25ns_,
  in case of a combinational path, the setup delay within the SoC must be added.
* After the `XE`/`YE` transition to low, the data is only valid for _Tdh_ (data hold time),
  at _0.5ns_ it should be enough for FPGA register hold requirements.

![4 cycle protocol](protocol_4cyc.svg)

### Removing the idle state

The timing diagrams in the Gowin device documentation seem to indicate,
`SE` pulses can be issued without lowering the address enable signals `XE`/`YE`.
Unfortunately the address signals `XADDR`/`YADDR` in the diagram remain unchanged,
so the documentation is not clear.

So I guessed address enable gaps are not really necessary,
I removed them from the controller state machine and tested the setup.
Again unfortunately the Flash model does not support this,
so I was only able to test this on the actual running hardware using the demo design.

While the demo apparently works as I would have hoped,
there could still be unexpected side effect affecting Flash reliability.
I would need the full embedded flash documentation from the manufacturer (TSMC 55nm).

![3 cycle protocol](protocol_3cyc.svg)

### Removing the `SE` setup state

Since the _Tas_ (time from address and `XE`/`YE` pos-edge to `SE` pose-edge) is just _0.1ns_,
it can be implemented with some combinatorial logic delay (`LUT4` in this design)
instead of a full clock period. This saves another clock period
not going toward the Flash access time.

If the `SE` high pulse is a full clock period long,
there must be at least another state where `SE` is low.

![2 cycle protocol](protocol_2cyc.svg)

**WARNING:** The propagation delay of a `LUT4` (input I0) is about _250ps_,
while interconnect delays can be larger (_500ps_).
So the proper timing might depend on logic placement and routing.
To reliably (repeatably) solve this issue, controller logic locations should be constrained.

### Half period `SE` pulse

The `SE` pulse length can be reduced to a half clock period.
The solution given here is to have a positive clocked `SEp` signal
togling each system bus access cycle and a negatively clocked `SEn` signal
following the positive one.
The `SE` signal is obtaining by XOR-in the positive/negative signals.
The XOR implementation with `LUT4` provides enough propagation delay
to cover the _Tas_ requirement.

This protocol configuration allows for a single clock cycle access to the Flash
at up to 100MHz (`SE` high pulse must be at lest _5ns_ log).
But since above _40MHz_ the access time is already at 2 clock periods,
the previous configuration makes more sense (it is simpler).

![1 cycle protocol](protocol_1cyc.svg)

NOTE: With combinational logic the possibility of
[glitches](https://en.wikipedia.org/wiki/Race_condition) should be considered.
A glitch can occur when a signal is split,
propagated through separate paths with different delays and later recombined.
Based on my understanding of Gowin `LUT4` logic, glitches should not be a problem.

WARNING: the same warning about interconnect timing repeatability applies here.

## APPENDIX: Test demo and timing testbench

The demo is designed for the **Tang Nano 9k** board
(608kb or 76kB of Flash memory).

A few notes on the RTL design:
* The Flash control signals `[X/Y]E`, `SE` and `VALID`/`READY` are encoded into the FSM states themselves,
  since only 4 signals control the FSM (VALID and counter), all can be implemented using only LUT4.
  So there is the FSM does not consume any additional logic.
* Some primitive instances of `DFF*` and `LUT4` are used instead of simple `always_ff` statements,
  this allows for simple wildcard references for placement constraints.
* While the controller could be tested using a RISC-V CPU,
  I thought it would be easier writing a custom FSM for the demo,
  than finding a simple RISC-V CPU performing back to back reads each clock period.

The controller and demo code can be found in:
* RTL: `hdl/rtl/flash`,
* testbench: `hdl/tbn/flash`.

The system clock is _27MHz_ (directly from the `XTAL_IN` input).
I did not test with other clock frequencies yet,
a PLL could be added for further testing at a broader frequency range.

A reset pulse is created at power-up using the button `S[1]` debouncer.

A Flash readout sequence can be triggered by pressing `S[2]`,
or by sending any character over USB UART.
The readout sends out to USB UART (115200 baudrate).

The readout is done by reading 4kB blocks (for a total of 19 blobks)
of Flash contents into a SRAM buffer,
then sending the data from the buffer to a host over USB UART.
Flash reads are 32bit wide back to back transfers (1k transfers per block).

The default parameter setting is the 1 clock period protocol,
for testing (simulating) other protocol configurations,
change the [protocol cycle length at the controller instance](https://github.com/jeras/tangnano9k-SoC/blob/main/hdl/rtl/flash/tang_nano_9k_flash_demo.sv#L192).

### Simulating

**WARNING:** Do not expect correct behavior from the official
`FLASH608K` Flash model packed with Gowin IDE.
The hardware test still works properly.

Clone the projects and submodules and enter the simulation folder:
```sh
git clone --recursive git@github.com:jeras/tangnano9k-SoC.git
cd tangnano9k-SoC
cd sim/flash
```

Creating a user Flash content file (a binary file, containing text):
```sh
./incrementing_lines.py
```

Simulate using _Icarus Verilog_ (testing using a Git HEAD build of Icarus Verilog):
```sh
./simulate-iverilog.sh
```

To observe the FST waveforms using `surfer` do:
```sh
surfer tangnano9k_flash_demo_tb.fst
```

Simulate using _Questa_:
```sh
./simulate-questa.sh
```

### Synthesis

#### Gowin IDE

A Gowin IDE project can be found in the `fpga/gowin_ide/flash` folder.

#### Yosys/Apicula

The demo project can be compiled with Yosys:
```sh
cd fpga/yosys/flash
./tangnano9k_flash_demo.sh
```

**WARNING:** While it seems the Flash is properly read,
it seems Yosys does not infer the BSRAM buffer correctly,
so the data received over UART does not match the reference
(upper and lower 16-bit of each 32-bit word are swapped).

**WARNING:** Nextpnr does not seem to support primitive instance placing constraints
`INS_LOC`, `GROUP` and `GRP_LOC`.

### FPGA board programming

Enter the simulation folder and generate the user Flash contents file:
```sh
cd sim/flash
./incrementing_lines.py
```

Programming both the FPGA bitstream Flash and user Flash.
```sh
openFPGALoader -b tangnano9k -f ../../fpga/gowin_ide/flash/impl/pnr/tangnano9k_flash_demo.fs --user-flash incrementing_lines.txt
```

Programming the FPGA bitstream into Flash, keeping the user Flash unchanged:
```sh
openFPGALoader -b tangnano9k -f ../../fpga/gowin_ide/flash/impl/pnr/tangnano9k_flash_demo.fs
```

Programming the FPGA bitstream into SRAM, keeping the user Flash unchanged:
```sh
openFPGALoader -b tangnano9k -m ../../fpga/gowin_ide/flash/impl/pnr/tangnano9k_flash_demo.fs
```

### Live hardware testing

Read flash contents with a shell script (WARNING: it is not working):
```sh
./flash_readout.sh /dev/ttyUSB1 flash_contents.txt
```

Read flash contents with a Python script (with TTY device and output file as arguments):
```sh
./flash_readout.py /dev/ttyUSB1 flash_contents.txt
```

Check the user Flash contents:
```sh
diff flash_contents.txt incrementing_lines.txt
```

## APPENDIX: Placement

A discussion about where the user flash is connected to the grid
can be found in this [Apicula issue](https://github.com/YosysHQ/apicula/issues/662) discussion.

According to the Apicula project, the FLash is connected to the FPGA grid as follows:
* Control (`XE`, `YE`, `SE`, `PROG`, `ERASE`, `NVSTR`) and address (`XADR[8:0]`, `YADR[5:0]`) inputs
  are connected inside tile `X0Y0` (`nextpnr` notation).
  The Gowin IDE florplan notation would probably be (`R1C1`).
* Write data inputs (`DIN[32:0]`) are connected inside tile `X9Y46` (`nextpnr` notation)
  The Gowin IDE florplan notation would probably be (`R10C47`).
* Data outputs (`DOUT[12:0]`) are connected inside tile `X0Y0`.
  Data outputs (`DOUT[31:13]`) are connected inside tile `X9Y46`.

See the [embedded_flash_controller.cst](../../fpga/gowin_ide/flash/embedded_flash_controller.cst)
constraint file and the `*.cst` files for the demo to understand
how to write instance location constraints.

**NOTE:** With the current constraints a single `LUT4` delay for `SE` gives only a _35ps_ margin
for the time between the last address signal change and rising `SE`,
while chaining two `LUT4` gives approximately _500ps_ margin.
It might be possible to write constraints with better address signal timing
so a single `LUT4` would provide enough delay for `SE` rising edge.

To see the Flash signal timing,
first build the `tangnano9k_flash_timing.gprj` Gowin IDE project,
than run the timing annotated netlist simulation [simulate-timing-questa.sh](../../sim/flash/simulate-timing-questa.sh)
and observe the resulting CSV waveforms.

**NOTE:** Read data placment constraints have not been properly tested yet.

## References

Official vendor documentation:

1. [UG285 - Gowin BSRAM & SSRAM (User Guide)](https://gowinsemi.com/upload/database_doc/2470/document/68f6993855a87.pdf)
2. [DS117 - GW1NR series of FPGA Products (Data Sheet)](https://gowinsemi.com/upload/database_doc/1785/document/6b008320624e0.pdf)

3. [UG295 - Gowin User Flash (User Guide)](https://cdn.gowinsemi.com.cn/UG295E.pdf)
4. [Gowin Flash Control (IP documentation)](https://gowinsemi.com/en/support/ip_detail/38/)

5. [SUG940 - Gowin Design Timing Constraints (User Guide)](https://www.gowinsemi.com/upload/database_doc/1875/document/6abd2bec0078c.pdf)
6. [SUG1541 - Gowin Software Physical Constraints (User Guide)](https://www.gowinsemi.com/upload/database_doc/1872/document/6abd2c88904cc.pdf)

7. [SUG283 - Gowin Primitives (User Guide)](https://gowinsemi.com/upload/database_doc/1880/document/6abd2b61df545.pdf)
8. [UG288 - Gowin Configurable Function Unit (CFU) (User Guide)](https://gowinsemi.com/upload/database_doc/1777/document/62e351486e153.pdf)
8. [SUG550 - GowinSynthesis (User Guide)](https://www.gowinsemi.com/upload/database_doc/1878/document/6a34655863c9a.pdf)

Open source Flash controller implementations:

7. [`Flash_Controller` from `](https://github.com/htminuslab/Flash_Controller)

8. [Gowin User Flash on Tang Nano 9K FPGA Development Board](https://www.youtube.com/watch?v=uRGNqobXO5E)
9. [Faster User Flash Controller for the Tang Nano 9K](https://www.youtube.com/watch?v=LX4mTK7icNk)
10. [faster_user_flash](https://github.com/grughuhler/picorv32/tree/faster_user_flash)
