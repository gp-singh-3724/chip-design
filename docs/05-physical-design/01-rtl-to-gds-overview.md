# The ASIC flow: from RTL to GDSII

**What you will learn**
- Every step between a Verilog file and a file the factory can build, and what each step consumes and produces.
- The file formats that carry a design between tools (.v, .lib, .lef, .def, .sdc, .spef, .gds, .sdf) and what is actually inside them.
- Who performs each step inside a real chip company.
- How the FPGA (Field Programmable Gate Array) flow differs, and why you should run your design on an FPGA before spending money on silicon.
- Which open source and commercial tools do each job, and what a PDK (Process Design Kit) is.

**Prerequisites**
- You can write and simulate a small Verilog module (a counter, a mux) with Icarus Verilog.
- You know what a flip-flop is and what a clock does. See the lessons in `lessons/01-gates` if not.
- No physical design knowledge is assumed.

---

## 1. Why there is a "flow" at all

When you write Python, one tool (the interpreter) takes your text and runs it. When you write Verilog for a chip, nothing "runs" your text. The text is a description of a machine, and the goal is to build that machine out of transistors on a piece of silicon.

Between the text and the transistors there is a very large gap:

- Your Verilog says `q <= a + b`. Silicon does not know what `+` means. Somebody must pick real adder gates from a catalogue.
- Gates need to sit somewhere on a rectangle of silicon. Somebody must decide where.
- Gates need wires between them. Wires are drawn on several metal layers and must not touch each other.
- Every flop must receive the same clock at nearly the same moment, even though the chip is millimetres wide and signals travel at a finite speed.
- The factory only accepts polygons. It does not know what a gate or a wire is. It knows "draw this rectangle on metal layer 2".

No single tool crosses that gap. Instead, the industry uses a chain of tools, each transforming the design a little more from "abstract description" to "physical polygons". That chain is what everyone calls **the flow**. Learning chip design is largely learning what every link of that chain does, why it exists, and how it can go wrong.

The final output of the flow is a file in **GDSII** format (Graphic Design System II, usually just "GDS"), which is a list of polygons on named layers. Sending that file to a factory is called **tapeout**, a term from the days when the data was literally written onto magnetic tape and posted to the fab.

---

## 2. The big picture

```
   +------------------+
   |  RTL (.v / .sv)  |   Your Verilog: registers, logic, hierarchy
   +--------+---------+
            |
            v
   +------------------+
   |   Lint / CDC     |   Static checks: unassigned wires, width mismatch,
   |                  |   latches, clock domain crossings
   +--------+---------+
            |
            v
   +------------------+   Inputs:  RTL, .lib (cell library), .sdc (constraints)
   |    Synthesis     |   Output:  gate-level netlist (.v), area/timing reports
   +--------+---------+
            |
            v
   +------------------+   Inputs:  netlist, .lef (cell shapes), die size, IO list
   |   Floorplanning  |   Output:  .def with die/core/IO/macro positions
   +--------+---------+
            |
            v
   +------------------+   Adds power rings, straps, rails to the .def
   |  Power planning  |
   +--------+---------+
            |
            v
   +------------------+   Assigns every standard cell an (x, y) location
   |    Placement     |   Output: placed .def
   +--------+---------+
            |
            v
   +------------------+   Builds a buffered clock network with balanced delay
   |  Clock tree      |   Output: .def with clock buffers, updated netlist
   |  synthesis (CTS) |
   +--------+---------+
            |
            v
   +------------------+   Draws every wire on metal layers, inserts vias
   |     Routing      |   Output: routed .def
   +--------+---------+
            |
            v
   +------------------+   Measures resistance and capacitance of real wires
   |   Parasitic      |   Output: .spef
   |   extraction     |
   +--------+---------+
            |
            v
   +------------------+   Inputs: netlist, .lib, .sdc, .spef
   |  Static timing   |   Output: timing reports, .sdf for gate-level sim
   |  analysis (STA)  |
   +--------+---------+
            |
            v
   +------------------+   DRC: are the polygons legal for the factory?
   |  Physical        |   LVS: do the polygons match the netlist?
   |  verification    |   Antenna: will long wires damage gates during fab?
   +--------+---------+
            |
            v
   +------------------+   All checks clean, all reviews signed, all waivers
   |     Signoff      |   documented
   +--------+---------+
            |
            v
   +------------------+
   |  Tapeout (.gds)  |   Polygons go to the fab. No more changes.
   +------------------+
```

Two things to notice:

1. The design gets more **physical** as you go down. At the top it has no size, no position, no delay. At the bottom it is a set of rectangles with measured resistance and capacitance.
2. The flow is drawn as a straight line but in real life it is a loop. Timing fails after routing, so you go back and change the placement, or the RTL. A real chip goes around this loop dozens of times.

The steps from floorplanning to routing are collectively called **physical design** or **place and route (PnR)**. The steps at the end are called **signoff**. This chapter walks the whole chain once, and the later chapters in this directory zoom in on each part.

---

## 3. Step by step

### 3.1 RTL

**RTL** stands for Register Transfer Level. It is Verilog (or VHDL, or SystemVerilog) written in a style that describes registers and the combinational logic between them, and nothing else. This is the input to the whole flow.

