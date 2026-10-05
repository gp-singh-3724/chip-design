# The learning path: a three-year self-study plan

**What you will learn**
- How the twelve lessons in the roadmap expand into a three-year curriculum with clear milestones.
- For every lesson: what you must already know, what you will learn, which documents to read, which book chapters and free courses to use, which HDLBits problems to solve, and what to build with acceptance criteria and an hour estimate.
- The year 1, year 2 and year 3 milestones: a chip in your hand, a RISC-V computer on an FPGA running C, and a specialisation that gets you hired.
- A weekly study template that fits around a job or a degree.
- How to build a portfolio that a hiring manager at a design house will actually read.

**Prerequisites**
- Read `01-the-field.md` first so the roles and the lifecycle mean something.
- Ability to use a terminal and write a small Python program. Nothing else.

---

## 1. The shape of the three years

```
   Year 1: Fundamentals and a real chip
   ==========================================================================
   Lessons 00 - 07          |  Lesson 08 - 09     |  Lesson 10-12
   logic, Verilog, FSMs,    |  a RISC-V CPU,      |  cocotb, OpenLane,
   UART, FIFO               |  then pipelined     |  Tiny Tapeout SUBMITTED
   ~ months 1-5             |  ~ months 6-8       |  ~ months 9-12

   Year 2: A computer you built, running your software
   ==========================================================================
   FPGA board, SoC with bus, UART, timer, GPIO, SRAM | C toolchain, bare-metal
   programs, an RTOS or a tiny Linux-less kernel     | cocotb regression + CI
   OpenLane hardening of the whole SoC               | second Tiny Tapeout

   Year 3: Specialise and enter the industry
   ==========================================================================
   Track A: Verification (SystemVerilog, UVM, formal)
   Track B: Physical design (STA, P&R, signoff on OpenROAD, then commercial)
   Track C: Architecture (caches, out-of-order, accelerators, performance modelling)
   Plus: contribute to an open-source core, apply to C2S / DLI, job or startup
```

Total time: about 1,400 to 1,800 hours over three years, which is roughly
10 hours per week. Each lesson below has an hour estimate; they add up to
about 600 hours for year 1, which is the heaviest year.

The rule that makes this work: **every lesson ends with a working
artifact under version control.** No lesson is "done" because you read
about it. It is done when the tests pass and the README is written.

---

## 2. Books you will use (buy or borrow these)

| Short name | Full title | Edition to get | Why this one |
|---|---|---|---|
| DDCA | Harris and Harris, *Digital Design and Computer Architecture* | RISC-V Edition (2021) | The best single book from gates to a CPU, with Verilog and RISC-V. Chapters map onto lessons 00 to 09 almost one to one. |
| COD | Patterson and Hennessy, *Computer Organization and Design* | RISC-V Edition (2nd, 2020) | Deeper on architecture than DDCA. Chapter 4 (the processor) and 5 (memory hierarchy) are the reference for lessons 08, 09 and year 3 track C. |
| Weste | Weste and Harris, *CMOS VLSI Design: A Circuits and Systems Perspective* | 4th (2010) | The standard VLSI text. Chapters 1, 4, 10 and 14 explain what synthesis and physical design tools are doing to your RTL. Used in lesson 11 and track B. |
| Bhasker | Bhasker, *A Verilog HDL Primer* | 3rd (1999) | Short, precise reference for Verilog-2001 syntax. Indian edition is cheap. Use as a dictionary, not a course. |
| Spear | Spear and Tumbush, *SystemVerilog for Verification* | 3rd (2012) | The standard introduction to SystemVerilog testbenches, classes, randomisation, coverage. Track A. |
| Rabaey | Rabaey, Chandrakasan, Nikolic, *Digital Integrated Circuits* | 2nd (2003) | Transistor-level view of gates, wires, timing. Chapters 5, 6, 7, 10 explain delay and setup/hold from first principles. Optional in year 1, needed in track B. |

Free companion texts: the RISC-V ISA specification (volume 1, unprivileged)
and the cocotb documentation. Both are read in full during this plan.

---

## 3. Free courses, and where they fit

| Course | Provider | Best used for |
|---|---|---|
| Digital Circuits (Prof. Santanu Chattopadhyay, IIT Kharagpur) | NPTEL | Lessons 00 to 04, the theory. |
| Hardware Modeling Using Verilog (Prof. Indranil Sengupta, IIT Kharagpur) | NPTEL | Lessons 01 to 07, Verilog. Closest match to this curriculum. |
| Digital System Design (Prof. Neeraj Goel, IIT Ropar) | NPTEL | Lessons 02 to 07. |
| Computer Organization and Architecture (Prof. Indranil Sengupta, IIT Kharagpur) | NPTEL | Lessons 08 and 09. |
| Computer Architecture (Prof. Smruti Sarangi, IIT Delhi) | NPTEL | Year 3 track C. Uses his own free textbook. |
| VLSI Physical Design (Prof. Indranil Sengupta, IIT Kharagpur) | NPTEL | Lesson 11 and track B. |
| CMOS Digital VLSI Design (Prof. Sudeb Dasgupta, IIT Roorkee) | NPTEL | Track B, alongside Weste. |
| Design Verification and Test of Digital VLSI Circuits (Prof. Jatindra Deka, IIT Guwahati) | NPTEL | Track A and DFT. |
| 6.004 Computation Structures | MIT OpenCourseWare | Lessons 00 to 09, a full alternative path through the same material. |
| CS61C Great Ideas in Computer Architecture | UC Berkeley (lectures and labs online) | Lesson 08: the RISC-V assembly and the software side. |
| CS152 / CS252 Computer Architecture | UC Berkeley | Track C. |
| EECS151 Digital Design and Integrated Circuits | UC Berkeley | Lessons 03 to 11: the labs use Verilog and a full ASIC flow. |
| Digital Design and Computer Architecture (Prof. Onur Mutlu) | ETH Zurich, on YouTube | Lessons 00 to 09; the lectures are recorded every year and are outstanding. |
| Computer Architecture (Prof. Onur Mutlu, graduate) | ETH Zurich, on YouTube | Track C. |
| Zero to ASIC Course (Matt Venn) | zerotoasiccourse.com (paid, but the free videos cover much) | Lessons 11 and 12. |
| Building a RISC-V CPU Core (Steve Hoover) | Linux Foundation on edX, free | Lesson 08, an alternative style using TL-Verilog. |
| Nand2Tetris | nand2tetris.org, Coursera | If lessons 00 to 03 feel too abstract, this builds a computer from NAND in a simulator. |

