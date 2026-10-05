# Logic synthesis: from RTL to gates

**What you will learn**
- What a synthesiser actually does to your Verilog, step by step: elaboration, technology-independent optimisation, and technology mapping.
- What is inside a liberty (`.lib`) file and how the synthesiser uses it.
- How to read a synthesised netlist and the area, timing, and power reports.
- The SDC (Synopsys Design Constraints) commands you must write, with examples: `create_clock`, `set_input_delay`, `set_output_delay`, false paths, multicycle paths.
- How your coding style changes the gates you get: resource sharing, mux versus priority chains, retiming, FSM extraction.
- A complete Yosys walkthrough on a counter and an ALU, mapping to SKY130 cells, and how to read `stat` output.
- A short look at high-level synthesis.

**Prerequisites**
- You have read `01-rtl-to-gds-overview.md` and know where synthesis sits in the flow.
- You can write a Verilog module with an `always_ff` block and a case statement.
- Yosys is installed (`brew install yosys` on macOS, or it comes with OpenLane; see `06-openlane-walkthrough.md`).

---

## 1. Why synthesis exists

You write `assign y = (a & b) | (c ^ d);`. Silicon cannot execute that expression. It can only be built from cells the fab knows how to make: a NAND with two inputs, an XOR, an inverter, a flop. Somebody has to translate the expression into a network of those cells, and do so in a way that is small, fast, and low power.

Doing this by hand for a 32-bit adder is tedious. For a million-gate design it is impossible. **Logic synthesis** is the program that does it. It is to Verilog what a compiler is to C, with one important difference: a C compiler produces a sequence of instructions to be executed one after another, while a synthesiser produces a physical structure in which everything happens at once.

The output is a **gate-level netlist**. It is still Verilog, and you can simulate it with Icarus, but it looks completely different from what you wrote.

---

## 2. The three phases

```
   RTL (.v)
     |
     v
   [1] Elaboration          Parse, resolve parameters, build a
                            hierarchy of modules, turn always blocks
                            into flops and muxes
     |
     v
   [2] Technology-          Simplify logic using Boolean algebra,
       independent           remove dead code, share resources,
       optimisation          extract FSMs. No cell library used yet.
     |
     v
   [3] Technology           Choose real cells from .lib to implement
       mapping               each piece of logic, sized to meet timing.
     |
     v
   Gate-level netlist (.v) + reports
```

### 2.1 Elaboration

Elaboration reads the text and builds an internal model. Specifically it:

- Parses the Verilog. Syntax errors stop here.
- Resolves parameters (`parameter WIDTH = 8`) and generates (`generate for`) into concrete hardware.
- Builds the module hierarchy: which module instantiates which.
- Converts `always_ff @(posedge clk)` blocks into flip-flops with the logic that feeds their D inputs.
- Converts `always_comb` and `assign` into combinational logic.
- Converts `if`/`case` into multiplexers.
- Converts `+`, `-`, `*`, `<`, etc. into abstract arithmetic cells (an "adder" cell with no particular implementation yet).

At the end of elaboration your design is a graph of abstract cells: `$add`, `$mux`, `$dff`, `$eq`, and so on (those are the Yosys names). Each still has the full bit width you wrote.

A very common surprise at this stage: **latches**. If a combinational block does not assign an output on every path, the synthesiser must remember the old value, and the only thing that can do that without a clock is a latch:

```verilog
// BAD: y is not assigned when sel == 2'b11, a latch is inferred
always_comb begin
    case (sel)
        2'b00: y = a;
        2'b01: y = b;
        2'b10: y = c;
    endcase
end

// GOOD: default covers every path
always_comb begin
    y = 1'b0;
    case (sel)
        2'b00: y = a;
        2'b01: y = b;
        2'b10: y = c;
        default: y = 1'b0;
    endcase
end
```

### 2.2 Technology-independent optimisation

This phase improves the abstract graph without knowing what cells the fab has:

- **Constant propagation.** If a signal is always 0, everything that depends only on it is simplified. `a & 1'b0` becomes `1'b0`.
- **Dead code removal.** Logic whose output goes nowhere is deleted. This is why an unused output can make an entire block vanish from the area report.
- **Boolean minimisation.** `(a & b) | (a & ~b)` becomes `a`. Tools like ABC use techniques far beyond Karnaugh maps, but the goal is the same.
- **Resource sharing.** If two adders are never used at the same time (they are in different branches of a case), one adder plus a mux is cheaper than two adders.
- **FSM extraction and re-encoding.** If the tool recognises a state register with a next-state case statement, it can choose a better encoding (one-hot for speed, binary for area).
- **Register optimisation.** Flops with a constant D input, or two flops that always hold the same value, are removed or merged.

### 2.3 Technology mapping

Now the liberty file is opened. The tool decides that this particular 3-input AND-OR expression is best made from a `sky130_fd_sc_hd__a21o_1` cell, that this flop is a `dfxtp_1`, and that this 8-bit adder should be a ripple of `fa_1` full adders (or, if timing is tight, something faster).

Mapping is driven by the constraints. Without a clock constraint every path is "fast enough" and the tool chooses the smallest cells. With a tight clock it chooses bigger, faster cells on the critical paths and small ones elsewhere.

