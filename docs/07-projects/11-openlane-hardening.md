# Project 11: Hardening a design with OpenLane 2

**What you will learn**
- What "hardening" means: turning Verilog into a manufacturable layout
  (GDSII) with every check passing.
- How to write an OpenLane 2 `config.json`, run the flow, and read every
  report it produces: synthesis statistics, timing slack, utilisation,
  design rule check (DRC), layout versus schematic (LVS), antenna.
- How to fix the violations that a first run almost always produces.
- How to look at your own chip's layout in KLayout and understand what you
  are seeing.

**Prerequisites**
- A lint-clean, simulation-clean design from project 06 (UART) or a small
  SoC top from projects 08/09 plus 06.
- All of ../05-physical-design/ , especially
  ../05-physical-design/01-rtl-to-gds-overview.md,
  ../05-physical-design/02-synthesis.md,
  ../05-physical-design/03-static-timing-analysis.md and
  ../05-physical-design/06-openlane-walkthrough.md.
- OpenLane 2 installed through Nix, plus KLayout, see
  ../06-tools/01-toolchain-setup-macos.md. On macOS the flow runs inside the
  Nix shell; on Linux it also runs natively.

Lesson directory: ../../lessons/11-openlane-hardening/

---

## 1. Goal

Produce `uart_top.gds` (or `soc_top.gds`) for the SKY130A process such that:

1. Synthesis, floorplan, placement, clock tree synthesis (CTS), routing and
   signoff all complete without errors.
2. Setup and hold slack are both positive at the target clock period.
3. DRC reports zero violations. LVS reports the layout matches the netlist.
   Antenna check reports zero violations (or all fixed with diodes).
4. You can open the GDS in KLayout, point at a region and say what it is.
5. The design is packaged the way project 12 (Tiny Tapeout) expects:
   a `runs/` directory you can delete, a `config.json` you can explain line by
   line, and a README with the numbers.

## 2. Background

Everything you have done so far produced a description of behaviour. A
foundry cannot manufacture behaviour. It manufactures polygons: rectangles on
about a dozen mask layers that define where transistors, contacts and metal
wires go. The flow that gets from Verilog to polygons is called RTL-to-GDS or
physical design, and OpenLane is an open-source implementation of it built
from Yosys (synthesis), OpenROAD (floorplan, place, CTS, route, timing),
Magic and KLayout (DRC, extraction, GDS), and Netgen (LVS).

The word **hardened** is industry slang for a block whose layout is finished
and frozen. A "soft" IP is Verilog; a "hard" IP is a GDS with a timing model
(`.lib`) and an abstract (`.lef`) so it can be dropped into a larger chip
without re-running its physical design. Project 12 takes your hardened block
and drops it into the Tiny Tapeout chip alongside hundreds of others.

The process you target is SKY130A: SkyWater's 130 nm CMOS process, open
sourced with Google in 2020. 130 nm is old (Pentium III era) but it is real,
fabricated in Minnesota, and the standard cell library `sky130_fd_sc_hd` (high
density) is what OpenLane uses by default. See
../05-physical-design/01-rtl-to-gds-overview.md for what a standard cell is.

The flow, with what each step consumes and produces:

```
  Verilog RTL
      |
      v
  [Yosys synthesis] ---> gate-level netlist (sky130 cells), cell count report
      |
      v
  [Floorplan] ---> die area, core area, IO pin placement, power rings/straps
      |
      v
  [Placement] ---> every cell has an (x, y); utilisation report
      |
      v
  [CTS] ---> clock buffer tree so every flip-flop sees the clock at the same time
      |
      v
  [Routing] ---> metal wires on met1..met5 connecting every net
      |
      v
  [Signoff: STA, DRC, LVS, antenna, IR drop] ---> reports, and the GDS
      |
      v
  uart_top.gds  +  uart_top.lef  +  uart_top.lib  +  uart_top.nl.v
```

## 3. Specification

### 3.1 Design under hardening

Use `uart_top` from project 06 with these ports (rename to match yours):

