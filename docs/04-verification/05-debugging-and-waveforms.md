# Debugging and waveforms

**What you will learn**
- A repeatable workflow for going from "the test failed" to "here is the
  line that is wrong".
- How to read waveforms effectively in GTKWave (and Surfer), including
  grouping, radix, markers, and saving your setup.
- How to find the first point of divergence, binary search over time, and
  trace a wrong output backwards through the datapath.
- The common bug classes in RTL and what each looks like in a waveform.
- How to debug X propagation.
- A complete worked debugging session on a broken FIFO.
- What gate-level simulation is for and when to trust the tool over your
  own design.

**Prerequisites**
- `01-why-verification.md` and `02-cocotb.md` (the FIFO from section 9 of
  the cocotb document is the one broken here).
- You have opened a VCD file in GTKWave at least once
  (`lessons/01-gates` does this with `make wave`).
- Verilog: non-blocking assignment, reset, the meaning of X and Z.

---

## 1. The debug workflow

Debugging is a search. The bug is somewhere in the design (or the
testbench, or your understanding of the specification), and each step of
the workflow shrinks the region where it can be.

```
   +---------------------------+
   | 1. Reproduce              |  same test, same seed, same RTL
   +-------------+-------------+
                 v
   +---------------------------+
   | 2. Read the FIRST error   |  not the last; later errors are usually consequences
   +-------------+-------------+
                 v
   +---------------------------+
   | 3. Form a hypothesis      |  "count is off by one after a simultaneous read/write"
   +-------------+-------------+
                 v
   +---------------------------+
   | 4. Find the first         |  waveform: the earliest cycle where any signal
   |    divergence in time     |  differs from what the spec says it should be
   +-------------+-------------+
                 v
   +---------------------------+
   | 5. Trace backwards        |  from the wrong signal to the signals that
   |    through logic          |  computed it, one level at a time, until you
   |                           |  reach a signal that is correct
   +-------------+-------------+
                 v
   +---------------------------+
   | 6. Locate the RTL line    |  the assignment between the last correct
   |                           |  signal and the first wrong one
   +-------------+-------------+
                 v
   +---------------------------+
   | 7. Fix, and write a       |  a directed test that fails before the fix
   |    regression test        |  and passes after
   +---------------------------+
```

Two rules that beginners break constantly:

- **Do not change the code before you understand the bug.** "Let me try
  flipping this and see" produces a design that passes the one failing
  test and fails three others next week.
- **Do not trust your memory of the RTL.** Open the file. The line you
  remember writing is not always the line that is there.

Time budget: steps 1 to 4 should take minutes. If step 5 is taking more
than an hour, your hypothesis is wrong; go back to step 3 and form a
different one.

---

## 2. Reading GTKWave effectively

GTKWave is the standard open source waveform viewer. It reads VCD (Value
Change Dump), FST (a compressed format that is much faster for large
dumps), and a few others.

### 2.1 Getting a waveform

In a plain Verilog testbench:

```verilog
initial begin
    $dumpfile("wave.vcd");
    $dumpvars(0, tb_fifo);   // 0 = this scope and everything below it
end
```

With cocotb, `make WAVES=1`. With Verilator, `--trace` or `--trace-fst`.
For anything over a few thousand cycles prefer FST: with Icarus, run
`vvp sim.vvp -fst` and the `$dumpfile` output becomes FST automatically.

Open it: `gtkwave wave.vcd` or `gtkwave wave.fst`.

### 2.2 The layout

```
   +-------------------+-----------------------------------------------------+
   | SST (tree of      |  Signals    |  Waves                                |
   | module instances) |  (names,    |  time ---->                           |
   |                   |   values at |                                       |
   |  tb_fifo          |   cursor)   |   clk    _|~|_|~|_|~|_|~|_|~|_        |
   |   +- dut          |             |   rst_n  ____|~~~~~~~~~~~~~~~~        |
   |       +- ...      |  clk        |   wr_ptr 0   |1  |2  |3  |0          |
   |                   |  rst_n      |                                       |
   | [signal list for  |  wr_ptr[2:0]|                                       |
   |  selected scope]  |  ...        |                                       |
   +-------------------+-------------+---------------------------------------+
```

- **SST** (Signal Search Tree): click a module instance and its signals
  appear below. Double-click or use "Append" to add them to the wave
  panel.
- **Signals** column shows names and the value at the primary marker.
- **Waves** panel is where the time axis lives.

### 2.3 Adding and organising signals

The single most effective habit: **add signals in the order of the data
flow and group them by interface**, not in alphabetical order.

For the FIFO:

```
   --- clock and reset ---
   clk
   rst_n
   --- write side ---
   in_valid
   in_ready
   in_data[7:0]
   --- read side ---
   out_valid
   out_ready
   out_data[7:0]
   --- internal ---
   wr_ptr[2:0]
   rd_ptr[2:0]
   full
   empty
   mem[0..3]
```

The "---" lines are **blank/comment traces**: `Edit > Insert Comment` and
`Edit > Insert Blank`. They cost nothing and make the panel readable.

**Grouping**: select several signals, `Edit > Combine Down` merges them
into one bus (useful for turning `wr_en` and `rd_en` into a 2-bit "op"
trace). Right-click a group to collapse it. Version 3.3.100 and later
also have `Edit > Create Group` to make a named, collapsible folder.

