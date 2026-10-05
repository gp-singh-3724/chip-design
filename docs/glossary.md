# Glossary

**What you will learn**
- The meaning of every term of art used across these documents, in plain English, in one place.
- Enough about each term to follow a conversation, a datasheet or a job description that uses it.

**Prerequisites**
- None. Use this as a dictionary: look up a term when you meet it, and read the linked document for depth. Terms are alphabetical; acronyms are listed under their letters and spelled out.

**How to use it.** Each entry is one to three sentences. Where a document
in this tree covers the term properly, it is named. If a definition sends
you to another entry, that entry is written in *italics*.

---

## A

- **ABC.** An open-source logic optimisation and technology mapping tool from Berkeley, used inside Yosys to shrink logic and map it to a cell library.
- **Abstraction.** Hiding detail so you can think at one level at a time: transistors, gates, registers, instructions, programs. Chip design is a stack of abstractions and the skill is knowing which one you are in.
- **ADC (Analog-to-Digital Converter).** A circuit that turns a continuous voltage into a binary number. Every sensor reading passes through one.
- **ALU (Arithmetic Logic Unit).** The combinational block in a processor that adds, subtracts, compares and does bitwise logic. Built in `07-projects/02-adders-and-muxes.md`.
- **Always block.** A Verilog construct describing logic that "always" responds to something: `always @(posedge clk)` for flip-flops, `always @*` (or `always_comb`) for combinational logic. See `02-verilog/03-always-blocks-and-procedural-code.md`.
- **Antenna effect.** During manufacturing, a long metal wire connected to a transistor gate can collect charge and damage the gate before the wire is connected to anything that would drain it. Antenna rules limit wire length per gate; the fix is a diode or a metal hop.
- **APB, AHB, AXI.** ARM's family of on-chip bus protocols (AMBA). APB is simple and slow for peripherals; AHB is a single-channel system bus; AXI is the high-performance bus with separate read and write channels and out-of-order support.
- **Architecture (computer).** The programmer-visible definition of a processor: its instructions, registers, and memory model. Contrast with *microarchitecture*.
- **ASIC (Application-Specific Integrated Circuit).** A chip built for one purpose, as opposed to a general processor or an FPGA. Also the name for the design flow that produces manufactured (rather than programmable) chips.
- **Assertion.** A statement in a testbench or design that a property must always hold, checked automatically during simulation or formal verification. SystemVerilog Assertions (SVA) is the usual language.
- **Asynchronous.** Not tied to a clock edge. An asynchronous reset takes effect immediately; an asynchronous FIFO crosses between two clock domains.
- **ATE (Automated Test Equipment).** The million-dollar machine in a test floor that applies patterns to each chip and decides if it passes.
- **ATPG (Automatic Test Pattern Generation).** Software that computes the input patterns needed to detect manufacturing faults in a scan-based design.
- **ATMP (Assembly, Testing, Marking and Packaging).** The Indian government's term for the packaging and test stage of chip manufacturing, as done at Micron Sanand.

## B

- **Back end.** The physical design half of the flow: synthesis onward to GDS. "Back-end engineer" means physical design engineer. Contrast *front end*.
- **Bandwidth.** How much data per second an interface can move, for example 64 bits per clock at 100 MHz is 6.4 gigabits per second.
- **Baud rate.** Symbols per second on a serial line. For a UART with one bit per symbol, baud rate equals bits per second, for example 115200.
- **Behavioural model.** Code that describes what a block does without describing hardware structure. Testbenches and reference models are behavioural; RTL is structural at the register level.
- **BiCMOS.** A process offering both bipolar and CMOS transistors, for analog and RF. IHP's SG13G2 (used by Tiny Tapeout) is one.
- **Binary.** Base 2. See `01-foundations/01-number-systems.md`.
- **BIST (Built-In Self-Test).** On-chip logic that tests a block, usually a memory, without external patterns.
- **Bit.** One binary digit, 0 or 1.
- **Bit-select and part-select.** In Verilog, `a[3]` picks one bit of a vector; `a[7:4]` picks a range.
- **Blocking assignment.** Verilog `=`. Executes immediately, in order, like software. Used for combinational logic and in testbenches. Contrast *non-blocking assignment*.
- **Block RAM (BRAM).** Dedicated memory blocks inside an FPGA. Synthesis "infers" them from a suitably written Verilog array.
- **Boolean algebra.** The mathematics of 0 and 1 with AND, OR, NOT. See `01-foundations/03-boolean-algebra.md`.
- **Branch.** An instruction that changes the program counter conditionally. Branches cause *control hazards* in a pipeline.
- **Branch prediction.** Guessing which way a branch will go so a pipeline can keep fetching. Static (always not-taken, backward-taken) or dynamic (a table of history).
- **Bring-up.** The first weeks after silicon arrives, when engineers power it on and get each feature working.
- **Bubble.** An empty slot in a pipeline, created by a *stall* or a *flush*, that does no useful work.
- **Buffer (cell).** A gate that copies its input to its output, used to strengthen a signal driving a long wire or many loads. Physical design tools insert thousands.
- **Bus.** A set of wires and a protocol shared by several blocks for moving data, such as a 32-bit data bus. See `03-computer-architecture/06-soc-and-beyond.md`.
- **Byte.** Eight bits.