```verilog
module uart_top (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,
    output wire       tx,
    input  wire [7:0] tx_data,
    input  wire       tx_valid,
    output wire       tx_busy,
    output wire [7:0] rx_data,
    output wire       rx_valid
);
```

Target clock: 50 MHz (period 20 ns). This is deliberately easy. SKY130 can do
100 MHz or more for a design this small; you will tighten it as a stretch.

### 3.2 Directory layout

```
lessons/11-openlane-hardening/
  uart/
    config.json
    src/
      uart_top.v            copied or symlinked from ../../06-uart/rtl
      uart_tx.v
      uart_rx.v
    pin_order.cfg           optional: which side each pin goes on
    runs/                   created by OpenLane, git-ignored
  Makefile                  make harden, make gui, make clean
  README.md
```

### 3.3 config.json

```json
{
  "DESIGN_NAME": "uart_top",
  "VERILOG_FILES": [
    "dir::src/uart_top.v",
    "dir::src/uart_tx.v",
    "dir::src/uart_rx.v"
  ],
  "CLOCK_PORT": "clk",
  "CLOCK_PERIOD": 20,
  "FP_SIZING": "absolute",
  "DIE_AREA": [0, 0, 150, 150],
  "FP_CORE_UTIL": 40,
  "PL_TARGET_DENSITY_PCT": 55,
  "FP_PIN_ORDER_CFG": "dir::pin_order.cfg",
  "SYNTH_STRATEGY": "AREA 0",
  "MAX_FANOUT_CONSTRAINT": 10,
  "RUN_HEURISTIC_DIODE_INSERTION": true,
  "HEURISTIC_ANTENNA_THRESHOLD": 90,
  "GRT_REPAIR_ANTENNAS": true,
  "RUN_KLAYOUT_XOR": false
}
```

Field by field:

| Field | Meaning | Why this value |
|---|---|---|
| `DESIGN_NAME` | Top-level module name | Must match exactly, case-sensitive |
| `VERILOG_FILES` | Source list. `dir::` means relative to the config file | Order does not matter to Yosys |
| `CLOCK_PORT` | Which input is the clock | STA builds the clock from this |
| `CLOCK_PERIOD` | In nanoseconds | 20 ns = 50 MHz |
| `FP_SIZING` | `absolute` uses `DIE_AREA`; `relative` computes from `FP_CORE_UTIL` | Absolute is what Tiny Tapeout requires |
| `DIE_AREA` | `[x0, y0, x1, y1]` in micrometres | 150 x 150 um is generous for a UART (about 300 cells) |
| `FP_CORE_UTIL` | Percent of core area the cells should fill (used with `relative`) | 40 to 50 is safe; 70+ makes routing hard |
| `PL_TARGET_DENSITY_PCT` | How tightly the placer packs cells | Usually `FP_CORE_UTIL + 10 to 15` |
| `FP_PIN_ORDER_CFG` | File assigning pins to die sides | Optional; random order works for a test |
| `SYNTH_STRATEGY` | `AREA 0..3` or `DELAY 0..4` | Small design: optimise area |
| `MAX_FANOUT_CONSTRAINT` | Insert buffers when a net drives more than this | Keeps hold and transition clean |
| `RUN_HEURISTIC_DIODE_INSERTION` | Pre-place antenna diodes on long nets | Cheap insurance against antenna violations |

Optional `pin_order.cfg`:

```
#N
clk
rst_n

#W
rx
tx_data.*
tx_valid

#E
tx
tx_busy
rx_data.*
rx_valid
```

### 3.4 Running the flow

```bash
# Inside the Nix shell (nix-shell from the openlane2 checkout, or
# `nix develop` depending on your install; see the toolchain doc)
cd lessons/11-openlane-hardening/uart
openlane config.json
```

A run takes 3 to 10 minutes for a UART. Output lands in
`runs/RUN_<timestamp>/`. The final artefacts are in `runs/.../final/`:

```
final/
  gds/uart_top.gds
  lef/uart_top.lef
  lib/uart_top__nom_tt_025C_1v80.lib
  nl/uart_top.nl.v            gate-level netlist
  pnl/uart_top.pnl.v          powered netlist (with VPWR/VGND)
  sdf/                        delays for gate-level simulation
  spef/                       parasitics
  metrics.json                every number in one place
```

