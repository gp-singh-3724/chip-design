# Testbenches and simulation

**What you will learn**
- What a testbench is and how it differs from the design it tests.
- The testbench toolkit: `timescale`, `initial`, delays, clock and reset
  generation, `$display` and friends, VCD dumping, `$finish`.
- How to write a self-checking testbench that reports PASS or FAIL
  without you reading a waveform.
- How the simulator schedules events, and why race conditions happen.
- Icarus Verilog versus Verilator, and when to use each.
- Two complete worked examples (full adder, counter) and a Makefile
  template you can copy for every lesson.

**Prerequisites**
- `docs/02-verilog/03-always-blocks-and-procedural-code.md`.
- `docs/02-verilog/04-design-patterns.md` (the counter is tested here).
- Icarus Verilog and GTKWave installed, as used in `lessons/01-gates/`.

---

## 1. What a testbench is

A **testbench** is a Verilog module with no ports that instantiates your
design (the **DUT**, device under test), drives its inputs, and looks at
its outputs. It is software that happens to be written in Verilog. It
never becomes hardware, so every rule about synthesizability is
suspended: delays, `initial`, `$display`, file I/O, `while` loops, all
allowed.

```
   +-------------------- testbench (tb) ----------------------+
   |                                                          |
   |   stimulus  ---->  +-------------+  ---->  checker       |
   |   (initial,        |    DUT      |         (compare,     |
   |    tasks,          | your design |          count errors)|
   |    clock gen)      +-------------+                       |
   |                                                          |
   |   $dumpvars -> waveform.vcd      $display -> terminal    |
   +----------------------------------------------------------+
```

The DUT does not know it is being tested. The testbench is the "outside
world" from its point of view: the other chips on the board, the user
pressing buttons, the software writing registers.

The industry runs hundreds of thousands of testbench simulations per
chip. Learning to write good ones is half of what a hardware engineer
does. Verification engineers, who do it full time, outnumber designers
roughly two to one on most projects.

## 2. The toolkit

### 2.1 `timescale`

```verilog
`timescale 1ns/1ps
```

`timescale <unit>/<precision>`. The unit says what `#1` means (1 ns). The
precision says how finely time is tracked (1 ps), so `#0.001` is
meaningful and `#0.0001` is rounded. Put it at the top of every
testbench file, before the module. If the DUT files have no timescale,
they inherit the testbench's, which is the situation in these lessons.
Mixing files with different timescales is legal but confusing; keep them
the same.

`$time` returns the current time in the unit of the module it is called
from. `%t` in a format string prints it in the precision unit unless you
set `$timeformat`. To print in nanoseconds with a suffix:

```verilog
initial $timeformat(-9, 1, " ns", 8);   // unit 10^-9, 1 decimal, suffix, min width 8
```

### 2.2 `initial` blocks

An `initial` block starts at time 0 and runs its statements in order,
pausing at delays, until it reaches the end. A testbench usually has
several: one for the main stimulus, one for a timeout, one for dumping.
They all start at time 0 and run concurrently.

```verilog
initial begin
    // main stimulus
end

initial begin
    #100000;                       // safety net: kill a runaway simulation
    $display("TIMEOUT");
    $finish;
end
```

### 2.3 Delays

`#10;` pauses this block for 10 time units. `#10 a = 1;` pauses then
assigns. `@(posedge clk);` pauses until the next rising edge of `clk`.
`@(negedge clk);`, `@(a or b);` (any change on a or b), `wait (done);`
(pause until `done` is 1) are the other forms. `repeat (5) @(posedge
clk);` waits five edges.

In a testbench, prefer `@(posedge clk)` / `@(negedge clk)` over raw
`#` delays for anything that interacts with a clocked DUT. Raw delays
break as soon as the clock period changes.

### 2.4 Clock generation

```verilog
logic clk = 0;                      // must start at a known value, not x
always #5 clk = ~clk;               // toggles every 5 ns: 10 ns period, 100 MHz
```

Or with a parameter:

```verilog
localparam time CLK_PERIOD = 10ns;  // SystemVerilog time literal
logic clk = 0;
always #(CLK_PERIOD / 2) clk = ~clk;
```

The `always` block with no sensitivity list runs forever; it is what
keeps the simulation alive. If nothing is scheduled (no clock, no
pending delays), the simulator ends by itself.

### 2.5 Reset sequences

```verilog
logic rst_n = 0;                    // asserted from time 0
initial begin
    repeat (3) @(posedge clk);      // hold reset for 3 clocks
    @(negedge clk) rst_n = 1;       // release away from the rising edge
end
```

Releasing at `negedge` avoids a race with the DUT's `always_ff
@(posedge clk or negedge rst_n)`. Section 8 explains why.

### 2.6 Driving stimulus

Drive DUT inputs from `initial` blocks or tasks. The two safe styles:

```verilog
// Style A: change inputs at the falling edge, so they are stable at the rising edge.
@(negedge clk) a = 8'd5;