Full URLs and more are in `../resources.md`.

---

## 4. HDLBits mapping

HDLBits (hdlbits.01xz.net) is a set of about 180 small Verilog problems
checked by an online simulator. Do them as daily practice; each takes 5 to
20 minutes. The mapping to lessons:

| HDLBits section | Do during lesson |
|---|---|
| Getting Started; Verilog Language: Basics | 01 |
| Verilog Language: Vectors | 02 |
| Verilog Language: Modules: Hierarchy | 02 |
| Circuits: Combinational: Basic Gates, Multiplexers, Arithmetic Circuits | 02 |
| Circuits: Combinational: Karnaugh Map to Circuit | 02 (after reading `../01-foundations/03-boolean-algebra.md`) |
| Verilog Language: Procedures | 03 |
| Circuits: Sequential: Latches and Flip-Flops, Counters, Shift Registers | 03 |
| Verilog Language: More Verilog Features (generate, reduction, for loops) | 03 to 05 |
| Circuits: Sequential: Finite State Machines (all of them, there are about 25) | 04 |
| Circuits: Sequential: More Circuits | 05 |
| Circuits: Building Larger Circuits | 06 and 07 |
| Verification: Reading Simulations; Verification: Writing Testbenches | 06 and 10 |
| CS450 (timer, counter, history shift, branch predictor) | 09 |

Finishing all of HDLBits by the end of lesson 07 is an explicit milestone.
It is the equivalent of the first few weeks of any job.

---

## 5. Lesson by lesson

Each lesson has the same layout. Hours are for a person with no
background; halve them if you have a digital logic course behind you.

### Lesson 00: Theory of digital chips (no tools)

**Hours:** 20.

**Prerequisites:** none.

**Concepts:** why binary; the transistor as a switch; CMOS; the six basic
gates and their truth tables; Boolean algebra and De Morgan; NAND
universality; sum-of-products; combinational versus sequential; the
clock; binary numbers and addition.

**Read:**
- `../../lessons/00-theory/README.md` (the lesson itself)
- `../01-foundations/01-number-systems.md`
- `../01-foundations/02-transistors-and-cmos.md`
- `../01-foundations/03-boolean-algebra.md`

**Books:** DDCA chapter 1 (From Zero to One), all of it. Weste chapter 1
sections 1.1 to 1.4 for the CMOS pictures. COD chapter 1 for the "big
picture" and Appendix A sections A.1 to A.3.

**Courses:** NPTEL Digital Circuits weeks 1 to 3. Onur Mutlu DDCA lectures
1 to 4.

**Deliverable:** the six exercises in the lesson README, worked on paper
and then typed into `lessons/00-theory/solutions.md`.

**Acceptance criteria:**
- [ ] You can write the truth table of any 2- or 3-input gate from memory.
- [ ] You can simplify a 3-variable Boolean expression using the identities
      and check it against a truth table.
- [ ] You can explain to someone else why a flip-flop plus a clock makes a
      circuit predictable.
- [ ] You can convert between binary, decimal and hexadecimal for 8-bit
      numbers without a calculator.

### Lesson 01: Logic gates, Verilog basics, testbenches

**Hours:** 25.

**Prerequisites:** lesson 00; the toolchain installed per
`../06-tools/01-toolchain-setup-macos.md`.

**Concepts:** module, ports, `assign`, wire versus reg, the testbench
idea, `initial`, `#delay`, `$display`, `$dumpfile`, `$dumpvars`, VCD
waveforms, GTKWave, the compile-run-view loop, Makefiles.

**Read:**
- `../../lessons/01-gates/README.md` and the three files in that directory.
- `../02-verilog/01-hardware-thinking.md`
- `../02-verilog/02-language-basics.md`
- `../02-verilog/05-testbenches-and-simulation.md`
- `../06-tools/02-tool-reference.md` sections on iverilog, vvp and GTKWave.

**Books:** DDCA chapter 4 sections 4.1 to 4.3 (introduction to HDLs,
combinational logic, structural modelling). Bhasker chapters 1 to 4 and 7
(dataflow modelling).

**Courses:** NPTEL Hardware Modeling Using Verilog weeks 1 to 3.

**HDLBits:** Getting Started; Basics (all 8 problems).

**Deliverable:** `lessons/01-gates/` extended with NAND, NOR, XNOR outputs, a
testbench that prints the full truth table for all seven outputs, and a
screenshot of the waveform in the README.

**Acceptance criteria:**
- [ ] `make` compiles with no warnings under `iverilog -g2012 -Wall`.
- [ ] The printed truth table matches the one in lesson 00 for all 4 rows.
- [ ] You can open the VCD in GTKWave and add signals to the view.
- [ ] You can explain the difference between `reg` and `wire` and why the
      testbench uses `reg` for inputs.

