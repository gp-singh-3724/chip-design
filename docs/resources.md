# Resources: books, courses, projects, communities

**What you will learn**
- Which books to buy, in which edition, and why each one earns its place.
- Which free courses, websites and YouTube channels are worth your hours, with the address of each.
- Which open-source processor projects to read, in what order, and what each one teaches.
- Where to ask questions, where the Indian programmes and institutions are, which specifications to read in full, and which conferences to follow.

**Prerequisites**
- None. Read `00-overview/02-learning-path.md` first so you know which lesson each resource belongs to; this document is the annotated list, not the plan.

**A note on links.** Web addresses change. Every address below was correct
when written; if one fails, search for the name in quotes. Prefer the
official site of a project over mirrors and course-sharing sites.

---

## 1. Books

Listed in the order you will need them. Prices in India for the listed
editions range from about 500 rupees (Indian reprints) to 6,000 rupees
(imports); the Indian editions of Harris, Patterson, Weste and Bhasker
are identical in content and much cheaper. Buy the first two; borrow or
buy the rest as the lesson that needs them arrives.

### 1.1 Core (buy)

**Harris and Harris, *Digital Design and Computer Architecture: RISC-V
Edition*, Morgan Kaufmann, 2021.**
The single most useful book for this curriculum. It starts from
transistors, teaches Boolean algebra, combinational and sequential
design, Verilog and SystemVerilog side by side with VHDL, then builds a
RISC-V single-cycle, multicycle and pipelined processor with complete
HDL. Get the RISC-V edition, not the earlier ARM or MIPS editions: the
instruction encodings, the datapath diagrams and the code all match
lessons 08 and 09. Chapter mapping is in `00-overview/02-learning-path.md`.
The companion site has lecture slides, lab exercises and solutions to
odd-numbered problems.

**Patterson and Hennessy, *Computer Organization and Design: The
Hardware/Software Interface, RISC-V Edition*, 2nd edition, Morgan
Kaufmann, 2020.**
The standard undergraduate architecture text. Deeper and longer than
Harris on the processor, pipelining, hazards, caches and virtual memory.
Buy the 2nd RISC-V edition; the 1st RISC-V edition (2017) has errata and
the MIPS editions have the wrong instruction set. Read chapters 2, 4 and
5 in full during lessons 08, 09 and year 2. The appendices on logic design
and on the RISC-V assembler are useful references.

### 1.2 Reference (buy or borrow when the lesson arrives)

**Bhasker, *A Verilog HDL Primer*, 3rd edition, Star Galaxy, 1999.**
A short, exact description of Verilog-1995 and Verilog-2001 syntax and
semantics. Old, but the language has not changed underneath
SystemVerilog, and its precision about blocking versus non-blocking
assignment, event scheduling and the semantics of `always` is still the
clearest in print. Use it to look things up, not to learn from. The
Indian edition is inexpensive.

**Weste and Harris, *CMOS VLSI Design: A Circuits and Systems
Perspective*, 4th edition, Pearson, 2010.**
The reference for what happens below RTL: transistor behaviour, delay
estimation, power, wires, sequential circuit timing, datapath circuits,
memories, and the design methodology chapters that describe synthesis,
place and route, and test. The 4th edition is the latest; there is no
newer one and it remains current for everything up to FinFETs. Read
chapters 1, 4, 10 and 14 for lesson 11; the rest is year 3 track B.

**Spear and Tumbush, *SystemVerilog for Verification: A Guide to
Learning the Testbench Language Features*, 3rd edition, Springer, 2012.**
The standard introduction to SystemVerilog as a verification language:
data types, classes, randomisation, threads, mailboxes, functional
coverage and a complete testbench. Chapter 1 is worth reading during
lesson 10 regardless of language; the rest is year 3 track A. The 3rd
edition covers SystemVerilog-2009; the language has gained little since
that matters for a beginner.

