# Chip Design Documentation

A complete, self-contained curriculum for going from zero to designing and
taping out digital chips. Written for a self-learner in India with no prior
electronics background.

Read in order the first time. Later, use it as a reference.

## 00 Overview
- [The field: what chips are, who makes them, where India fits](00-overview/01-the-field.md)
- [The learning path: a 3-year self-study plan](00-overview/02-learning-path.md)

## 01 Foundations (digital logic, no tools needed)
- [Number systems and binary arithmetic](01-foundations/01-number-systems.md)
- [Transistors and CMOS](01-foundations/02-transistors-and-cmos.md)
- [Boolean algebra and logic minimisation](01-foundations/03-boolean-algebra.md)
- [Combinational building blocks: adders, muxes, decoders, ALU](01-foundations/04-combinational-building-blocks.md)
- [Sequential logic: latches, flip-flops, timing, counters](01-foundations/05-sequential-logic.md)
- [Finite state machines](01-foundations/06-finite-state-machines.md)

## 02 Verilog and SystemVerilog (describing hardware in text)
- [Hardware thinking: the mindset shift from software](02-verilog/01-hardware-thinking.md)
- [Language basics: modules, ports, types, operators](02-verilog/02-language-basics.md)
- [Always blocks and procedural code](02-verilog/03-always-blocks-and-procedural-code.md)
- [Design patterns: registers, counters, FIFOs, memories](02-verilog/04-design-patterns.md)
- [Testbenches and simulation](02-verilog/05-testbenches-and-simulation.md)
- [Lint and the 30 most common pitfalls](02-verilog/06-lint-and-pitfalls.md)

## 03 Computer Architecture (building a processor)
- [What is a computer](03-computer-architecture/01-what-is-a-computer.md)
- [The RISC-V instruction set](03-computer-architecture/02-risc-v-isa.md)
- [Single-cycle datapath](03-computer-architecture/03-single-cycle-datapath.md)
- [Pipelining and hazards](03-computer-architecture/04-pipelining.md)
- [Memory hierarchy and caches](03-computer-architecture/05-memory-hierarchy.md)
- [Systems on chip and beyond](03-computer-architecture/06-soc-and-beyond.md)

## 04 Verification (proving it works)
- [Why verification, and how the industry does it](04-verification/01-why-verification.md)
- [cocotb: testbenches in Python](04-verification/02-cocotb.md)
- [SystemVerilog for verification: classes, constraints, coverage, assertions](04-verification/03-systemverilog-verification.md)
- [UVM and formal verification](04-verification/04-uvm-and-formal.md)
- [Debugging and waveforms](04-verification/05-debugging-and-waveforms.md)

## 05 Physical Design (from logic to silicon)
- [RTL to GDS: the complete flow](05-physical-design/01-rtl-to-gds-overview.md)
- [Synthesis](05-physical-design/02-synthesis.md)
- [Static timing analysis](05-physical-design/03-static-timing-analysis.md)
- [Floorplan, placement, clock tree, routing](05-physical-design/04-floorplan-place-route.md)
- [Signoff and tapeout](05-physical-design/05-signoff-and-tapeout.md)
- [OpenLane walkthrough](05-physical-design/06-openlane-walkthrough.md)

## 06 Tools
- [Toolchain setup on macOS](06-tools/01-toolchain-setup-macos.md)
- [Tool command reference](06-tools/02-tool-reference.md)

## 07 Projects (one per lesson)
- [02 Adders and multiplexers](07-projects/02-adders-and-muxes.md)
- [03 Flip-flops and counters](07-projects/03-flip-flops-and-counters.md)
- [04 Finite state machine](07-projects/04-fsm.md)
- [05 Memory and register file](07-projects/05-memory-and-register-file.md)
- [06 UART](07-projects/06-uart.md)
- [07 FIFO](07-projects/07-fifo.md)
- [08 Single-cycle RISC-V](07-projects/08-single-cycle-riscv.md)
- [09 Pipelined RISC-V](07-projects/09-pipelined-riscv.md)
- [10 cocotb verification](07-projects/10-cocotb-verification.md)
- [11 OpenLane hardening](07-projects/11-openlane-hardening.md)
- [12 Tiny Tapeout](07-projects/12-tiny-tapeout.md)

## Reference
- [Glossary](glossary.md)
- [Resources: books, courses, projects, communities](resources.md)

## How the docs map to the lessons
| Lesson | Read first |
|---|---|
| 00 theory | 01-foundations/01 to 03 |
| 01 gates | 02-verilog/01, 02, 05 |
| 02 adders | 01-foundations/04, 02-verilog/03 |
| 03 counters | 01-foundations/05, 02-verilog/04 |
| 04 FSM | 01-foundations/06 |
| 05 memory | 02-verilog/04 |
| 06 UART, 07 FIFO | 02-verilog/04, 03-computer-architecture/06 |
| 08, 09 RISC-V | 03-computer-architecture/01 to 04 |
| 10 cocotb | 04-verification/01, 02, 05 |
| 11 OpenLane | 05-physical-design/all |
| 12 Tapeout | 05-physical-design/05, 06 |
