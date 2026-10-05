# The field: what chips are, who makes them, and where India fits

**What you will learn**
- What a chip physically is and the main categories of chips that exist.
- The complete lifecycle of a chip, from a product idea to a part shipping in volume.
- Every major job role in the industry, what those people do all day, and what they need to know.
- How the business works: fabless companies, foundries, IDMs, the EDA industry, and the economics of masks, NRE and volume.
- Moore's law, why it is slowing, and the geopolitics of chip manufacturing.
- The Indian semiconductor picture in 2026 and a candid assessment of what you, one person, can realistically do.

**Prerequisites**
- None. This is the first document. Read it before anything else so that every later topic has a place to sit.

---

## 1. What a chip is

A chip (also called an integrated circuit, IC, or die) is a small rectangle of
crystalline silicon, usually between 1 mm and 800 mm square, on which
billions of transistors and the wires between them have been built up in
layers. Nothing moves inside a chip. It is a fixed pattern of switches and
wires. What makes it a computer, a radio, or a memory is only the pattern.

The physical stack, from bottom to top:

```
     ------------------------------------------------   metal 10+  (thick power wires)
     ------------------------------------------------   metal 5..9 (long signal wires)
     ---- ---- ---- ---- ---- ---- ---- ---- ---- ----   metal 1..4 (short local wires)
     |  via   via   via   via   via   via   via   |
     [gate][gate][gate][gate][gate][gate][gate]        polysilicon or metal gates
     ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~   doped silicon (source/drain)
     ==============================================   silicon substrate (the wafer)
```

The transistors sit at the bottom in the silicon itself. Above them are
layers of metal wiring separated by insulator, connected vertically by vias.
A modern chip has 10 to 18 metal layers. The bottom layers are thin and
dense (for connecting neighbouring gates); the top layers are thick and
sparse (for distributing power and clock across the whole die).

Chips are made on wafers: round discs of ultra-pure silicon, today 300 mm
across. Hundreds of identical copies of the chip are printed on one wafer,
then the wafer is cut ("diced"), and each good die is placed in a package
with metal pins or solder balls so it can be soldered onto a printed circuit
board (PCB).

A few numbers to calibrate your intuition:

| Chip | Transistors | Die area | Process node |
|---|---|---|---|
| Intel 4004 (1971) | 2,300 | 12 mm² | 10 micrometre |
| ARM Cortex-M0 core alone | ~12,000 | ~0.01 mm² at 40 nm | 40 nm |
| Raspberry Pi RP2040 | ~ tens of millions | ~2 mm² | 40 nm |
| Apple M-series (2020s) | 16 to 130 billion | 120 to 800 mm² | 5 nm to 3 nm |
| NVIDIA data-centre GPU | 80 to 200 billion | ~800 mm² (reticle limit) | 4 nm to 3 nm |

The "process node" (28 nm, 7 nm, 3 nm and so on) is a marketing name for a
generation of manufacturing technology. Since roughly 2010 the number no
longer corresponds to any physical dimension on the chip. Treat it as a
version number: smaller means newer, denser and more expensive.

---

## 2. The categories of chips

The industry is usually divided by what the chip does. Each category has
its own design methods, tools, companies and career tracks.

### 2.1 Logic chips (digital)

These process information. This curriculum is about designing these.

- **CPU (Central Processing Unit).** Executes a stream of instructions. Intel
  Core, AMD Ryzen, Apple M-series, Qualcomm Snapdragon's CPU cores, and the
  RISC-V core you will build in lesson 08.
- **GPU (Graphics Processing Unit).** Thousands of small arithmetic units
  running the same program on different data. Originally for graphics, now
  the workhorse of machine learning. NVIDIA, AMD, Intel, Apple, ARM Mali.
- **SoC (System on Chip).** One die containing CPUs, GPU, memory
  controllers, video codecs, radios' digital parts, and dozens of
  peripherals (UART, SPI, I2C, USB). Every phone chip is an SoC. Most modern
  chips are SoCs; a "CPU" sold today is an SoC in practice.
- **ASIC (Application-Specific Integrated Circuit).** A chip designed for one
  job: a Bitcoin miner, a network switch, a Google TPU, a car's radar
  processor. "ASIC design" is also the name of the general skill of turning
  logic into a manufactured chip, which is what lessons 11 and 12 teach.
- **FPGA (Field-Programmable Gate Array).** A chip full of small
  configurable logic blocks and programmable wiring. You load a
  configuration and it behaves like whatever circuit you described. Xilinx
  (now AMD), Intel (Altera), Lattice, Microchip. FPGAs are how you test a
  design on real hardware without paying for a fab run, and are a product in
  their own right (telecom, aerospace, prototyping).
- **Microcontrollers (MCU).** Small SoCs with a CPU, flash, RAM and
  peripherals on one die, costing from a few rupees to a few hundred. STM32,
  ESP32, the C-DAC VEGA line. Billions ship every year.
- **AI accelerators / NPUs.** Arrays of multiply-accumulate units for
  neural networks. Google TPU, Tesla Dojo, and NPU blocks inside every
  phone SoC.

### 2.2 Memory chips

These store information. Designed by a small number of very large
companies with their own fabs, because memory is a commodity business where
manufacturing cost per bit is everything.

- **DRAM (Dynamic Random Access Memory).** Each bit is one transistor and
  one capacitor. The capacitor leaks, so the chip must "refresh" every few
  milliseconds. This is your computer's main memory. Samsung, SK hynix,
  Micron make almost all of it. HBM (High Bandwidth Memory) is stacked DRAM
  for GPUs.
- **NAND flash.** Non-volatile: keeps data with the power off. Bits are
  stored as charge trapped in a floating gate. SSDs, phone storage, USB
  sticks. Samsung, Kioxia, Micron, SK hynix, Western Digital, YMTC.
- **SRAM (Static RAM).** Six transistors per bit, no refresh, very fast,
  large area. This is not sold as a separate chip any more; it is the cache
  and register memory inside every logic chip. As a logic designer you will
  instantiate SRAM blocks from the foundry's "memory compiler".
- **NOR flash, EEPROM, MRAM, ReRAM.** Smaller niches: boot code storage,
  configuration, and emerging memories.

