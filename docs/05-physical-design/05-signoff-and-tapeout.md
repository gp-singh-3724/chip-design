# Signoff and tapeout

**What you will learn**
- The signoff checks: DRC, LVS, parasitic extraction, signoff STA with SPEF, power analysis, IR drop, electromigration, formal equivalence, gate-level simulation with SDF.
- What is inside a GDSII file.
- The tapeout checklist, and what happens at the fab afterwards: masks, lithography, wafers, dicing, packaging, test.
- Shuttle runs and multi-project wafers, Tiny Tapeout step by step, and the Efabless chipIgnite programme.
- Bring-up: what to do on the day your chip arrives.

**Prerequisites**
- The four previous chapters in this directory. This chapter assumes you know what a netlist, a `.def`, a SPEF, and a timing path are.
- You have simulated a Verilog design and produced a VCD waveform file at least once.

---

## 1. Why signoff exists

Every step of the flow can make mistakes, and every tool trusts the output of the previous one. The router trusts that the placer's cells do not overlap. STA trusts that the netlist matches the RTL. The fab trusts that the polygons obey its rules. Signoff is where you stop trusting and start verifying, with independent tools where possible, before spending money that cannot be recovered.

The cost of a mistake found:

| Found during | Cost |
|---|---|
| RTL simulation | Minutes |
| Synthesis or PnR | Hours |
| Signoff | Days |
| After tapeout, before silicon | A new mask set: lakhs of rupees for SKY130 shuttles, crores for a full mask set, tens of crores at 5 nm |
| On the bench | The above plus 3 to 6 months of schedule |
| In customers' hands | Recall. Companies have gone bankrupt from this. |

Signoff is the last cheap place.

---

## 2. DRC: design rule check

The fab's process can only reliably print shapes above a certain size and above a certain distance from each other. The **design rules** encode those limits. A DRC tool takes the GDS and checks every polygon against every rule.

### 2.1 The main rule types

```
   min width           min spacing          enclosure               min area
   +------+            +---+   +---+        +-----------+           +-+
   |      |            |   |   |   |        |  +-----+  |           | |  too small,
   |      |<-- w -->   |   |<s>|   |        |  | via |  |           +-+  not allowed
   +------+            +---+   +---+        |  +-----+  |
                                            +-----------+
   w >= W_min          s >= S_min           metal must extend past
                                            via by >= E_min on each side
```

| Rule | SKY130 example | Why it exists |
|---|---|---|
| Minimum width | met1 >= 0.14 um | Narrower lines may break or not print |
| Minimum spacing | met1 to met1 >= 0.14 um | Closer lines may short after lithography blur |
| Enclosure | met1 must extend >= 0.03 um past an mcon via cut (0.06 um on at least two opposite sides) | A via at the edge of a wire may miss the wire after alignment error |
| Minimum area | met1 area >= 0.083 um^2 | Tiny islands lift off during processing |
| Density | met1 between 35 and 70 percent in every 700 um window | Chemical-mechanical polishing needs uniform metal to polish flat |
| Well spacing | nwell to nwell >= 1.27 um | Wells at different potentials must not merge |
| Poly extension | poly must extend >= 0.13 um past diffusion | Otherwise the transistor's edge is ill-defined |
| Antenna | ratio limits, see chapter 4 | Gate oxide damage during etch |

There are several hundred rules in SKY130 and thousands in an advanced node.

### 2.2 Reading a DRC report

Magic's report (`reports/drc.rpt` in OpenLane):

```
met1 spacing < 0.14um (met1.2)
----------------------------------------
 123.450 45.670 123.590 45.810
 200.120 33.400 200.260 33.540

nwell to nwell spacing < 1.27um (nwell.2)
----------------------------------------
 50.000 60.000 51.270 61.000

[INFO]: COUNT: 3
```

Each block is one rule; each line is the bounding box of one violation. `met1.2` is the rule name in the design rules manual. Open the GDS in KLayout, go to the coordinate, and look. For a design produced by OpenLane with clean routing, the common causes are: fill cells missing (well gaps), a macro whose internal DRC was never clean, or metal density violations on a very sparse design (fixed by adding metal fill, which OpenLane does automatically for the final GDS).

KLayout's DRC engine reads the same GDS with a different rule deck (`.lydrc` script) and produces a `.lyrdb` marker database that you open in KLayout's marker browser. OpenLane runs both because they catch slightly different things.

### 2.3 Waivers

Sometimes a violation is known and acceptable: the fab's own pad cells violate a rule they have approved, or a density rule is violated at the die edge where the seal ring will be. A **waiver** is a written justification, reviewed and signed. At tapeout, every remaining violation must have a waiver, and the shuttle organiser (Tiny Tapeout, Efabless, or the fab's own service) will check.

---

## 3. LVS: layout versus schematic