A tiny RTL block, compilable with `iverilog -g2012`:

```verilog
// counter.v : 8-bit counter with synchronous reset and enable
module counter (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       en,
    output logic [7:0] count
);
    always_ff @(posedge clk) begin
        if (!rst_n)
            count <= 8'd0;
        else if (en)
            count <= count + 8'd1;
    end
endmodule
```

RTL that simulates correctly is not necessarily RTL that can be built. Code that uses `#10` delays, `initial` blocks that set data, `$display`, or file I/O is fine for a testbench but meaningless to a synthesiser. "Synthesisable RTL" is the subset that describes hardware.

**Consumes:** your brain, the specification.
**Produces:** `.v` / `.sv` files.

### 3.2 Lint and CDC checking

**Lint** is a static analysis of the RTL text without simulating it. It catches things a simulator happily ignores:

- A signal declared 8 bits wide assigned from a 9-bit expression (silent truncation).
- An `always @*` block where some branch does not assign an output (a latch is inferred, almost always a bug).
- Undriven or unused wires.
- Blocking assignments (`=`) in a clocked block where nonblocking (`<=`) was meant.

**CDC** stands for Clock Domain Crossing. When a signal produced in one clock domain is read in another, it must pass through a synchroniser, otherwise the receiving flop can go **metastable** (settle to neither 0 nor 1 for a while). CDC tools trace every crossing and check it is protected.

Open source: **Verilator** with `--lint-only` is the standard lint tool. There is no mature open source CDC checker; people rely on discipline and code review.

**Consumes:** `.v`.
**Produces:** a list of warnings. No design file changes.

### 3.3 Synthesis

Synthesis turns RTL into a **gate-level netlist**: a Verilog file that contains no `always` blocks, no `+`, no `if`, only instances of cells from a library (NAND, NOR, flip-flop, full adder, ...) connected by wires.

Inputs:

- The RTL.
- A **liberty file** (`.lib`): a text catalogue of every cell the factory can build, with its logic function, area, delay as a function of load, and power.
- An **SDC** file (Synopsys Design Constraints): the clock period, input and output delays, and exceptions. Without this the synthesiser has no idea how fast the logic must be.

Outputs:

- A netlist `.v`.
- Reports: total area, cell count by type, estimated worst path delay, estimated power.

The synthesiser is also the first tool that tells you whether your design is plausible. If you asked for a 500 MHz clock and synthesis says the worst path is 4 ns, you have a problem before you have spent any time on layout.

The chapter `02-synthesis.md` covers this in depth.

### 3.4 Floorplanning

The netlist has no geometry. Floorplanning creates the physical canvas:

- The **die**: the total rectangle of silicon.
- The **core**: the inner rectangle where standard cells will go.
- The **IO ring**: the strip between core and die edge where pad cells sit.
- Positions of any **macros** (large pre-built blocks like SRAM, PLLs, analogue).
- Pin positions on the edges.

The key number is **utilisation**: what fraction of the core area will be covered by cells. Too high and routing will fail (no room for wires). Too low and you waste silicon and money. Typical targets are 40 to 70 percent.

**Consumes:** netlist, `.lef` (cell outlines and pin positions), a target die area or utilisation.
**Produces:** a **DEF** file (Design Exchange Format) with the die, core, rows, pins, and macro positions.

### 3.5 Power planning

Every cell needs VDD (supply) and VSS (ground). Power planning draws:

- A **ring** around the core on thick upper metals.
- **Straps**: vertical and horizontal bars across the core, connected to the ring.
- **Rails**: the thin horizontal VDD/VSS lines that run along every standard cell row.

The goal is that every cell sees a supply voltage close to nominal. Wires have resistance, so current flowing through them causes a voltage drop (**IR drop**, from V = I times R). If the middle of the chip sees 1.6 V when the pad supplies 1.8 V, its gates are slower than the timing model assumes, and the chip may fail.

**Consumes:** floorplanned `.def`.
**Produces:** `.def` with power geometry.

### 3.6 Placement

Placement chooses an (x, y) location for every standard cell. For a small chip that is thousands of cells, for a large one hundreds of millions.

Objectives, in rough order of priority:

1. **Legality**: cells sit on rows, on the site grid, and do not overlap.
2. **Wirelength**: cells that talk to each other should be close together.
3. **Timing**: cells on critical paths get extra priority for closeness.
4. **Routability**: do not create a region so dense that routing cannot get through.

Placement is done in stages: **global placement** (find a rough position, overlaps allowed), **legalisation** (snap to rows, remove overlaps), **detailed placement** (small local swaps to improve wirelength).

**Consumes:** `.def` with power, netlist, `.lef`, `.lib`, `.sdc`.
**Produces:** placed `.def`.

### 3.7 Clock tree synthesis (CTS)

Until now the clock net is a single wire from the clock pin to every flip-flop. A single wire driving ten thousand flops would have a horrible rise time and a delay that varies wildly from flop to flop. CTS builds a tree of buffers so that:

- The clock arrives at every flop at nearly the same time (low **skew**).
- Each buffer drives a reasonable load.
- The total delay from clock pin to flop (**insertion delay** or **latency**) is small.