### 2.3 Analog, RF and power chips

These deal with continuous signals from the real world.

- **Analog.** Amplifiers, voltage references, comparators, analog-to-digital
  converters (ADC) and digital-to-analog converters (DAC). Every sensor
  reading and every audio signal passes through analog.
- **RF (Radio Frequency).** Transmitters and receivers for Wi-Fi, 4G/5G,
  Bluetooth, GPS. Qualcomm, Broadcom, Skyworks, Qorvo. Signalchip and
  Saankhya in India.
- **Power management (PMIC).** Regulators that convert battery voltage to
  the dozen different voltages a phone needs. Texas Instruments, Analog
  Devices, Infineon.
- **Mixed-signal.** Chips with both analog and digital halves on one die,
  which is most real chips. Even a pure CPU has analog phase-locked loops
  (PLLs) to generate its clock and analog I/O drivers.

Analog design is a different discipline from digital design. It is done at
the transistor level, by hand, in a schematic editor, with SPICE
simulation, and it does not scale with process nodes the way digital does.
Analog designers are scarce and well paid. This curriculum touches analog
only where a digital designer must understand it (I/O, clocks, timing).

### 2.4 MEMS and sensors

Micro-Electro-Mechanical Systems: chips with actual moving parts etched
into silicon. Accelerometers, gyroscopes, microphones, pressure sensors,
the mirror arrays in projectors. Bosch, STMicroelectronics, TDK InvenSense.
Image sensors (Sony, Samsung, OmniVision) are a related category: arrays of
photodiodes with a digital readout.

### 2.5 Where the money is

Rough 2025 global semiconductor revenue split (about 650 to 700 billion
US dollars total):

```
   Logic (CPU, GPU, SoC, ASIC, FPGA)   ~ 35 %  ##################
   Memory (DRAM, NAND)                 ~ 25 %  ############
   Analog, RF, power, mixed-signal     ~ 15 %  #######
   Micro (MCU, DSP)                    ~ 10 %  #####
   Discrete, opto, sensors, MEMS       ~ 15 %  #######
```

Logic is the largest segment and the one where a small team with no fab
can compete. That is why this curriculum is about digital logic design.

---

## 3. The lifecycle of a chip

From the first idea to a chip shipping in volume takes 18 months for a
simple derivative and 3 to 5 years for a new architecture. Here is every
stage, in order. Later documents cover each in depth; this is the map.

```
  Product     Architecture   RTL        Verification   Synthesis   Physical    Signoff   Tapeout
  spec    ->  and micro-  -> design  -> (in parallel -> and STA -> design   -> and     -> (send
              architecture             with RTL)                  (P&R)       DRC/LVS    GDS)
                                                                                           |
                                                                                           v
  Volume  <-  Product    <-  Bring-up  <-  Package   <-  Wafer     <-  Mask   <-  Fab receives
  ship        qualification  and test      and test      fab           making     GDS
```

### 3.1 Product specification

Marketing and engineering agree on what the chip must do: features,
performance targets, power budget, cost target, package, schedule. A
phone SoC spec might say "8 CPU cores at 3.2 GHz, 5G modem, 4K60 video
decode, under 5 W sustained, 3 nm, sample silicon in Q3." This document
drives everything.

### 3.2 Architecture and micro-architecture

Architects decide how to meet the spec: how many cores, what cache sizes,
which bus fabric, how many memory channels, which accelerators. They build
performance models (usually in C++ or Python) and run workloads through
them to make trade-offs before a single line of hardware is written. The
result is a micro-architecture specification: block diagrams, interfaces
between blocks, pipeline depths, register maps.

### 3.3 RTL design

Register Transfer Level (RTL) design is writing the hardware in a hardware
description language (HDL), which is Verilog, SystemVerilog or VHDL. An RTL
designer takes one block of the micro-architecture spec (a cache
controller, a DMA engine, a UART) and writes it as registers and the logic
between them. This is what lessons 01 to 09 teach you.

### 3.4 Verification

Design Verification (DV) engineers build testbenches that prove the RTL
does what the spec says, in simulation, before any silicon exists. This is
the single largest engineering effort in a chip project: typically 60 to
70 percent of the engineering hours. A bug found here costs an afternoon; a
bug found in silicon costs a mask respin (millions of dollars and three
months). Lesson 10 and the 04-verification documents cover this.

### 3.5 Synthesis and static timing analysis