Mapping combinational logic is done by ABC in the open source flow. ABC converts the logic into an **AIG** (And-Inverter Graph, a network of only 2-input ANDs and inverters), optimises it, and then covers it with library cells using dynamic programming: for each node, what is the cheapest cell whose function matches the local structure?

---

## 3. What is inside a liberty file

A `.lib` is a text catalogue. The important parts, using `sky130_fd_sc_hd__tt_025C_1v80.lib` (typical process, 25 C, 1.8 V) as the example:

### 3.1 Header

```
library (sky130_fd_sc_hd__tt_025C_1v80) {
    technology (cmos);
    delay_model : "table_lookup";
    time_unit : "1ns";
    capacitive_load_unit (1.0, "pf");
    voltage_unit : "1V";
    leakage_power_unit : "1nW";
    nom_process : 1.0;
    nom_temperature : 25.0;
    nom_voltage : 1.8;
    ...
```

The name tells you the **corner**: `tt` typical transistors, 25 degrees, 1.8 volts. There are separate `.lib` files for `ss_100C_1v60` (slow, hot, low voltage: the worst case for setup) and `ff_n40C_1v95` (fast, cold, high voltage: the worst case for hold). The STA chapter explains why.

### 3.2 A cell

```
    cell (sky130_fd_sc_hd__a21o_1) {
        area : 7.5072;
        cell_leakage_power : 0.0012;
        pin (A1) { direction : input; capacitance : 0.0017; }
        pin (A2) { direction : input; capacitance : 0.0016; }
        pin (B1) { direction : input; capacitance : 0.0018; }
        pin (X) {
            direction : output;
            function : "(A1&A2)|B1";
            max_capacitance : 0.16;
            timing () {
                related_pin : "A1";
                timing_sense : positive_unate;
                cell_rise (del_1_7_7) {
                    index_1 ("0.01, 0.023, 0.053, 0.12, 0.28, 0.65, 1.5");
                    index_2 ("0.0005, 0.0012, 0.003, 0.0075, 0.019, 0.047, 0.12");
                    values ( "0.11, 0.13, 0.16, 0.24, 0.42, 0.90, 2.1", \
                             ... 7 rows ... );
                }
                cell_fall (del_1_7_7) { ... }
                rise_transition (del_1_7_7) { ... }
                fall_transition (del_1_7_7) { ... }
            }
            timing () { related_pin : "A2"; ... }
            timing () { related_pin : "B1"; ... }
            internal_power () { ... }
        }
    }
```

Reading this:

- `area : 7.5072` is in square micrometres. The cell is 2.72 tall, so it is 2.76 wide, or 6 sites of 0.46 micrometre each.
- `function : "(A1&A2)|B1"` is what the cell computes. `a21o` means "AND 2 inputs, then OR with 1 more".
- `capacitance` on each input pin is how much load this pin presents to whoever drives it. Bigger cells (`_4`) have bigger input capacitance.
- `max_capacitance` on the output is the most load the cell may drive. Exceeding it is a **max cap violation**, and the tool will insert buffers.
- Each `timing ()` group is a **timing arc** from one input pin to the output. `cell_rise` is the delay for the output rising, as a 7 by 7 table indexed by input transition time (`index_1`, in ns) and output load (`index_2`, in pF). `rise_transition` is how slow the output edge will be, which becomes the `index_1` of the next cell.
- `timing_sense : positive_unate` means a rising input causes a rising output (for A1, with B1 = 0 and A2 = 1). `negative_unate` is inverting. `non_unate` is for XOR-like pins where the direction depends on other inputs.

### 3.3 A flop

```
    cell (sky130_fd_sc_hd__dfxtp_1) {
        area : 20.0192;
        ff (IQ, IQ_N) { clocked_on : "CLK"; next_state : "D"; }
        pin (CLK) { direction : input; clock : true; capacitance : 0.0025; }
        pin (D) {
            direction : input;
            timing () {
                related_pin : "CLK";
                timing_type : setup_rising;
                rise_constraint (...) { values (...); }
                fall_constraint (...) { values (...); }
            }
            timing () {
                related_pin : "CLK";
                timing_type : hold_rising;
                ...
            }
        }
        pin (Q) {
            direction : output;
            function : "IQ";
            timing () {
                related_pin : "CLK";
                timing_type : rising_edge;
                cell_rise (...) { ... }   /* this is the clk-to-q delay */
            }
        }
    }
```

A flop's `.lib` entry carries three numbers that STA needs: **setup** (D must be stable this long before CLK), **hold** (D must stay stable this long after CLK), and **clk-to-q** (Q changes this long after CLK). All three are tables too.

### 3.4 Power

```
            internal_power () {
                related_pin : "A1";
                rise_power (pwr_template) { values (...); }
                fall_power (pwr_template) { values (...); }
            }
```

Internal power is the energy dissipated inside the cell per transition, not counting the energy to charge the output load (which is computed from capacitance separately). `cell_leakage_power` is the static current when nothing switches. These feed the power report.

---

## 4. SDC: telling the synthesiser what "fast enough" means