CTS changes the netlist (buffers are added) and the placement (buffers need positions).

**Consumes:** placed `.def`, netlist.
**Produces:** `.def` and netlist with clock buffers.

### 3.8 Routing

Routing draws the actual wires. A modern process has anywhere from 5 to 15 metal layers. Each layer has a **preferred direction** (say, odd layers horizontal, even layers vertical) and a **track pitch** (the spacing on which wires are allowed to sit). Connections between layers are made with **vias**.

Routing is done in two stages:

- **Global routing** divides the chip into a coarse grid and assigns each net a path through grid cells, checking that no grid cell is asked to carry more wires than fit.
- **Detailed routing** draws exact rectangles on exact tracks, obeying all the spacing and width rules of the process.

Routing is the step that most often fails outright. If the placement is too dense, the router leaves some nets unconnected or connected with **DRC violations** (Design Rule Check, see 3.11).

**Consumes:** `.def` after CTS, `.lef` (routing layer rules), netlist.
**Produces:** fully routed `.def`, and usually a preliminary `.gds`.

### 3.9 Parasitic extraction

Every wire has resistance (long and thin means more) and capacitance to its neighbours and to the substrate. These "parasitic" R and C values determine how fast a signal actually travels. Before routing, tools estimate them from wirelength. After routing, an extraction tool measures them from the real geometry.

**Consumes:** routed `.def` or `.gds`, process technology file with per-layer resistance and capacitance.
**Produces:** a **SPEF** file (Standard Parasitic Exchange Format) listing R and C for every net.

### 3.10 Static timing analysis (STA)

STA checks, for every path from a flop output to a flop input, that the signal arrives early enough to meet **setup** time and late enough to meet **hold** time. It does this without simulation: it adds up the delays of the cells and wires along each path and compares to the clock period.

STA runs several times in a flow: after synthesis (with estimated wires), after placement, after CTS (now with real clock skew), and after routing (with SPEF, the definitive check). The last one is **signoff STA**.

**Consumes:** netlist, `.lib`, `.sdc`, `.spef`.
**Produces:** timing reports (slack per path), and an **SDF** file (Standard Delay Format) that back-annotates delays onto the netlist for gate-level simulation.

The chapter `03-static-timing-analysis.md` covers this in depth.

### 3.11 DRC: design rule check

The fab publishes rules like "metal 1 must be at least 0.14 micrometre wide" and "two metal 1 shapes must be at least 0.14 micrometre apart". If the layout violates them, the shapes may not print correctly and the chip may not work. DRC checks every polygon against every rule.

**Consumes:** `.gds`, the rule deck from the PDK.
**Produces:** a list of violations with coordinates.

### 3.12 LVS: layout versus schematic

LVS takes the polygons, works out from them which transistors exist and how they are connected (**extraction**), and then compares that to the netlist you meant to build. If somebody's routing shorted two nets, or a power pin was left floating, LVS catches it.

**Consumes:** `.gds`, netlist.
**Produces:** match / mismatch report.

### 3.13 Antenna check

During fabrication, metal layers are built one at a time. While a long metal wire is being etched with plasma, it collects charge. If that wire is connected only to a transistor gate (a very thin insulator) and not yet to anything that can drain the charge, the gate oxide can be punctured. The **antenna rule** limits the ratio of metal area to gate area on each layer. Fixes are inserting a diode or jumping the wire up a layer.

**Consumes:** `.gds` or `.def`.
**Produces:** list of violating nets.

### 3.14 Signoff and tapeout

Signoff is the process of collecting evidence that the chip is correct: clean DRC, clean LVS, clean antenna, timing met at every corner, power within budget, formal equivalence between RTL and netlist, gate-level simulation passed. A signoff review meeting goes through every check and every waiver.

Tapeout is the act of sending the GDS to the fab. After tapeout, the design is frozen. Any bug found now costs a new set of masks (lakhs to crores of rupees on a modern process, millions of dollars on advanced nodes) and months of delay.

The chapter `05-signoff-and-tapeout.md` covers this in depth.

---

## 4. The file formats

| Format | Full name | Contains | Produced by | Consumed by |
|---|---|---|---|---|
| `.v` / `.sv` | Verilog / SystemVerilog | RTL, or a gate-level netlist | You; synthesis | Everything |
| `.lib` | Liberty | Cell functions, timing, area, power | The PDK vendor | Synthesis, STA, PnR |
| `.lef` | Library Exchange Format | Cell outlines, pin shapes, metal layer rules | The PDK vendor | Floorplan, place, route |
| `.def` | Design Exchange Format | Die, rows, placed cells, routed wires for one design | PnR tools | PnR tools, extraction |
| `.sdc` | Synopsys Design Constraints | Clocks, IO delays, exceptions | You | Synthesis, STA, PnR |
| `.spef` | Standard Parasitic Exchange Format | R and C of every net | Extraction | STA, power analysis |
| `.gds` | GDSII stream | Polygons on layers | PnR / layout tools | DRC, LVS, the fab |
| `.sdf` | Standard Delay Format | Per-instance delays | STA | Gate-level simulation |

### 4.1 What a .lib looks like