### Lesson 02: Multi-bit signals, adders, multiplexers

**Hours:** 35.

**Prerequisites:** lesson 01.

**Concepts:** vectors `[7:0]`, concatenation, bit-select, part-select,
signed and unsigned, arithmetic operators, half and full adders,
ripple-carry adder, the idea of carry-lookahead, 2:1 and 4:1 multiplexers,
the ternary operator, `case`, `parameter`, a simple ALU, a zero flag,
overflow detection.

**Read:**
- `../01-foundations/04-combinational-building-blocks.md`
- `../02-verilog/03-always-blocks-and-procedural-code.md` (the `always @*`
  half)
- `../07-projects/02-adders-and-muxes.md` (the project spec)

**Books:** DDCA chapter 2 (Combinational Logic Design) and chapter 5
sections 5.1 to 5.2 (arithmetic circuits). COD chapter 3 sections 3.1 to
3.3. Bhasker chapter 8 (behavioural modelling) sections on `always`,
`case`, `if`.

**Courses:** NPTEL Hardware Modeling weeks 4 to 5. Mutlu DDCA lectures 5
to 7.

**HDLBits:** Vectors (all), Modules: Hierarchy (all), Basic Gates,
Multiplexers, Arithmetic Circuits, Karnaugh Map to Circuit.

**Deliverable:** as specified in `../07-projects/02-adders-and-muxes.md`: a
parameterised ripple-carry adder, a 4:1 mux, and an 8-bit ALU with a
self-checking testbench.

**Acceptance criteria:**
- [ ] Adder passes an exhaustive test for width 4 and a random test of 10,000
      vectors for width 32, compared against the `+` operator.
- [ ] ALU passes all operations with zero flag checked.
- [ ] The testbench prints PASS or FAIL and exits with a nonzero code on
      FAIL.
- [ ] Yosys `synth` runs on the ALU and you can report the cell count.

### Lesson 03: Sequential logic: the clock, flip-flops, counters

**Hours:** 40.

**Prerequisites:** lesson 02.

**Concepts:** the D flip-flop, `always @(posedge clk)`, non-blocking
assignment `<=` and why it exists, synchronous versus asynchronous reset,
enable, registers, counters, setup and hold time, clock period, the
critical path, clock dividers, shift registers, the debouncer, clock
generation in a testbench with `always #5 clk = ~clk`.

**Read:**
- `../01-foundations/05-sequential-logic.md`
- `../02-verilog/03-always-blocks-and-procedural-code.md` (the clocked half)
- `../02-verilog/04-design-patterns.md` sections on registers and counters
- `../02-verilog/06-lint-and-pitfalls.md` (read it now, then re-read it
  after every lesson)
- `../07-projects/03-flip-flops-and-counters.md`

**Books:** DDCA chapter 3 (Sequential Logic Design), all of it, including
3.5 on timing. DDCA chapter 4 sections 4.4 to 4.5 (sequential logic in
HDL). Rabaey chapter 7 sections 7.1 to 7.4 if you want the transistor view
of a flip-flop. Bhasker chapter 8, the parts on non-blocking assignments.

**Courses:** NPTEL Hardware Modeling weeks 6 to 7. Mutlu lectures 8 to 10
(sequential logic and timing). MIT 6.004 lectures on sequential logic.

**HDLBits:** Procedures (all), Latches and Flip-Flops (all), Counters
(all), Shift Registers (all).

**Deliverable:** per `../07-projects/03-flip-flops-and-counters.md`.

**Acceptance criteria:**
- [ ] Counter with load, enable, up/down passes directed tests for wrap,
      load, hold.
- [ ] You have drawn (in ASCII or on paper and photographed) the waveform
      of a counter showing the value changing only at rising edges.
- [ ] You can state the setup and hold rule in one sentence each and
      explain what violates them.
- [ ] Verilator `--lint-only -Wall` is clean.

### Lesson 04: Finite state machines

**Hours:** 40.

**Prerequisites:** lesson 03.

**Concepts:** Moore versus Mealy, state diagrams, state encoding (binary,
one-hot, Gray), the three-always-block style, `localparam` for state
names, default assignments, unreachable state recovery, output glitches
in Mealy machines, timers inside FSMs, sequence detectors, protocol
controllers.

**Read:**
- `../01-foundations/06-finite-state-machines.md`
- `../02-verilog/04-design-patterns.md` section on FSMs
- `../07-projects/04-fsm.md`

**Books:** DDCA chapter 3 section 3.4 (FSMs) and chapter 4 section 4.6
(FSMs in HDL). Bhasker chapter 12 modelling examples.

**Courses:** NPTEL Digital Circuits weeks on FSM design. NPTEL Hardware
Modeling week 8.

**HDLBits:** all Finite State Machine problems (Fsm1 through Fsm
serialdata, ps2data, the lemmings series). This section is the single best
practice available; do all of it.

**Deliverable:** per `../07-projects/04-fsm.md`: sequence detector, traffic
light controller, vending machine.

**Acceptance criteria:**
- [ ] Each FSM has a state diagram in the README and the code matches it.
- [ ] Testbench checks the state sequence, not just the output.
- [ ] A test proves recovery from an illegal state (force one with
      `$deposit` or a `force` statement, or via reset).
- [ ] Synthesis with Yosys shows the expected number of flip-flops for the
      chosen encoding.

### Lesson 05: Memory and register files

**Hours:** 30.

**Prerequisites:** lesson 04.

**Concepts:** arrays of regs, synchronous RAM, read latency, read-during-
write, dual port, the register file with two read ports and one write
port, x0 hardwired to zero, `$readmemh`, ROM, what synthesis infers (block
RAM versus flip-flops), why big RAMs are compiled macros on a chip.