Makefile:

```makefile
harden:
	openlane uart/config.json

gui:
	openlane --last-run --flow OpenInKLayout uart/config.json

metrics:
	python3 -c "import json,glob; \
	  m=json.load(open(sorted(glob.glob('uart/runs/*/final/metrics.json'))[-1])); \
	  [print(f'{k:60s}{v}') for k,v in m.items() if any(s in k for s in \
	  ['slack','utilization','drc','lvs','antenna','cell_count','die__area'])]"

clean:
	rm -rf uart/runs
```

## 4. Step-by-step build plan

1. **Lint first.** `verilator --lint-only -Wall src/*.v`. Fix everything.
   Synthesis is far less forgiving than simulation about widths, latches and
   multiple drivers.
2. **Synthesise alone with Yosys** (not OpenLane yet) using the script in
   ../06-tools/02-tool-reference.md with the SKY130 liberty file. Check the
   `stat` output: cell count, and confirm there are no `$dlatch` or
   `$_DLATCH_` cells. Record the count.
3. **First OpenLane run** with the config above. Expect it to finish. If it
   fails, read section 6 before touching anything.
4. **Read every report** (section 5). Fill in the numbers table in the README.
5. **Open the GDS in KLayout.** Identify: the die boundary, the power ring,
   the rows of standard cells, the clock tree buffers (search for cells
   containing `clkbuf`), the IO pins on the edges, the fill cells (`decap`,
   `fill`).
6. **Tighten the clock.** Set `CLOCK_PERIOD` to 10, then 8, then 6. Find the
   period where setup slack goes negative. Record the best passing period.
7. **Shrink the die.** Halve `DIE_AREA` until placement or routing fails.
   Record the smallest passing area and its utilisation.
8. **Gate-level simulation.** Run your project 06 (or project 10 cocotb)
   testbench against `final/nl/uart_top.nl.v` with the SKY130 cell models.
   The same tests must pass. This proves synthesis did not change behaviour.
9. **Restore a comfortable config** (the tightest clock with 10% margin, the
   die with 40 to 50% utilisation), re-run, and commit that as the final.

## 5. Reading the reports

All reports are under `runs/RUN_*/` in numbered step directories. The most
important ones:

### 5.1 Synthesis

`XX-yosys-synthesis/reports/stat.rpt`:

```
   Number of cells:                305
     sky130_fd_sc_hd__a21o_1        12
     sky130_fd_sc_hd__and2_1         8
     sky130_fd_sc_hd__dfrtp_1       41      <- flip-flops with async reset
     sky130_fd_sc_hd__dfxtp_1        6      <- plain flip-flops
     sky130_fd_sc_hd__inv_2         20
     sky130_fd_sc_hd__mux2_1        24
     sky130_fd_sc_hd__nand2_1       31
     ...
   Chip area for module '\uart_top': 3120.5
```

Sanity checks: the flip-flop count (`dfrtp` + `dfxtp` + `dfstp`) should equal
the number of register bits in your RTL. Count them by hand for the UART
(baud counters, shift registers, state bits, output registers). If Yosys has
more, you probably have a register you did not mean to create; fewer means
something was optimised away, usually because an output is unused.

### 5.2 Static timing analysis (STA)

`XX-openroad-stapostpnr/summary.rpt` (post-route, the one that matters) and
`nom_tt_025C_1v80/max.rpt` (setup) and `min.rpt` (hold):

```
Corner              Setup WNS   Setup TNS   Hold WNS   Hold TNS   Max slew  Max cap
nom_tt_025C_1v80      14.21        0.00       0.31       0.00        ok       ok
nom_ss_100C_1v60      11.02        0.00       0.28       0.00        ok       ok
nom_ff_n40C_1v95      15.90        0.00       0.12       0.00        ok       ok
```

- WNS = worst negative slack. Positive is good. Setup WNS of 14.21 ns at a
  20 ns clock means your critical path takes about 5.8 ns; you could run near
  170 MHz.