Logic synthesis converts RTL into a netlist: a list of standard cells (NAND,
NOR, flip-flop, and a few hundred others from the foundry's cell library)
and the wires between them. Static Timing Analysis (STA) checks that every
path through the logic is fast enough for the target clock, without
simulating anything. See `../05-physical-design/02-synthesis.md` and
`../05-physical-design/03-static-timing-analysis.md`.

### 3.6 Physical design

Also called place and route (P&R) or "back end". The netlist is turned into
actual geometry: a floorplan decides where each big block goes; placement
positions each of the millions of cells; clock tree synthesis builds a
balanced tree to deliver the clock everywhere at the same instant; routing
draws every wire on the metal layers. The output is a GDSII file (GDS), the
industry's layout format. Lesson 11 does this with OpenLane.

### 3.7 Signoff

A battery of checks that the layout is manufacturable and correct:

- **DRC (Design Rule Check):** every shape obeys the foundry's geometric
  rules (minimum width, spacing, enclosure).
- **LVS (Layout Versus Schematic):** the layout's extracted circuit matches
  the netlist.
- **STA with parasitics:** timing re-checked with the real wire resistance
  and capacitance extracted from the layout, at every process corner,
  voltage and temperature.
- **Power, IR drop, electromigration, antenna, ERC.**

### 3.8 Tapeout

The moment the final GDS file is sent to the foundry. The name comes from
the era when the data went on magnetic tape. It is the point of no return;
teams celebrate it and then immediately start worrying.

### 3.9 Mask making

The foundry (or a mask shop) converts each layer of the GDS into a
photomask: a quartz plate with the pattern in chrome. A 3 nm chip needs
around 80 to 100 masks, some made with extreme ultraviolet (EUV) technology.
The mask set is the biggest single fixed cost of a chip (see section 6).

### 3.10 Wafer fabrication

The fab runs each wafer through hundreds to over a thousand process steps
(deposition, photolithography, etch, ion implantation, chemical-mechanical
polishing) over 2 to 4 months. Then wafer-level tests identify the good dice.

### 3.11 Packaging and test

Good dice are cut out and packaged (wire-bond, flip-chip, or advanced 2.5D
and 3D packaging with multiple dice). Each packaged part goes through
automated test equipment (ATE) that runs the test patterns the Design for
Test (DFT) engineers inserted. This stage is called OSAT (Outsourced
Semiconductor Assembly and Test) when done by a third party, and ATMP
(Assembly, Testing, Marking and Packaging) in Indian government documents.

### 3.12 Bring-up and product qualification

The first packaged samples arrive at the design house. Engineers put them
on a board, apply power, and hope. Firmware is brought up, every feature
is exercised, performance and power are measured against the spec. Parts
are stressed at temperature and voltage extremes to prove they will last
10 years. If a bug is found, it is either worked around in software, fixed
in a metal-only respin (only rewiring the upper layers, cheaper), or fixed
in a full respin.

### 3.13 Volume production

The chip goes into mass production. Yield (the fraction of dice that
work) is improved over months. Product engineers watch the test data
from every lot. Eventually the chip is replaced by its successor.

---

## 4. Job roles in the industry

Each role below has a description of a typical day and the skills needed.
The roles are listed roughly in lifecycle order. A large SoC team might
have 300 to 1000 people spread across them; a startup might have 10 people
each doing three of these.

### 4.1 Chip architect / micro-architect

**Daily:** Reads workload data, writes and runs performance models, argues
in meetings about trade-offs (a bigger cache versus another core), writes
specification documents, reviews RTL designers' proposals against the spec,
answers hundreds of questions from designers and verification engineers.

**Skills:** Deep computer architecture (caches, coherence, pipelines,
memory systems, interconnects), C++ or Python for modelling, statistics,
strong writing. Usually 10 or more years of RTL experience first. This is
the role most students dream of and it is reached by first being an
excellent designer.

### 4.2 RTL design engineer (logic designer)

**Daily:** Writes Verilog/SystemVerilog for an assigned block. Draws block
diagrams and timing diagrams before coding. Runs lint, runs a quick
synthesis to check area and timing, fixes timing paths that are too long,
debugs failures that the verification team reports (staring at waveforms),
writes the block's micro-architecture document, reviews colleagues' code.

**Skills:** Digital logic, Verilog/SystemVerilog, understanding of
synthesis and timing (what makes a path slow), scripting (Python, Tcl,
Makefiles), reading waveforms, reading and writing specs. Optional but
valuable: computer architecture, a specific domain (video, networking,
DSP, security).

This is the role this curriculum trains you for first.

### 4.3 Design verification (DV) engineer

**Daily:** Writes a verification plan listing every feature to test. Builds
a testbench, usually in SystemVerilog with the UVM (Universal Verification
Methodology) library, or in Python with cocotb. Writes constrained-random
tests, reference models, scoreboards, assertions and coverage. Runs
thousands of regression tests every night. Debugs failures and files bugs
against the RTL. Tracks coverage to know when testing is done.

**Skills:** Everything an RTL designer knows plus object-oriented
programming, SystemVerilog classes and constraints, UVM, Python, scripting,
and a suspicious mind. There are more DV jobs than design jobs (the ratio is
about 2:1 in a typical team) and they are often the easiest entry point.

### 4.4 Physical design (PD) engineer

**Daily:** Runs the place-and-route flow (Synopsys Fusion Compiler /
IC Compiler II, Cadence Innovus) on a block. Writes Tcl scripts. Creates the
floorplan. Fixes timing violations by adjusting placement, buffering,
cell sizing. Fixes congestion (too many wires in one area). Runs DRC and
fixes violations. Manages power grid and clock tree. Waits for tools to
finish (runs take hours to days) and does three blocks in parallel.

**Skills:** STA in depth, CMOS basics, Tcl scripting, understanding of the
PDK (Process Design Kit) and the design rules, patience. Lesson 11 gives
you the open-source version of this job.

### 4.5 STA / timing engineer

**Daily:** Owns the timing constraints (SDC files) for the chip. Runs
PrimeTime or Tempus across all corners. Reviews violations, decides whether
each is real, and hands fixes to RTL or PD. Manages clock definitions,
false paths, multicycle paths, I/O timing. On a large SoC this is a
full-time specialty.

**Skills:** Deep understanding of setup, hold, clock skew, jitter, on-chip
variation, derating, and the SDC language. Very detail-oriented.

### 4.6 DFT (Design for Test) engineer

**Daily:** Inserts scan chains (turning all the flip-flops into a giant
shift register so the tester can load and read any state), builds memory
BIST (Built-In Self-Test), boundary scan (JTAG), and generates test
patterns with ATPG (Automatic Test Pattern Generation) tools. Works with
the product/test engineers to get the pattern set running on the ATE.
Targets test coverage above 99 percent.

**Skills:** Digital logic, scan architecture, Tessent/DFT Compiler/Modus
tools, fault models, a bit of test economics (every second on the tester
costs money).

### 4.7 Analog / mixed-signal designer

**Daily:** Designs circuits at the transistor level in a schematic editor
(Cadence Virtuoso). Runs SPICE simulations across process corners and
temperature. Designs PLLs, ADCs, LDOs, SerDes, I/O pads. Works closely with
a layout engineer. Analyses measured silicon.

**Skills:** Analog circuit theory (small-signal models, feedback, noise),
device physics, SPICE, and years of apprenticeship. A master's degree is
the usual entry qualification. Rare and valuable.

### 4.8 Layout engineer (analog / custom layout)

**Daily:** Draws the polygons for analog circuits and custom digital cells
by hand in Virtuoso Layout, following matching rules, symmetry, and the
DRC rules. Runs DRC and LVS. This is skilled craft work; a good layout
engineer makes or breaks an analog block.

**Skills:** Design rules, device matching techniques, parasitic awareness,
tool proficiency. Often a diploma or bachelor's degree; the skill is
learned on the job.

### 4.9 CAD / EDA / methodology engineer

**Daily:** Builds and maintains the flows the design teams run: the
synthesis scripts, the regression infrastructure, the version control and
release process, the compute farm and license management. Writes Python
and Tcl. Evaluates new tools. At an EDA company (Synopsys, Cadence,
Siemens) this becomes "R&D engineer": writing the algorithms inside the
tools in C++.

**Skills:** Software engineering (Python, Tcl, C++), Linux, the tools
themselves, algorithms (graph algorithms, SAT solvers for the EDA R&D
side).

### 4.10 Process / device engineer

**Daily:** Works in the fab. Owns one process module (lithography, etch,
implant). Tunes recipes, monitors yield and defect data, runs experiments
on test wafers. Device engineers characterise transistors and build the
SPICE models the designers use.

**Skills:** Materials science, physics, chemistry, statistics. Master's or
PhD in electrical engineering, physics or chemical engineering. In India
this role is new: it did not exist at scale before the Tata and Micron
plants.

### 4.11 Product engineer / test engineer

**Daily:** Owns the chip from first silicon through production. Develops
the test program on the ATE (Advantest, Teradyne), characterises the chip
across voltage and temperature, sets the test limits, analyses yield loss,
qualifies the part for the customer, and chases down field failures.

**Skills:** Digital and analog basics, statistics, ATE programming, lab
skills (oscilloscopes, thermal chambers), problem solving under production
pressure.

### 4.12 Firmware / embedded software engineer

**Daily:** Writes the boot ROM, drivers, and low-level software for the
chip. Works with hardware designers before tapeout to define the register
map, and after tapeout to bring up silicon. Writes the software the
verification team uses in "co-simulation" tests.

**Skills:** C, assembly, computer architecture, reading hardware specs,
debugging with JTAG. Bridges the hardware and software worlds and is often
the person who finds the hardware bugs.

### 4.13 Other roles worth knowing

- **FPGA engineer:** RTL design targeted at FPGAs, with a different set of
  constraints and tools (Vivado, Quartus). Many Indian jobs are here.
- **Emulation engineer:** runs the whole SoC on a giant FPGA box or an
  emulator (Palladium, Zebu) to boot an operating system before tapeout.
- **Package engineer, signal integrity engineer, board designer.**
- **IP engineer:** designs reusable blocks (a PCIe controller, a DDR PHY)
  sold to many chip companies. ARM, Synopsys, Cadence, Rambus, Arteris.
- **Applications engineer / field engineer:** the technical interface
  between a chip or tool company and its customers.

### 4.14 The ratio and the entry points

In a typical digital SoC team:

```
   Verification   ####################   ~35 %
   RTL design     ###########            ~20 %
   Physical/STA   ###########            ~20 %
   DFT            ###                    ~ 5 %
   Analog/layout  #####                  ~10 %
   CAD/firmware   #####                  ~10 %
```

For a self-taught person, the realistic entry points are DV, RTL design
and physical design, roughly in that order of ease. All three are
covered by this curriculum. Analog is very hard to enter without a
degree programme, and process engineering requires a fab.

---

## 5. The business models: fabless, foundry, IDM

### 5.1 IDM (Integrated Device Manufacturer)

A company that designs and manufactures its own chips: Intel (mostly),
Samsung, Micron, SK hynix, Texas Instruments, STMicroelectronics,
Infineon. This was the only model until the late 1980s. It requires
owning fabs, which today cost 20 to 30 billion US dollars each for a
leading-edge plant.

### 5.2 Foundry

A company that manufactures chips designed by others and sells no chips of
its own. TSMC (Taiwan Semiconductor Manufacturing Company, founded 1987)
invented this model. Others: Samsung Foundry, GlobalFoundries, UMC, SMIC
(China), Intel Foundry (since 2021), Tower, and in India, Tata Electronics
(from around 2026 to 2027) and the government's SCL (Semi-Conductor
Laboratory, Chandigarh, 180 nm).