## C

- **Cache.** A small fast memory holding copies of recently used data from a large slow memory. See `03-computer-architecture/05-memory-hierarchy.md`.
- **CAD (Computer-Aided Design).** In chip companies, the team that maintains the tools and flows. Also a synonym for *EDA*.
- **Carry-lookahead adder.** An adder that computes carries in parallel rather than rippling them, faster at the cost of more gates.
- **Case statement.** Verilog's multi-way branch, the natural way to write a multiplexer or an FSM's next-state logic.
- **CDC (Clock Domain Crossing).** A signal passing from logic clocked by one clock to logic clocked by another. Requires a *synchroniser* or an asynchronous FIFO; the leading cause of chips that fail intermittently.
- **Cell (standard cell).** A pre-designed, pre-characterised gate or flip-flop layout of fixed height from the foundry's library, such as `sky130_fd_sc_hd__nand2_1`. Synthesis maps your logic to cells; placement arranges them in rows.
- **Characterisation.** Measuring a cell's or a chip's delay, power and other properties across conditions, producing the tables in a *liberty* file or a datasheet.
- **Chiplet.** One of several small dice packaged together to act as one chip.
- **Clock.** The periodic signal that steps all flip-flops together. See `01-foundations/05-sequential-logic.md`.
- **Clock domain.** All the logic driven by one clock. A chip may have dozens.
- **Clock gating.** Turning a block's clock off when it is idle to save power, using a special cell to avoid glitches.
- **Clock skew.** The difference in arrival time of the same clock edge at two flip-flops, caused by unequal wire lengths. Eats into timing margin.
- **Clock tree synthesis (CTS).** Building a balanced tree of buffers so the clock reaches every flip-flop with nearly equal delay. See `05-physical-design/04-floorplan-place-route.md`.
- **CMOS (Complementary Metal-Oxide-Semiconductor).** The transistor technology of nearly all chips: paired pMOS and nMOS so that one is always off, giving near-zero static power. See `01-foundations/02-transistors-and-cmos.md`.
- **cocotb.** A Python framework for writing testbenches that drive a Verilog or VHDL simulator. See `04-verification/02-cocotb.md`.
- **Code coverage.** The fraction of RTL lines, branches, conditions and toggles exercised by a test suite. Necessary but not sufficient.
- **Combinational logic.** Logic whose output depends only on its current inputs, with no memory. Gates, adders, multiplexers.
- **Congestion.** Too many wires needing to pass through one region of the chip for the available routing tracks. Fixed by spreading cells out.
- **Constrained random.** Generating test stimulus randomly within rules ("addresses are aligned, bursts are 1 to 16"), so a testbench explores cases a human would not think of.
- **Constraints (timing).** The designer's statement of clocks, their periods, input and output delays, and exceptions, in an *SDC* file. STA is meaningless without them.
- **Control hazard.** In a pipeline, the uncertainty about which instruction to fetch next after a branch. See `03-computer-architecture/04-pipelining.md`.
- **Control unit.** The block that decodes an instruction into the signals that steer the datapath.
- **Corner (PVT).** A combination of process (fast, typical, slow transistors), voltage and temperature at which timing is checked. Signoff covers many corners.
- **Counter.** A register that increments each clock. The simplest useful sequential circuit.
- **CPI (Cycles Per Instruction).** Average clock cycles each instruction takes. A perfect pipeline has CPI 1; hazards raise it.
- **CPU (Central Processing Unit).** The processor that executes a program's instructions.
- **Critical path.** The slowest combinational path between two flip-flops; it sets the maximum clock frequency.
- **CSR (Control and Status Register).** In RISC-V, special registers for machine state (interrupt enables, timers, trap handling), accessed by `csrrw` and friends.

## D