A liberty file is a large text file. One cell entry, trimmed heavily:

```
cell (sky130_fd_sc_hd__nand2_1) {
    area : 3.7536;
    pin (A) { direction : input; capacitance : 0.0015; }
    pin (B) { direction : input; capacitance : 0.0015; }
    pin (Y) {
        direction : output;
        function  : "!(A&B)";
        timing () {
            related_pin : "A";
            timing_sense : negative_unate;
            cell_rise (delay_template) {
                index_1 ("0.01, 0.05, 0.1");    /* input slew, ns */
                index_2 ("0.001, 0.01, 0.1");   /* output load, pF */
                values ("0.05, 0.08, 0.20", \
                        "0.07, 0.10, 0.22", \
                        "0.10, 0.13, 0.26");
            }
            /* cell_fall, rise_transition, fall_transition ... */
        }
    }
}
```

The key idea: delay is not a single number. It is a **table** indexed by how slowly the input changes (slew) and how much capacitance the output drives. The STA tool interpolates in these tables.

### 4.2 What a .lef looks like

LEF describes the physical shape of the same cell, but says nothing about what the cell does:

```
MACRO sky130_fd_sc_hd__nand2_1
  CLASS CORE ;
  SIZE 1.38 BY 2.72 ;
  ORIGIN 0 0 ;
  SITE unithd ;
  PIN A
    DIRECTION INPUT ;
    PORT
      LAYER li1 ;
        RECT 0.62 1.075 0.92 1.445 ;
    END
  END A
  PIN Y
    DIRECTION OUTPUT ;
    PORT
      LAYER li1 ;
        RECT 1.03 0.375 1.29 1.875 ;
    END
  END Y
  OBS
    LAYER li1 ;
      RECT 0.10 0.10 0.50 2.0 ;
  END
END sky130_fd_sc_hd__nand2_1
```

`SIZE` is the cell's width and height. `PIN ... PORT ... RECT` says where the router may land a wire to connect to that pin. `OBS` (obstruction) says where the router may not go because the cell's internal wiring is there. The placer and router never see inside the cell; LEF is a deliberate abstraction.

### 4.3 What a .def looks like

DEF describes one particular design's physical state:

```
VERSION 5.8 ;
DESIGN counter ;
UNITS DISTANCE MICRONS 1000 ;
DIEAREA ( 0 0 ) ( 100000 100000 ) ;

ROW ROW_0 unithd 5520 10880 N DO 150 BY 1 STEP 460 0 ;
ROW ROW_1 unithd 5520 13600 FS DO 150 BY 1 STEP 460 0 ;

COMPONENTS 2 ;
  - _12_ sky130_fd_sc_hd__nand2_1 + PLACED ( 23000 10880 ) N ;
  - _13_ sky130_fd_sc_hd__dfxtp_1 + PLACED ( 41400 13600 ) FS ;
END COMPONENTS

PINS 1 ;
  - clk + NET clk + DIRECTION INPUT + USE SIGNAL
    + LAYER met2 ( -300 -1000 ) ( 300 1000 )
    + PLACED ( 50000 0 ) N ;
END PINS

NETS 1 ;
  - net5 ( _12_ Y ) ( _13_ D )
    + ROUTED met1 ( 23500 11000 ) ( 30000 11000 )
      NEW met2 ( 30000 11000 ) ( 30000 14000 ) ;
END NETS
END DESIGN
```

Units: `DISTANCE MICRONS 1000` means one DEF unit is 1/1000 of a micrometre, so `( 23000 10880 )` is (23.0 um, 10.88 um). `N` and `FS` are orientations (north, flipped south): alternate rows are flipped so that adjacent rows share a power rail.

### 4.4 What an SDC looks like

```tcl
create_clock -name clk -period 10.0 [get_ports clk]
set_input_delay  -clock clk 2.0 [get_ports {rst_n en}]
set_output_delay -clock clk 2.0 [get_ports count]
set_clock_uncertainty 0.2 [get_clocks clk]
```

This says: the clock is 10 ns (100 MHz); inputs arrive 2 ns after the clock edge; outputs must be valid 2 ns before the next edge; and allow 0.2 ns of margin for jitter. SDC is Tcl, and the synthesis chapter explains each command.

### 4.5 What a SPEF looks like

```
*SPEF "IEEE 1481-1998"
*DESIGN "counter"
*T_UNIT 1 NS
*C_UNIT 1 FF
*R_UNIT 1 OHM

*D_NET net5 0.0123
*CONN
*P net5:1 O *C 23.5 11.0 *D sky130_fd_sc_hd__nand2_1
*I _13_:D I *C 30.0 14.0 *D sky130_fd_sc_hd__dfxtp_1
*CAP
1 net5:1 0.0041
2 net5:2 0.0052
3 _13_:D 0.0030
*RES
1 net5:1 net5:2 12.3
2 net5:2 _13_:D 8.7
*END
```

This says net5 has a total capacitance of 12.3 fF, split over three nodes, with two resistors of 12.3 and 8.7 ohm connecting them. The STA tool builds a small RC network per net and computes the delay across it.

### 4.6 What an SDF looks like