**Highlighting**: click a signal name to highlight its trace. Use
`Edit > Color Format` to give a colour to important signals (say, red for
`full`, green for the handshake).

### 2.4 Radix

Right-click a bus name, `Data Format`: Hex, Decimal, Signed Decimal,
Binary, ASCII, Octal. Set every data bus to hex and every counter/pointer
to decimal. For a signed datapath (audio, DSP) use Signed Decimal; the
same bits displayed unsigned look like garbage.

`Data Format > Analog > Step` turns a bus into an oscilloscope-style plot;
excellent for watching a counter climb or a filter output.

### 2.5 Markers, zoom, search

- **Primary marker**: left-click in the wave panel. The Signals column
  now shows every value at that time. This is your cursor.
- **Baseline marker** (`Markers > Drop Named Marker` or `B` key): set it
  at the last known-good cycle, then the status bar shows the delta from
  baseline to the primary marker, which is how you count cycles.
- **Named markers**: `Markers > Drop Named Marker`, up to 26, labelled
  A to Z. Drop one at every "interesting event" you find: reset release,
  first write, first mismatch.
- **Zoom**: `Ctrl + scroll`, or `Time > Zoom > Zoom Fit`, `Zoom In`,
  `Zoom Out`. The `+` and `-` keys. **Zoom Best Fit** is often what you
  want after opening.
- **Go to time**: `Time > Move To Time`, type `1237ns`. Your failing
  assertion printed the time; this takes you there.
- **Find an edge**: select a signal, then `Search > Signal Search Tree`
  or use the toolbar arrows "find next edge / previous edge" to jump to
  the next transition of the highlighted signal. Very fast for "when did
  `full` first assert?"
- **Find a value**: `Search > Pattern Search` lets you search for the
  cycle where a bus equals a value, or where a set of signals matches a
  pattern (for example `in_valid=1 in_ready=1 full=1`). This is how you
  find "the first illegal write" in a million-cycle dump.

### 2.6 Saving your setup: the .gtkw file

Every time you reopen a VCD, GTKWave starts empty. `File > Write Save
File` writes a `.gtkw` file with your signal list, groups, radixes,
colours, markers, and zoom. Reopen with:

```
gtkwave wave.vcd fifo_debug.gtkw
```

Or from a Makefile target. Keep one `.gtkw` per block in the repository
next to the test; the next person to debug that block will thank you.
The file is plain text and can be hand-edited (for example, to fix up the
path when the top module is renamed).

### 2.7 Command line and scripting

```
gtkwave -a fifo.gtkw wave.fst          # load save file
gtkwave --rcvar 'fontname_signals Monospace 10' wave.vcd
```

GTKWave has a Tcl interface (`-S script.tcl`) for automation: open a dump,
add a signal list, zoom to a time, and write a PNG. This is used in
continuous integration to attach a screenshot to a failing regression
job automatically.

---

## 3. Surfer as an alternative

Surfer is a newer waveform viewer written in Rust. It runs natively and
also in a browser (there is a hosted version and a VS Code extension). It
reads VCD and FST.

Why people choose it:

- Much faster on large FST files, and a modern interface.
- Keyboard-driven: type a signal name to add it, `f` to fit, and so on.
- Signal "translators": display a bus as an enum name, a RISC-V
  instruction disassembly, or a floating point number.
- State files (`.surf.ron`) equivalent to `.gtkw`.
- Runs inside VS Code next to your RTL, and supports clicking a signal to
  jump to its source.

Why you still need GTKWave: it is installed everywhere, every tutorial
uses it, and it handles some old dump formats Surfer does not. Learn both;
the concepts (groups, radix, markers, save files) are identical.

---

## 4. Finding the first point of divergence

A test fails. The log has 40 errors. Which one matters?

**The first one.** Almost always. Once a FIFO returns one wrong item,
every later item is also "wrong" because the sequence is shifted. Once a
counter skips, every later value is wrong. Later errors are symptoms of
the first.

But even the first *error message* is downstream of the actual bug. The
scoreboard reports when it *sees* a wrong value at the output, which is
after the wrong value was written, which is after the flag that allowed
the write was wrong. So:

1. Note the time of the first error message: `T_err`.
2. Open the waveform at `T_err` and confirm the output is wrong there.
3. Walk backwards (section 6) to find the earliest cycle `T_div` where
   any signal you can see differs from what the specification says it
   should be.

`T_div` is the first point of divergence. The bug is in the logic that
produced the signal that diverged at `T_div`, or in the inputs to that
logic in the cycle before.

A helpful trick for finding `T_div` when you have a reference model:
**dump the reference model's state into the waveform too**. In a Verilog
testbench, keep the model in `reg`s so `$dumpvars` records it. In cocotb,
write the model's expected value into a spare testbench signal each cycle
(or just log it with the time, and compare logs). Seeing `expected_count`
and `dut.count` on adjacent traces makes divergence visible at a glance:

```
   dut.count       0  1  2  3  3  4  5
   model.count     0  1  2  3  4  5  6
                            ^
                            T_div: the DUT failed to increment here
```

---

## 5. Binary search over time

For long tests, when you do not know where things went wrong:

1. Run the test, note total cycles `N` and that the end state is wrong.
2. Add a check at cycle `N/2` (a `$display` of key state, or dump the
   model versus DUT state). Is it right at `N/2`?
3. If right, the bug is in the second half; check at `3N/4`. If wrong,
   check at `N/4`.
4. Repeat. `log2(N)` runs pin the failure to one cycle.

With a waveform you do the same by eye: drag the marker to the middle,
look at whether the state is sane, move left or right. This is faster than
scrolling from the start.

An even better trick, if the test is random and fails after 50,000
cycles: **shorten the random test** by reducing the item count until it
just barely still fails, then add reset-to-failure directed steps. This is
the reduction technique from `01-why-verification.md` exercise H1.

---

## 6. Using `$display` strategically

`$display` is a debugging tool, not a checking tool. Used well it is
faster than a waveform for some questions; used badly it buries the
answer in ten thousand lines.

Good uses:

```verilog
// 1. Print state transitions only, not every cycle
always @(posedge clk)
    if (state != next_state)
        $display("[%0t] state %s -> %s", $time, state.name(), next_state.name());

// 2. Print only the interesting event
always @(posedge clk)
    if (wr_en && full)
        $display("[%0t] WRITE WHILE FULL wr_ptr=%0d rd_ptr=%0d", $time, wr_ptr, rd_ptr);

// 3. Print in a window around a known time
always @(posedge clk)
    if ($time > 1200 && $time < 1300)
        $display("[%0t] count=%0d in=%b out=%b", $time, count, in_valid, out_valid);

// 4. Guard with a define so it can be switched off
`ifdef DEBUG_FIFO
    ...
`endif
```

Always include `$time` and the module instance (`%m` prints the
hierarchical name). Use `$strobe` instead of `$display` when you want the
value **after** the non-blocking assignments of this time step have
settled; `$display` at `posedge clk` shows the values before the update.

In cocotb, `dut._log.info` with `get_sim_time()` plays the same role. Note
that Python-side logging is slower than `$display`; for a per-cycle trace
of internal signals over a long run, a Verilog `$display` inside the DUT
(under `ifdef`) is faster and produces a log you can `grep`.

Bad uses: printing every signal every cycle; printing without time;
leaving debug prints in code that is committed.

---

## 7. Tracing a bug backwards through the datapath

The waveform gives you the wrong value. The RTL gives you the equation
that computed it. Alternate between them:

```
   Wrong output:   out_data == 0xA5 at T_err, expected 0x11
        |
        v  RTL says: assign out_data = mem[rd_ptr]
   Check: rd_ptr at T_err == 0    (is that the right slot? spec says yes, first item)
   Check: mem[0] at T_err == 0xA5 (wrong! should be 0x11)
        |
        v  RTL says: mem[wr_ptr] <= in_data when do_write
   Find: when was mem[0] last written?  (previous edge of mem[0] in GTKWave)
   At T_w: wr_ptr == 0, in_data == 0xA5, do_write == 1
   Check: should a write have been allowed at T_w?
        |
        v  RTL says: do_write = in_valid && in_ready;  in_ready = !full
   At T_w: full == 0. Spec says: 4 items stored, so full should be 1.
        |
        v  RTL says: full = ((wr_ptr - rd_ptr) == DEPTH)
   At T_w: wr_ptr == 0, rd_ptr == 0.  wr_ptr - rd_ptr == 0, not 4.
   But 4 writes happened. wr_ptr should be 4. It is 0.
        |
        v  RTL says: reg [AW-1:0] wr_ptr;   AW = 2 -> wr_ptr is 2 bits
   ROOT CAUSE: wr_ptr wraps at 4, so full can never be detected.
```

Each step asks one question: "which signals feed this one, and were they
right?" You stop when you reach a signal that is right, and the bug is in
the logic between it and the previous (wrong) signal.

Use GTKWave's "previous edge" button on the wrong signal to jump to the
moment it became wrong; that is usually the cycle you need.

---

## 8. Common bug classes

Each entry: the bug, what it looks like, the fix.

### 8.1 Off by one on counters and pointers

```verilog
// Bug: intends to count 0..N-1 then wrap, but compares with N-1 after incrementing
always @(posedge clk)
    if (count == N - 1) count <= 0;
    else                count <= count + 1;
// This wraps 0..N-1: correct. The common mistake is the other way:
    if (count == N) count <= 0;  // counts 0..N, one too many
```

Waveform sign: a sequence has one extra or one missing value; a "done"
pulse arrives one cycle early or late; a FIFO reports full with one slot
free or empty with one item left.

Fix: write the sequence you want on paper (0, 1, 2, 3, 0) and check the
comparison against the value **before** the increment.

### 8.2 Reset polarity

```verilog
// Bug: active-low reset treated as active-high
always @(posedge clk)
    if (rst_n) count <= 0;        // resets when NOT in reset
    else if (en) count <= count + 1;
```

Waveform sign: the design does nothing after reset is released (it is
being held in reset), or it is never reset (values are X at start).

Fix: name reset signals with their polarity (`rst_n` for active low) and
always write `if (!rst_n)`.

### 8.3 Wrong clock edge

```verilog
always @(negedge clk) ...   // meant posedge
```