- **DAC (Digital-to-Analog Converter).** Turns a binary number into a voltage.
- **Data hazard.** In a pipeline, an instruction needing a result that an earlier instruction has not yet written back. Solved by *forwarding* or *stalling*.
- **Datapath.** The registers, ALU, multiplexers and memories through which data flows in a processor, as distinct from the *control unit* that steers it.
- **DDR (Double Data Rate).** The family of DRAM interfaces (DDR4, DDR5, LPDDR5) that transfer on both clock edges.
- **Debounce.** Cleaning up a mechanical switch's bouncing contact into a single clean edge, by waiting for it to be stable for some milliseconds.
- **Decoder.** A combinational block that turns an n-bit code into one of 2^n outputs, such as an address decoder selecting one peripheral.
- **De Morgan's laws.** NOT(a AND b) = (NOT a) OR (NOT b), and the dual. The reason NAND and NOR are interchangeable with AND and OR plus inverters.
- **DEF (Design Exchange Format).** A text file describing a placed and routed design: cell positions, nets, routing.
- **Delay.** The time from an input change to the output change of a gate or path, typically tens of picoseconds per gate at advanced nodes and a few hundred at 130 nm.
- **Dennard scaling.** The observation (1974) that shrinking transistors kept power density constant. It ended around 2005, which is why clock speeds stopped rising.
- **Design rule.** A geometric constraint from the foundry: minimum width, spacing, enclosure, density. Collectively the DRC deck.
- **DFT (Design for Test).** Structures added to a chip so a tester can find manufacturing defects: scan chains, BIST, JTAG.
- **Die.** One chip as cut from the wafer. Plural dice or dies.
- **Directed test.** A hand-written test for a specific scenario, as opposed to *constrained random*.
- **DLI (Design Linked Incentive).** The Indian scheme reimbursing part of a startup's chip design costs. See `00-overview/01-the-field.md`.
- **DMA (Direct Memory Access).** A block that moves data between memory and peripherals without the CPU doing each transfer.
- **Don't care.** A truth table entry (written `x` or `-`) where either output is acceptable, which synthesis exploits to simplify logic.
- **DRAM (Dynamic RAM).** One-transistor-one-capacitor memory needing refresh; the main memory of computers.
- **DRC (Design Rule Check).** The signoff check that a layout obeys every design rule. See `05-physical-design/05-signoff-and-tapeout.md`.
- **Driver.** In hardware, the gate that sets a wire's value. In a testbench, the component that applies stimulus to the DUT's inputs.
- **DUT (Device Under Test).** The design being tested by a testbench. Also DUV (Design Under Verification).
- **DV (Design Verification).** The discipline and job of proving RTL correct before tapeout. See `04-verification/01-why-verification.md`.
- **DVFS (Dynamic Voltage and Frequency Scaling).** Lowering clock and supply voltage when full speed is not needed, to save power.

## E

- **ECC (Error-Correcting Code).** Extra bits stored with data that let single-bit errors be corrected, used in server memory and caches.
- **EDA (Electronic Design Automation).** The software industry that makes chip design tools: Synopsys, Cadence, Siemens, and the open-source tools.
- **Edge (clock).** The transition of the clock from 0 to 1 (rising, positive) or 1 to 0 (falling). Flip-flops act on one of them.
- **Elaboration.** The step after parsing where a tool resolves parameters and builds the module hierarchy.
- **Electromigration.** Metal atoms in a wire being pushed along by high current until the wire fails. A signoff check limits current density.
- **Emulation.** Running a whole chip design on a large FPGA-based machine (Palladium, Zebu, Veloce) at near-MHz speed to boot software before tapeout.
- **Enable.** A control input that allows a register to update (or a block to operate) on this clock edge.
- **Encoder.** The opposite of a decoder: 2^n inputs to an n-bit code. A priority encoder reports the highest-numbered active input.
- **Endianness.** Byte order of multi-byte values in memory. RISC-V is little-endian: the least significant byte is at the lowest address.
- **Equivalence checking.** Formally proving two netlists (RTL and post-synthesis, say) implement the same function. Synopsys Formality, Cadence Conformal, Yosys `equiv_*`.
- **EUV (Extreme Ultraviolet).** 13.5 nm light lithography used from 7 nm onward, made only by ASML.
- **Exception.** A synchronous event (illegal instruction, misaligned access) that transfers control to a handler. Contrast *interrupt*.

## F

- **Fab.** A semiconductor fabrication plant. Costs 10 to 30 billion US dollars at the leading edge.
- **Fabless.** A company that designs chips but owns no fab.
- **False path.** A timing path that STA sees but that can never be exercised in operation, declared in SDC so the tool ignores it.
- **Fanout.** The number of gate inputs a signal drives. High fanout means a slow signal; tools buffer it.
- **FIFO (First In, First Out).** A queue in hardware. See `07-projects/07-fifo.md`.
- **FinFET.** A transistor whose channel is a vertical fin wrapped by the gate on three sides, used from 22 nm (Intel) and 16 nm (TSMC) to 3 nm.
- **Firmware.** Software that lives permanently on a device and talks directly to the hardware.
- **Flip-flop.** A one-bit memory that copies its D input to its Q output on a clock edge. The fundamental sequential element. See `01-foundations/05-sequential-logic.md`.
- **Floorplan.** The first physical design step: die size, placement of large blocks and macros, pin locations, power grid.
- **Flush.** Discarding instructions already in a pipeline, after a taken branch or an exception.
- **Formal verification.** Proving properties mathematically for all inputs, rather than simulating some. See `04-verification/04-uvm-and-formal.md`.
- **Forwarding (bypassing).** Feeding an ALU result directly to the next instruction's input before it is written to the register file, to avoid a data hazard stall.
- **Foundry.** A company that manufactures chips for others: TSMC, Samsung Foundry, GlobalFoundries, SMIC, Tata Electronics.
- **FPGA (Field-Programmable Gate Array).** A chip of configurable logic blocks and routing, programmed with a bitstream to implement any digital circuit.
- **Front end.** RTL design and verification, the part of the flow before synthesis. Contrast *back end*.
- **FSM (Finite State Machine).** A circuit with a finite set of states, moving between them on clock edges according to inputs. See `01-foundations/06-finite-state-machines.md`.
- **FST.** A compressed waveform file format from GTKWave, much smaller and faster than VCD.
- **Full adder.** Adds three bits (a, b, carry-in) producing sum and carry-out. Chained, it makes a multi-bit adder.
- **Functional coverage.** Counting whether specified interesting situations (a FIFO going full, each opcode, a corner of a protocol) occurred during testing. The measure of "are we done verifying".