**Read:**
- `../02-verilog/04-design-patterns.md` sections on memories
- `../03-computer-architecture/05-memory-hierarchy.md` sections 1 to 3
  (SRAM and how it is used)
- `../07-projects/05-memory-and-register-file.md`

**Books:** DDCA chapter 5 section 5.5 (memory arrays). Weste chapter 12
sections 12.1 to 12.2 for what an SRAM cell is. COD chapter 5 section 5.1.

**Courses:** Mutlu lectures on memory.

**HDLBits:** More Circuits; More Verilog Features.

**Deliverable:** per `../07-projects/05-memory-and-register-file.md`.

**Acceptance criteria:**
- [ ] Register file: writing to x0 has no effect; two simultaneous reads
      of different registers are correct; a read of the register being
      written returns the old value (document which behaviour you chose).
- [ ] RAM initialised from a hex file and verified word by word.
- [ ] Yosys reports the RAM as a memory (`$mem`) rather than thousands of
      flip-flops, or you can explain why it did not.

### Lesson 06: UART, the first real peripheral

**Hours:** 45.

**Prerequisites:** lesson 05.

**Concepts:** serial communication, baud rate, 8N1 framing, start and
stop bits, oversampling, the baud rate generator, transmitter and receiver
FSMs, handshake signals (`tx_start`, `tx_busy`, `rx_valid`), framing
errors, metastability and the two-flop synchroniser on the `rx` input,
loopback testing, the memory-mapped register interface.

**Read:**
- `../02-verilog/04-design-patterns.md` sections on handshakes and
  synchronisers
- `../03-computer-architecture/06-soc-and-beyond.md` sections on
  peripherals and memory-mapped I/O
- `../07-projects/06-uart.md`

**Books:** DDCA chapter 9 (I/O systems, online chapter) sections on
serial interfaces. Weste chapter 10 section 10.6 on synchronisers.

**Courses:** NPTEL Hardware Modeling weeks 9 to 10 (larger examples).

**HDLBits:** Building Larger Circuits; Verification: Reading Simulations.

**Deliverable:** per `../07-projects/06-uart.md`: transmitter, receiver,
baud generator, loopback testbench. If you have an FPGA board already,
transmit "Hello from Verilog" to a laptop terminal.

**Acceptance criteria:**
- [ ] Loopback of all 256 byte values passes at two different baud rates.
- [ ] Framing error is detected when the stop bit is missing.
- [ ] Receiver samples in the middle of the bit, verified in the waveform.
- [ ] The README has an ASCII waveform of one byte on the wire.

### Lesson 07: FIFO and handshaking

**Hours:** 35.

**Prerequisites:** lesson 06.

**Concepts:** why buffers exist, valid/ready handshake, the synchronous
FIFO, pointer arithmetic and the wrap bit, full and empty, almost-full,
throughput and backpressure, the skid buffer, an introduction to clock
domain crossing and the asynchronous FIFO (Gray code pointers), the
scoreboard testbench.

**Read:**
- `../02-verilog/04-design-patterns.md` section on FIFOs
- `../03-computer-architecture/06-soc-and-beyond.md` sections on buses
  and streaming interfaces
- `../07-projects/07-fifo.md`

**Books:** DDCA chapter 5 section 5.5. Weste chapter 10 section 10.6
(synchronisers) again, this time for the asynchronous FIFO.

**Courses:** Cliff Cummings' papers on FIFOs (free, see
`../resources.md`) are the standard reference; treat them as a course.

**HDLBits:** finish anything remaining. Milestone: HDLBits complete.

**Deliverable:** per `../07-projects/07-fifo.md`.

**Acceptance criteria:**
- [ ] Fill to full, drain to empty, simultaneous read and write, and a
      randomised test of 100,000 operations against a Python or Verilog
      queue model.
- [ ] Never loses or duplicates a word.
- [ ] The FIFO is parameterised in width and depth and tested at two
      depths including a non-power-of-two depth (or you document why you
      require a power of two).

### Lesson 08: Single-cycle RISC-V CPU

**Hours:** 80.

**Prerequisites:** lessons 02, 04, 05. This is the first big project; expect
a month at 10 hours a week, more likely two.

**Concepts:** what an instruction set is, RV32I encoding, the five
instruction formats, the register file, the immediate generator, the ALU,
the program counter, the datapath, the control unit as a big lookup
table, loads and stores, branches, jumps, memory-mapped I/O, assembling
programs with the GNU toolchain, `$readmemh` loading, self-checking test
programs, the riscv-tests suite.

**Read:**
- `../03-computer-architecture/01-what-is-a-computer.md`
- `../03-computer-architecture/02-risc-v-isa.md`
- `../03-computer-architecture/03-single-cycle-datapath.md`
- `../07-projects/08-single-cycle-riscv.md`
- The RISC-V unprivileged specification, chapter 2 (RV32I), read fully,
  and chapter 24 (instruction listings) kept open while coding.

**Books:** DDCA chapter 6 (Architecture) all of it, chapter 7 sections 7.1
to 7.3 (single-cycle processor), chapter 7.6 (HDL for the processor; do
not copy it, write your own first). COD chapter 2 (Instructions) and
chapter 4 sections 4.1 to 4.4.

**Courses:** Berkeley CS61C lectures on RISC-V assembly and the datapath.
NPTEL Computer Organization and Architecture weeks 1 to 6. Mutlu DDCA
lectures on ISA and microarchitecture. Steve Hoover's edX course as an
alternative walk-through.

**HDLBits:** none; the project is the practice.

**Deliverable:** per `../07-projects/08-single-cycle-riscv.md`: an RV32I
CPU that runs assembled programs from a hex file, with a UART for output.