Waveform sign: outputs change half a cycle after you expect; a
testbench that samples on `posedge` sees values that are one cycle stale
or one cycle early depending on setup. Mixed-edge designs produce
half-cycle paths that fail timing in synthesis.

Fix: one edge for the whole design unless there is a documented reason.

### 8.4 Width truncation

```verilog
reg [7:0] sum;
wire [7:0] a, b;
assign sum = a + b;          // carry out is lost; 200 + 100 = 44
```

Waveform sign: values wrap unexpectedly; a comparison that should be
true is false; a counter never reaches its limit (`count == 256` with an
8-bit `count` is never true).

Fix: size every result explicitly (`wire [8:0] sum = a + b;`), and read
the warnings from Verilator's lint (`-Wall`), which reports width
mismatches.

### 8.5 Sign extension

```verilog
wire [7:0]  imm8;
wire [15:0] imm16 = imm8;              // zero-extended: 0xFF becomes 0x00FF
wire [15:0] imm16_s = {{8{imm8[7]}}, imm8};  // sign-extended: 0xFF becomes 0xFFFF
```

Waveform sign: negative values become large positive ones; a branch
offset jumps forward instead of backward; an audio sample clips.

Fix: be explicit. Use `$signed()` on both operands of arithmetic that must
be signed, and remember that a single unsigned operand makes the whole
expression unsigned.

### 8.6 Uninitialised state and X propagation

```verilog
reg [3:0] state;                     // never reset
always @(posedge clk) case (state) ... endcase
```

Waveform sign: red (X) traces from time zero that never resolve, or that
resolve after a random time; `if (x)` branches silently not taken.

Fix: reset every state-holding register, or, where a reset is deliberately
omitted (large datapath registers, to save area), make sure nothing
depends on the value before it is first written. Section 9.

### 8.7 Race between testbench and DUT

```verilog
// Testbench drives with blocking assignment at the same edge the DUT samples
always @(posedge clk) begin
    in_valid = 1;          // does the DUT see this on THIS edge or the next?
end
```

Waveform sign: behaviour changes when you reorder unrelated code, or
between simulators, or when you add a `$display`. Values that "should" be
sampled are off by one cycle inconsistently.

Fix: drive from the testbench with non-blocking assignments (`<=`), or
on the opposite edge, or after a small delay (`#1`), or via a clocking
block in SystemVerilog. Sample DUT outputs with the same discipline
(`02-cocotb.md` section 6.4).

### 8.8 Blocking versus non-blocking inside the design

```verilog
always @(posedge clk) begin
    a = b;          // blocking: b's new value is used by the next line immediately
    c = a;          // c gets b, not old a: a shift register collapses into one stage
end
```

Waveform sign: a pipeline has fewer stages than intended; a shift
register outputs its input with no delay.

Fix: `<=` for everything inside clocked blocks. Blocking only in
combinational `always @(*)` blocks.

### 8.9 Incomplete sensitivity list or latch inference

```verilog
always @(a) y = a & b;      // b missing: y does not update when b changes
always @(*) if (sel) y = a; // no else: y holds its value = latch
```

Waveform sign: an output updates late or not at all; synthesis reports a
latch you did not intend.

Fix: `always @(*)` and a default assignment at the top of every
combinational block.

### 8.10 Multiple drivers

Two `always` blocks or an `assign` and an `always` writing the same
signal. Simulators show X when the drivers disagree (for `wire`) or the
last one wins (for `reg`, in some simulators, unpredictably).

Fix: one signal, one driver. Verilator lint reports this.

---

## 9. X-propagation debugging

X means "unknown" and it is the four-state simulator's way of saying "I
do not know what this would be in real hardware". X comes from:

- registers that were never assigned (all `reg`s start as X in Icarus),
- reading a memory location that was never written,
- multiple drivers with different values,
- an operation with an X input (`X + 1 = X`, `X & 0 = 0`, `X & 1 = X`).

X spreads. One unreset flop feeding a mux select makes the mux output X,
which feeds an adder, and within a few cycles half the design is red.

### 9.1 Finding the source

X propagates **forward** in time and through logic. The source is the
**earliest** X, and the one **furthest upstream**.

1. In GTKWave, add the top-level outputs. Find the first time any is X.
2. Add the signals that feed it. Find which of those is X at that time or
   earlier.
3. Repeat until you find a signal that is X from time zero or from its
   first assignment and whose inputs are not X. That is the source.

Shortcut: `grep` the VCD. Every `x` value change is recorded as
`bx...` in the file; the first ones after `$enddefinitions` are the
earliest X's. The identifiers map to signal names in the header.

Another shortcut with cocotb: `int(sig.value)` raises on X, so a test that
converts every output every cycle fails at the first X and tells you the
time.

### 9.2 X optimism and pessimism

Verilog's `if` is **X-optimistic**: `if (x_signal)` takes the `else`
branch, as if X were 0. So a design with an unreset control flop can look
correct in simulation (the `else` branch happened to be the right one) and
fail in real silicon, where the flop powers up as 1 half the time.

The `case` statement is also X-optimistic unless you use `casex`/`casez`
carefully (do not).

Gate-level simulation (section 11) is X-pessimistic: an X on a gate input
tends to produce X on the output. That is one reason gate-level
simulation catches reset bugs that RTL simulation hid.