## G

- **GAA (Gate-All-Around).** A transistor with the gate wrapped completely around stacked nanosheet channels, used at 3 nm (Samsung) and 2 nm (TSMC, Intel).
- **Gate.** A basic logic element (AND, OR, NOT, NAND, NOR, XOR). Also the control terminal of a transistor.
- **Gate-level simulation.** Simulating the post-synthesis netlist of cells rather than the RTL, often with real delays (SDF), to check that synthesis and timing are right.
- **GDS / GDSII.** The binary file format for chip layout: every polygon on every layer. Tapeout means sending the GDS. OASIS is the newer, smaller alternative.
- **Generate.** A Verilog construct for creating repeated or conditional hardware structure at elaboration time: `for` loops that instantiate modules.
- **Glitch.** A brief unwanted pulse on a signal caused by unequal path delays in combinational logic. Harmless if the signal is only sampled at clock edges; dangerous on clocks, resets and asynchronous inputs.
- **GPIO (General-Purpose Input/Output).** Pins a processor can read or set under software control.
- **GPU (Graphics Processing Unit).** A processor with thousands of small cores for parallel arithmetic, now the main chip of machine learning.
- **Gray code.** A binary encoding in which consecutive values differ in exactly one bit, used for pointers that cross clock domains.

## H

- **Half adder.** Adds two bits: sum = XOR, carry = AND.
- **Handshake.** A protocol where a sender asserts *valid* and a receiver asserts *ready*, and the transfer happens when both are true. See `07-projects/07-fifo.md`.
- **Hardening.** Taking a block through the full physical design flow to a fixed, placed-and-routed layout with known timing and area. See `07-projects/11-openlane-hardening.md`.
- **Hazard.** In a pipeline, a situation that would produce a wrong result if the pipeline simply proceeded: data, control and structural hazards.
- **HBM (High Bandwidth Memory).** Stacks of DRAM dice next to a GPU on a silicon interposer, with a very wide interface.
- **HDL (Hardware Description Language).** A language for describing circuits: Verilog, SystemVerilog, VHDL, and newer ones like Chisel and Bluespec.
- **Hexadecimal.** Base 16, digits 0-9 and A-F. One hex digit is four bits.
- **Hierarchy.** Modules instantiating modules. Tools may "flatten" it for optimisation.
- **Hold time.** The time after a clock edge during which a flip-flop's input must remain stable. A hold violation cannot be fixed by slowing the clock; it needs delay inserted.

## I

- **I2C (Inter-Integrated Circuit).** A two-wire serial bus (clock and data) for connecting sensors and small peripherals at up to a few MHz.
- **IDM (Integrated Device Manufacturer).** A company that both designs and fabricates chips: Intel, Samsung, TI, Micron.
- **Immediate.** A constant encoded inside an instruction, such as the 5 in `addi x1, x2, 5`.
- **Instruction.** One operation a processor performs, encoded as a fixed-size word (32 bits in RV32I).
- **Interconnect.** Wires between blocks, and by extension the bus fabric or *NoC* of an SoC. At advanced nodes wires, not gates, dominate delay.
- **Interposer.** A silicon or organic substrate with fine wiring on which several dice are mounted, for 2.5D packaging.
- **Interrupt.** An asynchronous signal from a peripheral that makes the processor stop what it is doing and run a handler.
- **IP (Intellectual Property) block.** A reusable design block licensed or reused, such as an ARM core, a USB controller or a PLL. "IP" in chip design almost always means this, not patents.
- **IR drop.** The voltage lost across the power grid's resistance under load, so a distant cell sees less than the nominal supply and runs slower. A signoff check.
- **ISA (Instruction Set Architecture).** The specification of a processor's instructions and their encoding. See `03-computer-architecture/02-risc-v-isa.md`.
- **ISM (India Semiconductor Mission).** The Government of India programme funding fabs, packaging plants and design. See `00-overview/01-the-field.md`.

## J

- **Jitter.** Cycle-to-cycle variation in a clock's period, which reduces the usable clock period in STA.
- **JTAG.** A four- or five-wire debug and test port standard (IEEE 1149.1), used for boundary scan and for attaching a debugger to a processor.
- **Jump.** An unconditional change of the program counter, such as RISC-V `jal` and `jalr`.

## K

- **Karnaugh map (K-map).** A grid form of a truth table for simplifying Boolean expressions by eye, for up to about five variables. See `01-foundations/03-boolean-algebra.md`.
- **KLayout.** An open-source layout viewer and editor for GDS and OASIS, with DRC and scripting.