- TNS = total negative slack, the sum over all failing paths. Must be 0.
- Corners: `tt` typical, `ss` slow-slow (worst for setup), `ff` fast-fast
  (worst for hold). The design must pass all corners.
- Hold WNS must be positive at the `ff` corner. Hold violations cannot be
  fixed by slowing the clock; OpenROAD inserts delay buffers to fix them.

The `max.rpt` file shows the worst path with every cell and net delay
annotated. Read one completely, once. Recognise the structure:
launch flip-flop clock-to-Q, then a chain of gates, then the capture
flip-flop's setup time. See
../05-physical-design/03-static-timing-analysis.md.

### 5.3 Utilisation and placement

`metrics.json` keys `design__instance__utilization` (after placement) and
`design__instance__area`. Utilisation of 0.35 to 0.55 is comfortable. Above
0.7 the router struggles and you get DRC violations from overcrowded metal.

### 5.4 DRC

`XX-magic-drc/reports/drc_violations.magic.rpt` and the KLayout DRC
report. Must say 0. If not, each violation names a rule (for example
`met1.5: min spacing 0.14um`) and coordinates. Open the GDS in KLayout, use
the DRC marker browser (Tools > Marker Browser, load the `.xml` or `.lyrdb`
report), and jump to each one.

### 5.5 LVS

`XX-netgen-lvs/reports/lvs.netgen.rpt` ends with either

```
Circuits match uniquely.
```

or a list of mismatched nets and devices. A mismatch usually means a floating
net, a power connection problem, or two cells overlapping so that their
transistors merged during extraction.

### 5.6 Antenna

`XX-openroad-checkantennas/reports/antenna_summary.rpt`. An antenna violation
is a long metal wire attached to a transistor gate that, during
manufacturing, collects charge and can blow the gate oxide before the wire is
connected to anything that drains it. The fix is a diode cell on the net.
OpenLane's `GRT_REPAIR_ANTENNAS` does this automatically; verify the count is
0 after repair.

### 5.7 Numbers table for the README

| Metric | Value |
|---|---|
| Standard cells | 305 |
| Flip-flops | 47 |
| Die area | 150 x 150 um |
| Core utilisation after placement | 38% |
| Clock period (target) | 20 ns |
| Setup WNS, ss corner | +11.02 ns |
| Hold WNS, ff corner | +0.12 ns |
| Fastest passing clock | 7 ns (143 MHz) |
| DRC violations | 0 |
| LVS | match |
| Antenna violations | 0 |
| Runtime | 6 min |

## 6. Fixing common violations

| Symptom | Likely cause | Fix |
|---|---|---|
| Synthesis error `Latch inferred for signal` | `always @(*)` with a missing `else` or missing case default | Add default assignments at the top of the block |
| Synthesis warning: `Replacing memory with registers` | Memory array with async read or reset | Expected for small memories; for big ones use a macro |
| Negative setup slack | Clock too fast or a long combinational chain | Increase `CLOCK_PERIOD`, or pipeline the path, or change to `SYNTH_STRATEGY: DELAY 1` |
| Negative hold slack that repair does not fix | Usually a clock domain crossing or a path from an input with no delay constraint | Set `IO_DELAY_CONSTRAINT` (percent of period), check for unregistered inputs |
| Placement fails: `overflow` or `cannot place` | Die too small or `PL_TARGET_DENSITY_PCT` too low for the utilisation | Increase `DIE_AREA` or raise density 5 points |
| Routing congestion, `GRT` reports overflow | Utilisation too high, or a big mux fanning out | Lower `FP_CORE_UTIL`, add area, or set `RT_MAX_LAYER: met4` |
| DRC `met1 spacing` after routing | Routing too dense in one region | More area, or lower density so cells spread out |
| LVS mismatch on `VPWR`/`VGND` | A cell without power connections, usually a hand-instantiated cell | Let OpenLane insert power; do not instantiate cells manually |
| Antenna violations remain | Very long nets from one driver | Enable `RUN_HEURISTIC_DIODE_INSERTION`, or split the net with a buffer in RTL |
| `max slew` or `max cap` violations | A net with huge fanout (reset, enable) | `MAX_FANOUT_CONSTRAINT: 8`, or duplicate the register in RTL |
| Flow stops at `checker` step with "X unconnected" | An output port left undriven or an input unused | Drive every output; tie unused inputs consciously |