Verilator has no X at all; every signal is 0 or 1 (with a configurable
random initial value using `--x-initial unique`). Running the same test
under Icarus (4-state) and Verilator with random initial values is a
cheap way to expose reset dependence: if results differ, something relies
on an unreset value.

### 9.3 The X checklist

- Every control register (state machines, valid flags, pointers, counters)
  has a reset.
- No `if` or `case` on a signal that can be X after reset.
- Memory reads before the first write are either impossible by design or
  explicitly qualified with a "valid" bit.
- Testbench inputs are all driven from time zero (an undriven input is Z,
  which becomes X in logic).

---

## 10. Worked debugging session: the broken FIFO

The FIFO from `02-cocotb.md` section 9, with one change made by a
hypothetical colleague who "cleaned up the pointer widths":

```verilog
module fifo #(parameter WIDTH = 8, parameter DEPTH = 4) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             in_valid,
    output wire             in_ready,
    input  wire [WIDTH-1:0] in_data,
    output wire             out_valid,
    input  wire             out_ready,
    output wire [WIDTH-1:0] out_data
);
    localparam AW = $clog2(DEPTH);

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [AW-1:0]    wr_ptr;          // <-- was [AW:0]
    reg [AW-1:0]    rd_ptr;          // <-- was [AW:0]

    wire empty = (wr_ptr == rd_ptr);
    wire full  = ((wr_ptr - rd_ptr) == DEPTH);

    assign in_ready  = !full;
    assign out_valid = !empty;
    assign out_data  = mem[rd_ptr];

    wire do_write = in_valid  && in_ready;
    wire do_read  = out_valid && out_ready;

    always @(posedge clk) begin
        if (!rst_n) begin
            wr_ptr <= 0;
            rd_ptr <= 0;
        end else begin
            if (do_write) begin
                mem[wr_ptr] <= in_data;
                wr_ptr <= wr_ptr + 1'b1;
            end
            if (do_read)
                rd_ptr <= rd_ptr + 1'b1;
        end
    end
endmodule
```

### 10.1 The failure

Run the cycle-accurate cocotb test with `gap_prob=0.0` and
`ready_prob=0.1` (the "mostly full" setting):

```
   180.00ns INFO  seed = 8814412
   ...
   275.00ns INFO  cocotb.regression  test_random_traffic failed
                  AssertionError: read mismatch: got 0x5e expected 0x11
```

One error, at 275 ns. Time to reproduce: `make RANDOM_SEED=8814412
WAVES=1`. It fails identically. Good.

### 10.2 Hypothesis

"Got 0x5e expected 0x11": the first item read is not the first item
written. Either the FIFO returned the wrong slot, or the first slot was
overwritten. With `ready_prob=0.1` the FIFO fills fast, so "overwritten
when full" is the leading suspect.

### 10.3 The waveform

Open `gtkwave sim_build/fifo.fst`, add signals in data-flow order, set
`in_data`/`out_data`/`mem` to hex and the pointers to decimal, and go to
275 ns. Zoom to show 180 to 280 ns. Here is what it shows (sketched;
each column is one 10 ns clock cycle, edge at the left of the column):

```
   time(ns)   190  200  210  220  230  240  250  260  270  280
   clk        _|~~|__|~~|__|~~|__|~~|__|~~|__|~~|__|~~|__|~~|__|~~|__
   rst_n      ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
   in_valid   ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
   in_ready   ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~   <-- never drops
   in_data    |11  |22  |33  |44  |5e  |6f  |70  |81  |92  |a3
   out_ready  ______________________________________|~~~~|__________
   out_valid  _____|~~~~~~~~~~~~~~~~~~|____|~~~~~~~~~~~~~~~~~~~~~~~~   <-- drops at 240!
   out_data   |xx  |11  |11  |11  |11  |5e  |5e  |5e  |5e  |6f
   wr_ptr     |0   |1   |2   |3   |0   |1   |2   |3   |0   |1        <-- wraps at 4
   rd_ptr     |0   |0   |0   |0   |0   |0   |0   |0   |1   |1
   full       ____________________________________________________   <-- never asserts
   empty      ~~~~~|____________________|~~~~|________________________
   mem[0]     |xx  |11  |11  |11  |11  |5e  |5e  |5e  |5e  |5e       <-- overwritten at 230
   mem[1]     |xx  |xx  |22  |22  |22  |22  |6f  |6f  |6f  |6f
```

(The exact data values are from the seed; the pattern is what matters.)

### 10.4 Finding the first divergence

The scoreboard complained at 270 ns (the read at the 260 to 270 edge
returned 0x5e). Walk backwards:

- `out_data` is 0x5e from 230 ns. It equals `mem[rd_ptr]`; `rd_ptr` is 0,
  so `mem[0]` is 0x5e. `mem[0]` should hold 0x11, the first item, until it
  is read. **`mem[0]` diverged at 230 ns.**
- `mem[0]` was written at the 230 edge because `do_write` was 1 with
  `wr_ptr == 0`. Should a write have been allowed? Four items (0x11,
  0x22, 0x33, 0x44) had been written and none read, so the FIFO was full.
  The specification says `in_ready` must be 0. **`in_ready` diverged at
  220 ns** (it should have dropped when the fourth write completed).