Without constraints the synthesiser does not know your clock frequency. It will happily build a 32-bit ripple-carry adder that takes 8 ns because nobody said that was too slow. The SDC file fixes this.

### 4.1 create_clock

```tcl
create_clock -name clk -period 10.0 -waveform {0 5} [get_ports clk]
```

Defines a clock named `clk` on the port `clk`, period 10 ns, rising at 0 and falling at 5. `-waveform` is optional; the default is 50 percent duty. Every path between flops clocked by `clk` now has a 10 ns budget.

If you have a second clock:

```tcl
create_clock -name spi_clk -period 100.0 [get_ports sck]
```

Paths from `clk` flops to `spi_clk` flops are now checked with both clocks' edges. Usually that is wrong (they are asynchronous, and you have a synchroniser), so you declare them as separate groups:

```tcl
set_clock_groups -asynchronous -group {clk} -group {spi_clk}
```

### 4.2 set_input_delay and set_output_delay

Your chip's inputs come from another chip, or from a pad, and arrive some time after the clock edge. The synthesiser needs to know how much of the cycle is already used up.

```tcl
set_input_delay -clock clk -max 3.0 [get_ports data_in]
set_input_delay -clock clk -min 0.5 [get_ports data_in]
```

"Data on `data_in` arrives at most 3 ns after the clock edge, and at least 0.5 ns after." The `-max` is used for setup (the path from the port to the first flop has only 10 - 3 = 7 ns) and `-min` for hold.

```tcl
set_output_delay -clock clk -max 2.0 [get_ports data_out]
set_output_delay -clock clk -min -0.5 [get_ports data_out]
```

"The external device needs `data_out` stable 2 ns before its clock edge." So the path from the last flop to the port has 10 - 2 = 8 ns. A negative `-min` means the outside world needs the data held for 0.5 ns after the edge.

A common shortcut for a chip with no known board: set all input and output delays to 20 to 30 percent of the period.

### 4.3 False paths

Some paths exist in the netlist but are never exercised in a way that matters for timing. A classic case is a configuration register written once at boot and never changed:

```tcl
set_false_path -from [get_ports test_mode]
set_false_path -from [get_clocks clk] -to [get_clocks spi_clk]
```

The tool ignores these paths. Be careful: a false path that is actually real is a chip-killing bug that no tool will catch.

### 4.4 Multicycle paths

Suppose a multiplier takes two clock cycles by design, and the control logic only samples its output every second cycle. The path is allowed 20 ns, not 10:

```tcl
set_multicycle_path -setup 2 -from [get_pins mult/a_reg*/CLK] -to [get_pins mult/p_reg*/D]
set_multicycle_path -hold  1 -from [get_pins mult/a_reg*/CLK] -to [get_pins mult/p_reg*/D]
```

The second line is needed because by default the hold check moves along with the setup check and would demand the data to be held for a full cycle, which is not what you want. The `-hold 1` moves it back to the normal edge. This asymmetry trips up almost everyone the first time.

### 4.5 Other useful commands

```tcl
set_clock_uncertainty 0.25 [get_clocks clk]      ;# jitter + skew margin
set_clock_transition 0.15 [get_clocks clk]       ;# assumed clock edge slew
set_max_fanout 10 [current_design]
set_max_transition 1.5 [current_design]
set_load 0.05 [all_outputs]                       ;# pF on each output port
set_driving_cell -lib_cell sky130_fd_sc_hd__buf_2 [all_inputs]
```

### 4.6 A complete SDC for the counter

```tcl
# counter.sdc
create_clock -name clk -period 10.0 [get_ports clk]
set_clock_uncertainty 0.25 [get_clocks clk]
set_input_delay  -clock clk -max 2.0 [get_ports {rst_n en}]
set_input_delay  -clock clk -min 0.5 [get_ports {rst_n en}]
set_output_delay -clock clk -max 2.0 [get_ports count*]
set_output_delay -clock clk -min 0.0 [get_ports count*]
set_load 0.02 [all_outputs]
set_driving_cell -lib_cell sky130_fd_sc_hd__buf_2 [all_inputs]
```

---

## 5. Yosys walkthrough 1: the counter

### 5.1 The RTL

```verilog
// counter.v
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

### 5.2 The script

Save as `counter.ys`:

```
# 1. Read the RTL
read_verilog -sv counter.v

# 2. Elaborate: set top module, check hierarchy
hierarchy -check -top counter

# 3. Convert always blocks to flops and muxes
proc

# 4. Technology-independent optimisation
opt
fsm
opt
memory
opt

# 5. Show the abstract design before mapping
stat

# 6. Map abstract cells (adders, muxes) to gate-level primitives
techmap
opt

# 7. Map flops to library flops
dfflibmap -liberty sky130_fd_sc_hd__tt_025C_1v80.lib

# 8. Map combinational logic with ABC using the library
abc -liberty sky130_fd_sc_hd__tt_025C_1v80.lib

# 9. Clean up and report
opt_clean
stat -liberty sky130_fd_sc_hd__tt_025C_1v80.lib