// Style B: change inputs at the rising edge with NONBLOCKING assignment.
@(posedge clk) a <= 8'd5;      // the DUT's always_ff sees the old a this edge, new a next edge
```

Never change inputs with blocking assignment exactly at `posedge clk`.
That is the race that produces "works in Icarus, fails in Verilator".

### 2.7 Printing: `$display`, `$write`, `$monitor`, `$strobe`

| Task | Behaviour |
|---|---|
| `$display(fmt, args...)` | Print now, with a newline. |
| `$write(fmt, args...)` | Print now, no newline. |
| `$strobe(fmt, args...)` | Print at the **end** of the current time step, after all nonblocking updates. Use when you want to see what a `<=` did. |
| `$monitor(fmt, args...)` | Print at the end of any time step in which any argument changed. Only one `$monitor` can be active; a new one replaces the old. |

Format specifiers:

| Spec | Prints | Example (value 8'b1010_0101) |
|---|---|---|
| `%b` | binary, full width | `10100101` |
| `%h` | hex, full width | `a5` |
| `%d` | decimal, padded to max width | `     165` |
| `%0d` | decimal, no padding | `165` |
| `%0h`, `%0b` | no padding | `a5` |
| `%s` | string | |
| `%t` | time | |
| `%c` | character | |
| `%m` | hierarchical name of the module | `tb.dut.u_fifo` |
| `%%` | a literal percent | |

Use `%0d` almost always. `%d` pads to the width of the largest value the
signal could hold, which for a 32-bit `int` is 10 characters.

```verilog
$display("[%0t] a=%h b=%h sum=%0d", $time, a, b, sum);
```

Tips:
- Put `[%0t]` at the front of every message. When something goes wrong,
  the time is what you need to find it in the waveform.
- Give each testbench message a prefix such as `PASS`, `FAIL`, `INFO`,
  so that a script can grep for failures.
- `$display` with an `x` argument prints `x` for `%b`/`%h` and `x` or
  `X` for `%d`. Seeing an `x` in a display is a bug report.

### 2.8 Waveform dumping: `$dumpfile`, `$dumpvars`, VCD

```verilog
initial begin
    $dumpfile("sim.vcd");       // output file name
    $dumpvars(0, tb);           // 0 = all levels below tb; 1 = only tb's own signals
end
```

VCD (value change dump) is a text file recording every change of every
dumped signal. It gets big: a million-cycle simulation of a real block
can be gigabytes. Dump only what you need (`$dumpvars(1, tb.dut.u_fifo)`)
for long runs. `$dumpoff` and `$dumpon` pause and resume dumping.

### 2.9 Reading waveforms in GTKWave

`gtkwave sim.vcd` opens the viewer. The left panel is the module
hierarchy; click a module to list its signals; drag or "Append" signals
into the wave panel.

What to do first, every time:

1. Add `clk` and `rst_n` at the top. Everything is relative to them.
2. Add the DUT's inputs, then outputs, then internal state (counters,
   pointers, state registers). Group them in that order.
3. Right-click a bus and set **Data Format** to Hex or Decimal (the
   default is binary, unreadable for wide signals). Signed values need
   Signed Decimal.
4. Zoom to fit (the magnifier with the square), then zoom into the first
   few cycles after reset release. Half of all bugs are there.
5. Look for **red** (x) and **orange/yellow** (z) traces. Any red after
   reset is a bug.
6. Use the marker (click in the wave) and read the values in the left
   column at that instant. Use the search buttons to jump to the next
   edge of the selected signal.
7. Save the signal list with File > Write Save File (`.gtkw`), and
   reload it next time with `gtkwave sim.vcd sim.gtkw`. Setting up the
   view is the slow part; do it once.

What to look for:

- A register that changes at any time other than a clock edge (it is a
  latch, or driven combinationally by mistake).
- An output that changes in the same cycle as the input (combinational
  when you expected registered, or vice versa).
- `x` at the start: missing reset. `x` later: an uninitialised memory
  read, or a conflict.
- A `valid` without matching `ready`, or a FIFO `full` that never drops.

### 2.10 `$finish` and `$stop`

`$finish` ends the simulation and exits the simulator. `$stop` pauses it
and drops into the interactive prompt (useful with commercial tools,
rarely with Icarus). Every testbench must end with `$finish`, or it
runs until the clock generator is killed, which is never.

## 3. Self-checking testbenches

The lesson 1 testbench prints a truth table and you check it by eye.
That does not scale. A **self-checking** testbench compares every
output against an expected value and prints a single PASS or FAIL.

The pattern:

```verilog
int errors = 0;