```
(DELAYFILE
  (SDFVERSION "3.0")
  (DESIGN "counter")
  (TIMESCALE 1ns)
  (CELL
    (CELLTYPE "sky130_fd_sc_hd__nand2_1")
    (INSTANCE _12_)
    (DELAY (ABSOLUTE
      (IOPATH A Y (0.083:0.083:0.083) (0.061:0.061:0.061))
      (IOPATH B Y (0.079:0.079:0.079) (0.058:0.058:0.058))
    ))
  )
)
```

This says: in instance `_12_`, a change on A causes Y to rise after 83 ps and fall after 61 ps. The three numbers are min:typ:max. A gate-level simulator reads this and applies these delays, so you can see the chip's real timing behaviour in a waveform viewer.

---

## 5. Who does what in a company

A small startup may have three people covering everything. A large company has separate teams for each of these. The titles vary but the split is fairly standard.

| Step | Typical title | What their day looks like |
|---|---|---|
| Specification | Architect | Writing documents, arguing about bus widths, modelling in C or Python |
| RTL | RTL design engineer, "front end" | Writing Verilog, running lint, fixing simulation failures |
| Verification | Design verification (DV) engineer | Writing testbenches (UVM), coverage, chasing bugs. Often 2 DV per 1 RTL |
| Synthesis and constraints | Synthesis engineer, or the RTL engineer | Writing SDC, reading area and timing reports, iterating on RTL |
| Floorplan through routing | Physical design (PD) engineer, "back end" | Running PnR tools, tuning utilisation, fixing congestion and timing |
| CTS specifically | PD engineer, sometimes a clock specialist | Balancing skew, managing multiple clock domains |
| STA | Timing engineer, or PD | Running STA at all corners, generating ECO fixes |
| DRC/LVS/antenna | Physical verification (PV) engineer | Running Calibre, debugging violations with the layout team |
| Signoff | PD lead plus a signoff review board | Reviewing every check, chasing waivers |
| Tapeout | Tapeout lead, "mask shop" liaison | Packaging the GDS, checking the fab's incoming checks pass |
| PDK and cell libraries | Library engineer, foundry liaison | Characterising cells, building .lib and .lef |
| Bring-up | Post-silicon validation engineer | Test boards, first power-on, finding silicon bugs |

In India, most large semiconductor employers (the design centres of Qualcomm, Intel, AMD, Nvidia, Texas Instruments, Samsung, MediaTek, and the service companies) hire heavily into DV and PD roles for freshers. Understanding this whole flow, even at overview level, makes interviews for any of those roles much easier because you can explain how your piece connects to the rest.

---

## 6. The FPGA flow in contrast

An FPGA is a chip that has already been fabricated. It contains a grid of small programmable blocks and programmable wires. You do not tape out an FPGA design; you **configure** an existing chip.

```
   RTL (.v)
     |
     v
   Synthesis     -> netlist of LUTs and flops (not NAND/NOR gates)
     |
     v
   Mapping       -> pack LUTs and flops into the FPGA's logic blocks
     |
     v
   Placement     -> assign each block to a physical block on the FPGA
     |
     v
   Routing       -> choose which programmable switches to close
     |
     v
   Bitstream     -> a binary file of switch settings (.bit / .bin)
     |
     v
   Program FPGA  -> send bitstream over USB/JTAG; chip now behaves as RTL
```

### 6.1 LUTs

The basic logic element in an FPGA is a **LUT** (Look-Up Table). A 4-input LUT is a 16-entry memory. You store the truth table of any 4-input function in it, and it computes that function. An ASIC synthesiser maps `a & b | c` onto an AND-OR cell; an FPGA synthesiser maps it onto one LUT with the 8-entry truth table loaded.

```
   4-input LUT:

   a --+
   b --+--> [ 16 x 1-bit memory ] --> out
   c --+       (address = {a,b,c,d})
   d --+

   To implement out = a & b | c, store:
   addr  a b c d | out
   0000  0 0 0 0 | 0
   0010  0 0 1 0 | 1     ... etc, 16 rows
```

Each LUT typically comes with an attached flop, so "LUT + FF" is the unit of FPGA area.

### 6.2 Why FPGA first is a good idea

| Concern | ASIC | FPGA |
|---|---|---|
| Cost of a mistake | New masks, months, large money | Re-run the tools, minutes |
| Time from RTL to running hardware | Months | Minutes to hours |
| Clock speed | Whatever timing allows, often 1 to 3 GHz | Typically 50 to 500 MHz |
| Unit cost at volume | Very low | High (you pay for unused blocks) |
| Power per function | Low | 10 to 50 times higher |

Nobody sends an untested design to a fab. Standard practice is:

1. Simulate the RTL.
2. Put it on an FPGA and run it with real inputs for hours or days. Bugs that need a billion cycles to appear show up here.
3. Only then start the ASIC flow.

FPGA prototyping also teaches you constraints (SDC files are used by FPGA tools too), timing reports, and the discipline of synthesisable code, all of which transfer directly.

Open source FPGA flow: **Yosys** (synthesis) plus **nextpnr** (place and route) plus **Project IceStorm / Trellis / Apicula** (bitstream generation) for Lattice iCE40, ECP5 and Gowin parts. Boards like the iCEBreaker, TinyFPGA, and Tang Nano cost less than a textbook and are a good first step before Tiny Tapeout.