The foundry gives its customers a PDK (Process Design Kit): the design
rules, the SPICE models, the standard cell libraries, the memory compilers
and the I/O cells. Everything a designer needs to target that process
without knowing how it is manufactured.

### 5.3 Fabless

A company that designs chips and sends them to a foundry. NVIDIA, AMD,
Qualcomm, Broadcom, MediaTek, Apple (for its own products), and thousands
of smaller companies. This model is why a startup of 20 people can ship a
chip: the 20 billion dollar fab is somebody else's problem, rented per
wafer.

Almost all Indian chip companies are fabless. This is the model this
curriculum prepares you for.

### 5.4 The supply chain around them

```
   EDA tools (Synopsys, Cadence, Siemens)   IP vendors (ARM, Synopsys, Cadence, Rambus, SiFive)
                 \                                   /
                  v                                 v
              Fabless design company  ---GDS--->  Foundry (TSMC, Samsung, Tata)
                      ^                                |
                      |                                v  wafers
                 Equipment makers                OSAT / ATMP (ASE, Amkor, Micron Sanand,
                 (ASML, Applied Materials,         Tata Assam, CG-Renesas, Kaynes)
                  Lam, Tokyo Electron, KLA)             |
                                                        v  packaged, tested chips
                                                  System company (phone, car, server maker)
```

Each box is a separate industry with its own giants. ASML (Netherlands) is
the only company on earth that makes EUV lithography machines, at about
200 to 400 million US dollars each.

---

## 6. The EDA industry and why the tools cost millions

EDA (Electronic Design Automation) is the software used to design chips.
Three companies dominate:

| Company | Headquarters | Key products |
|---|---|---|
| Synopsys | California | Design Compiler and Fusion Compiler (synthesis and P&R), VCS (simulation), PrimeTime (STA), Formality, IC Validator, also the largest IP vendor after ARM. Acquired Ansys in 2025. |
| Cadence | California | Genus (synthesis), Innovus (P&R), Xcelium (simulation), Tempus (STA), Virtuoso (analog), Palladium (emulation), Pegasus (physical verification). |
| Siemens EDA (formerly Mentor Graphics) | Oregon / Germany | Calibre (physical verification, the industry standard for DRC/LVS), Questa (simulation), Tessent (DFT), Veloce (emulation). |