task automatic check(input string what, input logic [7:0] got, expected);
    if (got !== expected) begin
        $display("[%0t] FAIL %s: got %h expected %h", $time, what, got, expected);
        errors++;
    end
endtask

// ... at the end:
initial begin
    // ... stimulus, calling check(...) ...
    if (errors == 0) $display("PASS");
    else             $display("FAIL: %0d errors", errors);
    $finish;
end
```

Rules:

- Compare with `!==` (case inequality) not `!=`. If `got` is `x`, `!=`
  returns `x`, `if (x)` is false, and the failure is **missed**. `!==`
  returns 1 when the values differ in any bit including `x`.
- Count errors; do not `$finish` on the first one. The full list is
  more useful than the first item.
- Print `PASS` exactly once, at the end, only when `errors == 0`. Scripts
  grep for it.
- Compute the expected value independently of the DUT. For arithmetic,
  the testbench can use the operator directly (`a + b`); the DUT is
  trusted only if it agrees with the language's own arithmetic. For a
  state machine, keep a software model in the testbench (a variable
  updated with the same rules) and compare every cycle.

## 4. Tasks for reusable stimulus

A task bundles a stimulus sequence with the delays it needs. Testbenches
for bus interfaces are mostly tasks: `write(addr, data)`, `read(addr,
expected)`, `send_byte(b)`.

```verilog
task automatic push(input logic [7:0] data);
    @(negedge clk);
    wr_en   = 1;
    wr_data = data;
    @(negedge clk);
    wr_en   = 0;
endtask

task automatic pop(input logic [7:0] expected);
    @(negedge clk);
    rd_en = 1;
    check("pop", rd_data, expected);     // combinational read: valid now
    @(negedge clk);
    rd_en = 0;
endtask
```

Always declare tasks `automatic`. Without it, two calls that overlap in
time (from different `initial` blocks, or via `fork`) share the same
argument storage and corrupt each other.

## 5. Reading test vectors from a file: `$readmemh`

For long stimulus sequences, or vectors generated by a Python script,
put them in a text file and load them into an array.

```
// vectors.hex : one vector per line, hex, "a b expected"  packed as 3 bytes
050307
0A0B15
FF0100
```

```verilog
logic [23:0] vec [0:255];        // up to 256 vectors of 24 bits
int          n_vec = 3;

initial begin
    $readmemh("vectors.hex", vec);
    for (int i = 0; i < n_vec; i++) begin
        a = vec[i][23:16];
        b = vec[i][15:8];
        #1;
        check("vector", sum, vec[i][7:0]);
    end
end
```

`$readmemh` reads hex; `$readmemb` reads binary. Lines may contain
comments (`//`) and `@addr` markers to skip to an address. Entries that
are not in the file stay `x`, so either count the vectors or check for
`x` in the loop. The file path is relative to where the simulator runs,
which is why the Makefile runs from the lesson directory.

Full-blown testbenches also use `$fopen`/`$fwrite`/`$fscanf` for
reading and writing arbitrary files; `$readmemh` covers most needs.

## 6. Event scheduling: how the simulator actually works

The simulator is an **event-driven** program. It keeps a list of pending
events sorted by time (the **time wheel**), and a current time. It takes
all the events at the current time, processes them, which may schedule
new events (at the current time or later), and when there is nothing
left at the current time it advances to the next time that has events.

Within one time step, events are processed in **regions**, in order:

```
   time step T
   +-------------------------------------------------------------+
   |  Active    : blocking assignments, continuous assigns,      |
   |              $display, evaluation of RHS of nonblocking     |
   |              assignments (values computed, not yet stored)  |
   |      |                                                      |
   |      v                                                      |
   |  Inactive  : #0 delays (avoid; they are a race hack)        |
   |      |                                                      |
   |      v                                                      |
   |  NBA       : the stored nonblocking values are written.     |
   |              Each write may wake blocks -> back to Active.  |
   |      |                                                      |
   |      v                                                      |
   |  Postponed : $monitor, $strobe print here, when all settled |
   +-------------------------------------------------------------+
   then advance to the next time step
```

(SystemVerilog adds more regions for assertions and program blocks.
These four are what matters for RTL and simple testbenches.)

The loop between Active and NBA within one time step is called a
**delta cycle**. Time does not advance, but the simulator iterates until
no more events are pending at this time. That is how a change to `a`
ripples through five `assign`s and an `always_comb` at "the same time".

### 6.1 Why nonblocking assignment works

At `posedge clk`, every `always_ff` in the design wakes up in the Active
region. Each evaluates its right-hand sides using the current (pre-edge)
register values and queues the results. Nothing is written yet. Then the
NBA region writes them all. So every flop sees the old value of every
other flop, exactly like real flops sampling on the same edge. This is
the whole reason `<=` exists.

### 6.2 Why races happen