---

## 7. Tools: open source and commercial

| Step | Open source | Commercial |
|---|---|---|
| Lint | Verilator | Synopsys SpyGlass, Cadence JasperGold Lint |
| Synthesis | Yosys (with ABC for logic optimisation) | Synopsys Design Compiler, Fusion Compiler; Cadence Genus |
| Floorplan, place, CTS, route | OpenROAD | Synopsys Fusion Compiler, IC Compiler II; Cadence Innovus |
| Flow orchestration | OpenLane, OpenROAD-flow-scripts (ORFS) | Vendor reference flows |
| Extraction | OpenROAD (built-in), Magic | Synopsys StarRC, Cadence Quantus |
| STA | OpenSTA | Synopsys PrimeTime; Cadence Tempus |
| DRC | Magic, KLayout | Siemens Calibre, Synopsys IC Validator |
| LVS | Netgen (with Magic extraction), KLayout | Siemens Calibre |
| Layout viewing and editing | Magic, KLayout | Cadence Virtuoso |
| Formal equivalence | Yosys (eqy), limited | Synopsys Formality; Cadence Conformal |
| Simulation | Icarus Verilog, Verilator | Synopsys VCS; Cadence Xcelium; Siemens Questa |

### 7.1 A few notes on the open source stack

- **Yosys** reads Verilog, elaborates it, does technology-independent optimisation, and maps onto a cell library. It hands the combinational logic to **ABC**, a separate tool from Berkeley, for the hard optimisation.
- **OpenROAD** is a single binary with Tcl commands for every physical step. It was funded by DARPA to prove that a fully automated no-human-in-the-loop flow is possible.
- **OpenLane** (now OpenLane 2, from Efabless) is a Python flow that calls Yosys, OpenROAD, Magic, Netgen, and KLayout in the right order with sensible defaults. This is what Tiny Tapeout uses. The chapter `06-openlane-walkthrough.md` is a full tutorial.
- **Magic** is a layout editor from the 1980s that is still the reference DRC and extraction tool for SKY130. It is odd to use but very capable.
- **KLayout** is a modern layout viewer with a Python API and its own DRC engine. Most people view GDS in KLayout and run signoff DRC in Magic and KLayout both.
- **Netgen** compares two SPICE netlists; the one extracted by Magic from layout and the one from synthesis.
- **OpenSTA** is the timing engine inside OpenROAD and can also run standalone. It reads .lib, .sdc, .spef and reports slack. Its report format is deliberately close to PrimeTime's so that skills transfer.

### 7.2 Why companies pay for commercial tools

Commercial tools produce measurably better results (smaller area, higher frequency, fewer iterations) on large designs, support advanced nodes (5 nm, 3 nm) whose PDKs are only released for those tools, and come with support engineers who will fix your problem tonight. A licence for a full flow costs more than a house. For learning, and for a chip on SKY130 or GF180, the open source flow is entirely sufficient, and the concepts are identical.

---

## 8. What a PDK is

A **PDK** (Process Design Kit) is everything the fab gives you so that your tools can target their process. Without a PDK you cannot do anything below synthesis. It contains:

| Content | Purpose |
|---|---|
| Standard cell libraries | `.lib`, `.lef`, `.gds`, `.v` (simulation models), SPICE netlists for every cell |
| Technology LEF | Metal layer names, widths, spacings, via definitions, preferred directions |
| DRC rule deck | Every geometric rule, in Magic, KLayout, or Calibre format |
| LVS setup | How to recognise transistors from polygons, device parameters |
| Extraction data | Per-layer sheet resistance and capacitance for SPEF generation |
| SPICE models | Transistor models for analogue simulation and cell characterisation |
| IO pad library | Cells that sit in the IO ring and survive electrostatic discharge |
| Documentation | Design rules manual, layer map, allowed voltages |

### 8.1 SKY130

**SKY130** is a 130 nanometre process from SkyWater Technology (a fab in Minnesota, USA), open-sourced with Google in 2020. It was the first process whose full PDK could be downloaded without signing anything. Its contents:

- `sky130_fd_sc_hd`: high density standard cells, the default. 2.72 micrometre tall rows. About 430 cells: gates, flops, latches, muxes, adders, clock buffers, fillers, taps, decaps, antenna diodes.
- `sky130_fd_sc_hs`, `_ms`, `_ls`, `_lp`, `_hdll`: high speed, medium speed, low speed, low power, and high density low leakage variants of the same cells.
- `sky130_fd_io`: the IO pads.
- `sky130_fd_pr`: transistor primitives (NMOS, PMOS in several flavours), resistors, capacitors, diodes for analogue work.
- `sky130_sram_*`: SRAM macros generated by OpenRAM.
- Five metal layers (`met1` to `met5`) plus a local interconnect layer `li1` below `met1`.
- Nominal supply 1.8 V for the core, 3.3 V (and 5 V tolerant) for IO.