- `in_ready = !full`. `full` is 0 at 220 ns. It should be 1.
- `full = ((wr_ptr - rd_ptr) == DEPTH)`. At 220 ns, `wr_ptr` is 0 and
  `rd_ptr` is 0. But four writes happened; `wr_ptr` should be 4. It
  wrapped to 0. **`wr_ptr` diverged at 220 ns.** Also notice `empty` went
  high at 220 ns (both pointers 0) and `out_valid` dropped: the FIFO
  thinks it is empty while holding four items. A second symptom of the
  same cause.
- `wr_ptr` is declared `[AW-1:0]` = `[1:0]`, two bits, maximum value 3.
  Adding 1 to 3 gives 0.

### 10.5 Root cause and fix

The pointers need one more bit than the address so that the difference
can represent `DEPTH` (full) as distinct from 0 (empty). Restore
`[AW:0]` and use the top bit for the full comparison, as in the original:

```verilog
reg [AW:0] wr_ptr, rd_ptr;
wire empty = (wr_ptr == rd_ptr);
wire full  = (wr_ptr[AW] != rd_ptr[AW]) && (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]);
assign out_data = mem[rd_ptr[AW-1:0]];
// and mem[wr_ptr[AW-1:0]] <= in_data;
```

Alternatively keep `AW`-bit pointers and add a separate `count` register.
Both are correct; the extra-bit form is the common idiom.

### 10.6 The regression test

Before closing the bug, write the directed test that fails on the broken
RTL and passes on the fixed one:

```python
@cocotb.test()
async def test_full_blocks_writes(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset(dut)
    depth = int(dut.DEPTH.value)
    dut.in_valid.value = 1
    for i in range(depth):
        dut.in_data.value = 0x10 + i
        await RisingEdge(dut.clk)
    await FallingEdge(dut.clk)
    assert int(dut.in_ready.value) == 0, "in_ready still high after DEPTH writes"
    assert int(dut.out_valid.value) == 1, "out_valid dropped while FIFO holds items"
    assert int(dut.out_data.value) == 0x10, "head of FIFO is not the first item written"
```

Twelve cycles, deterministic, and its name says what it checks. Add it
to the FIFO's vplan as the test for feature F2 (see
`01-why-verification.md` section 3.1) if it was not there already. It was
not, which is how the bug got in.

### 10.7 What the session teaches

- The error message pointed at 270 ns; the bug acted at 220 ns; the cause
  was a declaration on line 14. Every step backwards was one "which
  signal feeds this" question.
- Two symptoms (`full` never asserting, `empty` asserting wrongly) had one
  cause. Fixing the first symptom alone (say, by adding a count register
  only for `full`) would have left the second.
- The test that caught it used the "mostly full" regime. The default
  regime (`gap_prob=0.3`, `ready_prob=0.5`) took over 2000 cycles to fill
  the FIFO by chance, and sometimes never did. Stress settings exist to
  make bugs cheap to find.

---

## 11. Gate-level simulation and timing annotation

Everything above simulates **RTL**: your `always` blocks, interpreted by
the simulator. Synthesis turns RTL into a **netlist**: an instance list
of standard cells (NAND2, DFF, MUX2, and so on from the foundry library)
connected by wires. Gate-level simulation (GLS) simulates that netlist.

### 11.1 Why it exists

- **The netlist is what gets manufactured.** Synthesis tools have bugs,
  and more often, RTL has constructs that synthesise differently from
  how they simulate (the X-optimism of section 9.2, `initial` blocks
  that synthesis ignores, missing resets that RTL simulation hid).
- **Timing.** RTL has no delays. The real chip has gate delays and wire
  delays, and flip-flops have setup and hold requirements. GLS with
  **SDF** (Standard Delay Format, a file produced by the place-and-route
  tool giving every cell and wire delay) checks that the design works
  with real delays, and cell models report setup/hold violations as they
  happen.
- **Reset and power-up.** With X-pessimistic gate models and no
  assumptions about initial values, GLS shows whether every flop reaches
  a known state through the reset sequence.
- **Scan and test logic.** Design-for-test structures are inserted after
  synthesis and exist only in the netlist.

### 11.2 How it runs

```
   RTL  --synthesis-->  netlist.v  --place & route-->  netlist_pnr.v + design.sdf
                                                              |
              testbench + netlist_pnr.v + cell library models  |
                                    |                          |
                                    v                          v
                            iverilog / vcs  <--- $sdf_annotate("design.sdf", dut);
```

In the testbench:

```verilog
initial $sdf_annotate("design.sdf", dut);
```

Icarus supports SDF annotation. The cell library comes from the PDK as
Verilog models (for the open source SKY130 PDK they are in the
`sky130_fd_sc_hd` library) with `specify` blocks that hold the timing
checks.

### 11.3 What it costs and how it is used

GLS is 10 to 100 times slower than RTL simulation and the waveforms are
nearly unreadable (thousands of cells named `U1234`, no RTL signal
names). So teams run only a small subset of the regression at gate
level: reset, boot, one test per major feature, and the scan test.
Equivalence checking (`04-uvm-and-formal.md` section 9.1) proves the
netlist matches the RTL logically, which is why the GLS subset can be
small; GLS is there for timing, X, and the things equivalence checking
does not cover.