**Rabaey, Chandrakasan and Nikolic, *Digital Integrated Circuits: A
Design Perspective*, 2nd edition, Pearson, 2003.**
The other classic VLSI text, more circuit-oriented than Weste. Its
chapters on the inverter (5), combinational gates (6), sequential
circuits (7) and timing (10) explain setup, hold, clock skew and
metastability from the transistor up. Optional in year 1, valuable in
year 3 track B. Only the 2nd edition exists; used copies are cheap.

### 1.3 Further reading (year 3 and beyond)

- **Hennessy and Patterson, *Computer Architecture: A Quantitative
  Approach*, 6th edition, 2017.** The graduate architecture book. Chapters
  2 (memory hierarchy) and 3 (instruction-level parallelism) for track C.
- **Smruti Sarangi, *Basic Computer Architecture* and *Advanced Computer
  Architecture*.** Free PDFs from IIT Delhi, with RISC-V examples. The
  companion to the NPTEL course. Address: www.cse.iitd.ac.in/~srsarangi/
  (follow the books link).
- **Shen and Lipasti, *Modern Processor Design: Fundamentals of
  Superscalar Processors*, 2013 reprint.** Out-of-order execution in
  depth. Track C.
- **Sutherland, Davidmann and Flake, *SystemVerilog for Design*, 2nd
  edition, 2006.** The design-side complement to Spear.
- **Cliff Cummings' papers (Sunburst Design).** Free PDFs at
  www.sunburst-design.com/papers/. The papers on non-blocking
  assignments, FSM coding styles, asynchronous FIFOs (two of them),
  clock domain crossing, and reset design are read by every working
  designer. Treat them as required reading for lessons 03, 04 and 07.
- **Bruce Jacob et al., *Memory Systems: Cache, DRAM, Disk*, 2007.** For
  the day you must design a memory controller.
- **Kilts, *Advanced FPGA Design*, 2007.** Practical FPGA timing and
  architecture for year 2.
- **Naveed Sherwani, *Algorithms for VLSI Physical Design Automation*,
  3rd edition, 1999.** What the placement and routing tools actually do.
  Track B, and for anyone interested in EDA as a career.
- **Bushnell and Agrawal, *Essentials of Electronic Testing*, 2000.** The
  DFT and ATPG reference.
- **Chris Miller, *Chip War*, 2022.** Not a technical book: the history
  and geopolitics of the industry from section 9 of
  `00-overview/01-the-field.md`, told well. Read in any spare week.

---

## 2. Free courses

### 2.1 Indian (NPTEL and SWAYAM)

All at nptel.ac.in and swayam.gov.in; the video lectures are also on the
NPTEL YouTube channels. Enrolment is free; the proctored exam for a
certificate costs about 1,000 rupees and is optional.

| Course | Instructor and institute | Lessons |
|---|---|---|
| Digital Circuits | Prof. Santanu Chattopadhyay, IIT Kharagpur | 00 to 04 |
| Hardware Modeling Using Verilog | Prof. Indranil Sengupta, IIT Kharagpur | 01 to 07 |
| Digital System Design | Prof. Neeraj Goel, IIT Ropar | 02 to 07 |
| System Design Through Verilog | Prof. Shaik Rafi Ahamed, IIT Guwahati | 03 to 07 |
| Computer Organization and Architecture | Prof. Indranil Sengupta, IIT Kharagpur | 08 to 09 |
| Computer Architecture | Prof. Smruti Sarangi, IIT Delhi | Year 3 track C |
| VLSI Physical Design | Prof. Indranil Sengupta, IIT Kharagpur | 11, track B |
| CMOS Digital VLSI Design | Prof. Sudeb Dasgupta, IIT Roorkee | Track B |
| Design Verification and Test of Digital VLSI Circuits | Prof. Jatindra Kumar Deka, IIT Guwahati | 10, track A, DFT |
| Digital VLSI Testing | Prof. Santanu Chattopadhyay, IIT Kharagpur | DFT |
| Embedded Systems Design | Prof. Anupam Basu, IIT Kharagpur | Year 2 software |
| Analog Circuits and Analog IC Design | Prof. Nagendra Krishnapura, IIT Madras | If analog calls you |