Naming: `sky130_fd_sc_hd__nand2_1` means SkyWater 130, foundry (fd), standard cell (sc), high density (hd), a 2-input NAND, drive strength 1. `_2`, `_4`, `_8` are the same function with bigger transistors that drive more load faster.

### 8.2 GF180

**GF180MCU** is a 180 nanometre process from GlobalFoundries, open-sourced in 2022. It is older and larger than SKY130 but has some advantages: it supports higher voltages (5 V and 6 V IO), which is useful for motor drivers and interfacing to old logic, and its rules are simpler. Contents are similar in structure: `gf180mcu_fd_sc_mcu7t5v0` and `gf180mcu_fd_sc_mcu9t5v0` (7-track and 9-track cell libraries at 5 V), IO libraries, primitives, and up to 5 metal layers. Tiny Tapeout has run shuttles on both.

### 8.3 Getting a PDK

Both are installed with **ciel** (formerly **volare**), a small Python tool that downloads a pre-built PDK snapshot matching the OpenLane version you use. The OpenLane chapter shows the commands.

---

## 9. A worked example: following one signal through the flow

Take the counter from section 3.1 and trace the `en` input to bit 0 of `count`.

**RTL**: `count <= count + 1` when `en`. Bit 0 toggles when `en` is high: `count[0] <= en ^ count[0]`.

**Synthesis**: the synthesiser notices bit 0 needs only an XOR feeding a flop with reset. It emits something like:

```verilog
sky130_fd_sc_hd__xor2_1  _05_ (.A(en), .B(count[0]), .X(_n1_));
sky130_fd_sc_hd__and2_1  _06_ (.A(_n1_), .B(rst_n), .X(_n2_));
sky130_fd_sc_hd__dfxtp_1 _07_ (.CLK(clk), .D(_n2_), .Q(count[0]));
```

(Actually the reset would more likely fold into a mux or an AND with rst_n as shown, because `dfxtp` has no reset pin. A `dfrtp` cell has an async reset, but we asked for a synchronous one.)

**Floorplan**: die is set to 100 by 100 micrometres. Core is 90 by 90 inside it. Rows are 2.72 micrometres tall, so there are about 33 rows.

**Placement**: `_05_`, `_06_`, `_07_` are placed near each other and near the `en` pin on the left edge, at roughly (12, 21.76), (13.8, 21.76), (16, 21.76) micrometres.

**CTS**: `clk` gets one buffer `clkbuf_1` inserted, because there are only 8 flops and one buffer can drive them all.

**Routing**: the wire from the `en` pin to `_05_.A` is drawn on `met1` horizontally then `li1` down to the pin. The wire `_n1_` between `_05_.X` and `_06_.A` is a 1.4 micrometre segment on `li1`.

**Extraction**: `_n1_` has 0.8 fF capacitance and 4 ohm resistance. Negligible.

**STA**: path from `_07_.Q` through `_05_` and `_06_` back to `_07_.D`: clk to Q 0.35 ns, XOR 0.12 ns, AND 0.10 ns, setup 0.08 ns, total 0.65 ns. Clock is 10 ns. Slack is 9.35 ns. Easily met.

**DRC**: clean.
**LVS**: the extracted netlist has an XOR, an AND, and a flop connected exactly as the synthesis netlist says. Match.
**GDS**: about 15 kB of polygons.

That is one chip. A real one has a million more paths like this, and the tools handle them the same way.

---

## 10. Pitfalls

1. **Treating the flow as one-way.** Beginners run synthesis, then placement, then routing, see a timing failure, and do not know what to do. The answer is almost always: go back. Change the RTL, the constraints, or the floorplan, and rerun.
2. **Writing SDC too late.** Synthesis without a clock constraint produces a netlist optimised for nothing. Write the SDC on the same day you write the RTL.
3. **Confusing LEF and LIB.** LEF is shape (for placement and routing). LIB is behaviour and timing (for synthesis and STA). Both come from the PDK; both are needed; neither replaces the other.
4. **Assuming simulation passing means the chip works.** Simulation checks function with zero-delay gates. Timing, power, DRC, and LVS are all separate checks, and any one failing means a dead chip.
5. **Ignoring the FPGA step.** It feels like extra work. It is the cheapest bug-finding you will ever do.
6. **Not reading the PDK documentation.** Every PDK has quirks (SKY130 has a famous one: `li1` is a real routing layer that many tools were not built for). An hour reading the design rules manual saves days later.
7. **Thinking the open source flow is a toy.** Tiny Tapeout has shipped thousands of designs through it and Google has taped out real chips with it. The concepts are the same as the commercial tools.

---

## 11. Exercises

### Easy

**E1.** List the flow steps in order and, for each, name one input file format and one output file format.

*Answer:* RTL (in: spec; out: .v), lint (in: .v; out: warnings), synthesis (in: .v, .lib, .sdc; out: netlist .v), floorplan (in: netlist, .lef; out: .def), power plan (in: .def; out: .def), placement (in: .def; out: .def), CTS (in: .def; out: .def and netlist), routing (in: .def; out: .def / .gds), extraction (in: .def or .gds; out: .spef), STA (in: netlist, .lib, .sdc, .spef; out: reports, .sdf), DRC (in: .gds; out: violations), LVS (in: .gds, netlist; out: match report), antenna (in: .gds; out: violations), signoff (in: everything; out: a decision), tapeout (in: .gds; out: a chip).