Within the Active region, the order in which woken blocks run is **not
defined** by the standard. If two blocks wake at the same time and one
writes a variable with `=` that the other reads, the result depends on
which ran first. Different simulators, or the same simulator with files
in a different order, can differ. This is a **race condition**.

The classic race:

```verilog
// testbench
always @(posedge clk) d = $random;         // blocking write at the edge

// DUT
always_ff @(posedge clk) q <= d;           // reads d at the same edge
```

Does `q` capture the old `d` or the new one? Undefined. Two fixes:

- Testbench writes with `<=`. Then the write happens in NBA, after the
  DUT read `d` in Active: `q` gets the old value, deterministic.
- Testbench writes at `negedge clk`. Different time step, no race.

`$display` in the Active region is also racy relative to nonblocking
updates: `always @(posedge clk) $display(q)` may print `q` before or
after the `q <= ...` in the same time step is applied (actually always
before, since NBA comes after Active, which surprises people who expect
the new value). Use `$strobe` or display at `negedge` to see settled
values.

### 6.3 `#0`

`#0` moves the rest of a block to the Inactive region, "after the other
Active stuff". People use it to win a race. It is fragile (two `#0`s
race with each other) and banned in most style guides. Fix the race
properly.

## 7. Icarus Verilog versus Verilator

| | Icarus Verilog (`iverilog`, `vvp`) | Verilator |
|---|---|---|
| Kind | Interpreted event-driven simulator | Compiles Verilog to C++, then to a native executable |
| Speed | Slow (tens of kHz of simulated clock) | Very fast (MHz); 10 to 100x Icarus |
| Values | 4-state (0, 1, x, z) | 2-state (0, 1); x becomes 0 or random at start; z treated as 0 |
| Testbench | Plain Verilog: `initial`, `#`, `$display` | Historically a C++ or Python (cocotb) harness drives the clock; Verilator 5 with `--timing` and `--binary` also runs Verilog testbenches with delays |
| Standard support | Verilog-2005 plus the design subset of SystemVerilog; some verification features missing | Almost all synthesizable SystemVerilog; growing testbench support |
| Lint | Basic | Excellent: `--lint-only -Wall` is the best free lint tool (see `06-lint-and-pitfalls.md`) |
| Best for | Learning, small designs, seeing `x` propagate | Big designs, long runs, CPU cores booting software, CI |

The 2-state point matters. Verilator cannot show you a missing reset as
`x`; it initialises everything to 0 (or, with `--x-initial unique`, to
random values so that you can catch reset bugs by running twice). Icarus
shows `x`. For learning, use Icarus and watch the `x`s. For speed, use
Verilator.

A minimal Verilator C++ harness for a module `counter` with a `clk`
port (Verilator 4 or 5, the classic flow):

```cpp
// tb_counter.cpp
#include "Vcounter.h"
#include "verilated.h"
#include "verilated_vcd_c.h"

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);
    Vcounter* dut = new Vcounter;
    Verilated::traceEverOn(true);
    VerilatedVcdC* tfp = new VerilatedVcdC;
    dut->trace(tfp, 99);
    tfp->open("counter.vcd");

    dut->rst_n = 0; dut->en = 1; dut->clr = 0; dut->limit = 9;
    for (int cycle = 0; cycle < 40; cycle++) {
        if (cycle == 3) dut->rst_n = 1;
        dut->clk = 0; dut->eval(); tfp->dump(cycle * 10);
        dut->clk = 1; dut->eval(); tfp->dump(cycle * 10 + 5);
        printf("cycle %2d count=%d wrap=%d\n", cycle, dut->count, dut->wrap);
    }
    tfp->close();
    delete dut;
    return 0;
}
```

Build and run:

    verilator --cc --exe --build --trace counter.v tb_counter.cpp -o counter_sim
    ./obj_dir/counter_sim

You drive the clock yourself, call `eval()` after every input change,
and read the outputs as C++ struct members. This is what "cycle-based"
means in practice: you decide when the clock edges are.

With Verilator 5, the same Verilog testbench you wrote for Icarus can
often be run directly:

    verilator --binary --timing --trace counter.v counter_tb.v
    ./obj_dir/Vcounter_tb

Check the version installed (`verilator --version`); the lessons in this
tree use Icarus for simulation and Verilator for lint only.

## 8. Worked example 1: the full adder

The DUT, from `03-always-blocks-and-procedural-code.md`:

```verilog
// full_adder.v
module full_adder (
    input  logic a, b, cin,
    output logic sum, cout
);
    assign sum  = a ^ b ^ cin;
    assign cout = (a & b) | (cin & (a ^ b));
endmodule
```

A purely combinational DUT needs no clock. The testbench tries every
input combination (there are only 8) and compares with the language's
own addition.