### 2.2 International

| Course | Address | Lessons |
|---|---|---|
| MIT 6.004 Computation Structures | ocw.mit.edu (search 6.004) and the older 6.004 site at computationstructures.org | 00 to 09 |
| UC Berkeley CS61C Great Ideas in Computer Architecture | cs61c.org (current semester) and the YouTube playlists | 08 |
| UC Berkeley EECS151 Digital Design and Integrated Circuits | inst.eecs.berkeley.edu/~eecs151 | 03 to 11 |
| UC Berkeley CS152 / CS252 Computer Architecture | inst.eecs.berkeley.edu/~cs152 | Track C |
| ETH Zurich Digital Design and Computer Architecture (Onur Mutlu) | safari.ethz.ch/digitaltechnik (lectures on YouTube, "Onur Mutlu Lectures") | 00 to 09 |
| ETH Zurich Computer Architecture (Onur Mutlu, graduate) | safari.ethz.ch/architecture | Track C |
| Building a RISC-V CPU Core (Steve Hoover, Linux Foundation) | edx.org (search LFD111x) | 08 alternative |
| Nand2Tetris | nand2tetris.org and Coursera | If lessons 00 to 03 feel abstract |
| Zero to ASIC Course (Matt Venn) | zerotoasiccourse.com | 11 and 12 (paid; many free videos) |
| Verification Academy (Siemens) | verificationacademy.com | 10, track A (free registration) |
| Cornell ECE 4750 Computer Architecture (Christopher Batten) | www.csl.cornell.edu/courses/ece4750 | Track C; excellent lab handouts |
| Stanford EE282 and CS149 | Public course sites | Track C |
| VLSI System Design (VSD) workshops | vlsisystemdesign.com | 11 (paid, popular in India; SKY130 focused) |

---

## 3. Websites and online tools

| Site | Address | What it is |
|---|---|---|
| HDLBits | hdlbits.01xz.net | 180 Verilog exercises with instant checking. The daily practice for lessons 01 to 07. |
| EDA Playground | edaplayground.com | Run Verilog, SystemVerilog, UVM and VHDL in the browser on several simulators, including commercial ones. For trying SystemVerilog features iverilog lacks. |
| ChipVerify | chipverify.com | Reference articles on Verilog, SystemVerilog and UVM with examples. |
| ASIC World | asic-world.com | Older tutorials on Verilog and digital design; still a good quick reference. |
| Sunburst Design papers | sunburst-design.com/papers | Cliff Cummings' papers; see section 1.3. |
| ZipCPU blog | zipcpu.com | Dan Gisselquist's long articles on formal verification, FIFOs, buses, CDC and debugging FPGA designs. Some of the best free writing in the field. |
| Project F | projectf.io | Clear FPGA tutorials (graphics, maths) with open code. |
| RISC-V International | riscv.org | The specifications, the ratified extensions, the news. |
| RISC-V Online Assembler / Compiler Explorer | godbolt.org (choose a RISC-V gcc) | See what C compiles to; invaluable in lesson 08. |
| Tiny Tapeout | tinytapeout.com | The programme, its documentation, the past shuttles with every design's source. |
| OpenROAD | theopenroadproject.org | The P&R engine, documentation and tutorials. |
| OpenLane / LibreLane docs | openlane2.readthedocs.io (and the LibreLane site) | Installation, configuration variables, flow steps. |
| SKY130 PDK documentation | skywater-pdk.readthedocs.io | Design rules, cell library, layer map. |
| IHP Open PDK | github.com/IHP-GmbH/IHP-Open-PDK | The 130 nm BiCMOS open PDK used by recent Tiny Tapeout shuttles. |
| cocotb | docs.cocotb.org | The documentation. Read end to end in lesson 10. |
| Verilator | verilator.org | Manual; the "Language Extensions" and "Warnings" chapters. |
| Yosys | yosyshq.readthedocs.io | Command reference and the synthesis tutorial. |
| WikiChip | wikichip.org | Encyclopaedia of real processors and process nodes, with die shots and microarchitecture details. |
| SemiAnalysis, SemiWiki, EE Times, AnandTech archive | Various | Industry news and analysis; read to understand the business. |
| Semiconductor Engineering | semiengineering.com | Articles and a knowledge centre on every flow topic. |
| Awesome open source hardware lists | github.com (search "awesome hardware", "awesome RISC-V", "awesome open hardware") | Curated link lists. |