**E2.** Which file tells the placer how big a NAND gate is, and which file tells the STA tool how slow it is?

*Answer:* `.lef` gives the size (`SIZE 1.38 BY 2.72`). `.lib` gives the delay tables.

**E3.** Why is a FPGA design not "taped out"?

*Answer:* The FPGA chip already exists. The flow produces a bitstream that configures its programmable LUTs and switches. No masks or fabrication are involved.

### Medium

**M1.** A DEF file has `UNITS DISTANCE MICRONS 1000` and a component at `PLACED ( 41400 13600 )`. Rows are 2.72 micrometres tall and start at y = 10.88 micrometres. Which row is the component in, and is it a flipped row?

*Answer:* 13600 units is 13.6 micrometres. (13.6 - 10.88) / 2.72 = 1.0, so it is in ROW_1 (the second row, counting from 0). In the example DEF, ROW_1 has orientation FS (flipped south), so yes, the component would be placed with FS orientation to match.

**M2.** Explain, in your own words, why STA runs more than once in the flow and what changes between runs.

*Answer:* STA needs delays, and delays depend on wires and clock arrival times, which are unknown until later steps. After synthesis, wires are estimated from a statistical model (wire load model) and the clock is ideal (zero skew). After placement, wire lengths are estimated from cell positions. After CTS, the clock has real skew and insertion delay. After routing and extraction, wires have measured R and C from SPEF. Each run is more accurate; only the last is trusted for signoff.

**M3.** Your `.lib` says a NAND2 has delay 0.05 ns at 0.001 pF load and 0.20 ns at 0.1 pF load. The SPEF after routing says the net on its output has 0.05 pF. Roughly what delay will STA use, and what could you do if that is too slow?

*Answer:* Linear interpolation between the table points: 0.05 pF is about halfway (on a log scale closer to the upper point, but a simple linear estimate gives around 0.12 to 0.13 ns; the real tool interpolates on the table's axis). Fixes: upsize the cell to `nand2_2` or `nand2_4` (more drive, flatter curve), or move the driven cells closer to reduce the capacitance, or insert a buffer.

### Hard

**H1.** The antenna check exists because of a manufacturing effect, not a design error. Explain the mechanism and why "connect the wire through a higher metal layer" fixes it.

*Answer:* Metal layers are patterned in sequence, bottom to top. While layer N is being plasma-etched, every piece of metal on layer N that is already connected to a gate but not yet to a diffusion (source/drain, which can leak charge to substrate) collects charge from the plasma. The charge has nowhere to go except through the thin gate oxide, which can be damaged if the collected charge (proportional to metal area) is large relative to the oxide area (gate area). If the long wire is broken and the two halves are joined on a higher layer, then at the time layer N is etched, the piece attached to the gate is short (small area, little charge), and the long piece is not yet connected to anything. By the time the higher layer joins them, the gate is also connected to a drain through other routing, giving the charge a safe path.

**H2.** A company wants to move a design from a commercial flow at 28 nm to the open source flow on SKY130 for a low-volume product. List five things that will change beyond the tool names.

*Answer:* (1) The PDK: new .lib, .lef, DRC decks; every constraint must be re-derived. (2) Achievable clock frequency drops several times (130 nm is much slower than 28 nm), so the architecture may need re-pipelining or a lower spec. (3) Area grows by roughly (130/28)^2, about 20 times, so a 1 mm^2 design becomes 20 mm^2 and may not fit the shuttle's die size. (4) Power per operation rises. (5) IO voltage is 1.8 V or 3.3 V rather than 0.9 V, so the board changes. (6) No mature CDC tool or SpyGlass-equivalent, so more review discipline. (7) Available IP (SRAM, PLL, SerDes) is far more limited on SKY130. Any five of these.

**H3.** Sketch the ASCII flow diagram from memory, then annotate each arrow with the file format that crosses it. Compare with section 2 and section 4.

*Answer:* Compare your version with the diagram in section 2. The arrows carry: .v (RTL to lint and synthesis), .v netlist (synthesis to floorplan), .def (through all PnR steps), .spef (extraction to STA), .sdf (STA to gate simulation), .gds (routing to DRC/LVS/tapeout).

---

## 12. Where this shows up in a real chip

Every commercial chip, from the microcontroller in a washing machine to a phone processor, goes through exactly these steps. What changes is scale and the number of people. A mobile SoC (System on Chip) at 3 nm might have 500 engineers spread over the roles in section 5, a flow that takes a week of compute per iteration on a thousand-core server farm, and a tapeout checklist with thousands of items. A Tiny Tapeout design goes through the identical steps in twenty minutes on a laptop. When you interview for a physical design or verification role, the interviewer will expect you to be able to draw the section 2 diagram and explain what each file format is for. When you are on the job, you will spend most of your time in one or two boxes of that diagram, but you will constantly need to talk to the people in the boxes above and below you, and the vocabulary in this chapter is the shared language.

The next chapter, `02-synthesis.md`, opens the first box and shows exactly what Yosys does to your Verilog.