**Acceptance criteria:**
- [ ] Every RV32I instruction (except FENCE, ECALL, EBREAK, CSR) passes
      the riscv-tests `rv32ui` suite or an equivalent self-checking
      program set.
- [ ] A C program compiled with `riscv64-unknown-elf-gcc -march=rv32i`
      that prints a string over the UART runs in simulation and the string
      appears in the simulator log.
- [ ] The README has the datapath diagram and the control signal table.
- [ ] Yosys reports area and Verilator lint is clean.

### Lesson 09: Pipelined RISC-V CPU

**Hours:** 80.

**Prerequisites:** lesson 08, working and tested.

**Concepts:** why pipelining, the five stages, pipeline registers, data
hazards, forwarding, load-use stalls, control hazards, flushing, branch
prediction (static), the hazard unit, performance (CPI and clock rate),
the critical path after pipelining, verifying against the single-cycle
model.

**Read:**
- `../03-computer-architecture/04-pipelining.md`
- `../03-computer-architecture/05-memory-hierarchy.md` (all, for context
  on why the memory stage exists)
- `../07-projects/09-pipelined-riscv.md`

**Books:** DDCA chapter 7 sections 7.5 (pipelined processor) and 7.7 to
7.9 (advanced microarchitecture). COD chapter 4 sections 4.5 to 4.9 in
full; this is the definitive treatment, with every hazard diagrammed.

**Courses:** Mutlu DDCA lectures on pipelining (there are about four).
Berkeley CS61C pipelining lectures. NPTEL Computer Organization weeks 7
to 10.

**HDLBits:** CS450 section.

**Deliverable:** per `../07-projects/09-pipelined-riscv.md`.

**Acceptance criteria:**
- [ ] Same test suite as lesson 08 passes with identical final register
      and memory state.
- [ ] Directed hazard tests pass: back-to-back RAW, load-use, taken and
      not-taken branch, jalr after load.
- [ ] A pipeline trace (one line per cycle showing the instruction in each
      stage) is printed by the testbench and included in the README for a
      short program.
- [ ] Yosys plus OpenSTA report a higher achievable clock frequency than
      the single-cycle version, and you have written down both numbers.

### Lesson 10: cocotb verification in Python

**Hours:** 50.

**Prerequisites:** lessons 06 to 09; comfortable Python.

**Concepts:** why Python testbenches, coroutines and the simulator
scheduler, `Clock`, `RisingEdge`, `Timer`, drivers and monitors, the
reference model, the scoreboard, constrained-random stimulus with seeds,
functional coverage, regressions, continuous integration, verification
plans, bug reports.

**Read:**
- `../04-verification/01-why-verification.md`
- `../04-verification/02-cocotb.md`
- `../04-verification/05-debugging-and-waveforms.md`
- `../07-projects/10-cocotb-verification.md`
- `../06-tools/02-tool-reference.md` section on cocotb Makefiles

**Books:** Spear chapter 1 (verification guidelines) is language-neutral
and worth reading now. The cocotb documentation, read end to end (it is
short).

**Courses:** Verification Academy (Siemens, free with registration) has
introductory verification-methodology courses that transfer to cocotb.

**Deliverable:** per `../07-projects/10-cocotb-verification.md`: cocotb tests
for the UART, FIFO and CPU; a regression script; a GitHub Actions
workflow.

**Acceptance criteria:**
- [ ] `make regress` runs every lesson's tests and prints a summary table.
- [ ] The CI badge in the top-level README is green.
- [ ] At least one bug in your own earlier designs was found by the random
      tests and is documented in the README (there will be one).
- [ ] A coverage report shows which UART baud rates, FIFO occupancies and
      CPU opcodes were exercised.

### Lesson 11: OpenLane, Verilog to layout

**Hours:** 50.

**Prerequisites:** lesson 06 or 08; Docker or Nix working per
`../06-tools/01-toolchain-setup-macos.md`.

**Concepts:** the RTL-to-GDS flow, synthesis to a standard cell library,
SDC constraints, floorplanning, placement, clock tree synthesis, routing,
parasitic extraction, STA with real wires, DRC, LVS, antenna rules, the
SKY130 PDK, reading reports, fixing violations, viewing GDS in KLayout,
what "hardened" means.

**Read:**
- `../05-physical-design/01-rtl-to-gds-overview.md`
- `../05-physical-design/02-synthesis.md`
- `../05-physical-design/03-static-timing-analysis.md`
- `../05-physical-design/04-floorplan-place-route.md`
- `../05-physical-design/05-signoff-and-tapeout.md`
- `../05-physical-design/06-openlane-walkthrough.md`
- `../07-projects/11-openlane-hardening.md`

**Books:** Weste chapter 1 sections 1.5 to 1.8 (design flow), chapter 4
(delay), chapter 10 (sequential circuits and timing), chapter 14 (design
methodology and tools). Rabaey chapter 8 (implementation strategies) and
chapter 10 (timing).

**Courses:** NPTEL VLSI Physical Design weeks 1 to 8. Zero to ASIC videos.
The OpenROAD project's tutorials.

**Deliverable:** per `../07-projects/11-openlane-hardening.md`: the UART (or
the CPU, if it fits) hardened in SKY130 with clean DRC and LVS, positive
timing slack, and the GDS screenshot in the README.

**Acceptance criteria:**
- [ ] The flow completes with no DRC or LVS errors.
- [ ] Setup and hold slack are positive at the target clock period, and
      you have written down the period.
- [ ] You can explain the three largest numbers in the synthesis report and
      the STA report.
- [ ] KLayout screenshot with metal layers visible is in the README.

### Lesson 12: Tiny Tapeout submission