## L

- **Latch.** A level-sensitive memory element: transparent while its enable is high. Unintended latches appear when combinational code forgets an assignment; synthesis warns.
- **Latency.** The delay from a request to its response, in clock cycles or nanoseconds. Contrast *throughput*.
- **Layout.** The geometric drawing of a chip: polygons on layers. Also the job of drawing it by hand for analog.
- **LEF (Library Exchange Format).** A text file describing cells' physical outlines, pin positions and metal layer rules, used by placement and routing.
- **Liberty (.lib).** A text file describing each cell's function, delay and power as tables against input slew and output load. Synthesis and STA read it.
- **Lint.** Static checking of source code for likely mistakes and style violations, without running it. Verilator and Verible are linters. See `02-verilog/06-lint-and-pitfalls.md`.
- **Little-endian.** See *endianness*.
- **Load / store.** Instructions that read from or write to memory. In RISC-V these are the only instructions that touch memory (a load-store architecture).
- **Load-use hazard.** A data hazard where the instruction after a load needs the loaded value; forwarding cannot help, so the pipeline stalls one cycle.
- **Localparam.** A Verilog constant local to a module, not overridable from outside; used for state names and derived widths.
- **Logic synthesis.** See *synthesis*.
- **LSB / MSB.** Least and most significant bit.
- **LUT (Look-Up Table).** The basic logic element in an FPGA: a small memory that implements any function of its (typically 4 to 6) inputs.
- **LVS (Layout Versus Schematic).** The signoff check that the circuit extracted from the layout matches the netlist.

## M

- **Macro.** A large pre-built block (an SRAM, a PLL, an I/O cell) placed as a unit during floorplanning. Also a text-substitution `` `define`` in Verilog.
- **Magic.** An open-source layout tool from Berkeley, used by OpenLane for DRC and extraction.
- **Mask.** A quartz plate carrying one layer's pattern, used in photolithography. A mask set for one chip has dozens of them and costs from 100,000 US dollars at 130 nm to over 30 million at 3 nm.
- **Mealy machine.** An FSM whose outputs depend on the current state and the current inputs. Contrast *Moore machine*.
- **Memory-mapped I/O.** Peripherals that appear as addresses in the processor's memory space, so software controls them with ordinary loads and stores.
- **Metastability.** The state of a flip-flop whose input changed too close to the clock edge: its output hovers between 0 and 1 for an unpredictable time. Synchronisers exist to contain it.
- **Microarchitecture.** How a processor is built internally (pipeline depth, cache sizes, number of ALUs) as opposed to the *architecture* the programmer sees.
- **Microcontroller (MCU).** A small SoC with CPU, flash, RAM and peripherals for embedded control.
- **Moore machine.** An FSM whose outputs depend only on the current state.
- **Moore's law.** Transistor count per chip doubling roughly every two years, from 1965 to about 2015, now slower.
- **MPW (Multi-Project Wafer).** A fab run shared among many customers to split mask costs; also called a shuttle. Tiny Tapeout is an extreme MPW.
- **Multicycle path.** A timing path deliberately allowed more than one clock cycle, declared in SDC.
- **Multiplexer (mux).** A combinational block that selects one of several inputs based on a select code. The most common structure in a datapath.

## N

- **NAND.** NOT-AND. The cheapest CMOS gate (four transistors) and universal: any logic can be built from NANDs alone.
- **NAND flash.** Non-volatile memory used in SSDs and phones, named after the series-connected cell structure that resembles a NAND gate.
- **Netlist.** A list of cells (or gates or transistors) and the nets (wires) connecting them; the output of synthesis.
- **Nix.** A package manager that installs exact reproducible tool versions, used to install OpenLane 2.
- **NoC (Network on Chip).** A packet-switched interconnect for large SoCs, replacing shared buses.
- **Node (process).** A generation of manufacturing technology, named with a nanometre figure that is now only a label: 28 nm, 7 nm, 3 nm.
- **Non-blocking assignment.** Verilog `<=`. All right-hand sides are evaluated, then all assignments happen together at the end of the time step, modelling flip-flops correctly. Use it in clocked blocks. See `02-verilog/03-always-blocks-and-procedural-code.md`.
- **NRE (Non-Recurring Engineering).** The one-time cost of developing a chip: people, tools, IP, masks, prototypes.

## O

- **One-hot encoding.** Representing N states with N flip-flops, exactly one of which is 1. Fast decode, more flops; the usual FSM encoding on FPGAs.
- **Opcode.** The bits of an instruction that say which operation it is. In RV32I, the low 7 bits, plus `funct3` and `funct7` fields.
- **OpenLane / LibreLane.** The open-source RTL-to-GDS flow built on Yosys, OpenROAD, Magic and KLayout, targeting SKY130 and other open PDKs. See `05-physical-design/06-openlane-walkthrough.md`.
- **OpenROAD.** The open-source place-and-route engine (floorplan, placement, CTS, routing, STA) at the heart of OpenLane.
- **OpenSTA.** The open-source static timing analyser used by OpenROAD.
- **OSAT (Outsourced Semiconductor Assembly and Test).** A company that packages and tests chips for others: ASE, Amkor, and in India Tata Assam, CG-Renesas, Kaynes.
- **Out-of-order execution.** A microarchitecture that executes instructions as their inputs become ready rather than in program order, to hide latency. Every high-performance CPU since the 1990s.
- **Overflow.** When an arithmetic result does not fit in the available bits. For signed addition, detected when the carries into and out of the top bit differ.

## P

- **Parameter.** A Verilog constant that can be overridden when a module is instantiated, for example `#(.WIDTH(16))`. The way to write reusable blocks.
- **Parasitic.** The unintended resistance and capacitance of wires, extracted from layout for accurate timing.
- **PDK (Process Design Kit).** Everything a foundry gives a designer for one process: design rules, SPICE models, cell libraries, memory compilers, I/O cells. SKY130 is an open PDK.
- **Peripheral.** A block that connects a processor to the outside world: UART, SPI, I2C, GPIO, timer, USB.
- **Photolithography.** Projecting a mask's pattern onto photoresist on the wafer with light, then developing it, to define each layer.
- **Physical design.** Turning a netlist into a layout: floorplan, placement, CTS, routing. See `05-physical-design/04-floorplan-place-route.md`.
- **Pipeline.** Splitting a processor's work into stages separated by registers so that several instructions are in flight at once, raising clock frequency. See `03-computer-architecture/04-pipelining.md`.
- **Pipeline register.** The flip-flops between two pipeline stages that carry an instruction's state forward.
- **Placement.** Deciding where each standard cell goes within the rows of the core area, minimising wire length and congestion.
- **PLL (Phase-Locked Loop).** An analog circuit that generates a fast, stable clock from a slower reference.
- **PMIC (Power Management IC).** A chip of voltage regulators supplying the many rails a system needs.
- **Port.** An input, output or inout of a module. In a bus or memory, an independent access path (a "dual-port RAM").
- **Power gating.** Switching off the supply to an idle block entirely, saving leakage.
- **Program counter (PC).** The register holding the address of the current instruction.
- **Propagation delay.** See *delay*.
- **PVT.** Process, voltage, temperature. See *corner*.

