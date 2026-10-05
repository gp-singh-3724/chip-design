# Floorplanning, placement, clock tree, and routing

**What you will learn**
- The geometry of a chip: die, core, IO ring, pads, rows, sites.
- Floorplanning decisions: utilisation, aspect ratio, macro placement, halos.
- Power planning: rings, straps, rails, and the intuition behind IR drop and electromigration.
- Placement in its three stages, and what "wirelength driven" and "timing driven" mean.
- Clock tree synthesis: why a single wire is not enough, what an H-tree is, and why CTS is hard.
- Routing: global and detailed, metal layers, vias, tracks, preferred directions, and why the router obeys DRC.
- Crosstalk, the antenna effect, and the helper cells (filler, decap, tap, diode) that make a layout legal.
- What an ECO is, what a layout looks like in Magic or KLayout, and how an OpenLane run's output directories map to each step.

**Prerequisites**
- `01-rtl-to-gds-overview.md` for the flow, and `03-static-timing-analysis.md` for skew, setup, and hold.
- You know that a `.lef` file describes cell outlines and a `.def` file describes one design's physical state.

---

## 1. Why physical design is a separate discipline

After synthesis you have a netlist: a list of cells and the wires between them. It has no geometry. Turning that into rectangles on silicon involves questions the synthesiser never asked:

- How big is the chip? (Area is money: cost scales with die area, and a shuttle slot has a fixed size.)
- Where does each of the 50,000 cells go? (Cells that talk to each other should be near each other, or the wires will be slow.)
- How does power get to the middle of the chip without the voltage sagging?
- How does the clock reach every flop at the same time when the chip is 3 mm across and signals travel at about 0.1 mm per picosecond in silicon wires (much slower than light, because of RC)?
- Can all the wires actually be drawn without crossing? (A single metal layer cannot; you need several, and they are a scarce resource.)

Each of these is a hard optimisation problem, several are NP-hard, and they interact. Physical design (PD) is the discipline of solving them with heuristics good enough to ship. The tools are automatic; the engineer's job is choosing the inputs (utilisation, aspect ratio, macro locations, power grid, constraints) and diagnosing why the automation produced a bad result.

---

## 2. The geometry of a chip

```
   +-----------------------------------------------------------+
   |  IO ring: pad cells around the edge                       |
   |  +-----------------------------------------------------+  |
   |  |                                                     |  |
   |  |   +---------+                                       |  |
   |  |   |  SRAM   |    core: standard cell rows           |  |
   |  |   |  macro  |    ================================   |  |
   |  |   |         |    ================================   |  |
   |  |   +---------+    ================================   |  |
   |  |     (halo)       ================================   |  |
   |  |                  ================================   |  |
   |  |                  ================================   |  |
   |  |                                                     |  |
   |  +-----------------------------------------------------+  |
   |                                                           |
   +-----------------------------------------------------------+
   ^                                                           ^
   die edge (scribe line beyond this)                    die edge
```

- **Die**: the full rectangle that will be cut from the wafer. Its edges are surrounded by the **scribe line** (or seal ring), a strip sacrificed to the saw.
- **IO ring**: a band inside the die edge holding **pad cells**. Each pad is a large cell (in SKY130 about 75 micrometres wide and 200 tall) containing a metal square that a bond wire attaches to, plus ESD (electrostatic discharge) protection diodes and a level shifter between the 3.3 V pad voltage and the 1.8 V core. Corner cells connect the ring's power buses around the corners.
- **Core**: the inner rectangle where standard cells live, organised in **rows**.
- **Macros**: large pre-built blocks (SRAM, PLL, analogue). They are placed by hand or by a macro placer and are treated as obstacles by the standard cell placer.
- **Halo** (or keepout): a margin around each macro where no standard cells are placed, leaving room for routing to the macro's pins.

For a Tiny Tapeout design there is no IO ring in your design; you get a rectangle inside a larger chip that already has pads. For a chipIgnite or standalone design, the IO ring is yours.

### 2.1 Rows and sites

Standard cells all have the same height (2.72 micrometres in `sky130_fd_sc_hd`) and widths that are integer multiples of a **site** (0.46 micrometres). The core is divided into horizontal rows of exactly one cell height. Cells sit in rows, aligned to site boundaries.