**Hours:** 40 plus waiting.

**Prerequisites:** lessons 10 and 11.

**Concepts:** the shuttle model, the Tiny Tapeout template and pin
interface, `info.yaml`, the required cocotb test, the GitHub Actions
flow, tile limits, choosing a design that fits, documentation for
silicon, what happens after submission, bring-up on the demo board.

**Read:**
- `../05-physical-design/05-signoff-and-tapeout.md`
- `../07-projects/12-tiny-tapeout.md`
- The Tiny Tapeout documentation site, in full.

**Deliverable:** a submitted Tiny Tapeout design (an ALU, a UART loopback,
an FSM game, or a small CPU if it fits), with passing CI, and the
submission confirmation.

**Acceptance criteria:**
- [ ] The gds workflow, the test workflow and the docs workflow are all
      green on GitHub.
- [ ] Your design appears on the shuttle's public index page.
- [ ] `docs/info.md` explains how to test the chip with the demo board.
- [ ] Year 1 milestone achieved: you have taped out a chip.

---

## 6. Year 1 milestone: Tiny Tapeout

At the end of year 1 you will have submitted a design to a Tiny Tapeout
shuttle. Shuttles close roughly every two to three months, so plan
backward from a deadline: pick the shuttle whose deadline falls in your
month 11 or 12 and treat it as fixed. Chips arrive 6 to 9 months later.

If you are ahead of schedule, submit something small (the lesson 04 FSM or
the lesson 02 ALU) to an earlier shuttle as well. A second, better design
in year 2 is common.

Budget: Tiny Tapeout tile fee (a few hundred US dollars, varies by shuttle
and tile count) plus the demo board (about 100 US dollars). Import duty in
India adds about 40 percent. Total: 25,000 to 50,000 rupees over the year.
If that is not possible, the C2S programme and Tiny Tapeout's own
sponsorship schemes have covered students' fees; ask.

---

## 7. Year 2: a RISC-V SoC on an FPGA running C

Year 2 turns the CPU into a computer.

### 7.1 Hardware to buy

An FPGA board with at least 20,000 logic cells, on-board SRAM or DDR, a
USB-serial port, and a free toolchain. Options as of 2026, in rupees:

| Board | FPGA | Price (approx.) | Toolchain | Notes |
|---|---|---|---|---|
| iCEBreaker or iCESugar | Lattice iCE40UP5K (5k LUTs) | 6,000 to 10,000 | Fully open (Yosys, nextpnr) | Small; fits a minimal SoC. Best for learning the open flow. |
| ULX3S or Colorlight i5/i9 | Lattice ECP5 (25k to 85k LUTs) | 6,000 to 15,000 | Fully open | Enough for a pipelined CPU with caches. Colorlight boards are cheap salvaged LED-panel controllers. |
| Digilent Basys 3 or Arty A7-35 | AMD Artix-7 | 15,000 to 25,000 | Vivado (free edition) | Industry-standard tool; what most Indian FPGA jobs use. |
| Tang Nano 9K or 20K | Gowin | 2,000 to 4,000 | Gowin IDE or open (yosys-apicula) | Cheapest way to start; limited. |
| VEGA ARIES boards | (C-DAC RISC-V MCU, not FPGA) | 1,500 to 3,000 | GCC | For running your C on real Indian silicon, and as a comparison. |

Buy one board. The Colorlight i9 with the open toolchain is the best value
for this plan; the Basys 3 is the best for employability.

### 7.2 The SoC

```
                 +-----------------------------------------------+
                 |  your RV32I core (lesson 09)                  |
                 |     |  instruction bus     | data bus         |
                 |  +--v----------------------v-------------+    |
                 |  |  simple bus (Wishbone or your own)    |    |
                 |  +--+-------+-------+-------+-------+----+    |
                 |     |       |       |       |       |         |
                 |   SRAM    UART    Timer   GPIO    SPI/        |
                 |  (BRAM)  (les 6)         (LEDs)  boot ROM     |
                 +-----------------------------------------------+
```

Milestones, each a git tag:

1. **Month 13 to 14.** CPU plus BRAM plus UART on the board. A hand-written
   assembly program blinks an LED and prints over UART.
2. **Month 15 to 16.** A bus (Wishbone is the open standard; the docs in
   `../03-computer-architecture/06-soc-and-beyond.md` explain it), memory
   map, timer with interrupt, GPIO. Add the `Zicsr` extension and machine-
   mode interrupts to the core.
3. **Month 17 to 18.** Bare-metal C: a linker script, `crt0.S`, a
   `printf`, a build system. Run a C program that uses interrupts. Port
   FreeRTOS or Zephyr (both have RISC-V ports) if the core is stable.
4. **Month 19 to 20.** cocotb regression covering the whole SoC, with the
   C programs as tests, running in CI.
5. **Month 21 to 22.** OpenLane hardening of the whole SoC on SKY130.
   Report area, frequency and power. If it fits, submit it to Tiny
   Tapeout (multi-tile) or to a larger shuttle through C2S.
6. **Month 23 to 24.** Add a small instruction cache or a multiply/divide
   unit (the `M` extension), and measure the speedup on a benchmark
   (CoreMark or Dhrystone). Write it up.

**Reading for year 2:** COD chapter 5 (memory hierarchy) fully; DDCA
chapter 8; the RISC-V privileged specification chapters on machine mode
and interrupts; the Wishbone B4 specification; `../03-computer-architecture/05-memory-hierarchy.md`
and `06-soc-and-beyond.md`.

**Estimated hours:** 450.

---

## 8. Year 3: specialise and enter the industry

Pick one track by month 25. All three lead to jobs; pick by what you
enjoyed most in years 1 and 2.