The general strategy: change one thing, re-run, compare `metrics.json`. Keep a
log in the README of each run and what changed. That log is a better
demonstration of skill than a perfect first run.

## 7. Verification plan

Hardening has its own verification: proving the layout does what the RTL did.

| Check | How | Pass condition |
|---|---|---|
| RTL vs netlist equivalence (simulation) | Run project 06 testbench on `final/nl/uart_top.nl.v` with `sky130_fd_sc_hd.v` cell models | All tests pass |
| Gate-level with delays | Same, adding `+sdf` annotation from `final/sdf/` at the `ss` corner and the target clock | All tests pass, no `x` on outputs after reset |
| Timing signoff | OpenSTA reports in `stapostpnr` | Setup and hold WNS positive at every corner |
| Physical signoff | Magic DRC, KLayout DRC, Netgen LVS, antenna | 0, 0, match, 0 |
| Power connectivity | Look for `VPWR`/`VGND` on every cell in `pnl` netlist | No cell without both |
| Visual | KLayout screenshot with layers `met1` to `met5` on | Every pin reaches the core |

Gate-level simulation command with Icarus (paths depend on your PDK install;
`$PDK_ROOT` is set inside the Nix shell):

```bash
iverilog -g2012 -o sim/gl.vvp -DFUNCTIONAL -DUNIT_DELAY='#1' \
  -I $PDK_ROOT/sky130A/libs.ref/sky130_fd_sc_hd/verilog \
  $PDK_ROOT/sky130A/libs.ref/sky130_fd_sc_hd/verilog/primitives.v \
  $PDK_ROOT/sky130A/libs.ref/sky130_fd_sc_hd/verilog/sky130_fd_sc_hd.v \
  uart/runs/RUN_latest/final/nl/uart_top.nl.v \
  ../06-uart/tb/uart_tb.v
vvp sim/gl.vvp
```

## 8. Acceptance criteria

- [ ] `openlane config.json` completes with no errors and no `[ERROR]` lines
  in the log.
- [ ] Setup WNS and hold WNS are positive at all three corners in
  `stapostpnr/summary.rpt`.
- [ ] Magic DRC = 0, KLayout DRC = 0, LVS = match, antenna = 0.
- [ ] Flip-flop count in `stat.rpt` equals your hand count of register bits
  (state the count and the reasoning in the README).
- [ ] The project 06 testbench passes on the gate-level netlist.
- [ ] A KLayout screenshot in the README with at least four annotations
  (power ring, cell rows, clock buffers, a named pin).
- [ ] README has the numbers table and a run log with at least three
  configurations tried (clock or area sweeps).
- [ ] `config.json` is explained field by field in the README in your own
  words.
- [ ] `runs/` is in `.gitignore`; only `config.json`, `src/`, `pin_order.cfg`,
  the README and screenshots are committed.

## 9. Stretch goals

1. **Harden the whole SoC**: project 09 CPU plus UART plus a 1 KB memory
   made from flip-flops. Expect 10 to 20 thousand cells and a 30 minute run.
   Find the maximum clock.
2. **Use a SRAM macro** (`sky130_sram_1kbyte_1rw1r_32x256_8`) instead of
   flip-flops for the memory. Learn `MACROS`, `EXTRA_LEFS`, `EXTRA_GDS_FILES`
   and macro placement.
3. **Multiple corners with real IO constraints**: write your own `.sdc` with
   `set_input_delay`, `set_output_delay` and a false path on `rst_n`.
4. **Power analysis**: run OpenROAD's `report_power` on the routed design
   with a VCD from the gate-level simulation to get switching activity.
5. **Try the IHP SG13G2 PDK** (130 nm BiCMOS, also open source, used by some
   Tiny Tapeout shuttles) and compare cell count and timing.
6. **Write a custom OpenLane 2 flow in Python** that skips CTS for a
   purely combinational block, using the `Flow` and `Step` classes.