Together they hold about 75 percent of a roughly 20 billion dollar market.

**Why so expensive?** A single seat of a leading P&R tool costs on the
order of 200,000 to 1,000,000 US dollars per year. Reasons:

1. The customers are few and rich. A chip company spending 100 million on
   a project will pay 10 million for tools that reduce risk.
2. The algorithms are extraordinarily hard: placing 100 million cells and
   routing a billion wires, meeting timing at every corner, obeying
   thousands of design rules. Each tool has decades of R&D behind it.
3. The tools must be certified by the foundries for each new process,
   which requires a close partnership only large EDA companies can afford.
4. Switching costs: a company's whole flow is scripts around one vendor's
   tools.

**Open source alternatives.** Since about 2018 there has been a real
open-source flow: Yosys (synthesis), OpenROAD (P&R), OpenSTA (timing),
Magic and KLayout (layout and DRC), Netgen (LVS), Icarus Verilog and
Verilator (simulation), cocotb (verification). OpenLane wraps these into a
complete RTL-to-GDS flow. These are not as capable as the commercial tools
at 3 nm, but they are entirely sufficient for 130 nm and 180 nm chips, for
learning, and for real products at older nodes. Google's sponsorship of the
open SKY130 PDK (SkyWater 130 nm) in 2020 was what made a fully open flow
possible, and it is why you can tape out a chip as an individual. This
curriculum uses only open-source tools; the skills transfer directly to the
commercial ones, which do the same things with different commands.

---

## 7. The economics of a chip

### 7.1 Mask costs by node

The mask set is the largest fixed cost. Approximate 2025 figures:

| Node | Mask set cost (USD) | Typical use |
|---|---|---|
| 180 nm | 50,000 to 150,000 | MCUs, analog, power, SCL Chandigarh, first Shakti chips |
| 130 nm (SKY130, IHP SG13G2) | 100,000 to 250,000 | Tiny Tapeout shuttles, academic chips, mixed-signal |
| 65 nm | 500,000 to 1,000,000 | Mid-range MCUs, RF, image sensors |
| 28 nm | 1,500,000 to 3,000,000 | Mindgrove's Secure IoT SoC, Tata Dholera's most advanced node, IoT, automotive |
| 16 / 12 nm | 5,000,000 to 8,000,000 | Mid-range phone SoCs, networking |
| 7 nm | 10,000,000 to 15,000,000 | High-end phone SoCs, GPUs from 2018 to 2022 |
| 5 nm | 20,000,000 to 30,000,000 | Current phone SoCs, CPUs |
| 3 nm | 30,000,000 to 50,000,000 | Apple, NVIDIA, AMD flagships |

### 7.2 NRE (Non-Recurring Engineering)

The total one-time cost of a chip project: salaries, EDA licenses, IP
licences (an ARM core, a DDR controller, a PCIe PHY), masks, prototype
wafers, test development, packaging design. Rough all-in NRE:

| Chip | NRE (USD) |
|---|---|
| Tiny Tapeout tile (you, alone) | 150 to 600 |
| Small 130 nm SoC via a multi-project wafer (MPW) | 10,000 to 50,000 |
| 28 nm IoT SoC by a startup (Mindgrove class) | 10 to 30 million |
| 7 nm networking ASIC | 100 to 200 million |
| 3 nm flagship SoC | 500 million to over 1 billion |

### 7.3 MPW shuttles: how small players afford it

A Multi-Project Wafer (MPW, or "shuttle") puts dozens of different
customers' small designs on one mask set and one wafer run, splitting the
cost. Europractice, MOSIS, TSMC's CyberShuttle, and for individuals, Tiny
Tapeout (which packs hundreds of tiny designs on one die). The Indian C2S
programme provides shuttle access to students through SCL at 180 nm and
through partners at other nodes. Lesson 12 uses Tiny Tapeout. The price of a
Tiny Tapeout tile is a few hundred US dollars because the mask cost is
shared among hundreds of participants.

### 7.4 Volume

The per-unit cost is:

```
   unit cost = (NRE / volume) + wafer cost per die + package + test
```

A 28 nm wafer costs about 3,000 to 4,000 US dollars and yields perhaps
1,500 dice of 30 mm² each (before yield loss). So the silicon of a small
IoT chip costs about 3 dollars. At 100,000 units, 20 million of NRE adds 200
dollars each: unviable. At 10 million units, it adds 2 dollars: viable.
This is why chips are a volume business, why the phone SoC market has three
serious players, and why startups pick niches where a modest volume can
support a modest NRE.

### 7.5 Where the design effort goes (cost of a bug)

```
   Bug found in:          Cost to fix
   RTL review             minutes
   Simulation             hours
   FPGA prototype         days
   Post-silicon           a metal respin: ~1/4 of mask cost + 6 to 10 weeks
   Customer's product     a full respin + recall: potentially the company
```

This table explains why verification engineers outnumber designers.

---

## 8. Moore's law and its slowing

Gordon Moore observed in 1965 (and revised in 1975) that the number of
transistors on a chip that was economical to make doubled roughly every
two years. For fifty years this held, driven by shrinking the transistor.
Alongside it, Dennard scaling (1974) said that as transistors shrank, they
also got faster and used proportionally less power, so power density stayed
constant. That let clock speeds rise from 1 MHz to 3 GHz.

What changed:

- **Dennard scaling ended around 2005.** Leakage current stopped
  shrinking. Clock speeds froze at 3 to 5 GHz. The industry moved to
  multi-core: more transistors, not faster ones.
- **Cost per transistor stopped falling around 28 nm to 20 nm (2012 to
  2014).** Newer nodes have more transistors per mm² but each mm² costs so
  much more that the price per transistor is flat or rising. This is why
  28 nm is still one of the most-used nodes in the world and why Tata chose
  it for Dholera.
- **Lithography got exotic.** Below about 20 nm, the 193 nm light used for
  patterning could not resolve features, so multiple patterning (several
  masks per layer) was needed, until EUV (13.5 nm light) arrived in volume
  in 2019. EUV machines cost hundreds of millions each.