```verilog
// full_adder_tb.v
`timescale 1ns/1ps
module full_adder_tb;
    logic a, b, cin;
    logic sum, cout;
    int   errors = 0;

    full_adder dut (.a(a), .b(b), .cin(cin), .sum(sum), .cout(cout));

    initial begin
        $dumpfile("full_adder.vcd");
        $dumpvars(0, full_adder_tb);

        $display(" a b cin | cout sum | expected");
        for (int i = 0; i < 8; i++) begin
            {a, b, cin} = i[2:0];                 // walk the truth table
            #10;                                  // let the gates settle (zero delay, but be explicit)
            begin : chk                           // a named block may declare local variables
                logic [1:0] expected;
                expected = a + b + cin;           // 2-bit result: {carry, sum}
                $display(" %b %b  %b  |  %b    %b  |   %b%b", a, b, cin, cout, sum, expected[1], expected[0]);
                if ({cout, sum} !== expected) begin
                    $display("[%0t] FAIL: a=%b b=%b cin=%b got %b%b expected %b",
                             $time, a, b, cin, cout, sum, expected);
                    errors++;
                end
            end
        end

        if (errors == 0) $display("PASS: all 8 vectors correct");
        else             $display("FAIL: %0d errors", errors);
        $finish;
    end
endmodule
```

Expected output:

```
 a b cin | cout sum | expected
 0 0  0  |  0    0  |   00
 0 0  1  |  0    1  |   01
 0 1  0  |  0    1  |   01
 0 1  1  |  1    0  |   10
 1 0  0  |  0    1  |   01
 1 0  1  |  1    0  |   10
 1 1  0  |  1    0  |   10
 1 1  1  |  1    1  |   11
PASS: all 8 vectors correct
```

Notes:
- `{a, b, cin} = i[2:0];` assigns three signals from a 3-bit slice of the
  loop counter. Bit 2 goes to `a`, bit 0 to `cin`.
- `expected = a + b + cin;` is evaluated at 2 bits (the target width), so
  the carry is kept. A 1-bit target would lose it. Widths matter in
  testbenches too.
- The inner `begin : chk ... end` is a named block with a local
  variable. Naming the block is what makes the declaration legal in
  every Verilog version.

## 9. Worked example 2: the counter

The DUT is `counter` from `04-design-patterns.md` section 2 (W-bit, with
`rst_n`, `clr`, `en`, `limit`, `count`, `wrap`). The testbench keeps a
**software model** of what the count should be and compares every
cycle.

```verilog
// counter_tb.v
`timescale 1ns/1ps
module counter_tb;
    localparam int W = 4;

    logic         clk = 0;
    logic         rst_n = 0;
    logic         clr = 0, en = 0;
    logic [W-1:0] limit = 4'd9;      // count 0..9, a decade counter
    logic [W-1:0] count;
    logic         wrap;

    int errors = 0;
    int model = 0;                   // what the count SHOULD be

    always #5 clk = ~clk;

    counter #(.W(W)) dut (
        .clk(clk), .rst_n(rst_n), .clr(clr), .en(en),
        .limit(limit), .count(count), .wrap(wrap)
    );

    // Checker: at every falling edge (values are settled), compare DUT with model.
    always @(negedge clk) begin
        if (rst_n) begin
            if (count !== model[W-1:0]) begin
                $display("[%0t] FAIL count=%0d model=%0d", $time, count, model);
                errors++;
            end
        end
    end

    // Model: updated at the rising edge with the same rules as the DUT,
    // using nonblocking so it stays in step with the DUT's registers.
    always @(posedge clk) begin
        if (!rst_n)      model <= 0;
        else if (clr)    model <= 0;
        else if (en)     model <= (model == limit) ? 0 : model + 1;
    end

    initial begin
        $dumpfile("counter.vcd");
        $dumpvars(0, counter_tb);

        // Reset for 3 clocks, release at a falling edge.
        repeat (3) @(posedge clk);
        @(negedge clk) rst_n = 1;

        // Idle: en=0, count must stay 0.
        repeat (3) @(negedge clk);

        // Count through two full wraps.
        en = 1;
        repeat (22) @(negedge clk);

        // Synchronous clear in the middle of counting.
        clr = 1;
        @(negedge clk);
        clr = 0;
        repeat (5) @(negedge clk);

        // Check the wrap pulse: step to limit and watch wrap.
        en = 0;
        repeat (2) @(negedge clk);
        en = 1;
        while (count != limit) @(negedge clk);
        if (wrap !== 1'b1) begin
            $display("[%0t] FAIL wrap not asserted at limit", $time);
            errors++;
        end
        @(negedge clk);
        if (wrap !== 1'b0 || count !== '0) begin
            $display("[%0t] FAIL after wrap: wrap=%b count=%0d", $time, wrap, count);
            errors++;
        end

        if (errors == 0) $display("PASS");
        else             $display("FAIL: %0d errors", errors);
        $finish;
    end

    // Timeout guard.
    initial begin
        #10000;
        $display("TIMEOUT");
        $finish;
    end
endmodule
```