---

## 4. YouTube channels

| Channel | What to watch |
|---|---|
| Onur Mutlu Lectures | Full recorded courses from ETH Zurich: Digital Design and Computer Architecture, Computer Architecture, and seminar talks. The core video resource for this plan. |
| NPTEL (multiple channels: NPTEL-NOC IITM, IIT Kharagpur July 2018, and so on) | The courses in section 2.1. |
| Ben Eater | Building an 8-bit computer on breadboards, then a 6502 computer. The best intuition for what a clock, a bus and a control unit physically are. Watch during lessons 03 to 08. |
| Zero to ASIC Course (Matt Venn) | Tiny Tapeout news, chip bring-up videos, interviews with designers, OpenLane walkthroughs. |
| Asianometry | The history and economics of the semiconductor industry, TSMC, ASML, memory, and India's efforts, in 15-minute essays. |
| Branch Education | Animated explanations of how chips, memory and transistors physically work. |
| Sam Zeloof | A person who built a transistor fab in a garage. For perspective on what a fab is. |
| Robert Baruch | Building a 6800-class CPU with formal verification in nMigen; excellent on formal. |
| Phil's Lab, Great Scott, EEVblog | Electronics and PCB context for year 2 board work. |
| FOSSi Foundation | Recordings of ORConf and Latch-Up talks on open-source silicon. |
| OpenROAD project | Tutorials and talks on the flow. |
| Steve Hoover / Redwood EDA | TL-Verilog and the RISC-V core course. |
| Verification Academy (Siemens) | UVM and verification methodology sessions. |
| Computerphile | Occasional deep dives; not a course. |

---

## 5. Open-source projects worth reading

Reading good RTL teaches more than any book once you can write a little
yourself. Read them in this order, each after the lesson named. For each,
read the README, then one small file, then the top-level module, then the
testbench.