```
   y = 16.32  +-------+-----------+---+-------+--------------+
   ROW_2 (N)  | inv_1 |  nand2_1  |fil|and3_1 |   dfxtp_1    |
   y = 13.60  +-------+-----------+---+-------+--------------+   <- VSS rail (shared)
   ROW_1 (FS) | dfxtp_1            | xor2_1 | fill | a21oi_1 |
   y = 10.88  +--------------------+--------+------+---------+   <- VDD rail (shared)
   ROW_0 (N)  |  buf_2 | fill | nor2_1  |   dfxtp_1   | tap  |
   y =  8.16  +--------+------+---------+-------------+------+   <- VSS rail
              x = 5.52     each site is 0.46 wide  -->
```

Every cell has its VDD rail along its top edge and its VSS rail along its bottom edge (or vice versa). Rows alternate orientation: `N` (north, normal) and `FS` (flipped south, mirrored vertically). A flipped row has VDD at the bottom, so adjacent rows share one rail. This halves the number of power rails and is why the DEF has alternating `N` and `FS`.

---

## 3. Floorplanning

Floorplanning fixes the outer shape and the big immovable objects. Decisions:

### 3.1 Die and core size, utilisation

**Utilisation** is the fraction of the core area covered by standard cells:

```
    utilisation = (sum of cell areas) / (core area)
```

If synthesis says the cells total 50,000 square micrometres and you want 50 percent utilisation, the core must be 100,000 square micrometres, say 316 by 316 micrometres.

Why not 100 percent? Because:

- Routing needs space. Wires on the lower metals run over cells, but vias down to pins need room, and congested regions cannot be routed.
- CTS adds clock buffers (typically 2 to 5 percent more cells).
- Timing repair adds buffers and upsizes cells (another 5 to 15 percent).
- Fill and tap cells take a little.

Typical starting points: 50 percent for a first try on SKY130. Go up to 65 or 70 if it routes cleanly and you want a smaller die. Go down to 35 or 40 if routing fails or timing repair explodes.

OpenLane's `FP_CORE_UTIL` sets this. Alternatively set `DIE_AREA` explicitly with `FP_SIZING: absolute`, which is what Tiny Tapeout does (the tile is a fixed size).

### 3.2 Aspect ratio

`aspect_ratio = height / width`. Square (1.0) is the default and minimises the average wire length for a random netlist. Reasons to deviate: a shuttle slot that is rectangular, a macro that is long and thin, or a datapath that naturally flows left to right.

### 3.3 Macro placement

Macros are placed first, by hand or with an automatic macro placer, and everything else flows around them. Rules of thumb:

- Put macros at the edges or corners of the core, leaving the centre for standard cells so that logic can be placed close to whatever it connects to.
- Orient macros so their pins face the logic that uses them.
- Do not create narrow channels between two macros; the router will jam there.
- Leave a **halo** of a few micrometres around each macro for routing to its pins.
- Group macros that connect to each other.

A bad macro placement cannot be recovered by any later step. This is why in a large company the floorplan is reviewed by senior engineers before placement runs.

### 3.4 Pin placement

Where the top-level pins sit on the core edge. For a block inside a bigger chip, the pins go where the neighbouring block's pins are. For Tiny Tapeout the pin positions are fixed by the template. OpenLane's `FP_PIN_ORDER_CFG` lets you specify sides and order.

### 3.5 Worked example

Synthesised area: 32,000 square micrometres (about 1,600 flops and 6,000 logic cells). Target utilisation 55 percent. One SRAM macro 120 by 80 micrometres.

Core area for cells = 32,000 / 0.55 = 58,200. Plus macro 9,600. Plus halo around macro, say 10 micrometres each side: (140 x 100) - 9,600 = 4,400. Total core about 72,000 square micrometres, so 268 by 268. Add a 10 micrometre margin between core and die for the power ring: die 288 by 288. If this is a standalone chip, add the IO ring: about 200 micrometres per side, so die 688 by 688.

Put the SRAM in the top-left corner with pins facing right and down. Place the clock input pin on the left edge near the middle, data pins along the bottom.

---

## 4. Power planning

Every cell needs VDD and VSS. The power distribution network (PDN) is a hierarchy:

```
   met5 (thick, horizontal straps)   =========================
                                     |    |    |    |    |
   met4 (thick, vertical straps)     |    |    |    |    |
                                     |    |    |    |    |
   met1 (thin, horizontal rails)     ---------------------  every row
                                     ---------------------
                                     ---------------------
   cells connect to rails via li1/met1 pins on their top and bottom edges
```