Expected: `PASS`. If you change the DUT so that it wraps at `limit + 1`
(a common off-by-one), the checker prints a FAIL at the first wrap with
the time, and you open the VCD at that time to see `count` reach 10.

Points to notice:

- The checker runs at `negedge`, the stimulus changes at `negedge`, the
  DUT and model update at `posedge`. Nothing collides.
- The model is a plain `int`, compared against `count` with a
  part-select to match widths. The model uses the same conditions as the
  DUT but is written separately, which is the point: a bug copied into
  both would go unnoticed, so keep the model as simple and independent
  as possible.
- The `while` loop is fine here; this is a testbench.

## 10. Makefile template

Copy this into each lesson directory, edit the first three lines, and
every lesson has `make`, `make wave`, `make lint`, `make clean`.

```makefile
# ---- edit these three -------------------------------------------------
TOP  = counter_tb                 # testbench module name
RTL  = counter.v                  # design files (space separated)
TB   = counter_tb.v               # testbench files
# -----------------------------------------------------------------------
SRC  = $(RTL) $(TB)
VCD  = $(TOP:_tb=).vcd            # counter.vcd
SIM  = sim.out

.PHONY: run wave lint clean

run: $(SIM)
	vvp $(SIM) | tee sim.log
	@grep -q '^PASS' sim.log && echo "==> PASS" || (echo "==> FAIL"; exit 1)

$(SIM): $(SRC)
	iverilog -g2012 -Wall -o $(SIM) $(SRC)

wave: run
	gtkwave $(VCD) &

lint:
	verilator --lint-only -Wall $(RTL) --top-module $(TOP:_tb=)

clean:
	rm -f $(SIM) $(VCD) sim.log
	rm -rf obj_dir
```

What each target does:

- `run` compiles with `-g2012` (SystemVerilog) and `-Wall` (all Icarus
  warnings), runs, saves the log, and greps for `PASS` so that `make`
  exits non-zero on failure. That makes it usable from a script.
- `wave` runs and opens GTKWave.
- `lint` runs Verilator on the RTL only (never on the testbench; it
  would complain about every `#` and `$display`).
- Makefile recipes must begin with a **tab**, not spaces. This is the
  most common Makefile error.

## Pitfalls

**Changing inputs with `=` at `posedge clk`.** Race. Use `negedge` or
`<=`.

**Comparing with `!=` or `==`.** `x` makes the comparison `x`, the `if`
is skipped, the failure is missed. Use `!==` / `===` in checkers.

**No `$finish`.** The clock runs forever. Always add a timeout `initial`
too.

**Clock not initialised.** `logic clk;` starts as `x`, and `~x` is `x`,
so `clk = ~clk` never produces an edge. Write `logic clk = 0;`.

**`$display` right after `<=`.** Prints the old value (Active before
NBA). Use `$strobe` or wait a delta.

**Dumping everything for a long run.** Multi-gigabyte VCD. Dump the
module you are debugging.

**Reading the waveform before reading the log.** The self-checking
message tells you the time. Go straight there.

**Trusting an expected value that came from the DUT.** If you print the
DUT output and paste it back as the expected value, the test proves
nothing. Compute expectations independently.

**Task without `automatic`.** Overlapping calls corrupt each other.

**`%d` with wide signals.** Ten-character padding makes logs unreadable.
Use `%0d`.

**Forgetting `-g2012`.** Icarus defaults to Verilog-2005 and rejects
`logic`, `always_comb`, `int i` in `for`, and everything else from
SystemVerilog.

## Exercises

### Easy

**E1.** Convert the lesson 1 `gates_tb.v` into a self-checking testbench
using a loop over the 4 input combinations and `!==` comparisons
against `a & b`, `a | b`, `a ^ b`, `~a`. Print PASS or FAIL.

<details><summary>Answer</summary>

```verilog
`timescale 1ns/1ps
module gates_tb;
    logic a, b;
    logic y_and, y_or, y_xor, y_not_a;
    int   errors = 0;
    gates dut (.a(a), .b(b), .y_and(y_and), .y_or(y_or), .y_xor(y_xor), .y_not_a(y_not_a));
    initial begin
        for (int i = 0; i < 4; i++) begin
            {a, b} = i[1:0];
            #10;
            if (y_and !== (a & b)) begin errors++; $display("FAIL and %b %b", a, b); end
            if (y_or  !== (a | b)) begin errors++; $display("FAIL or  %b %b", a, b); end
            if (y_xor !== (a ^ b)) begin errors++; $display("FAIL xor %b %b", a, b); end
            if (y_not_a !== ~a)    begin errors++; $display("FAIL not %b",    a);    end
        end
        if (errors == 0) $display("PASS"); else $display("FAIL: %0d", errors);
        $finish;
    end