- **The transistor changed shape.** Planar transistors to FinFETs (2011,
  Intel 22 nm) to gate-all-around nanosheets (2022 to 2025, Samsung 3 nm,
  TSMC 2 nm, Intel 18A). Backside power delivery is next.
- **The node number became marketing.** A "3 nm" transistor has no
  3 nm dimension. TSMC N3 has a gate pitch around 45 nm and a metal pitch
  around 23 nm.

Where growth comes from now:

1. **Architecture.** Specialised accelerators (GPUs, TPUs, NPUs, video
   codecs) instead of general-purpose cores. This is why architecture and
   RTL skills are in demand: more design work per chip.
2. **Chiplets and advanced packaging.** Splitting a big chip into several
   small dice on a shared substrate (AMD's CPUs, Intel's Foveros, TSMC's
   CoWoS for NVIDIA GPUs). Yield improves, and each die can use the node
   that suits it.
3. **3D stacking.** HBM memory stacks 8 to 16 DRAM dice; logic-on-logic
   stacking is coming.
4. **Better design tools,** including machine learning in EDA.

The practical consequence for a learner: the interesting work has moved up
the stack, from "make the transistor smaller" (a fab problem) to "design a
better architecture and verify it" (a design problem). That is good news
for someone with a laptop and no fab.

---

## 9. The geopolitical picture

Chips are now treated by governments the way oil was in the twentieth
century. The key facts:

### 9.1 Concentration

- **TSMC** makes about 60 percent of all foundry output and over 90 percent
  of the most advanced logic chips (5 nm and below). Almost all of that is
  in Taiwan. Apple, NVIDIA, AMD, Qualcomm and MediaTek all depend on it.
- **Samsung** (South Korea) is the only other company at the leading edge
  of logic, and with SK hynix makes most of the world's memory.
- **Intel** (USA) fell behind TSMC around 2018 to 2020 and is trying to
  recover as a foundry with its 18A process, with heavy US government
  support (CHIPS Act, 2022, about 52 billion US dollars of subsidies) and
  in 2025 a direct US government equity stake.
- **ASML** (Netherlands) is the sole source of EUV machines.
- **Japan** dominates photoresist, wafers and many equipment segments, and
  is funding Rapidus to build a 2 nm fab by 2027.
- **China** is the largest chip consumer, and SMIC is its leading foundry.
  SMIC produced 7 nm class chips in 2023 (for Huawei) without EUV, using
  multiple patterning, at lower yield and higher cost.

### 9.2 Export controls

Starting in October 2022, and tightened in 2023 and 2024, the United
States restricted exports to China of advanced chips (especially AI GPUs),
of the equipment needed to make chips below about 14 to 16 nm, and of EDA
software for advanced nodes. The Netherlands and Japan aligned their
equipment export rules. China responded with its own controls on gallium,
germanium and rare earths, and with enormous domestic investment (the
"Big Fund", now in its third phase, over 40 billion US dollars).

For an Indian engineer the practical effects are: the tools and PDKs you
use commercially require export licences and compliance training; India is
seen by the US and its allies as a "trusted" location and is a beneficiary
of the effort to diversify away from Taiwan and China; and the global
shortage of engineers this diversification creates is pulling work to
India.

### 9.3 Fabs being built everywhere

Since 2021: TSMC in Arizona, Japan (Kumamoto) and Germany (Dresden);
Samsung in Texas; Intel in Ohio, Arizona and Germany (delayed); Micron in
New York, Idaho, Japan and India; Rapidus in Japan; and Tata in India. The
motive is resilience, not economics; most of these fabs will be more
expensive to run than their Taiwanese equivalents.

---

## 10. Where India fits

### 10.1 What India already has: design

India's real strength is design talent. The commonly cited figure is that
about 20 percent of the world's chip design engineers are in India, on the
order of 50,000 to 125,000 people depending on who is counted. Almost every
major chip company has a large design centre here:

- **Bengaluru:** Intel, Texas Instruments (India's first design centre,
  1985), Qualcomm, NVIDIA, AMD, Broadcom, Samsung, MediaTek, ARM, Synopsys,
  Cadence, Siemens EDA, Micron, Western Digital, Marvell, Analog Devices.
- **Hyderabad:** Qualcomm (its largest site outside the USA), AMD (its
  largest design centre globally), Micron, NVIDIA, Intel, Microsoft (custom
  silicon), Google.
- **Noida and Greater Noida:** STMicroelectronics, Samsung, Cadence,
  Synopsys, Renesas.
- **Chennai, Pune, Ahmedabad, Kolkata, Thiruvananthapuram:** smaller
  centres and most of the startups.

The work done here spans the entire design flow: architecture, RTL, DV,
PD, DFT, analog, and CAD. For years the criticism was that India did
"services" (executing pieces of a design owned elsewhere) rather than
"products" (owning the chip). That is changing but is still mostly true.
Indian engineering services companies that do chip work for others:
Tata Elxsi, HCLTech, Wipro, L&T Technology Services, Cyient, MosChip,
Tessolve, Sasken, eInfochips (Arrow), Sankalp Semiconductor (now HCL),
Mirafra, SmartSoC.

### 10.2 What India is building: the India Semiconductor Mission

The India Semiconductor Mission (ISM) was launched in December 2021 under
the Ministry of Electronics and Information Technology (MeitY) with an
outlay of 76,000 crore rupees (about 9 to 10 billion US dollars). It pays
50 percent of the project cost of fabs, display fabs and packaging plants,
with states adding roughly another 20 percent. A second phase (often called
ISM 2.0) with a larger outlay was under discussion in 2025 and 2026. The
approved projects, as of this writing:

| Project | Location | Type | Notes |
|---|---|---|---|
| Tata Electronics with PSMC (Taiwan) | Dholera, Gujarat | Wafer fab | About 91,000 crore rupees. 28 nm to 110 nm, 50,000 wafers per month at full scale. Construction started March 2024. First wafers targeted for late 2026 to 2027. This is India's first commercial fab. |
| Micron | Sanand, Gujarat | ATMP (memory assembly and test) | About 2.75 billion US dollars. First phase operational from 2025. Packages DRAM and NAND made elsewhere. |
| Tata Semiconductor Assembly and Test (TSAT) | Jagiroad (Morigaon), Assam | OSAT | About 27,000 crore rupees, targeting 48 million chips per day at full capacity. |
| CG Power with Renesas and Stars Microelectronics | Sanand, Gujarat | OSAT | About 7,600 crore rupees. |
| Kaynes Semicon | Sanand, Gujarat | OSAT | About 3,300 crore rupees. First Indian-packaged chips announced in 2025. |
| HCL with Foxconn | Jewar (near Noida), Uttar Pradesh | OSAT for display driver chips | Approved May 2025. |
| SCL Chandigarh modernisation | Mohali, Punjab | Government 180 nm fab | Existing since 1983, being upgraded. The fab where Shakti, Vega and ISRO's chips were made. |

Several further OSAT and compound-semiconductor (silicon carbide, gallium
nitride) projects were approved in 2025 and 2026. What India does not yet
have is a fab below 28 nm, and none is planned for this decade; 28 nm is a
sound commercial choice (see section 8) but it means advanced-node chips
designed in India will continue to be manufactured in Taiwan or Korea.

### 10.3 Schemes for designers and students

- **DLI (Design Linked Incentive) scheme.** Part of ISM, run by C-DAC as
  the nodal agency. Gives Indian startups and MSMEs up to 50 percent of
  eligible design expenditure (capped at 15 crore rupees per product) plus
  a "deployment-linked" incentive of 4 to 6 percent of net sales for five
  years (capped at 30 crore rupees). It also provides access to EDA tools
  and IP at subsidised rates through the ChipIN centre at C-DAC. Dozens of
  startups have been approved, including several in the list below.
- **Chips to Startup (C2S).** A MeitY programme to train 85,000 engineers
  in VLSI and embedded design over five years at over 100 academic
  institutions, with access to EDA tools and to shuttle tapeouts (at SCL
  180 nm and at foundries via partners). If you are enrolled anywhere, or
  can get attached to a participating institution, this is your path to
  professional tools and a real tapeout at no cost.
- **ChipIN Centre (C-DAC Bengaluru).** Centralised EDA tool access for
  academia and startups under DLI and C2S.
- **India Semiconductor Research Centre (ISRC)** and various IIT and IISc
  centres of excellence.
- **State policies** in Gujarat, Tamil Nadu, Karnataka, Uttar Pradesh,
  Odisha, and Assam offering additional subsidies and land.

### 10.4 Indian design houses and startups

A partial list of companies that own their own chips, to show what is being
done and where the jobs are:

- **Mindgrove Technologies (Chennai).** Incubated at IIT Madras Pravartak.
  Taped out "Secure IoT", a RISC-V (Shakti-derived) SoC on 28 nm in 2024,
  billed as India's first commercial high-performance SoC. Founded by
  IIT Madras people; a DLI beneficiary.
- **InCore Semiconductors (Chennai).** Also from the Shakti group at
  IIT Madras. Sells RISC-V core IP and a core generator; taped out test
  chips; targets automotive and industrial.
- **Saankhya Labs (Bengaluru).** Software-defined radio and broadcast
  (ATSC 3.0) chips; India's first fabless startup to ship a chip in volume
  (Pruthvi series). Acquired by Tejas Networks (Tata group) in 2022.
- **Signalchip (Bengaluru).** Designed the "Agumbe" series of 4G/5G
  baseband and RF transceiver chips, launched 2019. Some of the only
  Indian-owned RF designs.
- **Netrasemi (Thiruvananthapuram).** Edge AI SoCs (Netra A2000 and R1000
  series) for cameras and IoT; DLI beneficiary; taped out in 2024 to 2025.
- **Morphing Machines (Bengaluru).** Spun out of IISc. "REDEFINE", a
  runtime-reconfigurable many-core architecture for data-centre
  acceleration.
- **Others:** Sankhya (see above), Vervesemi (analog/mixed-signal,
  Noida), Fermionic Design (RF, Bengaluru), Aheesa Digital, Calligo
  Technologies (posit arithmetic, Bengaluru), Cientra, SiMa.ai (US company
  with large Bengaluru team), Ola's Krutrim (announced its own chips),
  L&T Semiconductor Technologies (Tata-scale ambition from L&T, 2023
  onwards), Tata Electronics' own design unit, and the design teams of
  Jio and Tata Communications.

### 10.5 Academic and government processors

- **Shakti (IIT Madras).** India's best-known open-source RISC-V processor
  family, started in 2014 in the RISE group under Prof. Kamakoti Veezhinathan.
  Classes: E (embedded, 3-stage), C (5-stage in-order, Linux-capable),
  I (out-of-order, planned), and others. The first chip "Rimo" was
  fabricated at Intel's 22 nm in 2018; "Moushik" was fabricated at SCL
  Chandigarh at 180 nm in 2020, making it fully made-in-India. Written in
  Bluespec SystemVerilog, a high-level HDL, which is worth knowing when you
  read the source. Mindgrove and InCore are commercial descendants.
- **VEGA (C-DAC Thiruvananthapuram).** A family of RISC-V cores and SoCs
  under the "Microprocessor Development Programme" of MeitY: ET1031
  (32-bit in-order), AS1061 (64-bit), AS2161 (dual-core), and the THEJAS32
  and THEJAS64 SoCs on the ARIES development boards. Chips were fabricated
  at SCL 180 nm. The boards are cheap and available in India, which makes
  them a good target for lesson 08's software.
- **ISRO's processors.** The Vikram 1601 (16-bit, 2009, flying in launch
  vehicles since 2016) and the Vikram 3201, announced in 2025 as the first
  fully indigenous 32-bit microprocessor for space, fabricated at SCL 180 nm
  and qualified for launch vehicle use. Also the Kalpana 3201, a 32-bit
  SPARC V8 (open standard) processor. These prove that the whole chain,
  design to fab to flight, can be done inside India at 180 nm.
- **AJIT (IIT Bombay).** A SPARC V8 processor, fabricated at SCL, used in
  the NavIC receiver programme.
- **IISc, IIT Bombay, IIT Delhi, IIT Kharagpur, IIT Hyderabad** all have
  VLSI groups doing tapeouts, largely through C2S and Europractice.