- **Ring**: a loop of VDD and a loop of VSS around the core on the two top metals, connected to the power pads (or to the parent chip's PDN for a block).
- **Straps**: vertical bars on one upper metal and horizontal bars on the next, forming a mesh across the whole core. Connected to the ring at the edges and to each other with via stacks at every crossing.
- **Rails**: the thin met1 lines along each row. Connected to the vertical straps with via stacks wherever a strap crosses a rail.

### 4.1 IR drop

Metal has resistance. A met1 rail in SKY130 has about 0.125 ohm per square (per unit length of a line as wide as it is thick). A rail 300 micrometres long and 0.48 wide is 625 squares, about 78 ohm end to end. If cells along it draw 1 mA in total, the far end sags by tens of millivolts. That does not sound like much, but:

- A 100 mV drop from 1.8 V is 5.5 percent, which makes gates roughly 8 to 10 percent slower on SKY130.
- The `.lib` at the `ss_100C_1v60` corner assumes 1.6 V. If the actual local voltage is 1.5 V, the STA is optimistic and the chip may fail setup even though signoff said it was fine.

The straps fix this by providing many parallel, low-resistance paths from the ring to every part of the core. The mesh is dense enough that no cell is more than a few tens of micrometres from a strap. Signoff IR drop analysis (chapter 5) verifies the result.

### 4.2 Electromigration

When current density in a wire is high (over roughly 1 to 2 mA per micrometre of width in copper at 100 C, less in aluminium), the moving electrons physically push metal atoms along, thinning the wire in one place and piling up metal in another. Over months or years the wire breaks. This is **electromigration** (EM). Signoff checks that no wire carries more than the process's rated current density for the product's lifetime. Power straps are the main concern because they carry the whole chip's current; signal wires switch both ways and mostly self-heal. Fix: widen the wire or add parallel wires.

### 4.3 OpenLane variables

`FP_PDN_VPITCH`, `FP_PDN_HPITCH` (strap spacing), `FP_PDN_VWIDTH`, `FP_PDN_HWIDTH` (strap width), `FP_PDN_CORE_RING` (whether to draw the ring). Tiny Tapeout sets these for you because your tile's PDN must line up with the parent chip's.

---

## 5. Placement

Placement assigns an (x, y) to every standard cell. It is done in three passes.

### 5.1 Global placement

Cells are treated as points that can overlap. The tool minimises a cost function, mostly **total wirelength** (estimated as the half-perimeter of the bounding box of each net's pins, called HPWL), subject to a density constraint that says no region may be fuller than the target. Modern global placers (OpenROAD's RePlAce, used by OpenLane) model the cells as electrically charged particles that repel each other and the nets as springs that attract, and iterate until the forces balance. The result is a smooth distribution with no region over the target density, but cells not aligned to rows and possibly overlapping slightly.

`PL_TARGET_DENSITY_PCT` in OpenLane is the density target for this step. It must be higher than `FP_CORE_UTIL`, typically by 5 to 10 percent, otherwise the placer cannot spread the cells into the available area and fails.

### 5.2 Legalisation

Every cell is snapped to a row and a site boundary, and overlaps are removed by shifting cells sideways. Good legalisers move cells as little as possible from their global position. If the global placement is too dense in some region, legalisation has to push cells far away and wirelength and timing suffer; the tool reports "high displacement".

### 5.3 Detailed placement

Small local improvements: swapping two adjacent cells if that shortens the wires, flipping a cell horizontally so its pins face the right way, sliding cells within a row. Also handles **timing-driven** placement: nets on critical paths get a higher weight in the cost function, so their cells are pulled closer, at the expense of non-critical nets.

### 5.4 Placement-aware optimisation

After placement, the tool knows approximate wire lengths and can do **resizing** (upsize drivers of long wires), **buffering** (split long nets), and **timing repair**. In OpenLane this is `OpenROAD.RepairDesign` (fix max slew, max cap, max fanout) followed by `OpenROAD.ResizerTimingPostGRT` (fix setup and hold with estimated routes).

### 5.5 What goes wrong

- **Overflow**: the placer cannot find room. Either the core is too small or the density target is too low for the cell area. Check that `PL_TARGET_DENSITY_PCT >= FP_CORE_UTIL + 5`, or increase the die area.
- **Congestion hot spots**: a region where many nets converge. Shows up later as routing failure. Fix by lowering utilisation, adding placement blockages, or changing the RTL to reduce fanout.
- **Long displacement during legalisation**: usually caused by a macro halo being too small or a badly placed macro.

---

## 6. Clock tree synthesis

### 6.1 The problem

After placement, the clock net is one wire from the clock input pin to every flop's CLK pin. If the design has 2,000 flops, that wire has 2,000 loads. A `clkbuf_1` cannot drive 2,000 loads; its output would take tens of nanoseconds to rise. And even with a big enough driver, the flop nearest the pin gets its edge much earlier than the flop in the far corner. That is skew, and the STA chapter showed it eats directly into hold margin.

### 6.2 The goal

Insert a tree of buffers such that:

- No buffer drives more than its `max_capacitance` or `max_fanout`.
- The **insertion delay** (source to any flop) is as short as possible.
- The **skew** (difference in insertion delay between any two flops) is as small as possible, ideally under 5 percent of the period.
- The clock edge is sharp (small slew) at every flop.

### 6.3 The H-tree

The classic structure. The root buffer sits at the centre, drives four buffers at the centres of the four quadrants, each of which drives four more, and so on. Because the wire from a parent to each of its children is the same length, delay is naturally balanced.

```
                    +--------[]--------+
                    |                  |
               +---[]---+         +---[]---+
               |        |         |        |
              []       []        []       []
             /  \     /  \      /  \     /  \
            f    f   f    f    f    f   f    f       f = flops
```

Real designs do not have flops spread uniformly, so real CTS uses a **clustering** algorithm: group nearby flops, insert a buffer per cluster, group the buffers, repeat. The result looks like a lopsided H-tree. OpenROAD's TritonCTS does this, with `CTS_CLK_BUFFER_LIST` naming the buffers it may use (`clkbuf_4`, `clkbuf_8`, `clkbuf_16` in SKY130).

### 6.4 Why CTS is hard

1. The buffers need positions, but placement is already done. CTS must find gaps or nudge cells.
2. Balancing delay requires knowing wire RC, but routing has not happened. CTS estimates, then routing changes the answer.
3. Different clock tree branches see different process variation. Two paths of the same nominal delay can differ by 5 percent, which is why `set_clock_uncertainty` still exists post-CTS.
4. Clock gating cells and clock muxes sit in the tree and add unequal delay to some branches.
5. Multiple clocks with different frequencies must each get a tree, and paths between them (if synchronous) need the two trees balanced against each other.
6. The clock tree is the largest power consumer in many chips (it switches every cycle and drives every flop), so more buffers for lower skew means more power.

### 6.5 After CTS

The netlist has new cells (`clkbuf_*`) and the clock is no longer ideal. STA is rerun with **propagated clocks** (`set_propagated_clock [all_clocks]`), meaning real latencies and skew replace the ideal zero. This is the first point at which hold violations become visible and fixable. OpenLane runs `OpenROAD.ResizerTimingPostCTS` to insert hold buffers and repair any setup regression.

---

## 7. Routing

### 7.1 The layer stack

SKY130 has:

| Layer | Preferred direction | Pitch (um) | Typical use |
|---|---|---|---|
| `li1` | any (local) | 0.46 | Inside cells, cell pin access |
| `met1` | horizontal | 0.34 | Short signal routes, power rails |
| `met2` | vertical | 0.46 | Signal routing |
| `met3` | horizontal | 0.68 | Signal routing |
| `met4` | vertical | 0.92 | Signal routing, power straps |
| `met5` | horizontal | 3.40 | Power straps, top-level clock |

**Preferred direction** means most wires on that layer run that way. Going against the grain is allowed for short jogs but wastes tracks. **Pitch** is the centre-to-centre spacing of adjacent tracks, set by minimum width plus minimum spacing. Wires sit on **tracks**, a grid at that pitch. The router only draws on tracks, which is what makes the problem tractable.

**Vias** connect adjacent layers: `mcon` (li1 to met1), `via` (met1 to met2), `via2`, `via3`, `via4`. A via has resistance (a few ohm each on SKY130) and a minimum enclosure rule (the metal above and below must extend past the via cut by a set amount).

```
   Side view of a route from a cell pin up to met3 and back down:

   met3  ========================================
            |                                  |
   via2     v                                  v
   met2     |                                  |
   via      v                                  v
   met1     |                                  |
   mcon     v                                  v
   li1    [pin A]                          [pin Y]
          cell 1                            cell 2
```

### 7.2 Global routing

The core is divided into a coarse grid of **gcells** (say 15 tracks square). Each gcell edge has a **capacity**: how many wires can cross it on each layer. Global routing assigns every net a path through gcells, trying to keep every edge within capacity. Where demand exceeds capacity, the region is **congested** and the global router reports **overflow**. Overflow in global routing means detailed routing will almost certainly fail there.

Global routing also estimates wire lengths accurately enough for a good timing estimate, so OpenLane runs a timing repair step after it (`ResizerTimingPostGRT`).

### 7.3 Detailed routing

Within each gcell, the detailed router draws exact rectangles on exact tracks, adds vias, and obeys every design rule: minimum width, minimum spacing, via enclosure, minimum area (a tiny stub of metal below a certain area is not allowed), and dozens of others. OpenROAD's TritonRoute does this iteratively: route everything, count DRC violations, rip up and reroute the violating nets with the violations as penalties, repeat for up to 64 iterations. If violations remain at the end, the design is not routable as placed.

The router is **DRC-aware** because it is much cheaper to avoid a violation while routing than to fix it afterwards. Signoff DRC still runs on the final GDS, because the router's rule model is a simplification of the fab's full deck.

### 7.4 Reading the routing report

```
[INFO DRT-0199]   Number of violations = 0.
Total wire length = 123456 um.
Total number of vias = 45678.
Up-via summary (total 45678):
   met1 -> met2 : 23000
   met2 -> met3 : 15000
   met3 -> met4 : 7000
   met4 -> met5 : 678
```

Zero violations is the goal. If the final iteration still has violations, the log tells you where (coordinates), and you look there in the layout viewer. Usually it is a region of dense placement, a pin that is hard to reach, or a macro edge.

---

## 8. Signal integrity: crosstalk

Two wires running parallel on the same layer form a capacitor. When one (the **aggressor**) switches, it injects charge into the other (the **victim**):

- If the victim is static, it gets a glitch. If the glitch is big enough to flip a flop or propagate through logic, that is a **functional** failure.
- If the victim is switching in the opposite direction at the same time, the aggressor slows it down (**delay push-out**). Switching the same direction speeds it up (**delay pull-in**). Both change timing.

Signoff STA with signal integrity (PrimeTime SI, or OpenSTA with coupling capacitances from SPEF) accounts for the delay effects. Prevention: keep critical nets short, space them from other nets (`NDR`, non-default rules with double spacing), shield the clock with grounded wires on both sides. On SKY130 at typical frequencies, crosstalk is a minor concern; at 7 nm and below it dominates timing.

---

## 9. The antenna effect and diodes

The mechanism was explained in the overview chapter: during fabrication, a long piece of metal connected to a gate but not yet to a drain collects plasma charge and can puncture the gate oxide.

The rule: for each net and each layer, `(metal area on that layer) / (gate area connected)` must be below a limit (in SKY130, about 400 for met1, higher for upper layers, with adjustments for via area).

Fixes:

1. **Layer hopping.** Route the long part on a higher layer. When the lower layer is etched, the gate is only connected to a short stub.
2. **Antenna diode.** Insert a `sky130_fd_sc_hd__diode_2` cell near the gate input, connected to the net. The diode's diffusion provides a discharge path to the substrate during fabrication. In normal operation it is reverse-biased and does nothing except add a little capacitance.

OpenLane runs `OpenROAD.CheckAntennas` and `OpenROAD.RepairAntennas`, which inserts diodes. `DIODE_ON_PORTS` and the `GRT_REPAIR_ANTENNAS` setting control this. A design with a few remaining antenna violations after repair usually needs those nets rerouted; Tiny Tapeout's checks will flag them.

---

## 10. The helper cells

After routing, the rows are not full. The gaps must be filled, and some special cells must be present for the silicon to work.

| Cell | SKY130 name | Purpose |
|---|---|---|
| Filler | `fill_1`, `fill_2`, `fill_4`, `fill_8` | Continue the n-well and the power rails across gaps. Without them, the well is discontinuous and DRC fails. Pure geometry, no transistors. |
| Decap | `decap_3`, `decap_4`, `decap_6`, `decap_8`, `decap_12` | A capacitor between VDD and VSS. Supplies the instantaneous current when many cells switch at once, smoothing the local supply. Placed in gaps instead of plain fillers where there is room. |
| Tap | `tapvpwrvgnd_1` | Connects the n-well to VDD and the p-substrate to VSS. Without taps, the well floats, and the parasitic bipolar transistor between wells can switch on (**latch-up**), shorting VDD to VSS and destroying the chip. SKY130 requires a tap every 14 micrometres or so along every row; OpenLane inserts them on a grid before placement (`FP_TAPCELL_DIST`). |
| Antenna diode | `diode_2` | See section 9. |
| End cap | `sky130_fd_sc_hd` has none; some libraries need them | Terminate rows correctly. |

The standard cells contain no well taps themselves (a "tapless" library), which is why the separate tap cells are mandatory. OpenLane places taps and fillers automatically; you will see them dominate the cell count in the final report, which is normal.

---

## 11. ECO: engineering change order

An **ECO** is a small, targeted change to a design that is already placed and routed, made without rerunning the whole flow. Reasons:

- A late bug fix in RTL that changes a few gates.
- A timing fix: upsize three cells and add one buffer.
- A hold fix after signoff found a new violation.

The tool takes the change as a list of cell swaps, insertions, and net reconnections, applies them, legalises the affected cells, and reroutes only the touched nets. A **metal-only ECO** goes further: the transistor layers are frozen (their masks are already made), and the change is made by rewiring spare gates that were deliberately placed and left unused. This saves the cost of the transistor masks, which are the most expensive. Large designs include 1 to 3 percent spare cells for this purpose.

In the open source flow, ECOs are usually just "edit the netlist or DEF and rerun from placement". OpenROAD has `eco` commands but they are less mature than the commercial ones.

---

## 12. What the layout looks like

Open a routed design in KLayout or Magic and zoom into a row. You will see something like this (colours are layers in the tool; here they are labels):

```
   met2 (vertical)    |      |         |    |       |
                      |      |         |    |       |
   met1 (horizontal) ==+======+====     ====+====   |
                      |      |              |       |
   VDD rail (met1) ====================================================
                   +-------+-------------+---------+------+-----------+
                   |  inv  |   nand2     |  fill   | tap  |  dfxtp    |
   li1 pins        |  A Y  |  A  B    Y  |         |      | CLK D  Q  |
   poly (gates)    |  |    |  |  |       |         |      |  |  |     |
   diffusion       | [nn]  | [n n n]     |         | [n]  | [nnnnnnn] |
                   | [pp]  | [p p p]     |         | [p]  | [ppppppp] |
                   +-------+-------------+---------+------+-----------+
   VSS rail (met1) ====================================================
```

Reading from bottom to top of the layer stack:

- **nwell / pwell**: the background that holds PMOS and NMOS transistors. The n-well is a continuous horizontal band across the whole row (this is why fillers exist).
- **diffusion** (active): the rectangles where transistors' sources and drains are.
- **poly**: the vertical stripes crossing the diffusion; each crossing is one transistor gate.
- **licon / li1**: local interconnect, used inside cells and for pins.
- **mcon / met1**: the first real metal. Power rails and short horizontal routes.
- **via / met2 / via2 / met3 / ...**: the routing above.

In KLayout, use the layer panel to turn off everything above met1 to see the cells, then turn met2 and met3 on to see the routing. In Magic, `:see no *` then `:see met1,met2` does the same.

A dense routed region looks like a grey blur at low zoom. Zoom to about 20 micrometres across to see individual wires.

---

## 13. How an OpenLane run's output maps to each step

An OpenLane 2 run directory (`runs/RUN_<date>/`) contains a numbered directory per step. The exact numbers change between versions but the order is stable. Roughly:

| Step directory | Flow step | Key outputs |
|---|---|---|
| `01-verilator-lint` | Lint | `verilator.log` |
| `04-yosys-synthesis` | Synthesis | `<design>.nl.v` (netlist), `reports/stat.rpt` |
| `05-openroad-checksdcfiles` | Constraint check | log |
| `06-openroad-staprepnr` | STA, pre-PnR | `max.rpt`, `min.rpt`, `summary.rpt` |
| `07-openroad-floorplan` | Floorplan | `<design>.def` (die, core, rows) |
| `08-odb-setpowerconnections` | Power connectivity | `.odb` |
| `10-openroad-tapendcapinsertion` | Tap cells | `.def` with taps |
| `11-openroad-ioplacement` | Pin placement | `.def` with pins |
| `13-openroad-generatepdn` | Power planning | `.def` with ring, straps, rails |
| `14-openroad-globalplacement` | Global placement | `.def` with rough positions |
| `15-openroad-repairdesignpostgpl` | Post-GPL repair | slew/cap/fanout fixes |
| `16-openroad-detailedplacement` | Legalise + detailed | `.def` legal |
| `17-openroad-cts` | CTS | `.def` with clock buffers; `reports/` skew |
| `18-openroad-stamidpnr` | STA post-CTS | timing reports |
| `19-openroad-globalrouting` | Global routing | congestion report |
| `20-openroad-repairantennas` | Antenna repair | diodes inserted |
| `22-openroad-resizertimingpostgrt` | Timing repair | resized cells |
| `24-openroad-detailedrouting` | Detailed routing | `.def` routed, DRC count |
| `27-openroad-fillinsertion` | Fill + decap | `.def` full rows |
| `28-openroad-rcx` | Parasitic extraction | `<design>.spef` per corner |
| `29-openroad-stapostpnr` | Signoff STA | `nom_tt_025C_1v80/` etc, `summary.rpt` |
| `30-openroad-irdropreport` | IR drop | `irdrop.rpt` |
| `31-magic-streamout` | GDS generation | `<design>.magic.gds` |
| `32-klayout-streamout` | GDS generation (KLayout) | `<design>.klayout.gds` |
| `33-klayout-xor` | Compare the two GDS | XOR report |
| `35-magic-drc` | DRC | `reports/drc.rpt`, violation count |
| `37-klayout-drc` | DRC (KLayout deck) | |
| `39-magic-spiceextraction` | Extraction for LVS | `<design>.spice` |
| `41-netgen-lvs` | LVS | `lvs.rpt` |
| `final/` | | `gds/`, `def/`, `nl/` (netlist), `pnl/` (powered netlist), `spef/`, `lib/`, `sdc/`, `metrics.json` |

The chapter `06-openlane-walkthrough.md` goes through a real run directory. The point here is: each directory is one box in the flow diagram of chapter 1, and if the run fails, the highest-numbered directory tells you which step broke.

---

## 14. Pitfalls

1. **Utilisation too high on the first run.** Start at 50 percent. A failed route at 70 percent teaches you nothing.
2. **`PL_TARGET_DENSITY_PCT` below `FP_CORE_UTIL`.** The placer cannot pack cells tighter than the core allows and fails with a cryptic message. Keep density 5 to 10 points above utilisation.
3. **Macro with no halo.** Cells get placed against the macro's edge, and the router cannot reach the macro's pins.
4. **Ignoring the tap cell distance.** Missing taps do not show up until DRC (as "nwell too far from tap") or, worse, as latch-up on the bench.
5. **Forgetting that CTS adds cells.** If placement is at 68 percent, CTS pushes it to 72 and routing fails. Leave headroom.
6. **Trusting pre-route timing.** Global routing estimates are decent; pre-placement estimates are not. Only post-route STA with SPEF counts.
7. **Clock as a normal net.** If the clock port is not named in `CLOCK_PORT` (or the SDC), CTS does nothing, the clock is routed as a signal with enormous fanout, and timing is a disaster.
8. **Overlapping power and signal pins on macros.** A macro whose LEF has power pins on the same layer and position as the strap grid will short. Check macro LEFs in KLayout before placing.
9. **Antenna violations left to "fix later".** They do not go away; they cause random gate failures on the actual silicon.

---

## 15. Exercises

### Easy

**E1.** A design has 4,000 flops (20 square micrometres each) and 15,000 logic cells (average 6 square micrometres). What core area gives 50 percent utilisation, and what is the side of a square core?

*Answer:* Cell area = 80,000 + 90,000 = 170,000. Core = 340,000 square micrometres. Side = 583 micrometres.

**E2.** Why do adjacent standard cell rows alternate between `N` and `FS` orientation?

*Answer:* So that neighbouring rows share a power rail: the VDD rail on top of an N row is the VDD rail on the bottom of the flipped row above it. This halves the rails and lets the cells abut vertically.

**E3.** Name the three helper cells that must be present for the layout to be manufacturable and safe, and say what each does in one sentence.

*Answer:* Filler cells keep the n-well and rails continuous across gaps. Tap cells tie the wells to the supplies to prevent latch-up. Antenna diodes discharge plasma charge during fabrication to protect gates.

### Medium

**M1.** A met1 rail is 400 micrometres long, 0.48 micrometres wide, with a sheet resistance of 0.125 ohm per square. Cells along it draw 2 mA total, distributed uniformly. Estimate the IR drop at the far end if the rail is fed from one end only. (Hint: for uniformly distributed current, the drop is half of what it would be if all the current were at the far end.)

*Answer:* Squares = 400 / 0.48 = 833. R = 104 ohm. If all 2 mA were at the far end, drop = 208 mV. Uniformly distributed: 104 mV. That is nearly 6 percent of 1.8 V, which is too much; this is why straps feed the rail every 50 to 100 micrometres, not from one end.

**M2.** Explain why CTS is run after placement rather than before, and why STA is rerun after CTS.

*Answer:* CTS needs flop positions to decide where to put buffers and how to balance wire lengths, so placement must come first. After CTS the clock has real latency and skew at each flop, which changes both setup and hold slack (hold, in particular, was meaningless with an ideal clock), so STA must be rerun with propagated clocks.

**M3.** A global router reports 3 percent overflow concentrated in one gcell region near a macro. List three fixes in order of increasing cost.

*Answer:* (1) Increase the macro halo so fewer cells sit near its pins. (2) Add a placement blockage in the congested area and rerun placement. (3) Lower the overall utilisation (larger core), which also increases die cost. If none work, change the RTL to reduce the fanout or bus width going to the macro.

### Hard

**H1.** Design a power strap grid for a 500 by 500 micrometre core. Assume the core draws 200 mA, met4 straps are 1.6 micrometres wide with sheet resistance 0.047 ohm per square, and the target is no more than 20 mV of drop from ring to the worst rail. Estimate the strap pitch needed. State your assumptions.

*Answer:* Assume straps are fed from both top and bottom rings, so the worst point is the middle, 250 micrometres from a ring. One strap: 250 / 1.6 = 156 squares, R = 7.3 ohm from ring to middle. If N vertical straps share 200 mA equally and each carries current uniformly along its length, the drop at the middle of each is roughly (200/N mA) x 7.3 ohm / 4 (uniform distribution halves it, and feeding from both ends halves it again): drop = 200 x 7.3 / (4N) mV = 365 / N mV. For 20 mV, N = 18 straps, so a pitch of about 28 micrometres. In practice you would also have horizontal met5 straps, which reduce this further, and OpenLane's default pitch of about 150 micrometres is far too coarse for a high-current design but fine for a Tiny Tapeout tile drawing a few mA.

**H2.** Explain, with a diagram, why a shift register of 1,000 flops in a straight line across a 2 mm chip is a hold nightmare, and how CTS and the placer might cooperate to fix it.

*Answer:* Each flop drives the next with no logic between (T_logic_min near zero). If the clock tree's insertion delay increases monotonically from left to right (which a naive tree would do), every stage has positive skew and violates hold. Diagram: flops in a row, clock arriving 1.2, 1.21, 1.22, ... ns. Fix: CTS must build a balanced tree (H-tree-like) so that neighbouring flops are on the same leaf buffer and see essentially zero skew; the placer should fold the chain into a serpentine so that consecutive flops are physically adjacent rather than 2 micrometres apart along a 2 mm line; and any remaining violations get hold buffers. This is exactly the scan chain problem in every real chip, and it is why scan chains are reordered after placement to follow the physical layout rather than the logical order.

**H3.** Take a routed OpenLane result and, in KLayout, find one net that goes up to met4. Explain why the router chose to go that high rather than staying on met2 or met3.

*Answer:* Typically because the net is long (met4 has a wider pitch and lower resistance per length, and going up frees lower-layer tracks in a congested area), because the lower layers were full along that path (congestion), or because it is a clock net that the CTS step routed with a non-default rule on upper layers for lower skew. Look at the net's length and what is around it on met2/met3 to decide which.

---

## 16. Where this shows up in a real chip

Physical design teams at large companies are organised by block: one engineer owns a block of one to five million cells from floorplan to signoff, iterating for months. Their daily loop is: run placement overnight, look at congestion and timing in the morning, adjust the floorplan or constraints, rerun. The floorplan of a full SoC (where the CPU cluster, GPU, memory controllers, and analogue blocks go) is decided by a small senior team a year before tapeout, because it constrains everything. Clock tree design on a phone chip is a full-time job for several engineers because the clock is the biggest single power consumer and skew across a 100 square millimetre die at 3 GHz is a first-order problem. Routing on advanced nodes has its own specialists who understand the hundreds of design rules and the tricks (track colouring, cut metal, multi-patterning) needed to satisfy them. Everything they do is the same flow you run in OpenLane; the difference is the size of the numbers and the number of iterations.

Next: `05-signoff-and-tapeout.md`, where the layout is checked and sent to the fab.