## 10. Common mistakes

1. **Running the flow on RTL that was never linted.** Most first-run failures
   are latches, undriven outputs and width mismatches that Verilator would
   have flagged in one second.
2. **Relative paths without `dir::`.** OpenLane 2 resolves paths relative to
   the current directory unless you use the `dir::` prefix.
3. **Ignoring the `ss` corner.** Passing at `tt` and failing at `ss` is
   failing. Chips are sold at the slow corner.
4. **Confusing pre-route and post-route STA.** `stamidpnr` (after placement)
   uses wire estimates. Only `stapostpnr` counts.
5. **Chasing zero hold slack manually.** Let the repair step do it; if it
   cannot, the design has a structural problem (usually a gated clock or a
   combinational loop).
6. **Very high utilisation to "save area".** For a first hardening, area is
   free and routing failures cost hours.
7. **Editing the netlist by hand.** Never. Fix the RTL or the config and
   re-run.
8. **Committing `runs/`.** It is gigabytes. Git-ignore it on day one.
9. **Forgetting the async reset polarity.** Yosys maps `negedge rst_n` to
   `dfrtp` cells. If you wrote the reset synchronously it maps to a mux in
   front of a `dfxtp`, which is fine but changes the cell count you expected.
10. **Assuming DRC clean means correct.** DRC only checks geometry. LVS and
    gate-level simulation check function. You need all three.

## 11. What to write in the README for the portfolio

1. One paragraph: "UART hardened to SKY130A with OpenLane 2: 305 cells, 150 x
   150 um, timing clean at 143 MHz across three corners, DRC/LVS/antenna
   clean, gate-level simulation passing the original testbench."
2. The numbers table.
3. The run log: a table of `(run, change, setup WNS, utilisation, result)`.
4. The annotated KLayout screenshot and a zoomed screenshot of a few cells.
5. The worst timing path, pasted from `max.rpt`, with two sentences
   explaining where the time goes.
6. The flip-flop reconciliation: your hand count versus Yosys.
7. What broke and how you fixed it (from section 6).
8. How to reproduce: the Nix command and `make harden`.

## 12. Exercises

**Easy**
1. Set `CLOCK_PERIOD` to 3 ns and run. Read `max.rpt`. Which RTL signal is the
   critical path? Would you have guessed it?
2. Change `SYNTH_STRATEGY` from `AREA 0` to `DELAY 4`. Compare cell count and
   setup slack.

**Medium**
3. Remove `RUN_HEURISTIC_DIODE_INSERTION` and `GRT_REPAIR_ANTENNAS` and run.
   How many antenna violations appear? Look at one in KLayout and measure the
   wire length.
4. Reduce `DIE_AREA` to `[0,0,60,60]`. What fails first: placement, routing
   or DRC? Read the log to find the exact step.

**Hard**
5. Do stretch goal 1 (full SoC). Report cells, area, max clock, and the
   critical path, which will almost certainly be in the CPU's EX stage or the
   memory read mux.
6. Write an OpenSTA script outside OpenLane that loads `final/nl/uart_top.nl.v`,
   the liberty file and `final/spef/*.spef`, and reproduces the `stapostpnr`
   setup WNS to within 0.1 ns.

## 13. Where this shows up in a real chip

At a commercial design house, physical design (PD) is its own department,
and a block like your UART is one of hundreds that a PD engineer hardens in a
tapeout cycle using Cadence Innovus or Synopsys Fusion Compiler instead of
OpenROAD. The steps, the reports and the vocabulary are identical: they read
`summary.rpt`-style timing tables every morning, chase WNS and TNS toward
zero, and argue with the RTL team about whether a violating path should be
fixed with a pipeline stage (RTL change) or a placement constraint (PD
change). The `config.json` you wrote is a small version of the hundreds of
Tcl variables in a commercial flow script. DRC and LVS signoff runs on
Siemens Calibre take days on a full chip and are the last gate before tapeout;
an engineer who has personally driven a block from RTL to DRC-clean GDS,
even at 130 nm with open tools, has done the real thing at small scale, and
that is exactly what Tiny Tapeout will manufacture in project 12.