Debugging GLS failures: correlate back to RTL names (synthesis keeps most
register names, often with a `_reg` suffix), check for setup/hold
violation messages first (they usually explain the X), and confirm
whether the same test passes in RTL. If it does, the bug is in the flow
(constraints, synthesis settings, a missing reset) rather than in the
logic.

---

## 12. When to trust the tool versus your design

Beginners, when a test fails, suspect the tool. Experienced engineers
suspect their design first, then the testbench, then the specification,
and the tool last. The order reflects the base rates:

| Suspect              | How often it is the cause | How to check                                        |
|----------------------|---------------------------|-----------------------------------------------------|
| Your RTL             | Very often                | Trace it (section 7)                                |
| Your testbench       | Often                     | Does the check make sense? Does the reference model agree with the spec? |
| The specification    | Sometimes                 | Two people read it differently; ask the architect   |
| Your understanding of the language | Sometimes    | Blocking/non-blocking, X semantics, width rules     |
| The simulator        | Rarely                    | Reproduce in a 20-line standalone case; try a second simulator |

Signs that it really is the tool:

- A minimal reproduction (20 lines) behaves differently in Icarus and
  Verilator (or a commercial tool) with no X or race involved.
- The language standard clearly specifies the behaviour and the tool
  does otherwise.
- The release notes or issue tracker mention the construct.

Icarus and Verilator are mature but not complete; SystemVerilog corner
cases (nested generate with interfaces, unusual array slicing, some
`$` system functions) are where their bugs live. When you find one,
write the 20-line reproduction, search the project's issue tracker,
file it if new, and work around it by rewriting the construct in a
simpler form. A construct that only one simulator understands is a
liability anyway.

Never work around a suspected tool bug by "adding a `#1` until it
passes". That hides a race that will come back.

---

## 13. Pitfalls

1. **Debugging from the last error.** Section 4. First error, then first
   divergence, which is earlier still.

2. **Changing code before understanding.** You will fix the symptom and
   keep the cause.

3. **No `.gtkw` file.** Every reopen costs ten minutes of re-adding
   signals. Save the setup.

4. **Wrong radix.** A signed value shown unsigned, or a pointer shown in
   hex, hides the pattern. Set radix per signal.

5. **Trusting `if (x == y)` in testbenches.** X-optimism makes the
   comparison silently false. Use `!==`/`===`, or convert to integer in
   cocotb so X raises.

6. **Assuming RTL simulation equals silicon.** Reset dependence, X
   optimism, and timing are invisible in RTL sim. GLS and a second
   simulator with random initial values expose them.

7. **Random test with an unrecorded seed.** You cannot reproduce; you
   cannot debug.

8. **Sampling at the clock edge without a convention.** Half of "one
   cycle off" bug reports are testbench sampling errors, not DUT bugs.
   `02-cocotb.md` section 6.4.

9. **Leaving `$display` debug output in committed code.** It slows the
   regression and drowns the next failure.

10. **Fixing without a regression test.** The bug returns after the next
    refactor. Section 10.6.

---

## 14. Exercises

### Easy

**E1.** A test log contains 37 error messages. The first is at 1,340 ns
and says "expected 0x2A got 0x2B". The last is at 9,870 ns. Where do you
place the GTKWave marker first, and what is the first signal you add?

*Answer.* At 1,340 ns, the first error. The first signal is the output
that was reported wrong (with its expected value in mind), then the
signals that compute it, in data-flow order. The 36 later errors are
almost certainly consequences.

**E2.** The waveform shows a signal in red from time zero until 45 ns,
then blue (a value) forever after. Another signal is red from time zero
forever. Which is the bug, and which is probably normal?

*Answer.* Red until 45 ns then resolved is normal: it is a register that
was X until reset (or the first assignment) at 45 ns. Red forever is a
bug (or an unused signal): it was never assigned, never reset, or has
conflicting drivers. Find what drives it.

**E3.** Why does `$strobe` show a different value from `$display` when
both are placed in the same `always @(posedge clk)` block?

*Answer.* `$display` executes immediately in the active region, before
the non-blocking assignments scheduled at this edge take effect, so it
shows the register values from before the edge. `$strobe` executes at the
end of the time step, after the non-blocking updates, so it shows the
values after the edge. For "what is the state after this clock", use
`$strobe`.

### Medium

**M1.** A 4-bit up counter with synchronous active-low reset produces the
sequence 0, 1, 2, 3, 4, 5, 6, 7, 0, 1, ... instead of counting to 15.
Give two different RTL bugs that produce this exact waveform, and say
which single signal you would add to the waveform to tell them apart.

*Answer.* Bug A: width truncation, `reg [2:0] count` declared 3 bits
wide. Bug B: a wrong wrap comparison, `if (count == 7) count <= 0`.
To tell them apart, add `count` itself in binary with its declared width
visible; GTKWave shows the bus as `count[2:0]` for bug A and `count[3:0]`
for bug B. Alternatively, add the expression driving the reset of the
counter; with bug B there is an explicit compare against 7. In practice,
the first thing to check is the declaration, because width bugs are more
common and Verilator's lint would flag the assignment of a 4-bit constant
to a 3-bit register.