DRC says the shapes are printable. It says nothing about whether they form the circuit you meant. LVS answers that.

### 3.1 How it works

```
   GDS polygons                          Synthesis netlist (.v)
        |                                        |
        v                                        v
   [ Extraction ]                          [ Convert to SPICE ]
   recognise transistors:                  each cell instance ->
   poly over diffusion = gate              its SPICE subcircuit
   trace connectivity of                   from the PDK
   metal, via, li1, contacts
        |                                        |
        v                                        v
   layout.spice                            schematic.spice
        |                                        |
        +------------->  [ Compare ]  <----------+
                              |
                              v
                     graph isomorphism:
                     same devices, same
                     connections, same
                     pin names?
                              |
                              v
                        MATCH / MISMATCH
```

**Extraction** (Magic's `extract` command in OpenLane) walks the polygons layer by layer. Where poly crosses diffusion inside an n-well it declares a PMOS transistor; outside, an NMOS. It follows every metal shape and via to build nets. The result is a SPICE netlist of thousands of transistors.

**Comparison** (Netgen) treats both netlists as graphs (devices are nodes, nets are edges) and tries to find a one-to-one mapping. It can match hierarchically (cell by cell, then the top) which is much faster and gives better error messages.

### 3.2 Reading an LVS report

Good:

```
Circuit 1 contains 1234 devices, Circuit 2 contains 1234 devices.
Netlists match uniquely.
Cells match uniquely.
```

Bad:

```
Circuit 1 contains 1234 devices, Circuit 2 contains 1232 devices.
NET mismatches: 4
Unmatched nets in circuit 1:
  VPWR
  VGND
Unmatched nets in circuit 2:
  vdd
  gnd
```

This one is the most common LVS failure in the open source flow: **power pin names**. The layout calls the supplies `VPWR` and `VGND` (the SKY130 cell pin names) and the Verilog netlist calls them `vdd` and `gnd`, or does not mention them at all. OpenLane handles this by writing a **powered netlist** (`pnl/`) with the power pins added to every cell, and by `VDD_NETS` / `GND_NETS` config variables. If you include a macro with different power pin names, you must tell the tool.

Other common causes: a net shorted by the router (DRC-clean but two nets touch through a via that should not be there, usually with a macro), a floating input on a cell that the netlist thinks is connected, or a hand-edited GDS.

---

## 4. Parasitic extraction and RC

Every wire has resistance R and capacitance C. Together they form a low-pass filter that delays and slows the signal edge.

```
   driver ---[R1]---+---[R2]---+---[R3]--- receiver
                    |          |          |
                   [C1]       [C2]       [C3]
                    |          |          |
                   GND        GND        GND
```

The time constant of a wire is roughly `R_total x C_total / 2` for a uniformly distributed line (the Elmore delay). For SKY130 met2, R is about 0.125 ohm per square and C about 0.1 fF per micrometre. A 1 mm wire (0.14 wide, so 7,000 squares) has R = 875 ohm and C = 100 fF: RC/2 = 44 ps. That is comparable to a gate delay, so it matters. A 3 mm wire has 9 times the delay (both R and C tripled), 390 ps, which is why long wires get buffers.

The extraction tool (OpenROAD's `rcx` in OpenLane, StarRC or Quantus commercially) reads the routed design and a **RC technology file** that gives per-layer resistance and capacitance to ground and to neighbouring wires, and writes a SPEF. The SPEF format was shown in chapter 1. It is produced per corner because metal thickness varies with process: OpenLane writes `nom`, `min`, and `max` SPEFs.

---

## 5. Signoff STA

The STA of chapter 3, run with:

- The final netlist (with hold buffers, fill, and everything).
- The SPEF for each RC corner.
- The `.lib` for each PVT corner.
- The signoff SDC (which may differ from the synthesis SDC: real IO delays from the board, real clock uncertainty from the oscillator datasheet).
- Propagated clocks.
- OCV derating.

Across all corners, the criteria are typically:

| Check | Criterion |
|---|---|
| Setup WNS | >= 0 at every corner (sometimes small negative at a corner the product excludes, with a waiver) |
| Hold WNS | >= 0 at every corner, no exceptions |
| Max transition | No violation (or only on unused outputs) |
| Max capacitance | No violation |
| Max fanout | No violation |
| Unconstrained paths | Zero (every endpoint has a clock) |
| Clock skew | Reported, within target |

OpenLane's `29-openroad-stapostpnr/summary.rpt` gives a table of these per corner. Look there first after every run.

---

## 6. Power analysis

### 6.1 The two kinds of power

**Static (leakage) power** flows whether or not anything switches. Every transistor leaks a little when off. Sum over all cells: `P_static = sum(cell_leakage_power)` from the `.lib`, scaled by voltage and temperature. On SKY130 it is small (microwatts for a Tiny Tapeout tile). On 5 nm it can be half the total.

**Dynamic power** is the energy to charge and discharge capacitances when signals switch:

```
    P_dynamic = alpha x C x V^2 x f
```

- `alpha` is the **activity factor**: the fraction of clock cycles on which the net toggles. A clock net has alpha = 1 (actually 2, one rising and one falling, but conventions vary). A data net in a busy datapath might be 0.2. A configuration register 0.
- `C` is the total capacitance on the net (wire plus the input pins it drives).
- `V` is the supply voltage.
- `f` is the clock frequency.

Plus **internal power** (the short-circuit current while both PMOS and NMOS are partly on during a transition), which comes from the `.lib` internal_power tables.

### 6.2 Where alpha comes from

The `.lib` gives C. The SDC gives f. V is known. `alpha` is the unknown, and it depends entirely on what the chip is doing. Two ways to get it:

1. **Guess.** `set_power_activity -input -activity 0.1` tells OpenSTA to assume every input toggles 10 percent of cycles and propagate probabilities through the logic. Rough, but quick.
2. **Simulate.** Run a realistic workload in a gate-level simulation and dump every net's toggles to a **VCD** (Value Change Dump) file, or the more compact **SAIF** (Switching Activity Interchange Format). The power tool reads the toggle counts and computes exact per-net alphas.

```tcl
# OpenSTA with a VCD from gate-level simulation
read_liberty sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog final/nl/counter.nl.v
link_design counter
read_sdc counter.sdc
read_spef final/spef/nom/counter.nom.spef
read_vcd -scope tb/dut counter.vcd
report_power
```

```
Group                  Internal  Switching    Leakage      Total
                          Power      Power      Power      Power (Watts)
----------------------------------------------------------------
Sequential             4.12e-05   6.30e-06   1.80e-09   4.75e-05
Combinational          1.23e-05   1.95e-05   4.20e-09   3.18e-05
Clock                  2.87e-05   1.10e-05   3.00e-10   3.98e-05
----------------------------------------------------------------
Total                  8.22e-05   3.68e-05   6.30e-09   1.19e-04
                          69.1%      30.9%       0.0%
```

Notice the clock group: a third of the power in a counter, and that fraction grows with flop count. This is why clock gating exists.

### 6.3 Why power matters at signoff

- The package has a thermal limit. Exceed it and the chip overheats.
- The power pads and PDN are sized for a current. Exceed it and IR drop and EM get worse.
- For a battery product, it is the product spec.
- For a Tiny Tapeout design, the concern is that your tile's current draw fits the shared power budget of the chip, which the organisers check.

---

## 7. IR drop analysis

Chapter 4 gave the intuition. Signoff IR drop analysis computes it exactly: build a resistor network from the PDN geometry (every strap, rail, via), attach a current source at each cell drawing its average (static analysis) or instantaneous (dynamic analysis) current, solve the network, and report the voltage at every cell.

OpenROAD's `psm` (power supply model) does static IR analysis; OpenLane runs it as `OpenROAD.IRDropReport`:

```
########## IR report #########
Worstcase voltage: 1.79e+00 V
Average voltage: 1.80e+00 V
Average IR drop: 3.21e-03 V
Worstcase IR drop: 1.15e-02 V
```

An 11.5 mV worst drop on 1.8 V is 0.6 percent, fine. Signoff limits are usually 2 to 5 percent of the supply. If the drop is higher, the fix is more straps or wider straps (chapter 4).

Commercial dynamic IR tools (Ansys RedHawk, Cadence Voltus) simulate the transient current from a VCD and find the worst instant, which is often when a large bus switches all at once. That is beyond the open source flow today.

---

## 8. Electromigration check

Also from the PDN model: the current in each strap and via, compared with the process's limit (SKY130 gives about 0.35 mA per micrometre of width for met1 at 110 C, more for thicker layers). Commercial tools report each violating segment. OpenROAD reports maximum current per layer in the same `psm` output. On low-current designs this is never a problem; on a 1 A chip it sets the strap widths.

---

## 9. Formal equivalence checking

Synthesis, timing repair, CTS, and ECOs all modify the netlist. Each is supposed to preserve function. **Equivalence checking** proves it mathematically, without simulation.

The tool takes the RTL (golden) and the final netlist (revised), matches up the flops (by name, which is why keeping register names through synthesis matters), and then for each flop proves that the combinational logic feeding it computes the same function in both designs, using SAT solvers or BDDs (binary decision diagrams). If it can prove all of them, the designs are equivalent for all inputs. If not, it gives a counterexample: an input pattern where they differ.

Commercial: Synopsys Formality, Cadence Conformal LEC. Open source: Yosys `eqy` (equivalence checking with Yosys), which works for small to medium designs:

```
# eqy config: compare RTL and final netlist
[gold]
read_verilog -sv counter.v
prep -top counter

[gate]
read_liberty -lib sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog counter.nl.v
prep -top counter

[strategy basic]
use sat
depth 10
```

If equivalence fails and you did not hand-edit anything, the usual cause is an optimisation the tool made that is only valid under an assumption (a `unique case`, an undriven input that the tool treated as a constant, an X in the RTL that synthesis resolved one way and simulation the other).

---

## 10. Gate-level simulation with SDF

Formal equivalence checks function but not timing. Gate-level simulation (GLS) checks both, by simulating the final netlist with every cell's actual delay from the SDF file:

```
iverilog -g2012 -o gls \
    -DFUNCTIONAL -DUNIT_DELAY=#1 \
    tb.v final/nl/counter.nl.v \
    $PDK_ROOT/sky130A/libs.ref/sky130_fd_sc_hd/verilog/primitives.v \
    $PDK_ROOT/sky130A/libs.ref/sky130_fd_sc_hd/verilog/sky130_fd_sc_hd.v
```

with, in the testbench:

```verilog
initial begin
    $sdf_annotate("final/sdf/max/counter.max.sdf", dut);
end
```

The `$sdf_annotate` system task reads the SDF and sets each cell's `specify` block delays. Now the simulation shows real propagation delays, and if a path violates setup or hold at the chosen corner, the flop's model prints a timing violation warning and outputs X.

GLS is slow (10 to 100 times slower than RTL simulation) and its main uses are:

- Confirming that the reset sequence works with real delays (X propagation at power-up is a classic GLS-only bug).
- Confirming that the STA constraints were right: if GLS shows a violation STA did not, a false path or multicycle path was wrong.
- Producing the VCD for power analysis.

Run GLS at the `max` (slow) corner for setup and `min` (fast) for hold, on at least the main functional test.

---

## 11. The GDSII file

GDSII is a binary format from 1978 that every fab still accepts. Its structure:

```
   Library
     units (1 database unit = 0.001 um is typical)
     Structure "counter"                    (a cell)
       Boundary  layer 68 datatype 20  [polygon points]   (met1)
       Boundary  layer 69 datatype 20  [polygon points]   (met2)
       Path      layer 68 datatype 20  width  [centreline points]
       SRef      "sky130_fd_sc_hd__nand2_1"  at (x, y)   (instance)
       ARef      "sky130_fd_sc_hd__fill_1"  array 10 x 1 (instance array)
       Text      layer 68 datatype 5  "clk" at (x, y)    (label)
     Structure "sky130_fd_sc_hd__nand2_1"
       Boundary  layer 66 datatype 20 ...    (poly)
       Boundary  layer 65 datatype 20 ...    (diffusion)
       ...
```

Layers are numbers; the PDK's **layer map** tells you that 68/20 is met1 drawing, 68/5 is met1 label, 68/44 is met1 pin. Cells are hierarchical: the top structure references the standard cells, which contain the polygons. A Tiny Tapeout tile is a few megabytes; a full SoC is tens of gigabytes, and the newer **OASIS** format compresses better, but GDS remains the exchange standard.

You can inspect the layer list and cell hierarchy in KLayout, and read it programmatically with the `gdstk` or `klayout` Python packages.

---

## 12. The tapeout checklist

Every organisation has one. A representative version for a small digital design:

**Design**
- [ ] RTL frozen, tagged in version control, with the git hash recorded in the GDS as a text label or in the design's ID register.
- [ ] All functional tests pass in RTL simulation.
- [ ] Lint clean, or every warning reviewed.
- [ ] Every CDC crossing has a synchroniser, reviewed.
- [ ] FPGA prototype ran the real workload.

**Synthesis and constraints**
- [ ] SDC reviewed by a second person. Every false path and multicycle path justified in a comment.
- [ ] No latches.
- [ ] Formal equivalence RTL vs final netlist passes.

**Physical**
- [ ] Utilisation and density within the shuttle's requirements.
- [ ] Zero routing DRC from the router.
- [ ] Zero antenna violations.
- [ ] All fill, tap, decap inserted.
- [ ] Power pins connected; LVS passes on the powered netlist.

**Signoff**
- [ ] DRC clean in Magic and KLayout, or all violations waived in writing.
- [ ] LVS clean.
- [ ] Setup and hold met at all corners with propagated clocks and OCV.
- [ ] No max transition, max capacitance, or max fanout violations.
- [ ] IR drop below limit.
- [ ] Power within budget.
- [ ] GLS passes at min and max corners with SDF.
- [ ] GDS XOR between Magic and KLayout streamouts is empty (they agree).
- [ ] GDS passes the shuttle organiser's precheck.

**Administrative**
- [ ] Shuttle submission form complete: pinout, power domains, design description.
- [ ] Export control and licence declarations (open source shuttles require an open licence for the design).
- [ ] Bring-up plan and test board design started.

Only when every box is ticked does the tapeout lead push the button. On a big chip this list has a thousand items and the review takes a week.

---

## 13. What happens at the fab

At intuition level, because the details are a separate discipline:

### 13.1 Masks

For each layer in the GDS, the fab (or a mask shop) makes a **photomask**: a quartz plate with the layer's pattern in chrome. For SKY130, about 40 layers, so about 40 masks. Masks cost from a few lakh rupees each on an old node to a crore or more at advanced nodes with extreme ultraviolet, which is why a full mask set is the dominant fixed cost and why shuttles exist.

### 13.2 Wafers and lithography

A **wafer** is a disc of pure silicon, 200 mm across for SKY130 (300 mm for modern nodes). The chip is built up in dozens of steps, each of which is roughly:

1. Deposit a layer (oxide, metal, polysilicon).
2. Coat with photoresist.
3. Shine ultraviolet light through the mask onto the resist (**lithography**). The mask pattern is stepped across the wafer, one die at a time, hundreds of times.
4. Develop the resist, leaving the pattern.
5. Etch away the exposed material (or implant dopants through the openings).
6. Strip the resist, polish flat.

Repeat for every layer, bottom (wells) to top (met5 and the passivation). The whole sequence takes 2 to 3 months for SKY130.

### 13.3 Wafer test, dicing, packaging

A **wafer prober** touches needles onto the pads of every die and runs a short test. Failing dies are marked. The wafer is then cut along the scribe lines with a diamond saw (**dicing**). Good dies are glued into a **package** (a plastic or ceramic body with metal legs or balls), and thin gold or copper **bond wires** are attached from each pad to a package lead. The package is sealed.

Alternatively, some shuttles deliver bare dies or dies on a **chip carrier** board for you to wire-bond yourself, which is cheaper.

### 13.4 Final test

Packaged chips are tested again, on automatic test equipment, with a program that applies the scan test vectors generated during signoff and checks the outputs. Chips that pass are binned by speed and shipped. For a Tiny Tapeout chip, the "test" is the organisers plugging one into the demo board and checking that the mux selects each project; the real test is up to you.

---

## 14. Shuttle runs and MPW

A **multi-project wafer** (MPW) or **shuttle** puts many designs from many customers on one mask set and one wafer. The mask cost is shared. Each participant gets a slot of a fixed size and receives a few dozen packaged chips a few months later. This is the only affordable route to silicon for students, startups, and researchers.

```
   One reticle (the area printed per lithography step):

   +--------+--------+--------+--------+
   | proj A | proj B | proj C | proj D |
   +--------+--------+--------+--------+
   | proj E | proj F | proj G | proj H |
   +--------+--------+--------+--------+
   | proj I | proj J | proj K | proj L |
   +--------+--------+--------+--------+

   Repeated over the wafer. Each project gets its dies after dicing.
```

Shuttle providers: Europractice and MOSIS (university programmes on commercial nodes), the fabs' own MPW services (TSMC CyberShuttle, GlobalFoundries), and for open PDKs, the programmes below.

---

## 15. Tiny Tapeout, step by step

**Tiny Tapeout** takes the shuttle idea further: instead of a whole reticle slot, you get a **tile** of about 160 by 100 micrometres on a chip shared with a few hundred other projects. All tiles connect to a common set of pins through a multiplexer, and the demo board lets you select which project drives the pins. The cost is low enough for an individual (roughly the price of a mid-range phone for one tile plus a board), and the flow is fully automated on GitHub.

### 15.1 The template

1. Go to the Tiny Tapeout website, find the current shuttle, and use the "Verilog template" repository as a GitHub template to create your own.
2. The repository contains:
   - `src/project.v`: your top module. It must be named `tt_um_<yourname>_<project>` and have exactly this interface:

```verilog
module tt_um_example (
    input  wire [7:0] ui_in,    // dedicated inputs
    output wire [7:0] uo_out,   // dedicated outputs
    input  wire [7:0] uio_in,   // bidirectional pins, input side
    output wire [7:0] uio_out,  // bidirectional pins, output side
    output wire [7:0] uio_oe,   // bidirectional enable: 1 = output
    input  wire       ena,      // 1 when your project is selected
    input  wire       clk,
    input  wire       rst_n     // active low reset
);
```

   - `src/config.json`: the OpenLane configuration. The die area, PDN, and pin positions are set by the template; you mainly edit `VERILOG_FILES` and `CLOCK_PERIOD`.
   - `info.yaml`: project name, author, description, pinout documentation, clock frequency, tile count. The organisers read this to build the datasheet.
   - `docs/info.md`: a description of how to use your chip, which goes in the printed datasheet.
   - `test/`: a cocotb testbench that runs in CI.
   - `.github/workflows/`: actions that run the tests, harden the design with OpenLane, run the precheck, and produce the GDS and a 3D render.

3. Write your design in `src/`, list the files in `config.json`, describe pins in `info.yaml`.

### 15.2 Constraints

- **Area**: one tile. If your design does not fit, `info.yaml` can request 2, 4, 6, or 8 tiles at higher cost. The synthesis area report tells you early: aim for under 50 percent utilisation of the tile.
- **Clock**: provided from the board, typically up to 50 MHz reliably, with 66 MHz the documented maximum. Set `CLOCK_PERIOD` in `config.json` accordingly (20 ns for 50 MHz).
- **Pins**: 8 in, 8 out, 8 bidirectional. No analogue unless you buy an analogue tile on an analogue shuttle.
- **Power**: shared 1.8 V. No power gating, no separate domains.
- **Reset**: `rst_n` is driven by the board. Use it synchronously or asynchronously as you like, but use it.
- **`ena`**: high when your project is selected. You may ignore it (the template does) since the mux disconnects unselected projects.
- **No latches, no tristates internally** (the `uio_oe` pins are the only tristate mechanism), no `initial` values on flops, all outputs driven.

### 15.3 Running the flow locally and in CI

Locally, with OpenLane 2 installed (chapter 6):

```
cd my-tt-project
pip install -r tt/requirements.txt
./tt/tt_tool.py --create-user-config
./tt/tt_tool.py --harden
./tt/tt_tool.py --print-stats
./tt/tt_tool.py --print-warnings
```

`--create-user-config` writes `src/user_config.json` with the tile geometry. `--harden` runs OpenLane. `--print-stats` shows utilisation and cell count. Pushing to GitHub runs the same thing in Actions; the results appear as artifacts on the workflow run, including a PNG render of your layout.

### 15.4 Precheck and submission

The precheck (run in CI as the `precheck` job) verifies: module name, pin list, no DRC, no LVS mismatch, no antenna violations, power pins correct, fill present, the GDS is within the tile, and `info.yaml` is complete.

When the precheck is green, go to the Tiny Tapeout site, log in with GitHub, choose your repository, and submit. Pay for the tile(s). Optionally buy the demo board and a breakout board at the same time.

### 15.5 Timeline and what you receive

- Shuttle deadline: about every 3 to 4 months.
- Tapeout to chips back: about 6 to 9 months (fab time plus packaging plus assembly onto the carrier).
- You receive: a small board holding the chip (a QFN package with all projects inside), and if ordered, the demo board with a microcontroller that configures the mux, provides the clock, and exposes the pins on headers.

### 15.6 Cost (indicative, changes by shuttle)

| Item | Approximate |
|---|---|
| One tile | 4,000 to 10,000 rupees (tens of US dollars) |
| Each extra tile | Similar per tile |
| Demo board | About 10,000 rupees |
| Breakout / PCB | A few thousand rupees |

Check the current shuttle page; prices and tile size change.

---

## 16. Efabless and chipIgnite

**Efabless** ran the first open source shuttles on SKY130 (the Google-funded **Open MPW** programme, free for open source designs, 2020 to 2023) and then the paid **chipIgnite** programme. The vehicle was **Caravel**, a harness chip with a RISC-V management core, 38 GPIO pads, and a user project area of about 10 square millimetres into which you dropped your design as a macro. You got about 100 to 300 packaged chips for roughly 10,000 US dollars (around 8 lakh rupees), which for a startup is remarkably cheap.

Efabless ceased operations in 2025. Tiny Tapeout has continued to run shuttles through direct arrangements with fabs (SkyWater, and IHP's open 130 nm SiGe process in Germany), and the Caravel harness remains open source for anyone who arranges their own fab slot. The lesson of the last few years is that the shuttle landscape changes; check what is currently available before planning a project around a particular programme.

---

## 17. Bring-up: when your chip arrives

### 17.1 Before it arrives

Design the test board while the chip is in fab. For Tiny Tapeout, the demo board is that, but you still need to plan what you will connect to the 24 pins: LEDs, a logic analyser, a serial adapter, whatever your design needs. Write the bring-up plan: a numbered list of tests from "does it draw a sane current" to "does the full application work".

### 17.2 First power-on

1. Visual inspection under a magnifier: bent pins, solder bridges.
2. Multimeter continuity: no short between VDD and VSS.
3. Power supply with **current limit** set to a few tens of milliamps. Turn on. Read the current. A dead short trips the limit (chip or board is bad). Zero current is also suspicious (open bond wire, wrong pinout). A few milliamps is what you hope for.
4. Apply the clock. Current should rise slightly (dynamic power). Confirm with an oscilloscope that the clock reaches the pin.
5. Release reset.

### 17.3 Blinking an LED

If your design has any output that toggles on its own (a counter's MSB is the classic), watch it on an LED or scope. The first time it blinks is a milestone worth a photo. If it does not:

- Is `ena` high (the right project selected)?
- Is reset actually released (check the pin with a scope)?
- Is the clock present at the expected frequency?
- Is the output enable set correctly for bidirectional pins?

### 17.4 Characterising

Now measure what STA predicted:

- **Maximum frequency.** Increase the clock until the design fails (wrong output, or a built-in self-check fails). Compare to the signoff f_max. Silicon is usually faster than the slow-corner STA (because most chips are near typical), so expect 1.3 to 2 times the signed-off frequency at room temperature.
- **Voltage margin.** Lower VDD until it fails. Raise it (within the process's absolute maximum) and see f_max improve.
- **Temperature.** A hair dryer or freezer spray on the package, watching f_max.
- **Power.** Current versus frequency gives a line whose slope is C x V^2 (dynamic) and whose intercept is leakage. Compare to the power report.
- **Functionality.** Every feature, every corner case from the test plan. Log everything. Silicon bugs that are found and understood become the next revision's fixes; bugs found and not understood become the next revision's bugs.

### 17.5 When it does not work

Most first chips have at least one bug. The approach: isolate. Can you get any output? Any flop to toggle? If the chip is dead, use the scan chain or debug port if you built one (you should). If some features work, find the boundary between working and not. Compare against GLS with SDF at the corner that matches your measured conditions. Common causes in order: reset or clock problem on the board, a CDC bug, an IO pin configured wrong, an unconstrained path, and, rarely, a real fab defect (which shows as one chip failing while others pass).

---

## 18. Pitfalls

1. **Running DRC only in one tool.** Magic and KLayout decks differ. Both are required by every shuttle precheck.
2. **LVS on the unpowered netlist.** The synthesis netlist has no power pins. LVS against it will fail or, worse, pass while missing a real power short. Use the powered netlist.
3. **Trusting an activity-factor guess for power.** A 0.1 guess can be off by 3 times either way. Use a VCD from a realistic test.
4. **Skipping GLS because "STA is exhaustive".** STA trusts the SDC. GLS is the check on the SDC.
5. **No version tag in the silicon.** When you have three revisions on the bench, you will not remember which is which. Put a read-only ID register in the design.
6. **No bring-up plan until the chip arrives.** The six months of fab time are when to build the board and write the tests.
7. **Powering on without a current limit.** A shorted chip on an unlimited supply becomes a burnt chip and a burnt board.
8. **Taping out without an FPGA run.** Repeated because it is the cheapest bug-finder and the most often skipped.

---

## 19. Exercises

### Easy

**E1.** Two met1 wires are 0.12 micrometres apart. Which rule do they violate, and what would the fab risk if it printed them?

*Answer:* Minimum spacing (met1 to met1 >= 0.14). The lithography blur could merge them into a short.

**E2.** What is the difference between what DRC checks and what LVS checks? Give one bug each would find that the other would miss.

*Answer:* DRC checks geometry against manufacturing rules; LVS checks that the geometry implements the intended circuit. DRC finds two wires too close (LVS does not care about spacing). LVS finds two nets shorted by a legally drawn via (DRC sees a legal via).

**E3.** A net has C = 50 fF, switches on 20 percent of cycles at 50 MHz, V = 1.8 V. Dynamic power?

*Answer:* P = 0.2 x 50e-15 x 1.8^2 x 50e6 = 0.2 x 50e-15 x 3.24 x 5e7 = 1.62e-6 W = 1.62 microwatts.

### Medium

**M1.** LVS reports "Circuit 1 contains 1234 devices, Circuit 2 contains 1232 devices" and two unmatched nets. List, in order of likelihood, three causes and how you would confirm each.

*Answer:* (1) Power pin naming mismatch: check whether the unmatched nets are VPWR/VGND vs vdd/gnd; confirm by comparing pin names in the LEF and the netlist. (2) Two decap or fill cells present in the layout but absent from the netlist (2 extra devices): check the device counts by cell type in the report. (3) A macro with a different power pin name or a floating pin: check the macro instance in the report. Run Netgen with `-verbose` and open the layout at the unmatched net to confirm.

**M2.** Explain why gate-level simulation with SDF can find a bug that STA cannot, and give a concrete example.

*Answer:* STA checks every path but only the paths the SDC tells it to check. If the SDC declares a false path that is not actually false, STA skips it. GLS with SDF simulates real delays on all paths regardless of constraints, so if the "false" path is exercised and violates setup, the flop model flags it and outputs X. Example: `set_false_path -from test_mode`, but `test_mode` is actually toggled at runtime by software; the resulting path is never checked by STA, and GLS with a test that toggles it shows the X.

**M3.** Your chip's signoff STA says f_max = 60 MHz at the ss corner. On the bench at 25 C and 1.8 V it works to 105 MHz. Is this expected? What would you conclude if it only worked to 40 MHz?

*Answer:* Expected: the ss_100C_1v60 corner is much slower than a typical die at room temperature; 1.5 to 2 times is normal. At 40 MHz, something is wrong: possible causes are IR drop on the board or package lowering the actual VDD, a board clock with much more jitter than the uncertainty assumed, an unconstrained or false-path-hidden critical path, or an IO timing problem (the failing path might be an in2reg path where the board's input timing is worse than the SDC assumed).

### Hard

**H1.** Compute the total dynamic power of a 1,000-flop design at 50 MHz, 1.8 V, where each flop's clock pin is 2.5 fF, the clock tree wire is 20 pF total, the average data net is 15 fF with alpha 0.15, and there are 5,000 data nets. Then explain what clock gating would do to this number if 80 percent of the flops are idle 90 percent of the time.

*Answer:* Clock: C = 1000 x 2.5 fF + 20 pF = 22.5 pF, alpha = 1 (one full toggle pair per cycle; using the convention P = C V^2 f for a clock). P_clk = 22.5e-12 x 3.24 x 50e6 = 3.65 mW. Data: C = 5000 x 15 fF = 75 pF, alpha 0.15: P_data = 0.15 x 75e-12 x 3.24 x 50e6 = 1.82 mW. Total about 5.5 mW. With clock gating on 80 percent of flops that are idle 90 percent of the time, the clock capacitance seen by the switching clock drops: 800 flops' pins (2 pF) plus their share of the tree (say 16 pF) are gated off 90 percent of the time, so effective clock C = 22.5 - 0.9 x 18 = 6.3 pF, P_clk = 1.02 mW. Data power also falls because idle flops' outputs do not toggle. Total roughly 2.5 mW: clock gating more than halved it.

**H2.** Write a bring-up plan for a Tiny Tapeout design that is an 8-bit UART transmitter: `ui_in` is the byte, `ui_in` bit 7 rising edge starts transmission, `uo_out[0]` is the serial output at 9600 baud from a 10 MHz clock. Number each step, state the expected observation, and state what you would conclude from each possible failure.

*Answer:* (1) Visual and continuity, expect no shorts. (2) Power at 20 mA limit, expect 1 to 5 mA; over limit means board or package short, zero means open. (3) Select project on demo board, apply 10 MHz clock, check with scope at clock pin; no clock means board configuration. (4) Release reset, check `uo_out[0]` idles high (UART idle); low means reset not released or output stuck, check `uio_oe` and `ena`. (5) Set `ui_in[6:0]` to 0x55, pulse bit 7, expect a start bit (low for 104 us), 8 data bits alternating, stop bit on scope; no activity means the edge detector or baud counter is broken, wrong bit timing means the clock divider constant assumed a different clock, wrong data means bit order. (6) Connect to a USB serial adapter at 9600, expect 'U' in a terminal. (7) Sweep clock from 5 to 50 MHz noting that baud scales with it; find the frequency where bits become corrupt, compare to STA. (8) Sweep VDD 1.5 to 2.0 V at 10 MHz. (9) Record current at each point.

**H3.** Describe the full sequence of events between "I push the submit button on Tiny Tapeout" and "an LED blinks on my desk", naming every party involved and estimating the time of each stage.

*Answer:* Submission closes (day 0); organisers merge all projects into the shuttle GDS with the mux and run full-chip DRC/LVS (1 to 2 weeks); the shuttle GDS goes to the fab (SkyWater or IHP) which makes masks (3 to 4 weeks) and processes wafers (8 to 12 weeks); wafers are diced and dies packaged by an assembly house (3 to 5 weeks); packaged chips are mounted on carrier boards and tested by the organisers (2 to 4 weeks); boards are shipped to participants, with customs for India adding 1 to 3 weeks; you plug it into the demo board, select your project, and blink the LED. Total 6 to 9 months.

---

## 20. Where this shows up in a real chip

Signoff at a large company is a formal gate with a named owner for every check. A physical verification engineer runs Calibre DRC and LVS on the full chip, which for a big SoC takes a day on hundreds of cores and produces reports that are reviewed violation by violation. The timing team runs PrimeTime across all corners and modes and presents a summary to the tapeout review board. Power integrity engineers run RedHawk dynamic IR analysis on the worst-case switching scenario from emulation. The DFT (design for test) team confirms scan coverage is above 99 percent so the fab's testers can find defective dies. The equivalence team runs Formality on every block. Then the tapeout lead, the project manager, and often a vice president sign a physical document, and the GDS is uploaded to the fab's secure server. Six months later, the bring-up lab receives the first wafers, and a post-silicon validation team of dozens works in shifts running the same bring-up steps you would on your Tiny Tapeout board, with better equipment. The process is identical; the scale is not.

Next: `06-openlane-walkthrough.md`, a hands-on tutorial through the whole thing.