endmodule
```
</details>

**E2.** What does this print, and why?

```verilog
logic [3:0] q = 0;
initial begin
    q <= 4'd7;
    $display("A: %0d", q);
    $strobe("B: %0d", q);
    #1 $display("C: %0d", q);
end
```

<details><summary>Answer</summary>

`A: 0`, `B: 7`, `C: 7`. `$display` runs in the Active region before the
nonblocking write lands; `$strobe` runs in Postponed, after it; by time
1 it has long since landed.
</details>

**E3.** Why does the counter testbench compare `count !== model[W-1:0]`
rather than `count !== model`?

<details><summary>Answer</summary>

`model` is a 32-bit `int`. `count` is 4 bits. In `count !== model`,
`count` is zero-extended to 32 bits and compared, which is actually
fine as long as `model` never exceeds 15. The part-select makes the
intent explicit and protects against a model bug where `model` grows
past 15 (which the comparison would then catch as a mismatch on the
DUT side rather than silently). Either works here; the explicit form
is the habit to build.
</details>

### Medium

**M1.** Write a testbench for `edge_det` from `04-design-patterns.md`
that drives `sig` high for 1, 2 and 5 cycles and checks that `rise` and
`fall` are each exactly one cycle wide every time.

<details><summary>Answer</summary>

```verilog
`timescale 1ns/1ps
module edge_det_tb;
    logic clk = 0, rst_n = 0, sig = 0, rise, fall;
    int errors = 0, rise_cnt = 0, fall_cnt = 0;
    always #5 clk = ~clk;
    edge_det dut (.*);

    always @(negedge clk) if (rst_n) begin
        rise_cnt += rise;
        fall_cnt += fall;
    end

    task automatic pulse(input int cycles);
        @(negedge clk) sig = 1;
        repeat (cycles) @(negedge clk);
        sig = 0;
        repeat (2) @(negedge clk);
    endtask

    initial begin
        repeat (2) @(negedge clk); rst_n = 1;
        pulse(1); pulse(2); pulse(5);
        if (rise_cnt !== 3 || fall_cnt !== 3) begin
            $display("FAIL rise=%0d fall=%0d (expected 3 each)", rise_cnt, fall_cnt);
            errors++;
        end
        if (errors == 0) $display("PASS"); else $display("FAIL");
        $finish;
    end
endmodule
```

Counting the total number of cycles in which `rise` was high, and
checking it equals the number of pulses, verifies "exactly one cycle
wide" for each pulse.
</details>

**M2.** Modify the full adder testbench to read its 8 vectors from a
file `fa_vectors.hex` with `$readmemh`, one 5-bit entry per line
formatted as `{a, b, cin, cout, sum}`. Write the file.

<details><summary>Answer</summary>

Work out each line from the truth table, (a,b,cin) -> (cout,sum), then
pack the five bits `{a,b,cin,cout,sum}` and convert to hex:

| a b cin | cout sum | bits | hex |
|---|---|---|---|
| 0 0 0 | 0 0 | 00000 | 00 |
| 0 0 1 | 0 1 | 00101 | 05 |
| 0 1 0 | 0 1 | 01001 | 09 |
| 0 1 1 | 1 0 | 01110 | 0E |
| 1 0 0 | 0 1 | 10001 | 11 |
| 1 0 1 | 1 0 | 10110 | 16 |
| 1 1 0 | 1 0 | 11010 | 1A |
| 1 1 1 | 1 1 | 11111 | 1F |

So `fa_vectors.hex` is:

```
00
05
09
0E
11
16
1A
1F
```

Testbench loop:

```verilog
logic [4:0] vec [0:7];
initial begin
    $readmemh("fa_vectors.hex", vec);
    for (int i = 0; i < 8; i++) begin
        {a, b, cin} = vec[i][4:2];
        #10;
        if ({cout, sum} !== vec[i][1:0]) begin errors++; $display("FAIL vec %0d", i); end
    end
    if (errors == 0) $display("PASS"); else $display("FAIL");
    $finish;
end
```

Hand-packed vectors like these are easy to get wrong (it is very easy
to swap the bit order). In practice, generate the file with a short
Python script, or, as in section 8, compute the expected values inside
the testbench.
</details>

### Hard

**H1.** Write a self-checking testbench for `sync_fifo` from
`04-design-patterns.md` (W=8, DEPTH=4) that: fills it to full and checks
`full`; tries one extra write and checks that `count` did not change;
drains it and checks each value in order and that `empty` asserts;
then does simultaneous read and write for 20 cycles with random data
and checks ordering with a software queue (a SystemVerilog queue,
`logic [7:0] q[$]`, which Icarus supports in testbenches).

<details><summary>Answer</summary>