**M2.** In the broken FIFO session, the test used `ready_prob=0.1`. With
`ready_prob=0.9` and `gap_prob=0.5`, the same broken RTL passes 2000 items
without error on most seeds. Explain why, and what that implies about
coverage.

*Answer.* With reads happening 90 percent of cycles and writes only
50 percent, the FIFO occupancy stays at 0 or 1 nearly always. The pointer
difference never reaches 4, so the missing bit never matters: `full` is
correctly 0 and `empty` is correct because the pointers only differ by 0
or 1. The bug is only visible when four writes happen without a read, and
that requires four consecutive write cycles with `out_ready` low, which
has probability about 0.5^4 times 0.1^4, one in 160,000 cycles. So a
2000-item test rarely hits it. Coverage would have shown the problem: a
coverpoint on occupancy would report that bin 4 (full) was never hit,
and the vplan's feature F2 was therefore untested regardless of how many
items passed. Passing tests without coverage prove nothing about the
untested regime.

**M3.** You are given a VCD file, no testbench, and the sentence "the UART
transmitter sends the wrong byte". Describe a procedure using only
GTKWave features from section 2 to determine whether the wrong byte was
wrong at the input to the transmitter or corrupted inside it.

*Answer.* Add `clk`, the transmitter's data input bus (hex), the
load/start strobe, the internal shift register (binary), the bit counter
(decimal), and the serial output `tx`. Drop a named marker at the first
load strobe. Read the input bus value at that marker: that is what was
requested. Set the serial output to be readable by adding the baud tick
signal, then step from the start bit through 8 data bits (using "next
edge" on the baud tick) and write down `tx` at each: that is what was
sent. If the requested byte and the sent byte differ, the bug is inside
(check the shift register's value at load: was it loaded with the input
bus, and does it shift the right direction, LSB first?). If they agree,
the "wrong byte" was wrong at the input and the bug is upstream. The
"combine down" feature can be used to build a pseudo-bus from the 8
sampled `tx` bits for quick reading. Save the `.gtkw` before handing it
back.

### Hard

**H1.** A design passes all tests in Icarus (4-state) and fails one test
in Verilator with `--x-initial unique`. The failing test shows a state
machine entering an illegal state in the first 10 cycles after reset.
Explain the mechanism, why Icarus did not catch it, and give the RTL fix
and the process fix.

*Answer.* Mechanism: some register that influences the state machine
(perhaps a `valid` flag, or the state register of a neighbouring block)
has no reset. In Icarus it starts as X; the state machine's `if` or
`case` on that X is X-optimistic and takes the default/else branch, which
happens to be the safe one, so the design "works". Verilator with
`--x-initial unique` initialises the register to a random 0 or 1; on the
seed where it is 1, the state machine sees a spurious `valid` and takes a
transition it should not, reaching an illegal state. Real silicon would
do the same on about half of power-ups. RTL fix: reset the register (or,
if it is a datapath register intentionally left unreset, qualify its use
with a reset `valid` bit). Process fix: run the regression under both
simulators, add a lint rule for unreset registers, and add an assertion
that the state register is always in a legal state so that the failure
is caught at the moment it happens rather than several cycles later.

**H2.** In gate-level simulation with SDF, a test that passes in RTL
fails with X's appearing on a bus exactly 3 cycles after reset release,
and the log contains `Timing violation in ... $setuphold ... rst_n`.
Explain what happened, why the RTL simulation could not see it, and what
the fix might be in the design and in the flow.

*Answer.* The reset signal was deasserted (released) too close to a clock
edge at some flip-flop, violating that flop's recovery/removal timing
(the setup/hold equivalent for asynchronous reset pins). The cell model
detected it and, as specified in the library, drove the flop's output to
X to represent "could be either". That X then propagated three cycles
down the pipeline to the bus. RTL simulation has no delays, so reset
release is instantaneous and always "in time". Design fix: synchronise
reset deassertion to the clock with a two-flop reset synchroniser so that
release always occurs a full cycle away from an edge. Flow fix: check
that the static timing analysis included recovery/removal checks on the
reset tree and that the reset was constrained (an unconstrained reset is
a common cause of exactly this). Also confirm the testbench releases
reset on the correct clock edge in GLS, since testbench timing that was
harmless in RTL (releasing reset at `#0` of a clock edge) becomes a real
violation with SDF.

---

## 15. Where this shows up in a real chip

On a real project, the debug workflow in section 1 is the daily routine
of every verification and design engineer: the overnight regression
produces a failure list, each failure is assigned, and the engineer's
first actions are reproduce, first error, waveform, first divergence.
Companies invest heavily in this loop because it is where engineer time
goes. Commercial waveform tools (Verdi, Visualizer, SimVision) add what
GTKWave lacks: click a signal to see the RTL line that drives it, "back
trace" a value through the logic cone automatically, and overlay
assertion results; but the method is identical to section 7, and
engineers who learned it on GTKWave use those tools better. Saved
waveform setups are checked into the repository per block. Gate-level
simulation is a scheduled milestone before tapeout with its own small
regression, and the reset-release timing bug in exercise H2 is one of
the classic things it finds. When first silicon arrives, the same skills
apply through the chip's debug port: the engineer captures internal
signals into an on-chip trace buffer, reads them out, and looks at them
in the same waveform viewer, hunting for the same first divergence.