### 10.6 What "designing advanced chips in India" realistically means in 2026

Be clear-eyed about what exists and what does not.

**True today:**

- Complete chips, including large SoCs at 3 nm and 5 nm, have substantial
  parts of their design and verification done in Indian offices of foreign
  companies. If you join AMD or Qualcomm or NVIDIA in Hyderabad or
  Bengaluru, you will work on leading-edge silicon, on the same tools and
  flows as your colleagues in Austin or San Diego.
- Indian-owned companies have designed and shipped chips at 28 nm
  (Mindgrove, Netrasemi) and at older nodes (Saankhya, Signalchip, ISRO,
  C-DAC). Their manufacturing happens at TSMC, GlobalFoundries, UMC, or
  SCL.
- An individual can design a real chip and have it fabricated for a few
  hundred to a few thousand US dollars via Tiny Tapeout or an MPW shuttle,
  with the open-source SKY130 or IHP 130 nm PDKs, and receive working
  silicon in the post. This was not possible before 2020. Hundreds of
  people, including students in India, have done it.
- Students at C2S institutions can tape out at SCL 180 nm and at
  commercial foundries via the programme, with professional tools.

**Not true yet:**

- India does not manufacture any commercial chip below 180 nm. Tata
  Dholera at 28 nm to 110 nm will be the first, around 2027, if on
  schedule.
- No Indian-owned company has designed a chip at 7 nm or below. The NRE
  (100 million dollars and up) and the customer base do not yet exist.
- The Indian EDA industry is essentially nonexistent as product companies,
  though Synopsys, Cadence and Siemens do large amounts of their R&D here.
- The equipment industry (lithography, etch, deposition) does not exist in
  India in any form.

**What one individual can achieve.** The honest answer, for someone starting
from this document with a laptop and three years of disciplined effort:

| Goal | Achievable? | How |
|---|---|---|
| Understand digital design at a professional level | Yes | This curriculum, lessons 00 to 09 |
| Design and simulate a RISC-V CPU | Yes | Lessons 08 and 09 |
| Run a CPU on an FPGA with real software | Yes | Year 2 of the learning path |
| Tape out a real chip, hold it in your hand | Yes | Tiny Tapeout, lesson 12, a few hundred dollars |
| Tape out a full SoC on a shuttle | Yes, with a group or institution | C2S, Europractice, chipIgnite-style MPW, 10,000 to 50,000 dollars |
| Get hired as an RTL or DV engineer | Yes | Portfolio plus the fundamentals; see `02-learning-path.md` |
| Start a fabless company | Possible, hard | DLI funding, a niche, a team, 5 to 20 crore rupees minimum |
| Design at 5 nm or 3 nm | Only inside a large company | Join one; nobody can do this alone |
| Build a fab | No | Not an individual activity at any scale; needs billions and a government |

The rest of this documentation is about the "Yes" rows. Everything in
them is within reach of a determined self-learner in India in 2026, and
the industry's demand for people who can do them exceeds supply.

---

## 11. Pitfalls in thinking about the field

- **Confusing "node" with "difficulty".** A 180 nm chip is not a toy. ISRO
  flies rockets on them. Advanced nodes make chips cheaper per transistor
  and faster, not smarter. The design skills are the same.
- **Thinking design is only about CPUs.** Most chip designers never touch a
  CPU. They build memory controllers, video pipelines, network switches,
  modem digital front ends, and the thousand peripherals in an SoC. CPUs
  are the best teaching vehicle because they exercise every concept; they
  are not most of the jobs.
- **Ignoring verification.** Many beginners want to design and treat
  testing as a chore. Verification is where most jobs are and where most of
  the intellectual difficulty lies. Take lesson 10 seriously.
- **Believing fabs are the "real" industry and design is secondary.** By
  revenue and by employment, design is the larger part. TSMC's customers
  (NVIDIA, Apple, AMD, Qualcomm) are worth more than TSMC.
- **Expecting to learn the commercial tools at home.** You cannot; the
  licences cost more than a house. Learn the open-source tools, which do
  the same things. Every company trains new hires on its tools.
- **Waiting for the "right" hardware.** Everything up to lesson 10 runs on
  any laptop. A 3,000 to 8,000 rupee FPGA board covers year 2.

---

## 12. Exercises

**Easy**
1. Name three chips in the device you are reading this on and classify each
   by the categories in section 2.
2. Put these lifecycle stages in order: signoff, RTL design, bring-up,
   architecture, mask making, verification, tapeout, product spec.
3. Which company makes the only EUV lithography machines, and in which
   country is it?

**Medium**
4. A 28 nm chip has a 2 million dollar mask set and 8 million dollars of
   other NRE. Its silicon, package and test cost 4 dollars per unit. Compute
   the per-unit cost at 50,000, 500,000 and 5,000,000 units. At which volume
   would you consider selling it for 8 dollars?
5. Explain, in your own words, why a bug found after tapeout is a hundred
   thousand times more expensive than one found in simulation. Use the
   numbers in section 7.
6. For each of the twelve job roles in section 4, write one sentence about
   which lesson in this curriculum gives the first taste of that role.

**Hard**
7. Research (from any source) the current status of the Tata Dholera fab
   and write a half-page update: node, capacity, first customers, schedule.
   Compare with what this document says and note what changed.
8. Read the Shakti project's overview page and the C-DAC VEGA page. List
   the processor variants each offers, the ISA extensions supported, and
   the fabrication details. Which one would you pick to run a small
   operating system, and why?
9. Argue both sides: "India should subsidise a 7 nm fab" versus "India
   should invest the same money in design startups and OSAT." Use the
   economics of sections 7 and 8.

---

## Where this shows up in a real chip

Every concept in this document is visible in the org chart of any chip
company. Walk into Qualcomm Hyderabad and you will find floors organised
exactly by the roles in section 4, running the lifecycle in section 3, on
the tools in section 6, under the cost pressure in section 7, targeting a
node chosen by the logic in section 8, at a foundry chosen by the politics
in section 9. When you interview, the question "walk me through how a chip
gets made" is asked to see whether you understand where your work fits.
After this document, you do. The next document, `02-learning-path.md`,
turns this map into a three-year plan.