| Project | Language | Size | Read after | What it teaches |
|---|---|---|---|---|
| **SERV** (olofk/serv) | Verilog | Tiny: a bit-serial RV32I core of about 200 cells | Lesson 08 | That a CPU can be almost anything; unusual and beautifully small. Also uses FuseSoC, the open package manager. |
| **PicoRV32** (YosysHQ/picorv32) | Verilog | Small: one file, about 3,000 lines, RV32IMC | Lesson 08 | A complete, widely used, configurable core in plain Verilog by the author of Yosys. The reference for "small and correct". Includes a full test setup with riscv-tests. |
| **NEORV32** (stnolting/neorv32) | VHDL | Medium: full SoC with many peripherals | Year 2 | The best-documented open SoC: every peripheral has a datasheet section. Read for how to document, even though it is VHDL. |
| **VexRiscv** (SpinalHDL/VexRiscv) | SpinalHDL (Scala) | Medium: a plugin-based pipelined core | Lesson 09 | A different way to build a pipeline, where each feature is a plugin; the generated Verilog is instructive too. Runs Linux. |
| **Ibex** (lowRISC/ibex) | SystemVerilog | Medium: 2-stage RV32IMC core, production quality | Lesson 09, then year 3 track A | Industrial coding style, lint-clean, with a UVM environment, formal, and CI. The code you should aspire to write. Part of OpenTitan. |
| **CVA6** (openhwgroup/cva6) | SystemVerilog | Large: 6-stage, Linux-capable RV64 core | Track C | A full application-class core with MMU and caches, from ETH Zurich, industrially maintained by OpenHW. |
| **Rocket Chip** (chipsalliance/rocket-chip) | Chisel (Scala) | Large: Berkeley's generator for RISC-V SoCs | Track C | The origin of many RISC-V chips (SiFive). Chisel is a different paradigm; reading the generated Verilog shows how tools produce RTL. |
| **BOOM** (riscv-boom/riscv-boom) | Chisel | Large: out-of-order core | Track C | The best-documented open out-of-order design. |
| **Shakti** (shakti.org.in, gitlab.com/shaktiproject) | Bluespec SystemVerilog | Medium to large: E-class, C-class cores and SoCs | Lesson 09 | India's open-source processor family from IIT Madras; taped out at 180 nm and 22 nm. Bluespec is a high-level HDL; read the documentation and the generated Verilog. |
| **C-DAC VEGA** (vegaprocessors.in) | Verilog (partial releases), documentation | SoCs and boards | Year 2 | The ARIES boards run your C on Indian-made silicon; the documentation shows a real memory map and peripheral set. |
| **OpenTitan** (lowRISC/opentitan) | SystemVerilog | Very large: a security chip | Track A or B | How a serious open silicon project is run: style guide, review process, DV methodology, CI. Read its Verilog style guide during lesson 03. |
| **PULP platform** (pulp-platform) | SystemVerilog | Many repositories: cores (CV32E40P, Ariane), peripherals, SoCs | Year 2 | ETH Zurich and Bologna's ecosystem; the AXI and common cells repositories are the best open library of bus and utility blocks. |
| **Caravel** (efabless/caravel) | Verilog | Medium: the SoC harness used by open MPW shuttles | Lesson 12 | What a padframe, a management core and a user area look like. |
| **Tiny Tapeout past designs** (github.com/TinyTapeout) | Verilog, others | Hundreds of tiny designs | Lesson 12 | Browse what fits in a tile and how people documented it. |
| **LiteX** (enjoy-digital/litex) | Migen (Python) | SoC builder | Year 2 | Assembles a SoC with DDR, Ethernet and a choice of cores for dozens of FPGA boards. The fastest way to get an FPGA SoC running Linux. |
| **cocotb, Verilator, Yosys, OpenROAD source** | Python, C++ | Large | Track for CAD interest | If EDA is your interest, these are the codebases. |

---

## 6. Communities

| Community | Where | Character |
|---|---|---|
| Tiny Tapeout Discord | Link from tinytapeout.com | The most beginner-friendly place in the field. Questions about OpenLane, SKY130, submissions and bring-up are answered within hours, often by the tool authors. |
| r/FPGA | reddit.com/r/FPGA | Active, practical, tolerant of beginners; mostly FPGA but much Verilog and verification discussion. |
| r/chipdesign | reddit.com/r/chipdesign | Industry-oriented: careers, tools, analog and digital. Read the career threads. |
| r/ECE, r/AskElectronics | reddit | General electronics. |
| OpenROAD and OpenLane GitHub Discussions and Slack | Links from theopenroadproject.org | For flow problems; file issues with logs attached. |
| FOSSi Foundation | fossi-foundation.org, its chat and mailing list | The umbrella body for open-source silicon; runs ORConf and Latch-Up conferences and the El Correo Libre newsletter. |
| cocotb Gitter / GitHub Discussions | Links from docs.cocotb.org | Fast help with cocotb. |
| YosysHQ community Slack | Link from yosyshq.net | Yosys, nextpnr, SymbiYosys questions. |
| RISC-V International mailing lists and Slack | riscv.org/community | Specification discussion; the "isa-dev" list is where the ISA is debated. |
| Verification Academy forums | verificationacademy.com | UVM and SystemVerilog questions, answered by Siemens engineers. |
| Stack Exchange: Electrical Engineering | electronics.stackexchange.com | Verilog and digital questions, with good moderation. |
| Hacker News, Twitter/X and Mastodon | Follow the people behind the projects above | News flows here first. |
| Indian communities | VLSI groups on LinkedIn, Telegram and WhatsApp; the "VLSI System Design" community; college IEEE and VLSI societies; the RISC-V India meetups organised by InCore, IIT Madras and others | Uneven quality; the best are those attached to a specific project or company. Ask specific technical questions with code and waveforms and you will find the serious people. |