## Q

- **Qualification.** Testing chips under stress (temperature cycling, humidity, voltage) to prove they will survive their rated life before shipping in volume.

## R

- **Race condition.** In simulation, an outcome that depends on the order the simulator happens to evaluate things in the same time step; usually from mixing blocking and non-blocking assignments wrongly. In hardware, a CDC or asynchronous timing problem.
- **RAM (Random Access Memory).** Memory readable and writable at any address. See `07-projects/05-memory-and-register-file.md`.
- **RAW, WAR, WAW.** Read-after-write, write-after-read, write-after-write: the three kinds of data dependence between instructions. Only RAW is a true dependence; the others are name conflicts that register renaming removes.
- **Ready / valid.** See *handshake*.
- **Reg.** The Verilog keyword for a variable assigned in an `always` or `initial` block. It does not necessarily become a register; a `reg` assigned in a combinational block is a wire. SystemVerilog's `logic` replaces it.
- **Register.** A group of flip-flops sharing a clock, storing a multi-bit value. In an ISA, one of the named storage locations (x0 to x31 in RISC-V).
- **Register file.** The array of processor registers with several read ports and one or more write ports.
- **Register renaming.** Mapping architectural registers to a larger pool of physical ones so that WAR and WAW hazards vanish; core to out-of-order execution.
- **Regression.** Running the full test suite, typically nightly, to catch anything a change broke.
- **Reset.** A signal that forces flip-flops to known values. Synchronous (acted on at a clock edge) or asynchronous (immediate). Every FSM and counter needs one.
- **Respin.** A new mask set to fix a bug found in silicon. A "metal-only" respin changes only the wiring layers and is cheaper.
- **Reticle.** The maximum area a lithography tool can expose at once, about 26 by 33 mm; the largest dice are "reticle-limited".
- **Ripple-carry adder.** Full adders chained so each carry ripples to the next; small but slow for wide words.
- **RISC (Reduced Instruction Set Computer).** A design philosophy of simple, uniform, fixed-length instructions that pipeline well. ARM, RISC-V, MIPS.
- **RISC-V.** An open, royalty-free ISA from Berkeley (2010), now an industry standard with a foundation in Switzerland. The base RV32I has 40 instructions. See `03-computer-architecture/02-risc-v-isa.md`.
- **ROM (Read-Only Memory).** Memory whose contents are fixed at manufacture or at synthesis.
- **Routing.** Drawing the wires between placed cells on the metal layers. Global routing plans regions; detailed routing draws exact tracks.
- **RTL (Register Transfer Level).** The abstraction at which you describe a chip as registers and the combinational logic that transfers data between them each clock. "RTL" is shorthand for synthesisable Verilog.
- **RV32I.** The 32-bit base integer instruction set of RISC-V. Extensions add multiply (M), atomics (A), floating point (F, D), compressed (C).