### Track A: Verification (the most jobs)

- Learn SystemVerilog for verification: Spear chapters 1 to 11, one chapter
  a week, with exercises on a free simulator (Verilator's SystemVerilog
  support has grown; the free editions of commercial simulators, where
  available, or the EDA Playground website, cover the rest).
- Learn UVM: `../04-verification/04-uvm-and-formal.md`, then the UVM
  Cookbook from Verification Academy. Build a UVM testbench for your UART
  and your FIFO.
- Learn assertions (SVA) and formal: prove your FIFO never overflows with
  SymbiYosys (open source). Formal is a small, high-value niche.
- Deliverable: a UVM environment for your SoC's peripherals, with
  coverage closure documented, on GitHub.
- Reading: `../04-verification/` all documents; Spear; the UVM 1.2 user
  guide; NPTEL Design Verification and Test course.
- Hours: 350.

### Track B: Physical design (the most open-source-friendly track)

- Go deep on STA: `../05-physical-design/03-static-timing-analysis.md`,
  then write SDC constraints for your SoC by hand and verify them with
  OpenSTA. Learn multi-corner analysis, on-chip variation, clock gating
  checks.
- Run the OpenROAD flow (not just OpenLane) step by step; read the log of
  every stage; change the floorplan and measure the effect on timing and
  congestion.
- Learn the standard cell library: read the SKY130 `.lib` file and
  understand every table. Build a cell from transistors in Magic and
  characterise it.
- DFT basics: scan insertion with Yosys, understand ATPG.
- Deliverable: the SoC hardened at 100 MHz or better, with a written
  timing closure report, plus a small custom cell.
- Reading: Weste chapters 4 to 7, 10, 14, 15; Rabaey chapters 4, 9, 10;
  NPTEL VLSI Physical Design; NPTEL CMOS Digital VLSI Design.
- Hours: 350.

### Track C: Architecture (the hardest, the most rewarding)

- Caches: build a two-way set-associative instruction and data cache with
  a write buffer. Measure hit rate on real programs.
- Branch prediction: a bimodal and then a gshare predictor. Measure.
- Out-of-order basics: read COD chapter 4.10 to 4.11, Mutlu's graduate
  lectures on out-of-order execution, and the source of a small
  out-of-order core (see `../resources.md`). Build a scoreboard or a
  simple Tomasulo core if ambitious.
- Accelerators: a systolic array for matrix multiply, attached to your
  SoC, with a C driver. This is the most employable single project in
  2026.
- Deliverable: a written performance study (a real report with graphs)
  and the RTL.
- Reading: COD chapters 4 to 6; Hennessy and Patterson's *Computer
  Architecture: A Quantitative Approach* chapters 2 and 3; Smruti
  Sarangi's free textbook; Mutlu graduate lectures.
- Hours: 400.

### All tracks: enter the industry

- **Contribute to an open-source core.** Fix a bug, add a test, or add a
  feature in Ibex, CVA6, NEORV32, VexRiscv, SERV or Shakti. A merged pull
  request in a well-known project is the strongest possible portfolio
  item because it proves you can work in someone else's codebase under
  review. Start with documentation and test fixes.
- **Apply to ISM programmes.** If you are affiliated with any college, get
  into C2S for tool access and a tapeout. If you want to start a company,
  the DLI scheme is the funding route; ChipIN at C-DAC provides tools.
  Applications go through MeitY and C-DAC; the ISM website lists open
  calls.
- **Apply for jobs.** Target titles: "RTL Design Engineer", "Design
  Verification Engineer", "Physical Design Engineer", "FPGA Engineer",
  and "Silicon Design Engineer" at entry or one-to-two-year levels. The
  services companies (Tata Elxsi, HCLTech, Wipro, LTTS, Cyient, MosChip,
  Tessolve, Sasken, Mirafra, eInfochips) hire self-taught people with
  portfolios more readily than the product companies do; a year there
  leads to the product companies. The startups (Mindgrove, InCore,
  Netrasemi, Morphing Machines, Vervesemi) hire on demonstrated skill.
- **Or start something.** With a taped-out chip, a working SoC and a track
  specialisation, you can credibly apply for DLI funding with a partner
  who has a market in mind. Most successful chip startups are founded by
  people with five to fifteen years of industry experience; the honest
  advice is to get a job first, unless you have a co-founder who has done
  that.

---

## 9. Weekly study template

Ten hours a week, sustainable alongside a job or a degree.

| Day | Time | Activity |
|---|---|---|
| Monday | 1.5 h | Read the docs or book chapter for the current lesson. Take notes in the lesson README. |
| Tuesday | 1.5 h | HDLBits (30 min) then coding on the project. |
| Wednesday | 1.5 h | Coding on the project. Commit at the end of every session, even if broken (use a branch). |
| Thursday | 1.5 h | Watch one lecture (Mutlu or NPTEL) at 1.5x speed. Write down two questions it raised. |
| Friday | 1 h | Debug day: only work on failing tests. If none fail, write a new test. |
| Saturday | 2.5 h | Long session: the hardest part of the project. Finish with the README update. |
| Sunday | 0.5 h | Review the week: what was learned, what is blocked, plan next week. Post a question in a community if blocked for more than two days. |

Rules that keep this working:

1. **Never end a session without a commit.** Half-finished is fine;
   uncommitted is lost.
2. **If stuck for more than two hours, write down exactly what you expected
   and what you observed**, with a waveform, and ask (Tiny Tapeout Discord,
   r/FPGA, the cocotb Gitter, or a colleague). Most beginners lose weeks to
   problems that take an experienced person five minutes.
3. **Re-read `../02-verilog/06-lint-and-pitfalls.md` after every lesson.**
   You will recognise a new pitfall each time.