Etiquette that gets your questions answered: state what you expected,
what you observed, the exact command, the exact error, and the minimal
code that reproduces it. Attach a waveform screenshot. Say what you have
already tried.

---

## 7. Indian resources and institutions

| Resource | Address | Notes |
|---|---|---|
| NPTEL / SWAYAM | nptel.ac.in, swayam.gov.in | Section 2.1. |
| India Semiconductor Mission (ISM) | ism.gov.in | Schemes, approved projects, calls for proposals, DLI details. |
| Design Linked Incentive (DLI) scheme | Via ism.gov.in and the C-DAC ChipIN centre (chipin.cdac.in) | For startups: reimbursement, tool access, IP. Read the guidelines document. |
| Chips to Startup (C2S) | c2s.gov.in | For students and faculty at participating institutions: tools, training, tapeouts. Check whether your institution is a partner; if not, the nearest one may accept collaborators. |
| C-DAC ChipIN Centre | chipin.cdac.in | Centralised EDA tool access for academia and DLI startups. |
| Semi-Conductor Laboratory (SCL), Mohali | scl.gov.in | The government 180 nm fab; MPW runs for academia through C2S. |
| IIT Madras Shakti | shakti.org.in | Documentation, cores, SoCs, and the SHAKTI development boards. The RISE lab publishes theses and papers on the design. |
| IIT Madras Pravartak | pravartak.org.in | The technology foundation that incubated Mindgrove; runs courses and hackathons. |
| C-DAC VEGA | vegaprocessors.in | Cores, SoCs, ARIES boards, SDK, and forum. Boards are sold through Indian distributors. |
| IISc, IIT Bombay, IIT Delhi, IIT Kharagpur, IIT Hyderabad VLSI groups | Their department sites | Theses, course pages and open-source releases. IIT Bombay's AJIT processor and EDA tools; IIT Kharagpur's course materials are the source of many NPTEL courses. |
| India Electronics and Semiconductor Association (IESA) | iesaonline.org | Industry body; reports on the Indian design workforce; the Vision Summit conference. |
| VLSI Design conference (VLSID) | vlsidesignconference.org | India's main academic VLSI conference, every January, with a student design contest and tutorials; Indian students can attend cheaply. |
| RISC-V Day / RISC-V India events | Announced via riscv.org and InCore | Talks from Indian RISC-V companies. |
| IEEE CAS, SSCS and EDS India chapters | ieee.org | Student memberships, distinguished lectures. |
| Indian startups' careers pages | mindgrovetech.in, incoresemi.com, netrasemi.com, morphing.in, signalchip.com, saankhyalabs.com, vervesemi.com | For internships and first jobs; small companies read portfolios. |
| Job boards | LinkedIn (search "RTL design", "design verification", "physical design" plus a city), the careers pages of the companies in `00-overview/01-the-field.md` section 10 | Set alerts. |

---

## 8. Datasheets and specifications worth reading in full

Engineers read specifications. These are the ones this curriculum relies
on, and each is free.