## S

- **Scan chain.** In DFT, flip-flops connected into a shift register in test mode, so any state can be loaded and observed from a few pins.
- **Scoreboard.** In a testbench, the component that compares what the DUT produced against what a reference model predicted.
- **SDC (Synopsys Design Constraints).** The de facto standard file format for timing constraints, read by all STA and P&R tools.
- **SDF (Standard Delay Format).** A file of per-cell and per-wire delays from the layout, back-annotated onto a gate-level simulation.
- **Sequential logic.** Logic with memory: its output depends on past inputs, via flip-flops. See `01-foundations/05-sequential-logic.md`.
- **SerDes (Serialiser/Deserialiser).** High-speed serial links (PCIe, USB, Ethernet) that turn parallel data into a multi-gigabit serial stream and back. Mostly analog design.
- **Setup time.** The time before a clock edge during which a flip-flop's input must already be stable. Violated when a path is too slow; fixed by slowing the clock or speeding up the path.
- **Shuttle.** See *MPW*.
- **Signoff.** The final checks (DRC, LVS, STA at all corners, power, antenna, ERC) before tapeout. See `05-physical-design/05-signoff-and-tapeout.md`.
- **Simulation.** Executing a model of the design in software to see what it does with given inputs. Event-driven (Icarus) or cycle-based/compiled (Verilator).
- **Single-cycle processor.** A processor that completes each instruction in one (long) clock cycle. The simplest design and the subject of `07-projects/08-single-cycle-riscv.md`.
- **SKY130.** The open-source 130 nm PDK from SkyWater Technology and Google (2020), the first open PDK for a real fab, used by Tiny Tapeout and OpenLane.
- **Skid buffer.** A one- or two-entry register stage that breaks a ready/valid handshake's combinational path without losing throughput.
- **Slack.** The margin on a timing path: required arrival time minus actual arrival time. Positive is good; negative is a violation.
- **Slew.** The time a signal takes to transition between 0 and 1, which affects the delay of the gate it drives.
- **SoC (System on Chip).** A chip containing processors, memory, and peripherals: a complete system. See `03-computer-architecture/06-soc-and-beyond.md`.
- **SPI (Serial Peripheral Interface).** A four-wire synchronous serial bus (clock, MOSI, MISO, chip select) for flash memories, displays and sensors.
- **SPICE.** The transistor-level circuit simulator (and its many descendants: ngspice, HSPICE, Spectre) used for analog design and cell characterisation.
- **SRAM (Static RAM).** Six-transistor memory cell, fast, no refresh; the caches and buffers inside logic chips.
- **STA (Static Timing Analysis).** Computing the delay of every path in a netlist and comparing it to the clock constraints, without simulation. See `05-physical-design/03-static-timing-analysis.md`.
- **Stall.** Holding a pipeline stage (and everything behind it) for a cycle while waiting for something, inserting a *bubble*.
- **Standard cell.** See *cell*.
- **State.** The values held in a circuit's flip-flops; in an FSM, which of its named states it is in.
- **Stimulus.** The inputs a testbench applies to the DUT.
- **Structural hazard.** Two instructions in a pipeline needing the same hardware in the same cycle.
- **Sum of products.** A Boolean expression as an OR of AND terms, the direct translation of a truth table.
- **Synchroniser.** Two (or more) flip-flops in series that take a signal from another clock domain and give metastability time to resolve. See `02-verilog/04-design-patterns.md`.
- **Synchronous.** Tied to a clock edge. Synchronous logic changes state only at edges; a synchronous reset is sampled at the edge.
- **Synthesis.** Converting RTL into a netlist of cells, with optimisation for area, speed and power. See `05-physical-design/02-synthesis.md`.
- **SystemVerilog.** The 2005 onward extension of Verilog with better types (`logic`), `always_ff` and `always_comb`, interfaces, and a large verification language (classes, constraints, coverage, assertions).

## T

- **Tapeout.** Sending the final GDS to the foundry. The end of design and the start of manufacturing.
- **Technology mapping.** The synthesis step that replaces generic gates with cells from a specific library.
- **Testbench.** Non-synthesisable code that instantiates a design, drives its inputs, and checks its outputs. See `02-verilog/05-testbenches-and-simulation.md`.
- **Throughput.** Results per unit time (one word per clock for a pipeline in steady state). Contrast *latency*.
- **Timescale.** The Verilog directive `` `timescale 1ns/1ps`` setting the unit and precision of `#delays`.
- **Timing closure.** The iterative process of fixing every timing violation until STA is clean at all corners. Often the longest phase of physical design.
- **Tiny Tapeout.** A programme that packs hundreds of small designs onto one shared chip so that individuals can tape out for a few hundred dollars. See `07-projects/12-tiny-tapeout.md`.
- **TLB (Translation Lookaside Buffer).** A cache of virtual-to-physical address translations in a processor with virtual memory.
- **Transistor.** The electrically controlled switch from which all chips are built. See `01-foundations/02-transistors-and-cmos.md`.
- **Tristate.** A signal that can be 0, 1 or high-impedance (Z, disconnected), for shared wires and bidirectional pins. Avoided inside modern chips; used at pads.
- **Truth table.** A table listing a combinational circuit's output for every input combination.
- **Two's complement.** The standard encoding of signed integers: negate by inverting all bits and adding 1. Addition then works the same for signed and unsigned.