# 10. Write the netlist
write_verilog -noattr counter_netlist.v
```

Run with `yosys counter.ys`. The `.lib` path must point to your PDK; with ciel-installed SKY130 it is under `$PDK_ROOT/sky130A/libs.ref/sky130_fd_sc_hd/lib/`.

### 5.3 What each command does

| Command | Phase | Effect |
|---|---|---|
| `read_verilog -sv` | Elaboration | Parse the file into Yosys's internal representation (RTLIL). `-sv` enables SystemVerilog syntax like `logic` and `always_ff`. |
| `hierarchy -check -top` | Elaboration | Pick the top module, instantiate submodules, error on missing ones. |
| `proc` | Elaboration | Turn `always` blocks ("processes") into `$dff`, `$mux`, and `$adff` cells. After this there are no processes left. |
| `opt` | Optimisation | A bundle of passes: `opt_expr` (constant folding), `opt_merge` (merge identical cells), `opt_muxtree` (remove unreachable mux inputs), `opt_reduce`, `opt_dff` (remove flops with constant inputs), `opt_clean` (remove unused wires and cells). |
| `fsm` | Optimisation | Detect state machines, extract them, re-encode, and re-insert. |
| `memory` | Optimisation | Convert `$memrd`/`$memwr` cells into either flops or a memory macro. |
| `stat` | Report | Count cells. Before mapping this shows abstract `$add`, `$mux` etc. |
| `techmap` | Mapping | Replace abstract cells with gate-level Yosys primitives (`$_AND_`, `$_XOR_`, `$_DFF_P_`) using Yosys's built-in techmap library. An `$add` becomes a chain of full adders built from XOR and AND. |
| `dfflibmap -liberty` | Mapping | Replace `$_DFF_P_` etc. with the closest flop in the `.lib`. |
| `abc -liberty` | Mapping | Send all combinational logic to ABC, which optimises and maps it onto library gates. |
| `opt_clean` | Cleanup | Remove wires and cells left dangling. |
| `stat -liberty` | Report | Count library cells and sum their areas. |
| `write_verilog -noattr` | Output | Write the netlist. `-noattr` omits Yosys's attribute comments for readability. |

### 5.4 The stat output before mapping

```
=== counter ===

   Number of wires:                  6
   Number of wire bits:             19
   Number of public wires:           4
   Number of public wire bits:      11
   Number of cells:                  4
     $add                            1
     $dff                            1
     $mux                            2
```

Read this as: one 8-bit adder, one 8-bit flop (Yosys counts a multi-bit flop as one cell here), and two 8-bit muxes (one for the reset, one for the enable). Exactly what the RTL says.

### 5.5 The stat output after mapping

```
=== counter ===

   Number of wires:                 31
   Number of wire bits:             46
   Number of public wires:           4
   Number of public wire bits:      11
   Number of cells:                 26
     sky130_fd_sc_hd__a21oi_1        3
     sky130_fd_sc_hd__and2_1         1
     sky130_fd_sc_hd__and3_1         2
     sky130_fd_sc_hd__and4_1         1
     sky130_fd_sc_hd__dfxtp_1        8
     sky130_fd_sc_hd__inv_1          1
     sky130_fd_sc_hd__nand2_1        2
     sky130_fd_sc_hd__nor2_1         2
     sky130_fd_sc_hd__o21ai_1        1
     sky130_fd_sc_hd__xor2_1         3
     sky130_fd_sc_hd__xnor2_1        2

   Chip area for module '\counter': 246.4128
```

Your exact numbers will differ by Yosys and ABC version, but the shape is always the same:

- 8 `dfxtp_1` flops, one per bit of `count`. These are 20.02 square micrometres each, so 160 of the 246 total area is flops. **Flops dominate the area of small designs.**
- XOR/XNOR cells for the sum bits of the incrementer.
- AND/NAND/NOR chains for the carry. An incrementer's carry into bit n is `en & count[0] & ... & count[n-1]`, which is why you see `and3`, `and4`.
- `a21oi` and `o21ai` are "AND-OR-invert" compound cells. ABC likes them because they implement a mux-like function in one cell.
- The reset is folded into the logic feeding D, since `dfxtp` has no reset pin. If you had written an asynchronous reset (`always_ff @(posedge clk or negedge rst_n)`), `dfflibmap` would pick `dfrtp_1` instead, which has one.

Area is the sum of `area` attributes from the `.lib`, in square micrometres. It does not include wires, fillers, or the empty space from utilisation, so the real chip will be about twice this.

### 5.6 The netlist

`counter_netlist.v`, trimmed to one bit:

```verilog
module counter(clk, rst_n, en, count);
  wire _00_;
  wire _01_;
  ...
  input clk;
  input rst_n;
  input en;
  output [7:0] count;

  sky130_fd_sc_hd__xor2_1 _15_ (
    .A(en),
    .B(count[0]),
    .X(_00_)
  );
  sky130_fd_sc_hd__and2_1 _16_ (
    .A(_00_),
    .B(rst_n),
    .X(_01_)
  );
  sky130_fd_sc_hd__dfxtp_1 _24_ (
    .CLK(clk),
    .D(_01_),
    .Q(count[0])
  );
  ...