| Specification | Where | When and why |
|---|---|---|
| **The RISC-V Instruction Set Manual, Volume I: Unprivileged ISA** | riscv.org/technical/specifications | Lesson 08. Chapters 1 and 2 (RV32I) fully; the instruction listing appendix kept open. Short and clearly written; the best single piece of technical writing in the field. |
| **RISC-V Volume II: Privileged Architecture** | Same | Year 2. Machine mode, CSRs, interrupts and traps, for the SoC. |
| **RISC-V Assembly Programmer's Manual** | github.com/riscv-non-isa/riscv-asm-manual | Lesson 08. Pseudo-instructions, register names, directives. |
| **RISC-V ELF psABI (calling convention)** | github.com/riscv-non-isa/riscv-elf-psabi-doc | Year 2. Which registers a C function may clobber; needed for `crt0` and interrupt handlers. |
| **SKY130 PDK documentation** | skywater-pdk.readthedocs.io | Lesson 11. The design rules chapter (skim), the `sky130_fd_sc_hd` cell library (browse the cell list and read one cell's datasheet), the layer table. |
| **SKY130 liberty file** | In the PDK under `libs.ref/sky130_fd_sc_hd/lib/` | Lesson 11. Open one `.lib` in a text editor and read one cell's timing tables. This is what STA consumes. |
| **OpenLane configuration variables reference** | openlane2.readthedocs.io | Lesson 11. Every `config.json` variable. |
| **Tiny Tapeout specification and FAQ** | tinytapeout.com/specs | Lesson 12. Pins, clocks, tile sizes, rules. |
| **IEEE 1800-2017 SystemVerilog LRM** | Free from IEEE through the "Get Program" | Reference from lesson 03 onward. Do not read it through; search it when a tool disagrees with you. The definitive answer to every "what does this construct mean" question. |
| **Wishbone B4 specification** | cdn.opencores.org (search "Wishbone B4") | Year 2. A simple bus you can implement in an afternoon; the classic and pipelined modes. |
| **AMBA AXI and ACE Protocol Specification (AXI4, AXI4-Lite, AXI-Stream)** | developer.arm.com (free download after registration) | Year 2 and 3. The industry's dominant on-chip bus; the valid/ready rules in chapter A3 are the model for lesson 07's handshake. AXI4-Lite is small enough to implement as a year 2 project. |
| **cocotb documentation** | docs.cocotb.org | Lesson 10. The "Writing Testbenches" and "Library Reference" sections in full. |
| **Verilator manual** | verilator.org/guide | Lesson 03 (warnings chapter) and lesson 10 (C++ interface). |
| **Yosys manual and command reference** | yosyshq.readthedocs.io | Lesson 02 onward. |
| **OpenSTA documentation (the `doc/OpenSTA.pdf` in the repository)** | github.com/parallaxsw/OpenSTA | Lesson 09 and 11. SDC commands and report formats. |
| **A microcontroller reference manual** (for example the STM32F103 or the RP2040 datasheet) | st.com, raspberrypi.com | Year 2. To see how a professional memory map, register description and peripheral documentation are written, before writing your own. |
| **JEDEC DDR4 or LPDDR4 specification** | jedec.org (free with registration) | Year 3 if you are drawn to memory controllers. |
| **IEEE 1149.1 (JTAG)** and the **RISC-V Debug Specification** | IEEE; github.com/riscv/riscv-debug-spec | Year 2 or 3, for adding a debugger to your SoC. |

---

## 9. Conferences and events

Follow the programmes and read the papers; attend when you can. Many
publish recordings.

| Event | When and where | Why it matters |
|---|---|---|
| **VLSID (International Conference on VLSI Design and Embedded Systems)** | January, India, rotating cities | India's main VLSI conference; affordable for students; design contest; tutorials by industry. |
| **DAC (Design Automation Conference)** | June/July, USA | The largest EDA and design conference; the exhibition is where every tool is shown. |
| **ISSCC (International Solid-State Circuits Conference)** | February, San Francisco | Where the world's flagship chips are first presented (Apple, NVIDIA, Intel, AMD, Samsung). Read the papers even if you never attend. |
| **Hot Chips** | August, Stanford | Architecture presentations of new processors, GPUs and accelerators, by their designers. Slides are free online. |
| **ISCA, MICRO, HPCA, ASPLOS** | Various | The four top computer architecture research conferences. Track C reading. |
| **DATE (Design, Automation and Test in Europe)** | March/April, Europe | EDA and design research. |
| **ICCAD** | November, USA | EDA algorithms research; where the tools' ideas come from. |
| **RISC-V Summit (North America, Europe, and the India events)** | Autumn in the USA; Europe in summer; India dates vary | RISC-V ecosystem news; Indian companies present. |
| **ORConf and Latch-Up (FOSSi Foundation)** | ORConf in Europe in autumn; Latch-Up in North America in spring | Open-source silicon: the people behind Yosys, OpenROAD, cocotb, Tiny Tapeout and the open cores present here. Recordings on YouTube. |
| **Tiny Tapeout demo days and online events** | Announced on the Discord | Bring-up of each shuttle, live. |
| **IEEE VLSI Symposium, IEDM** | June; December | Process technology; for understanding what the fabs are doing. |
| **IESA Vision Summit** | India, annually | The Indian industry's business conference; where ISM policy is discussed with companies. |
| **Semicon India** | India, annually since 2022 | Government and industry exhibition of the ISM projects. |

---

## 10. How to use this list

Do not try to consume it. The plan in `00-overview/02-learning-path.md`
names, for each lesson, the two or three items from this list that matter
then. Everything else is here so that when you need it, you know it exists
and where it is. A reasonable habit: one book chapter, one lecture and
one open-source file per week, always tied to the block you are currently
building.

---

## Pitfalls

- **Collecting instead of studying.** Bookmarking forty resources feels
  like progress and is not. Section 10 is the rule: one chapter, one
  lecture, one file per week, tied to the block you are building.
- **Buying the wrong edition.** The MIPS and ARM editions of Harris and
  of Patterson are cheaper second-hand and will cost you weeks in lesson
  08 when nothing matches RISC-V. Check the cover says RISC-V.
- **Learning from a paid course what the free one teaches better.** The
  NPTEL and ETH courses cover everything in years 1 and 2. Pay only for
  something specific (a tapeout, an FPGA board, a book).
- **Reading advanced cores too early.** CVA6 and BOOM will make no sense
  before lesson 09; PicoRV32 and SERV will. Follow the "read after" column.
- **Asking questions without the reproduction.** A question with the
  exact command, the exact error and a minimal file gets answered in an
  hour; one without gets ignored. See the etiquette note in section 6.

---

## Exercises

**Easy**
1. Enrol in the two NPTEL courses for lessons 00 to 07 and download the
   Harris and Harris companion slides. Put the links in your repository
   README.
2. Join the Tiny Tapeout Discord and read the last week of the beginners
   channel without posting. Note three problems people had that you
   expect to hit.

**Medium**
3. Download the RISC-V unprivileged specification and read chapter 2.
   Write down, from the spec alone, the encoding of `addi x5, x6, -1`
   in hexadecimal. Check it with the assembler in lesson 08.
4. Read the PicoRV32 README and its `picorv32.v` from the top through the
   instruction decoder. Write half a page on two things it does that you
   would not have thought of.

**Hard**
5. Find the ISSCC or Hot Chips presentation of any chip named in
   `00-overview/01-the-field.md` and write a one-page summary of its
   architecture, node, die area and power, with a block diagram redrawn
   by hand.
6. Read Cliff Cummings' asynchronous FIFO paper and reimplement the
   pointer comparison logic it describes as a stretch goal of lesson 07.

---

## Where this shows up in a real chip

Working engineers keep exactly this kind of list, usually in their heads
and bookmarks: which specification chapter settles an argument about a
bus, which paper explains the FIFO trick, which colleague's talk showed
the timing closure method, which conference published the competitor's
die size. The habit of going to the primary source (the specification,
the PDK document, the tool manual, the original paper) rather than a
summary of it is what separates an engineer who can be handed an
unfamiliar block from one who cannot. Build the habit on the free
resources here, and it will carry over to the proprietary ones you meet
at work.