```verilog
`timescale 1ns/1ps
module sync_fifo_tb;
    logic clk = 0, rst_n = 0, wr_en = 0, rd_en = 0, full, empty;
    logic [7:0] wr_data = 0, rd_data;
    logic [2:0] count;
    int errors = 0;
    logic [7:0] model[$];             // software queue

    always #5 clk = ~clk;
    sync_fifo #(.W(8), .DEPTH(4)) dut (.*);

    // Track what the DUT should hold, at the same edge it updates.
    always @(posedge clk) if (rst_n) begin
        if (wr_en && !full)  model.push_back(wr_data);
        if (rd_en && !empty) begin
            if (rd_data !== model[0]) begin
                $display("[%0t] FAIL pop got %h expected %h", $time, rd_data, model[0]);
                errors++;
            end
            void'(model.pop_front());
        end
    end

    initial begin
        repeat (2) @(negedge clk); rst_n = 1;

        // Fill.
        for (int i = 0; i < 4; i++) begin
            @(negedge clk); wr_en = 1; wr_data = 8'h10 + i[7:0];
        end
        @(negedge clk); wr_en = 0;
        if (full !== 1 || count !== 3'd4) begin $display("FAIL not full: full=%b count=%0d", full, count); errors++; end

        // Overflow attempt.
        @(negedge clk); wr_en = 1; wr_data = 8'hEE;
        @(negedge clk); wr_en = 0;
        if (count !== 3'd4) begin $display("FAIL overflow changed count"); errors++; end

        // Drain.
        for (int i = 0; i < 4; i++) begin
            @(negedge clk); rd_en = 1;
        end
        @(negedge clk); rd_en = 0;
        if (empty !== 1 || model.size() != 0) begin $display("FAIL not empty"); errors++; end

        // Simultaneous read/write with random data.
        for (int i = 0; i < 20; i++) begin
            @(negedge clk);
            wr_en = 1; wr_data = $urandom_range(0, 255);
            rd_en = (i > 1);          // start reading once there is something inside
        end
        @(negedge clk); wr_en = 0; rd_en = 0;

        if (errors == 0) $display("PASS"); else $display("FAIL: %0d errors", errors);
        $finish;
    end
endmodule
```

The queue-based model is the standard way to check ordering: push on
every accepted write, compare and pop on every accepted read. Note the
checker samples `rd_data` at the rising edge when `rd_en` is high;
because the DUT read is combinational, `rd_data` at that instant is the
head of the queue. The `void'()` cast discards the return value of
`pop_front`, which some tools warn about otherwise.
</details>

**H2.** Explain, using the region diagram in section 6, exactly what
happens in one time step when `clk` rises in the counter testbench:
which blocks wake, in which region each assignment takes effect, and
why the checker at `negedge` sees consistent values.

<details><summary>Answer</summary>

At the rising edge: the `always #5 clk = ~clk` block's scheduled toggle
runs in Active, writing `clk = 1`. That wakes the DUT's `always_ff`,
the model's `always @(posedge clk)`, and (in the DUT) any continuous
assign reading `clk` (none here). In Active, the DUT block evaluates
`count + 1'b1` and so on using the current `count`, and queues a
nonblocking write; the model block evaluates `model + 1` using the
current `model` and queues its write. Neither write is visible yet.
The order in which these two blocks ran does not matter, because
neither reads what the other writes, and both used pre-edge values.
Then the NBA region applies both writes. `at_limit` (`assign`) and
`wrap` re-evaluate in a fresh Active delta because `count` changed.
When nothing more is pending, time advances. At the falling edge, 5 ns
later, the checker block wakes; by then every NBA from the rising edge
has been applied and all combinational logic has settled, so `count`
and `model` are both post-edge values. Consistent by construction, not
by luck.
</details>

## Where this shows up in a real chip

The testbench structure here (clock generator, reset sequence, stimulus
tasks, software model, error counter, PASS/FAIL at the end) is the
skeleton of every industrial testbench, from a 200-line block test to
a UVM environment of a hundred thousand lines. The industrial version
adds constrained-random stimulus (the tool picks legal random
transactions), functional coverage (a record of which situations have
been exercised), and assertions (properties checked every cycle by the
simulator). The `PASS` grep in the Makefile is the seed of a
**regression**: a script that runs every test every night on a compute
farm and emails the list of failures; a design is "done" when the
regression has been clean for weeks. The race conditions in section 6
are why every company mandates a clocking discipline in testbenches
(drive at negedge, or use SystemVerilog `clocking` blocks, which
automate the skew). Verilator's speed is why a RISC-V core can boot
Linux in simulation in an hour, which would take a week in Icarus; and
its 2-state nature is why the same core is also run in a 4-state
simulator with random initialisation before tape-out, to catch reset
bugs Verilator cannot see.