4. **Do the exercises.** Reading is not learning in this field. The
   exercises in every document are calibrated: if the "medium" ones are
   hard, you are not ready for the next lesson.
5. **Take one full week off every quarter.** Burnout ends more self-study
   plans than difficulty does.

---

## 10. Building a portfolio

### 10.1 Repository structure

One repository, this one, organised so a stranger can navigate it in two
minutes:

```
chip-design/
  README.md               <- the roadmap table with links to each lesson, a
                             one-paragraph summary, your CI badge, a photo
                             of your chip
  docs/                   <- these documents (your notes; keep them)
  lessons/
    01-gates/
      README.md           <- what, how to run, what you learned, a waveform
      rtl/  tb/  Makefile
    ...
    08-riscv-single/
      README.md           <- datapath diagram, control table, test results
      rtl/  tb/  sw/  sim/  syn/
    ...
  soc/                    <- year 2: the SoC, its software, its hardening
  tapeout/
    tt-2026-xx/           <- the Tiny Tapeout submission, as submitted
  .github/workflows/      <- CI that runs every regression
```

Follow the directory conventions in `../06-tools/02-tool-reference.md`
(`rtl/`, `tb/`, `sim/`, `syn/`, `docs/`) from lesson 02 onward. Add a
`.gitignore` for simulation outputs from day one.

### 10.2 What each lesson README must contain

- One paragraph: what the block does and why it exists.
- A block diagram (ASCII is fine, a PNG is better).
- The interface: a port table.
- How to run the tests, in one command.
- Test results: a pasted summary, and one waveform screenshot showing
  something interesting.
- Synthesis numbers where relevant (cell count, frequency).
- "What went wrong": the bugs you found and how. This section is what
  experienced reviewers read first. Nobody believes a project with no bugs.
- What you would do differently.

### 10.3 What recruiters and hiring managers look for

From the point of view of a hiring manager at a design house reading your
GitHub for five minutes:

1. **Evidence of verification discipline.** Self-checking testbenches,
   randomised tests, a regression, CI. This separates people who "learned
   Verilog" from people who can be given a block to own.
2. **A CPU that runs compiled C.** Not because CPUs are the job, but
   because it proves you can carry a multi-thousand-line project to
   completion and debug across hardware and software.
3. **Physical awareness.** A synthesis report and an STA report with your
   commentary show you know that RTL becomes gates and gates have delay.
4. **A tapeout.** A photo of a chip you designed is a conversation starter
   that no certificate matches. Tiny Tapeout counts. Say clearly what part
   is yours.
5. **Clean, consistent code.** Lint-clean, formatted with Verible, one
   style throughout, meaningful names, comments that explain why.
6. **Writing.** Clear READMEs and diagrams. Chip design is a team activity
   conducted through documents.
7. **Contribution to a known project.** A merged pull request to Ibex or
   cocotb or OpenROAD is worth more than three private projects.

What they do not care about: certificates from online courses, the number
of repositories, a long list of "skills", or Verilog trivia. One deep
project beats ten shallow ones.

### 10.4 Beyond GitHub

- Write two or three long-form blog posts (the SoC bring-up story, the
  tapeout story, a bug hunt). Link them from the README.
- Give a talk at a local meetup or a college. Tiny Tapeout and the FOSSi
  Foundation run online events with open calls for short talks.
- Keep a LinkedIn profile that links to the repository and states what you
  have built in concrete terms ("designed and taped out a RISC-V core on
  SKY130 via Tiny Tapeout 2026 shuttle; 100% RV32I compliance, 45 MHz").

---

## 11. Pitfalls

- **Reading ahead instead of building.** The single most common failure.
  The plan is built so that you cannot pass a lesson without a working
  artifact. Honour that.
- **Skipping lesson 10.** People who love design skip verification. Their
  CPUs have bugs they never find, and their portfolios do not get them
  hired. Lesson 10 is the hinge of the whole plan.
- **Buying hardware too early.** You need nothing until year 2. Spend the
  money on books.
- **Perfectionism on lesson 08.** A single-cycle CPU with a hard-coded
  memory map is fine. The pipelined one is where you refine.
- **Trying to learn SystemVerilog, UVM, Python, Tcl and C at once.** Year 1
  uses Verilog and Python only. Add one language per year.
- **Underestimating tool setup.** Budget a full weekend for
  `../06-tools/01-toolchain-setup-macos.md` and do it before lesson 01.

---

## 12. Exercises

**Easy**
1. Write your own version of the weekly template that fits your actual
   schedule. Put it in the top of your repository README.
2. Compute the total hours in section 5 and divide by your weekly hours. Is
   the year 1 target realistic for you? If not, decide now which lessons
   get more time.

**Medium**
3. For lesson 08, read the acceptance criteria and write down the five
   things you do not yet know how to do. Find where each is taught in the
   plan.
4. Pick a Tiny Tapeout shuttle deadline. Work backwards and put the twelve
   lesson deadlines in a calendar.

**Hard**
5. Read one file of the Ibex core's RTL (the ALU is a good start). Write
   a half-page on what conventions it follows that your code does not yet.
   Adopt two of them.

---

## Where this shows up in a real chip

This plan is a compressed version of how a design engineer's first three
years at a company go: a year of small blocks and testbenches under
supervision, a year owning a subsystem end to end and seeing it through
synthesis and timing closure, and a third year specialising. The
difference is that at a company the tapeout deadline is set by the
business; here you set it yourself, using Tiny Tapeout. Treat the shuttle
deadline exactly the way a company treats tapeout: fixed, and the thing
everything else bends around. That habit, more than any specific skill, is
what makes someone a chip designer.