endmodule
```

Things to notice:

- Instance names are `_15_`, `_16_`. Wire names are `_00_`. Yosys does not try to keep your names for internal nodes. Your port names and register names (`count`) survive.
- Every cell is a module instance from the library. To simulate this you need the library's Verilog models: `iverilog -g2012 -o sim counter_netlist.v tb.v $PDK_ROOT/sky130A/libs.ref/sky130_fd_sc_hd/verilog/primitives.v $PDK_ROOT/.../sky130_fd_sc_hd.v`.
- The function is preserved. Bit 0 is `count[0] <= (en ^ count[0]) & rst_n`, which is exactly right: toggle when enabled, clear on reset.

---

## 6. Yosys walkthrough 2: an ALU

An ALU (Arithmetic Logic Unit) shows resource sharing and mux structure.

### 6.1 The RTL

```verilog
// alu.v
module alu (
    input  logic [7:0] a,
    input  logic [7:0] b,
    input  logic [2:0] op,
    output logic [7:0] y,
    output logic       zero
);
    always_comb begin
        case (op)
            3'b000: y = a + b;
            3'b001: y = a - b;
            3'b010: y = a & b;
            3'b011: y = a | b;
            3'b100: y = a ^ b;
            3'b101: y = a << 1;
            3'b110: y = a >> 1;
            default: y = 8'd0;
        endcase
    end
    assign zero = (y == 8'd0);
endmodule
```

### 6.2 Script

Same as the counter, with `alu.v` and `-top alu`. There are no flops, so `dfflibmap` does nothing, but it is harmless to leave it.

### 6.3 Before mapping

```
   Number of cells:                 12
     $add                            1
     $sub                            1
     $and                            1
     $or                             1
     $xor                            1
     $shl                            1
     $shr                            1
     $eq                             1
     $pmux                           1
     $logic_not                      1
     ...
```

One of each operation, and a `$pmux` (parallel mux, Yosys's representation of a case statement with one-hot selects). Notice `$add` and `$sub` are separate. A human would say "a - b is a + ~b + 1, share the adder". Yosys's `opt` does not do this by default; the `share` pass and `alumacc` pass can merge them:

```
alumacc      ;# recognise add/sub/compare and merge into $alu cells
share        ;# share resources used in mutually exclusive branches
opt
```

Add these after `proc` and before `techmap`, and the two arithmetic cells become one `$alu` cell with a mode input.

### 6.4 After mapping

```
   Number of cells:                 79
     sky130_fd_sc_hd__a21o_1         4
     sky130_fd_sc_hd__a21oi_1        7
     sky130_fd_sc_hd__a221o_1        2
     sky130_fd_sc_hd__a22o_1         6
     sky130_fd_sc_hd__and2_1         2
     sky130_fd_sc_hd__inv_1          5
     sky130_fd_sc_hd__mux2_1         8
     sky130_fd_sc_hd__mux4_1         4
     sky130_fd_sc_hd__nand2_1       11
     sky130_fd_sc_hd__nor2_1         8
     sky130_fd_sc_hd__nor3_1         2
     sky130_fd_sc_hd__o21ai_1        6
     sky130_fd_sc_hd__or2_1          2
     sky130_fd_sc_hd__xnor2_1        5
     sky130_fd_sc_hd__xor2_1         7

   Chip area for module '\alu': 508.9856
```

- `mux2` and `mux4` cells implement the case statement. An 8-way case on 8 bits needs about 8 mux4 + 8 mux2 or equivalent; ABC has merged some into `a22o` (two AND pairs ORed, which is a mux when the selects are one-hot).
- XOR/XNOR for the adder's sum bits and the XOR operation.
- The `zero` flag is an 8-input NOR built from `nor3` and `nand2`.
- 509 square micrometres with no flops at all. Combinational logic is not free.

### 6.5 Adding a timing constraint

Yosys by itself does not do timing-driven mapping (ABC has some support via `abc -D <delay_ps>`, and OpenLane passes the clock period through). To see the effect, rerun with:

```
abc -liberty sky130_fd_sc_hd__tt_025C_1v80.lib -D 2000   ;# target 2 ns
```

You will see more `_2` and `_4` drive strength cells and a bigger area. Then check the result with OpenSTA:

```tcl
# alu_sta.tcl
read_liberty sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog alu_netlist.v
link_design alu
create_clock -name virt -period 5.0
set_input_delay -clock virt 0 [all_inputs]
set_output_delay -clock virt 0 [all_outputs]
report_checks -path_delay max
```

A combinational block has no flops, so you use a **virtual clock** to give the tool a period to check against. The report will show the longest path (almost always through the adder's carry chain to the `zero` flag) with its delay. The STA chapter explains how to read it line by line.

---

## 7. How coding style changes the result

The synthesiser is smart, but it builds what you describe. Four patterns matter enormously.

### 7.1 Resource sharing

```verilog
// Version A: two multipliers
always_comb begin
    if (sel) y = a * b;
    else     y = c * d;
end

// Version B: one multiplier, two muxes
always_comb begin
    m1 = sel ? a : c;
    m2 = sel ? b : d;
    y  = m1 * m2;
end
```

Version A elaborates to two 8-bit multipliers (about 60 cells each) and a mux. Version B elaborates to two 8-bit muxes (8 cells each) and one multiplier. Yosys's `share` pass can convert A to B, but it does not always find it, especially across `always` blocks. Writing B explicitly is safer. The cost is that the mux delay now sits before the multiplier on the critical path.

### 7.2 Mux versus priority chain

```verilog
// if-else chain: PRIORITY. sel[0] beats sel[1] beats sel[2].
always_comb begin
    if      (sel[0]) y = a;
    else if (sel[1]) y = b;
    else if (sel[2]) y = c;
    else             y = d;
end

// case: PARALLEL. Synthesiser assumes only one matches.
always_comb begin
    case (1'b1)
        sel[0]:  y = a;
        sel[1]:  y = b;
        sel[2]:  y = c;
        default: y = d;
    endcase
end
```

The if-else chain produces a chain of 2:1 muxes, three deep. The delay from `sel[2]` to `y` passes through all three. If you know only one `sel` bit is ever set (one-hot), the case version with `unique case` or a `parallel_case` attribute produces an AND-OR structure one level deep. In SystemVerilog:

```verilog
always_comb begin
    unique case (1'b1)
        ...
    endcase
end
```

`unique` tells the synthesiser that no two items overlap, and tells the simulator to warn if they ever do. If your selects can overlap and you use `unique`, you get a silicon bug. Priority chains are the safe default; parallel muxes are the optimisation.

```
   Priority (if-else):          Parallel (unique case):

   d --\                        a --[AND sel0]--\
   c --[mux sel2]--\            b --[AND sel1]---[OR]-- y
   b --[mux sel1]---\           c --[AND sel2]--/
   a --[mux sel0]----[y]        d --[AND none]-/

   depth 3                      depth 2
```

### 7.3 Register retiming

Suppose you have a big combinational block followed by a flop, and the block is too slow:

```verilog
always_ff @(posedge clk) y <= f(g(h(x)));    // f, g, h each 3 ns; clock is 5 ns
```

Retiming moves flops across logic without changing function. If you add flops at the input:

```verilog
always_ff @(posedge clk) begin
    x_r <= x;
    y   <= f(g(h(x_r)));
end
```

the tool may move `x_r` forward to sit between `h` and `g`, and add another between `g` and `f`, so each stage is 3 ns. The output is now two cycles late, and the tool has to be told this is allowed. Commercial tools do this with a `-retime` option. Yosys does not retime across library cells automatically; the ABC `dretime` command can, but it is rarely used. In practice, on the open source flow, **you** pipeline by hand:

```verilog
always_ff @(posedge clk) begin
    s1 <= h(x);
    s2 <= g(s1);
    y  <= f(s2);
end
```

This is the single most important skill for meeting timing and the STA chapter returns to it.

### 7.4 FSM extraction

```verilog
typedef enum logic [1:0] {IDLE, RUN, DONE} state_t;
state_t state, next;

always_ff @(posedge clk)
    if (!rst_n) state <= IDLE;
    else        state <= next;

always_comb begin
    next = state;
    case (state)
        IDLE: if (start) next = RUN;
        RUN:  if (cnt == 7) next = DONE;
        DONE: next = IDLE;
        default: next = IDLE;
    endcase
end
```

Yosys's `fsm` pass finds `state`, sees it is only compared to constants and assigned constants, extracts the transition table, and re-encodes it. With `fsm_recode -encoding one-hot` you get three flops (one per state) and decode logic that is a single wire per state. With binary you get two flops and an AND gate per decode. One-hot is faster and often smaller for state machines with fewer than about 16 states. For the extraction to work, the state register must not be used in arithmetic or exported as an output; otherwise the tool cannot change its encoding and leaves it alone.

### 7.5 Things that block optimisation

- **Hierarchy.** By default, optimisation does not cross module boundaries. A constant driven into a submodule's input is not propagated inside it. Use `flatten` in Yosys (or leave `SYNTH_FLATTEN` at its default in OpenLane) to merge everything into one module before optimising.
- **`keep` attributes.** `(* keep *)` on a wire or cell prevents its removal. Useful for debug, harmful if forgotten.
- **Unused outputs.** If a module's output is left unconnected at the top, the logic driving it is deleted after flattening. Your area report can shrink alarmingly. This is correct behaviour.

---

## 8. Reading the reports

### 8.1 Area

From `stat -liberty`:

```
   Chip area for module '\alu': 508.9856
```

Divide by cell area to sanity-check. If flops are 20 square micrometres and you have 100 flops, that is 2000 square micrometres before any logic. For SKY130, a rule of thumb: 1 mm^2 holds about 100k to 150k cells at 50 percent utilisation.

Commercial tools report area broken down: combinational, sequential, buffer/inverter, macro. A high buffer count (over 20 percent) hints that the design has long wires or high fanout.

### 8.2 Timing

Yosys itself does not report timing. OpenSTA or OpenLane's synthesis STA step does. The essential summary:

```
wns  -0.35    ;# worst negative slack, ns
tns  -2.10    ;# total negative slack, ns
```

WNS is the worst single path; TNS is the sum over all failing paths. WNS of -0.35 with TNS of -2.10 means a handful of paths are failing by a small amount. WNS of -0.35 with TNS of -400 means thousands of paths are failing and the design needs architecture changes, not cell swaps.

Post-synthesis timing is pessimistic on wires (uses estimates) and optimistic on clocks (ideal, no skew). Treat it as a rough guide. If it fails by more than 20 percent of the period, fix the RTL now.

### 8.3 Power

OpenSTA can report power from the `.lib` data if you give it switching activity:

```tcl
set_power_activity -input -activity 0.1 -duty 0.5
report_power
```

```
Group                  Internal  Switching    Leakage      Total
                          Power      Power      Power      Power (Watts)
----------------------------------------------------------------
Sequential             1.20e-05   3.10e-06   2.10e-09   1.51e-05
Combinational          8.30e-06   9.40e-06   5.60e-09   1.77e-05
----------------------------------------------------------------
Total                  2.03e-05   1.25e-05   7.70e-09   3.28e-05
```

Internal power is inside the cells; switching power is charging the wires; leakage is static. Without a real activity file (VCD from simulation, covered in the signoff chapter) these numbers are guesses within a factor of 3.

---

## 9. A short section on high-level synthesis

**High-level synthesis** (HLS) takes C, C++, or Python-like code and produces RTL. The tool decides which operations happen in which clock cycle (scheduling), how many adders or multipliers to build (allocation), and which operation uses which unit (binding). You annotate the code with pragmas like "unroll this loop" or "pipeline this function with initiation interval 1".

```c
// HLS input: a 4-tap FIR filter
int fir(int x, int coef[4]) {
    static int shift[4];
    #pragma HLS PIPELINE II=1
    int acc = 0;
    for (int i = 3; i > 0; i--) shift[i] = shift[i-1];
    shift[0] = x;
    for (int i = 0; i < 4; i++) acc += shift[i] * coef[i];
    return acc;
}
```

The tool produces a pipelined datapath with four multipliers and an adder tree, plus a control FSM. Commercial tools: Vitis HLS (AMD/Xilinx), Catapult (Siemens), Stratus (Cadence). Open source: Bambu, and the Python-based generators (Amaranth, Chisel, PyMTL) which are better described as "RTL in a nicer language" than HLS.

HLS is widely used for signal processing and machine learning accelerators where the algorithm is clear and the datapath is regular. It is rarely used for processors, bus fabrics, or anything with complex control, because the generated RTL is hard to read and debug and the tool's timing is hard to control. Learn RTL first; HLS is a productivity tool for people who already understand what it will generate.

---

## 10. Pitfalls

1. **No SDC, or an SDC with a wrong clock.** Synthesis without constraints gives the smallest, slowest design. A period in the wrong units (10 meaning 10 ps instead of 10 ns) makes every path fail and the tool goes wild upsizing.
2. **Latches from incomplete case or if.** Always assign a default. Grep the synthesis log for "latch".
3. **Simulation and synthesis mismatch.** `initial` blocks, `#` delays, `x` comparisons (`if (a === 1'bx)`), and `casex` behave differently or not at all in synthesis. The netlist will not do what the RTL simulation did.
4. **Trusting post-synthesis timing.** It has no wires and no clock tree. A design that passes here can fail badly after routing.
5. **Forgetting the library Verilog models when simulating a netlist.** The error "unknown module sky130_fd_sc_hd__nand2_1" means you did not pass the PDK's `.v` files to iverilog.
6. **Multicycle path without the hold adjustment.** `set_multicycle_path -setup 2` alone moves the hold check too, creating impossible hold requirements. Always pair it with `-hold 1`.
7. **Large `case` with non-constant items.** The `fsm` pass and mux optimisation only work when case items are constants. `case (x) a: ... b: ...` with `a` and `b` signals produces a priority comparator chain.
8. **Expecting Yosys to retime.** It does not, by default. Pipeline by hand.

---

## 11. Exercises

### Easy

**E1.** Write the SDC for a design with a 50 MHz clock on port `clk`, all inputs arriving 4 ns after the clock, all outputs needed 4 ns before the next edge.

*Answer:*
```tcl
create_clock -name clk -period 20.0 [get_ports clk]
set_input_delay  -clock clk 4.0 [all_inputs]
set_output_delay -clock clk 4.0 [all_outputs]
```
(You should remove `clk` itself from `all_inputs`; tools warn but usually tolerate it. `[remove_from_collection [all_inputs] [get_ports clk]]` is the clean form.)

**E2.** Which Yosys command turns `always_ff` blocks into flop cells?

*Answer:* `proc`.

**E3.** In the counter `stat` output, why are there 8 `dfxtp_1` cells and not one?

*Answer:* Before mapping, Yosys represents the 8-bit register as one `$dff` cell of width 8. `dfflibmap` maps each bit onto a single-bit library flop, since SKY130 has no multi-bit flop cells.

### Medium

**M1.** Take the ALU and add a registered output (`y` becomes a flop output). Rerun Yosys. Predict how many `dfxtp_1` cells appear and how the area changes, then verify.

*Answer:* 8 flops for `y` (and 1 for `zero` if you register that too), so 8 or 9 `dfxtp_1`. Area rises by 8 x 20.02 = 160 (or 180) square micrometres, to around 670 to 690. The combinational count barely changes.

**M2.** Rewrite this priority chain as a parallel case, state the assumption you are making, and explain what happens if the assumption is wrong.

```verilog
if      (req[0]) grant = 4'b0001;
else if (req[1]) grant = 4'b0010;
else if (req[2]) grant = 4'b0100;
else if (req[3]) grant = 4'b1000;
else             grant = 4'b0000;
```

*Answer:*
```verilog
unique case (1'b1)
    req[0]:  grant = 4'b0001;
    req[1]:  grant = 4'b0010;
    req[2]:  grant = 4'b0100;
    req[3]:  grant = 4'b1000;
    default: grant = 4'b0000;
endcase
```
Assumption: at most one `req` bit is set at a time. If two are set, the original gave priority to the lowest; the `unique` version lets the synthesiser build an OR of the matching outputs, so `req = 4'b0011` could produce `grant = 4'b0011`, two grants at once. For an arbiter that is exactly the wrong result, so this rewrite is only valid if the requests are guaranteed one-hot.

**M3.** The `.lib` gives a NAND2 input capacitance of 0.0015 pF. A signal drives 20 NAND2 inputs plus 0.02 pF of wire. What load does the driver see, and what will happen if the driver's `max_capacitance` is 0.04 pF?

*Answer:* 20 x 0.0015 + 0.02 = 0.05 pF. This exceeds 0.04 pF, so it is a max capacitance violation. The synthesiser (or later the PnR tool) will either upsize the driver to a `_2` or `_4` cell with a higher limit, or insert a buffer tree splitting the fanout into two groups of 10.

### Hard

**H1.** Write a 4-state FSM (IDLE, LOAD, SHIFT, DONE) with a 3-bit counter in the SHIFT state. Synthesise once with `fsm_recode -encoding binary` and once with `-encoding one-hot`. Compare flop count, total cell count, and area. Explain the difference.

*Answer:* Binary: 2 state flops + 3 counter flops = 5 flops; the next-state logic decodes 2 bits with ANDs. One-hot: 4 state flops + 3 counter flops = 7 flops; next-state logic is smaller because each state is a single wire. For a 4-state machine the flop cost (2 extra x 20 = 40 square micrometres) usually outweighs the logic savings, so binary is smaller. One-hot becomes better for larger machines or when the state decode is on the critical path. Actual numbers depend on the Yosys version; the point is to run both and observe.

**H2.** Explain why `set_multicycle_path -setup 2` without `-hold 1` creates an impossible hold constraint. Draw the launch and capture edges.

*Answer:*
```
   clk   |____|----|____|----|____|----|
         0    5    10   15   20   25   30
   launch ^
   normal setup capture       ^ (10)
   MCP setup 2 capture                 ^ (20)
   default hold capture for MCP 2:     edge before setup capture = 10
   with -hold 1:  hold capture moves back 1 edge = 0
```
By default, the hold check is done against the edge one cycle before the setup capture edge. With setup at cycle 2 (edge at 20 ns), hold defaults to the edge at 10 ns, which demands the data launched at 0 must not change until after 10 ns. That means the path must be slower than 10 ns for hold and faster than 20 ns for setup, forcing the tool to insert 10 ns of delay. `-hold 1` moves the hold capture edge back by one cycle to 0 ns, the launch edge, restoring the normal "data must not change within the hold window after the launch edge" check.

**H3.** Take the counter netlist, simulate it with iverilog using the SKY130 Verilog models and a testbench, and confirm it counts. Then change one `.X` connection in the netlist by hand (introducing a bug) and show the testbench catches it. What check in the real flow would catch a bug like this, if it had been introduced by a tool?

*Answer:* The testbench should show count incrementing 0, 1, 2, ... when `en` is high; with the broken netlist it will show a wrong sequence. In the real flow, **formal equivalence checking** (RTL versus netlist, see the signoff chapter) would catch a tool-introduced logic error without needing a testbench, and **gate-level simulation** is the second line of defence.

---

## 12. Where this shows up in a real chip

On a commercial project, synthesis is run by the RTL team or a dedicated synthesis engineer, nightly, on every block, with Design Compiler or Genus. Each morning the team looks at the area trend (is the block growing?), the worst path (is it the same one as yesterday?), and the warnings (any new latches?). Synthesis constraints are reviewed as carefully as the RTL, because a wrong false path is invisible until the chip fails in the field. The netlist that synthesis produces is formally checked against the RTL, then handed to the physical design team, who will re-synthesise inside the PnR tool anyway (Fusion Compiler and Innovus both do "physical synthesis" with placement information). What you learned here with Yosys on a counter is the same thing they do on a hundred-million-gate SoC; the tools are bigger and the reports are longer, but `create_clock`, `stat`, the `.lib` tables, and the tension between priority and parallel logic are identical.

Next: `03-static-timing-analysis.md`, where the netlist meets the clock.