## U

- **UART (Universal Asynchronous Receiver/Transmitter).** The simplest serial interface: one wire each way, no clock, start and stop bits framing each byte. See `07-projects/06-uart.md`.
- **UVM (Universal Verification Methodology).** The standard SystemVerilog class library for building reusable, constrained-random testbenches; the industry's dominant verification framework. See `04-verification/04-uvm-and-formal.md`.
- **Utilisation.** The fraction of the core area occupied by cells. Around 50 to 70 percent is typical; higher causes routing congestion.

## V

- **Valid / ready.** See *handshake*.
- **VCD (Value Change Dump).** The standard text waveform file written by `$dumpvars`, read by GTKWave and Surfer.
- **Vector (Verilog).** A multi-bit signal such as `wire [7:0] data`.
- **Verification plan.** The document listing every feature to test, how, and the coverage goal; the contract between design and verification.
- **Verilator.** An open-source Verilog compiler that produces fast C++ simulations and strict lint.
- **Verilog.** The hardware description language (1984, IEEE 1364) used throughout these documents. Verilog-2001 is the last "pure Verilog" version; SystemVerilog superseded it.
- **VHDL.** The other major HDL, more verbose and strongly typed, common in Europe, defence and FPGA work.
- **Via.** A vertical metal connection between two wiring layers.
- **VLSI (Very Large Scale Integration).** The old name for chips with more than about 10,000 transistors; now just a synonym for chip design, as in "VLSI engineer".
- **VPI (Verilog Procedural Interface).** The C API into a simulator that cocotb uses to read and write signals.

## W

- **Wafer.** The round silicon disc, 200 or 300 mm across, on which hundreds of dice are made together.
- **Waveform.** A plot of signal values against time from a simulation. See `04-verification/05-debugging-and-waveforms.md`.
- **Wire.** In Verilog, a net driven by `assign` or a module output, with no storage. In physical design, an actual metal trace.
- **Wishbone.** A simple open-source on-chip bus specification, used by many open cores and by the Caravel harness that some shuttles use.
- **Write-back.** The pipeline stage where a result is written to the register file. Also a cache policy of writing to memory only on eviction.

## X

- **X (unknown).** Verilog's fourth logic value alongside 0, 1 and Z: a signal whose value the simulator cannot determine, typically before reset. An `x` appearing after reset is a bug.
- **XOR.** Exclusive OR: 1 when inputs differ. The heart of adders and parity.

## Y

- **Yield.** The fraction of manufactured dice that work. Falls with die area and with node immaturity; the main driver of chip cost.
- **Yosys.** The open-source logic synthesis tool used throughout these documents and inside OpenLane.

## Z

- **Z (high impedance).** The Verilog value of a wire nobody is driving. See *tristate*.
- **Zero flag.** An ALU output that is 1 when the result is zero, used for branch decisions.
- **Zicsr.** The RISC-V extension defining the CSR instructions, needed for interrupts and traps.

---

## Pitfalls

- **Learning the words instead of the things.** A glossary lets you sound
  fluent before you are. Interviewers detect this within minutes; build
  the block the term names before you use the term.
- **Assuming a term means the same everywhere.** "Port", "macro",
  "register", "IP" and "architecture" each have two meanings in this
  glossary and more in the wider industry. Check which one a document
  means from its context.
- **Treating node names as measurements.** "3 nm" is a label, not a
  dimension. Several entries here (node, FinFET, GAA) exist to make that
  point.
- **Confusing simulation terms with hardware terms.** `x`, `z`, race
  condition, blocking and non-blocking are properties of the language and
  the simulator; setup, hold, skew and metastability are properties of
  silicon. Keep the two lists separate in your head.

---

## Exercises

**Easy**
1. Without looking, write one sentence each for: flip-flop, setup time, hold time, synthesis, tapeout. Then compare with the entries.

**Medium**
2. Pick any project document in `07-projects/` and list every glossary term it uses. Which ones did you have to look up?

**Hard**
3. Twenty terms in this glossary refer to problems that only appear after lesson 09 (physical design, DFT, packaging). Find them and, for each, write which lesson or year of `00-overview/02-learning-path.md` first needs it.

---

## Where this shows up in a real chip

Every one of these terms appears in the daily vocabulary of a design
team, and most appear in the first hour of a job interview. Interviewers
ask "what is the difference between setup and hold", "what is a
synchroniser for", "what does LVS check", and "explain slack" not to test
memory but to see whether you know the concepts these words stand for.
When a term in this glossary feels like a mere definition rather than a
thing you have met, find the document it points to and build the thing.
