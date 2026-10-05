# Always blocks and procedural code

**What you will learn**
- When to use `assign` and when to use an `always` block.
- The three SystemVerilog always blocks (`always_comb`, `always_ff`,
  `always_latch`) and what they build.
- The definitive explanation of blocking `=` versus nonblocking `<=`, with
  examples that synthesize to different hardware.
- `if`, `case`, `casez`, `casex`, and how to avoid unintended latches.
- Loops, functions, tasks, generate blocks and parameters: the tools for
  describing many copies of something without typing them all.
- What an `initial` block means to a synthesis tool.

**Prerequisites**
- `docs/02-verilog/01-hardware-thinking.md` (concurrency, RTL).
- `docs/02-verilog/02-language-basics.md` (signals, widths, operators).

All examples build with `iverilog -g2012`.

---

## 1. Continuous assignment versus always blocks

There are exactly two ways to drive a signal in RTL.

**Continuous assignment**, `assign y = expr;`, welds `y` to the output of
the logic for `expr`. It is one expression, one line. It is perfect for
small combinational logic.

**Procedural block**, `always ... begin ... end`, lets you describe the
logic with `if`, `case`, loops and intermediate variables. It is the only
way to describe registers. Despite the word "procedural", it still
describes hardware; the tool reads the block, works out what value each
signal ends up with under every condition, and builds gates for that.

```verilog
// These two describe the identical circuit: a 2:1 mux.
assign y1 = sel ? a : b;

always_comb begin
    if (sel) y2 = a;
    else     y2 = b;
end
```

Choose `assign` for one-liners and `always` for anything with branches.
Never drive the same signal from both, or from two `always` blocks.

## 2. The three always blocks

Verilog-2001 has one keyword, `always`, and the tool guesses what you
meant from the sensitivity list and the assignment style. SystemVerilog
gives three keywords that state your intent, and the tool then checks
that the body matches.

| SystemVerilog | Verilog-2001 equivalent | Builds | Assignment operator |
|---|---|---|---|
| `always_comb` | `always @(*)` or `always @*` | Combinational gates | `=` blocking |
| `always_ff @(posedge clk)` | `always @(posedge clk)` | Flip-flops | `<=` nonblocking |
| `always_latch` | `always @(*)` with an incomplete `if` | Level-sensitive latches | `=` blocking |

### 2.1 always_comb

```verilog
always_comb begin
    // combinational: every output assigned on every path
    y = a & b;
    z = a | b;
end
```

Rules the tool enforces (and that you must follow even with plain
`always @*`):

1. Every signal assigned in the block must be assigned on **every**
   possible path through the block. Otherwise a latch is inferred
   (section 6).
2. Use blocking `=`.
3. No signal assigned here may be assigned anywhere else.
4. The block is automatically sensitive to every signal it reads. No
   sensitivity list is written; you cannot get it wrong.

`always_comb` also runs once at time 0 in simulation, so the outputs are
correct before any input changes. `always @*` does not, which is a
classic source of `x` at the start of a waveform.

### 2.2 always_ff

```verilog
always_ff @(posedge clk) begin
    q <= d;
end
```

1. The sensitivity list contains only clock and reset edges. Nothing else.
2. Use nonblocking `<=`.
3. Every signal assigned here becomes a flip-flop.
4. Signals assigned here may not be assigned anywhere else.

Asynchronous reset is written into the sensitivity list:

```verilog
always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) q <= 1'b0;       // reset branch first, always
    else        q <= d;
end
```

`04-design-patterns.md` covers reset styles in depth.

### 2.3 always_latch

```verilog
always_latch begin
    if (en) q = d;               // when en is 0, q holds: a latch
end
```

A **latch** is transparent when `en` is high (output follows input) and
holds when `en` is low. Latches are almost never wanted in synchronous
design (they break static timing analysis and are hard to test), so this
keyword exists mostly to make an intentional latch stand out in code
review. If you have not been told to build a latch, you do not want one.

### 2.4 Sensitivity lists

The list after `@` says which signal changes cause the simulator to
re-evaluate the block. For combinational logic it must include every
signal read in the block; missing one means the simulator does not update
the output when that input changes, while synthesis ignores the list and
builds the logic anyway. So simulation and silicon disagree, which is the
worst kind of bug. Verilog-2001's `@*` and SystemVerilog's `always_comb`
compute the list for you. Never write a sensitivity list by hand for
combinational logic.

For `always_ff`, the list must contain edge events only: `posedge clk`,
and optionally `posedge rst` or `negedge rst_n`. Putting a data signal in
it is an error in `always_ff` and a bug in plain `always`.

## 3. Blocking versus nonblocking: the definitive explanation

This is the topic that every Verilog course covers and most students still
get wrong a year later. So we do it from first principles.

### 3.1 What the simulator does

**Blocking `=`**: evaluate the right side, store the value in the left
side **immediately**, then move to the next statement. The next statement
sees the new value. This is exactly like assignment in Python.

**Nonblocking `<=`**: evaluate the right side **now**, but do not store
it yet. Put "store this value into this signal" on a list. Move on. When
every block that was triggered by the current event has finished, go
through the list and perform all the stores at once.

The consequence: inside one block, a series of nonblocking assignments
all read the **old** values of every signal, because none of the stores
has happened yet. A series of blocking assignments each see the results
of the previous ones.

### 3.2 Why this models flip-flops

Consider two flip-flops in a chain:

```
   d ---->| D  Q |----a---->| D  Q |----> b
          |  ^   |          |  ^   |
          +--|---+          +--|---+
            clk               clk
```

At a clock edge, both flops sample their D inputs **at the same instant**.
The second flop sees the value `a` had **before** the edge, because the
first flop has not updated yet (it takes a little time, the clock-to-Q
delay). So after the edge, `a` holds the old `d`, and `b` holds the old
`a`. Two edges to get `d` through to `b`.

Nonblocking assignment says exactly that: "evaluate all the D inputs
using pre-edge values, then update all the Qs together".

```verilog
always_ff @(posedge clk) begin
    a <= d;       // reads d
    b <= a;       // reads OLD a, because the store into a has not happened yet
end
```

With blocking, the second statement would read the **new** `a`, so `b`
would get `d` in the same cycle, which describes a single flop with two
names, not two flops in a chain.

### 3.3 The shift register: same text, different hardware

Compilable pair:

```verilog
// shift_nb.v : three flip-flops in a chain (a 3-cycle delay)
module shift_nb (
    input  logic clk,
    input  logic d,
    output logic q
);
    logic s1, s2;
    always_ff @(posedge clk) begin
        s1 <= d;
        s2 <= s1;
        q  <= s2;
    end
endmodule

// shift_b.v : LOOKS the same, but blocking assignments collapse the chain
module shift_b (
    input  logic clk,
    input  logic d,
    output logic q
);
    logic s1, s2;
    always_ff @(posedge clk) begin
        s1 = d;       // s1 is now d
        s2 = s1;      // s2 is now d
        q  = s2;      // q  is now d : one cycle after d, not three
    end
endmodule
```

Synthesis of `shift_nb`: three flip-flops in series.

```
   d -->[DFF]--s1-->[DFF]--s2-->[DFF]--> q
```

Synthesis of `shift_b`: `s1`, `s2` and `q` all equal "d captured at the
edge", so the tool builds one flip-flop and connects all three names to
it (or three flops with identical inputs, which it then merges).

```
   d -->[DFF]--+--> s1
               +--> s2
               +--> q
```

A testbench to see the difference:

```verilog
// shift_tb.v
`timescale 1ns/1ps
module shift_tb;
    logic clk = 0, d = 0, q_nb, q_b;
    always #5 clk = ~clk;                 // 10 ns period

    shift_nb u_nb (.clk(clk), .d(d), .q(q_nb));
    shift_b  u_b  (.clk(clk), .d(d), .q(q_b));

    initial begin
        $display("cycle d q_nb q_b");
        @(negedge clk) d = 1;             // change d away from the edge
        @(negedge clk) d = 0;
        repeat (5) @(negedge clk);
        $finish;
    end
    always @(negedge clk) $display("  %0t   %b   %b    %b", $time, d, q_nb, q_b);
endmodule
```

Expected: `q_b` goes high one clock after `d` and `q_nb` three clocks
after. (The exact printed times depend on when you read them; watch the
column for `q_nb` lag `q_b` by two lines.)

### 3.4 The swap

The classic example. Two registers exchange values every clock:

```verilog
always_ff @(posedge clk) begin
    a <= b;
    b <= a;      // reads the OLD a : a genuine swap. Two flops, cross-wired.
end
```

```
      +------------------+
      |                  v
   [DFF a]            [DFF b]
      ^                  |
      +------------------+
```

With blocking:

```verilog
always_ff @(posedge clk) begin
    a = b;       // a is now b
    b = a;       // b is now (the new a), which is b : nothing happens to b
end
```

After the edge, both hold the old `b`. The tool builds `a` as a flop fed
by `b`, and `b` as a flop fed by itself (which it then removes as it never
changes, so `b` is just a constant, and `a` follows it).

### 3.5 Blocking in combinational logic is correct

In `always_comb`, blocking is right, because you are describing a chain
of gates where each intermediate value feeds the next:

```verilog
always_comb begin
    t = a & b;       // an AND gate
    y = t | c;       // an OR gate fed by that AND gate
end
```

`t` here is not a register; it is a wire between two gates. Blocking
assignment says "the OR gate uses the AND gate's output", which is the
structure you want. Nonblocking in `always_comb` would still simulate
to the same steady state (after an extra delta cycle) but can produce
simulation races and is flagged by every lint tool.

### 3.6 The two rules

1. In `always_ff`, use `<=` only.
2. In `always_comb`, use `=` only.

Never mix them in one block. Never use `<=` in `always_comb`. Never use
`=` in `always_ff` (there is one advanced exception, a temporary variable
that is local to the block and not a register, and you will not need it
for a long time).

### 3.7 When it does not matter

A single nonblocking assignment in a block, or several nonblocking
assignments that do not read each other's targets, behave identically
with either operator. `q <= d;` and `q = d;` alone in an `always_ff` make
the same flop. The difference appears only when one assignment's target
is read by another in the same block. Since you cannot always tell at a
glance, follow the rules unconditionally.

## 4. if / else

```verilog
always_comb begin
    if (a > b)       y = a;
    else if (a > c)  y = a;
    else             y = c;
end
```

`if/else if/else` builds a **priority** chain of muxes. The first
condition that is true wins. The hardware is a chain: the last `else` is
the innermost mux, the first `if` is the outermost.

```
                     +---+
   c ---------------->|0  |
                     |mux|--+       +---+
   a ---------------->|1  |  +----->|0  |
                     +---+          |mux|----> y
                       ^     a ---->|1  |
                    a>c             +---+
                                      ^
                                     a>b
```

Every `if` in `always_comb` must have an `else`, or every output must be
given a default value before the `if`, or you get a latch (section 6).

## 5. case, casez, casex

### 5.1 case

```verilog
always_comb begin
    case (op)
        2'b00:   y = a + b;
        2'b01:   y = a - b;
        2'b10:   y = a & b;
        default: y = a | b;      // covers 2'b11 AND any x/z value in simulation
    endcase
end
```

`case` compares the expression with each item using `===` semantics (bit
for bit, including x and z). When the items are mutually exclusive
constants like this, synthesis builds a **parallel** mux (a 4:1 mux
selected by `op`), not a priority chain, which is smaller and faster than
the equivalent `if/else if`.

Always write a `default`. Two reasons: it prevents a latch if the items
do not cover every value, and in simulation an `x` on `op` falls through
to `default`, which makes the `x` visible on `y` instead of silently
holding.

### 5.2 casez

`casez` treats `z` (written `?` for readability) in a case **item** as a
"don't care" bit. This is how you write a priority encoder compactly:

```verilog
// prio_enc.v : which is the highest set bit in req?
module prio_enc (
    input  logic [3:0] req,
    output logic [1:0] idx,
    output logic       valid
);
    always_comb begin
        valid = 1'b1;
        casez (req)
            4'b1???: idx = 2'd3;    // bit 3 set, others don't care
            4'b01??: idx = 2'd2;
            4'b001?: idx = 2'd1;
            4'b0001: idx = 2'd0;
            default: begin idx = 2'd0; valid = 1'b0; end
        endcase
    end
endmodule
```

Items overlap (`4'b1???` and `4'b01??` are exclusive, but a `casez` in
general may have overlapping items), and the **first matching item
wins**, so the tool builds priority logic. This is fine; a priority
encoder is inherently priority logic.

### 5.3 casex and why not to use it

`casex` treats `x` **and** `z` as don't care, in both the items and the
**expression**. So if `req` is `4'bxxxx` in simulation (uninitialised),
`casex` matches the first item and reports "bit 3 set". The bug in your
reset logic is now hidden. Synthesis treats `casex` identically to
`casez`, so silicon and simulation differ. Every coding standard bans
`casex`. Use `casez`.

### 5.4 full_case and parallel_case: the pragmas you should not use

Old Verilog code contains `// synopsys full_case` and
`// synopsys parallel_case` comments after a `case`. `full_case` tells
the synthesis tool "assume every possible value is covered, so no latch
is needed even without a default". `parallel_case` says "assume the
items do not overlap, so build a parallel mux, not priority logic". Both
are instructions to the **synthesizer only**; the simulator ignores
comments. If the assumption is false, silicon and simulation differ.

SystemVerilog replaces them with `unique case` and `priority case`,
which are checked by the simulator too (a runtime warning if the
assumption is violated). They are acceptable, but the simplest safe
approach is: always write a `default`, and let the tool work out
parallelism from the constant items. That is what we do here.

## 6. Unintended latch inference

### 6.1 How a latch happens

```verilog
always_comb begin
    if (en)
        y = d;          // what is y when en is 0?  Nothing said. So: "hold".
end
```

Combinational logic has no memory. "Hold the old value" requires memory.
The tool obliges by building a latch, and issues a warning that nobody
reads. A latch here is wrong for three reasons: it was not intended, it
breaks timing analysis (the timing tool cannot tell when the latch is
transparent), and it is sensitive to glitches on `en`.

The same problem in `case` without `default`, in an `if` with a missing
`else`, and in a block where one output is assigned in some branches
but not others:

```verilog
always_comb begin
    case (sel)
        2'b00: begin y = a; z = 1'b0; end
        2'b01: begin y = b; z = 1'b1; end
        2'b10: begin y = c;           end   // z not assigned here: latch on z
        default: begin y = d; z = 1'b0; end
    endcase
end
```

### 6.2 How to avoid it

Three techniques, in order of preference:

**Assign defaults at the top of the block.** Then every path assigns
every output, and later statements override where needed.

```verilog
always_comb begin
    y = d;                 // defaults
    z = 1'b0;
    case (sel)
        2'b00: begin y = a;          end
        2'b01: begin y = b; z = 1'b1; end
        2'b10: begin y = c;          end
        default: ;         // nothing to do, defaults apply
    endcase
end
```

This is the idiom used in almost all professional RTL. It also makes the
"normal" value obvious.

**Complete every if with an else, every case with a default.**

**Use `always_comb`** rather than `always @*`. Icarus, Verilator and every
synthesis tool report a latch inferred in `always_comb` as an error or a
loud warning, because you said "comb" and the code is not.

## 7. for loops in hardware

Covered conceptually in `01-hardware-thinking.md`: the loop **unrolls**,
and the body becomes N copies of hardware. The bound must be a constant
(a literal, parameter or localparam).

```verilog
// rev8.v : reverse the bits of a byte. Pure wiring; the loop is a text convenience.
module rev8 (
    input  logic [7:0] x,
    output logic [7:0] y
);
    always_comb begin
        for (int i = 0; i < 8; i++)
            y[i] = x[7 - i];
    end
endmodule
```

Eight assignments, each one wire. No gates.

A loop that accumulates builds a chain:

```verilog
// popcount, from 01-hardware-thinking.md : 8 adders in series
always_comb begin
    count = '0;
    for (int i = 0; i < 8; i++)
        count = count + x[i];
end
```

Note the use of blocking `=` inside `always_comb` here: each iteration's
`count` feeds the next iteration's adder. That is the chain you want.

A loop in `always_ff` produces N flip-flops each with their own input
logic:

```verilog
always_ff @(posedge clk)
    for (int i = 0; i < 4; i++)
        if (we[i]) byte_reg[8*i +: 8] <= wdata[8*i +: 8];    // 4 byte-enabled registers
```

Rules:
- The loop variable is declared with `int` inside the `for` (SystemVerilog)
  or as an `integer` outside (Verilog-2001). It never becomes hardware.
- The bound must be constant. `for (i = 0; i < n; i++)` with `n` a signal
  is not synthesizable.
- Every iteration must assign different bits or different array elements.
  If two iterations assign the same signal, the last one wins (blocking)
  and the rest is deleted, which is rarely what you want.
- `while` and `do while` are synthesizable in theory if the tool can
  prove a constant bound, but no coding standard allows them. Use `for`.

## 8. Functions and tasks

### 8.1 Functions [RTL]

A **function** is a named piece of combinational logic that returns one
value. It may take inputs, may not contain delays or event controls, and
may not assign to signals outside itself (in synthesizable code). Calling
it inlines the logic at the call site: three calls means three copies.

```verilog
// parity.v
module parity_check (
    input  logic [7:0] data_a,
    input  logic [7:0] data_b,
    output logic       par_a,
    output logic       par_b
);
    // 'automatic' means every call gets its own copy of the local variables.
    // Always use it; it costs nothing in hardware and avoids simulation surprises.
    function automatic logic odd_parity(input logic [7:0] x);
        odd_parity = ^x;               // the function name is the return variable
    endfunction

    assign par_a = odd_parity(data_a);   // one XOR tree
    assign par_b = odd_parity(data_b);   // another XOR tree
endmodule
```

A function with a loop:

```verilog
function automatic logic [3:0] count_ones(input logic [7:0] x);
    count_ones = '0;
    for (int i = 0; i < 8; i++)
        count_ones = count_ones + x[i];
endfunction
```

Use functions for anything you would otherwise copy-paste: address
decoding, field extraction, encoding tables. They are the closest thing
Verilog has to a "helper".

Functions are also the right place for **constant calculation** at
elaboration time: `localparam int W = my_log2(DEPTH);` where `my_log2` is
a function with a loop. The tool evaluates it once and no hardware is
built. `$clog2` is built in, but for other formulas you write your own.

### 8.2 Tasks [TB]

A **task** may contain delays, event controls (`@`, `#`, `wait`), may
return several values through `output` arguments, and may call other
tasks. That makes tasks the workhorse of testbenches and (with rare
exceptions) unsuitable for RTL.

```verilog
task automatic apply_and_check(input logic [3:0] a_in, b_in, input logic [4:0] expected);
    a = a_in;
    b = b_in;
    #10;
    if (sum !== expected) begin
        $display("FAIL a=%0d b=%0d got %0d expected %0d", a_in, b_in, sum, expected);
        errors++;
    end
endtask
```

`05-testbenches-and-simulation.md` uses tasks heavily.

## 9. Generate blocks

A `generate` region contains `for` loops, `if`s and `case`s that are
evaluated at **elaboration** (when the tool builds the module hierarchy)
and produce **instances and always blocks**, not just assignments. Use
generate when you want N copies of a module, or want a piece of hardware
to exist only when a parameter says so.

### 9.1 for-generate: a ripple carry adder from full adders

```verilog
// full_adder.v
module full_adder (
    input  logic a, b, cin,
    output logic sum, cout
);
    assign sum  = a ^ b ^ cin;
    assign cout = (a & b) | (cin & (a ^ b));
endmodule

// ripple_adder.v
module ripple_adder #(
    parameter int W = 8
) (
    input  logic [W-1:0] a, b,
    input  logic         cin,
    output logic [W-1:0] sum,
    output logic         cout
);
    logic [W:0] c;             // carry chain: c[0] is cin, c[W] is cout
    assign c[0] = cin;

    genvar i;                  // a loop variable that exists only at elaboration
    generate
        for (i = 0; i < W; i = i + 1) begin : g_fa    // the label is required
            full_adder u_fa (
                .a    (a[i]),
                .b    (b[i]),
                .cin  (c[i]),
                .sum  (sum[i]),
                .cout (c[i+1])
            );
        end
    endgenerate

    assign cout = c[W];
endmodule
```

```
   a[0] b[0]      a[1] b[1]      a[2] b[2]           a[7] b[7]
     |   |          |   |          |   |               |   |
  +--v---v--+    +--v---v--+    +--v---v--+         +--v---v--+
  |   FA    |c[1]|   FA    |c[2]|   FA    |c[3] ... |   FA    |
cin|         |--->|         |--->|         |--->     |         |---> cout
  +----+----+    +----+----+    +----+----+         +----+----+
       |              |              |                   |
     sum[0]         sum[1]         sum[2]              sum[7]
```

Each iteration creates an instance named `g_fa[i].u_fa`; you will see
these names in the waveform viewer. The `begin : label` is mandatory in
SystemVerilog and good practice everywhere, because it gives the
instances readable names.

`genvar` is not a signal. It has no width, no hardware, and can only be
used inside generate loops. SystemVerilog allows writing
`for (genvar i = 0; ...)` inline, and the `generate`/`endgenerate`
keywords are optional; both forms are accepted by `iverilog -g2012`.

### 9.2 if-generate: optional hardware

```verilog
module reg_opt_parity #(
    parameter int W = 8,
    parameter bit WITH_PARITY = 1
) (
    input  logic         clk,
    input  logic [W-1:0] d,
    output logic [W-1:0] q,
    output logic         p
);
    always_ff @(posedge clk) q <= d;

    generate
        if (WITH_PARITY) begin : g_par
            always_ff @(posedge clk) p <= ^d;    // a parity flop exists
        end else begin : g_nopar
            assign p = 1'b0;                     // or it is tied off
        end
    endgenerate
endmodule
```

With `WITH_PARITY = 0`, the parity flop and XOR tree simply do not exist in
the netlist. This is how one source file serves several products.

## 10. Parameters and parameterised modules

Introduced in `02-language-basics.md` section 5.2. The full pattern:

```verilog
module counter #(
    parameter int W     = 8,          // width
    parameter int LIMIT = 2**W - 1    // wraps at this value; default depends on W
) (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         en,
    output logic [W-1:0] count
);
    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)              count <= '0;
        else if (en) begin
            if (count == LIMIT)  count <= '0;
            else                 count <= count + 1'b1;
        end
endmodule
```

Overriding at instantiation:

```verilog
counter #(.W(4), .LIMIT(9)) u_decade (.clk(clk), .rst_n(rst_n), .en(en), .count(digit));  // 0..9
counter #(.W(16))           u_wide   (.clk(clk), .rst_n(rst_n), .en(en), .count(big));    // LIMIT defaults to 65535
counter                     u_plain  (.clk(clk), .rst_n(rst_n), .en(en), .count(c8));     // all defaults
```

Rules:
- Always override by name, `#(.W(4))`, never by position `#(4)`.
- A parameter's default may depend on earlier parameters (`LIMIT` uses
  `W`).
- Parameters can be overridden from the command line of most tools
  (`iverilog -P top.W=16`), which is how one testbench tests many
  configurations.
- A `localparam` cannot be overridden and is for derived values.
- Parameter values must be constants known at elaboration. You cannot
  compute one from a signal.
- Do not use `` `define `` macros for what a parameter can do. Macros are
  global text substitution, invisible in the hierarchy, and a classic
  source of "it worked in my simulation" bugs.

## 11. initial blocks in synthesis: FPGA versus ASIC

An `initial` block runs once at simulation time 0. In a testbench it is
the main stimulus. In RTL, what does it mean?

**ASIC:** nothing. Silicon has no "time 0". Flip-flops power up in a
random state. An `initial q = 0;` in RTL is ignored (with a warning) by
Synopsys and Cadence tools, and the register starts as garbage. The only
way to get a known start is a reset. RTL that relies on `initial` will
simulate correctly and fail in silicon.

**FPGA:** the FPGA is configured from a bitstream at power-up, and the
bitstream can include the initial value of every flip-flop and every
block RAM. So Vivado, Quartus and Yosys (for iCE40 and ECP5) **do**
honour `initial` and the `logic [7:0] q = 8'd5;` declaration-initialiser
form. This is convenient (a ROM can be filled from `initial $readmemh`)
and many FPGA designs have no reset at all.

Rule for this course: **write every register with a reset, and do not
use `initial` in RTL.** Your code then works on both. If you are
targeting an FPGA only and want to initialise a ROM, `initial $readmemh`
into an array is accepted practice, and you should mark the file clearly
as FPGA-only.

## 12. A complete worked example

An 8-bit ALU with a registered output, showing every construct from this
document in one place.

```verilog
// alu8.v
module alu8 #(
    parameter int W = 8
) (
    input  logic         clk,
    input  logic         rst_n,
    input  logic [2:0]   op,
    input  logic [W-1:0] a, b,
    output logic [W-1:0] result,
    output logic         zero
);
    // Operation codes as named constants.
    localparam logic [2:0] OP_ADD = 3'd0, OP_SUB = 3'd1, OP_AND = 3'd2,
                           OP_OR  = 3'd3, OP_XOR = 3'd4, OP_SHL = 3'd5,
                           OP_SHR = 3'd6, OP_POP = 3'd7;

    function automatic logic [W-1:0] popcnt(input logic [W-1:0] x);
        popcnt = '0;
        for (int i = 0; i < W; i++) popcnt = popcnt + x[i];
    endfunction

    // Combinational part: compute next result. Defaults first, so no latch.
    logic [W-1:0] result_d;
    always_comb begin
        result_d = '0;
        case (op)
            OP_ADD:  result_d = a + b;
            OP_SUB:  result_d = a - b;
            OP_AND:  result_d = a & b;
            OP_OR:   result_d = a | b;
            OP_XOR:  result_d = a ^ b;
            OP_SHL:  result_d = a << 1;
            OP_SHR:  result_d = a >> 1;
            OP_POP:  result_d = popcnt(a);
            default: result_d = '0;
        endcase
    end

    // Sequential part: register it.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result <= '0;
            zero   <= 1'b1;
        end else begin
            result <= result_d;
            zero   <= (result_d == '0);
        end
    end
endmodule
```

```verilog
// alu8_tb.v
`timescale 1ns/1ps
module alu8_tb;
    logic       clk = 0, rst_n = 0;
    logic [2:0] op;
    logic [7:0] a, b, result;
    logic       zero;
    int         errors = 0;

    always #5 clk = ~clk;
    alu8 dut (.*);        // every port has a same-named signal here

    task automatic check(input logic [2:0] op_i, input logic [7:0] a_i, b_i, exp);
        op = op_i; a = a_i; b = b_i;
        @(posedge clk); #1;           // one clock to register, then a moment to settle
        if (result !== exp) begin
            $display("FAIL op=%0d a=%h b=%h got %h exp %h", op_i, a_i, b_i, result, exp);
            errors++;
        end
    endtask

    initial begin
        op = 0; a = 0; b = 0;
        repeat (2) @(posedge clk);
        rst_n = 1;
        check(3'd0, 8'h0F, 8'h01, 8'h10);   // add
        check(3'd1, 8'h10, 8'h01, 8'h0F);   // sub
        check(3'd2, 8'hF0, 8'h3C, 8'h30);   // and
        check(3'd3, 8'hF0, 8'h0F, 8'hFF);   // or
        check(3'd4, 8'hFF, 8'h0F, 8'hF0);   // xor
        check(3'd5, 8'h81, 8'h00, 8'h02);   // shl (top bit lost)
        check(3'd6, 8'h81, 8'h00, 8'h40);   // shr
        check(3'd7, 8'hB7, 8'h00, 8'h06);   // popcount of 1011_0111 = 6
        if (errors == 0) $display("PASS");
        else             $display("%0d errors", errors);
        $finish;
    end
endmodule
```

## Pitfalls

**Blocking in `always_ff`.** Collapses chains, breaks swaps, and the
simulation may still look plausible. Use `<=`.

**Nonblocking in `always_comb`.** Simulation races and lint errors. Use
`=`.

**Missing `else` or `default`.** Latch. Assign defaults at the top.

**`casex`.** Hides `x` bugs. Use `casez`.

**Hand-written sensitivity lists.** Always miss something. Use
`always_comb`.

**Two `always` blocks driving one signal.** Multiple drivers. Each signal
has exactly one home.

**Data signal in the `always_ff` sensitivity list.** Wrong hardware.
Only clock and reset edges.

**Loop bound from a signal.** Not synthesizable.

**Non-constant `parameter` override.** Must be a compile-time constant.

**`initial` for reset in ASIC RTL.** Ignored by the tool. Use a reset.

**Forgetting `begin : label` on a generate loop.** Required in
SystemVerilog; the label is the instance name in the hierarchy.

**Reading a register on the same edge that writes it.** Nonblocking
means you get the old value. That is correct and intended; do not "fix"
it with blocking.

## Exercises

### Easy

**E1.** What value does `q` hold after one rising clock edge, given
`a = 1, b = 0` before the edge?

```verilog
always_ff @(posedge clk) begin
    a <= b;
    q <= a;
end
```

<details><summary>Answer</summary>

`q = 1`. Both right sides are evaluated before any update: `q` takes the
old `a`, which is 1. `a` becomes 0.
</details>

**E2.** Same question with blocking:

```verilog
always_ff @(posedge clk) begin
    a = b;
    q = a;
end
```

<details><summary>Answer</summary>

`q = 0`. `a` becomes 0 immediately, then `q` reads the new `a`.
</details>

**E3.** Which of these blocks infers a latch?

```verilog
// (a)
always_comb if (en) y = d; else y = 1'b0;
// (b)
always_comb begin y = 1'b0; if (en) y = d; end
// (c)
always_comb if (en) y = d;
```

<details><summary>Answer</summary>

Only (c). (a) has an else. (b) assigns a default first.
</details>

### Medium

**M1.** Write a 4-to-1 mux with `case` and with `if/else if`. What is the
hardware difference?

<details><summary>Answer</summary>

```verilog
always_comb begin
    case (sel)
        2'd0: y = a; 2'd1: y = b; 2'd2: y = c; default: y = d;
    endcase
end

always_comb begin
    if      (sel == 2'd0) y = a;
    else if (sel == 2'd1) y = b;
    else if (sel == 2'd2) y = c;
    else                  y = d;
end
```

The `case` produces a single 4:1 mux (two levels of 2:1 muxes, balanced,
two mux delays). The `if` chain produces three 2:1 muxes in series, a
priority chain three deep. For a 4:1 mux the tool usually recognises the
mutually exclusive conditions and optimises both to the same thing, but
for wider selects and non-trivial conditions, `case` is the reliable way
to get a parallel mux.
</details>

**M2.** Rewrite the `rev8` module using a `generate` loop and `assign`
instead of `always_comb` and `for`. Which is better?

<details><summary>Answer</summary>

```verilog
module rev8_gen (
    input  logic [7:0] x,
    output logic [7:0] y
);
    for (genvar i = 0; i < 8; i++) begin : g_rev
        assign y[i] = x[7 - i];
    end
endmodule
```

They synthesize identically (wires). The `always_comb` version is more
common for pure combinational logic; `generate` is better when each
iteration is a module instance or an `always` block of its own. Either
is acceptable here.
</details>

**M3.** Fix the latch and the multiple-driver problems in this block.

```verilog
always_comb begin
    if (mode == 2'b00) begin out_a = x; end
    else if (mode == 2'b01) begin out_b = x; end
end
always_comb begin
    out_a = 1'b0;
end
```

<details><summary>Answer</summary>

`out_a` is driven by two blocks (multiple drivers), and both `out_a` and
`out_b` are latched in the first block. One block with defaults:

```verilog
always_comb begin
    out_a = 1'b0;
    out_b = 1'b0;
    if (mode == 2'b00)      out_a = x;
    else if (mode == 2'b01) out_b = x;
end
```
</details>

### Hard

**H1.** Design a parameterised module `onehot2bin #(N)` that converts an
N-bit one-hot input to a `$clog2(N)`-bit binary index using a `for` loop
in `always_comb` with OR-accumulation (no priority chain). Explain why
OR-accumulation gives smaller hardware than a `casez`.

<details><summary>Answer</summary>

```verilog
module onehot2bin #(
    parameter int N = 8
) (
    input  logic [N-1:0]         oh,
    output logic [$clog2(N)-1:0] bin
);
    always_comb begin
        bin = '0;
        for (int i = 0; i < N; i++)
            if (oh[i]) bin = bin | i[$clog2(N)-1:0];   // OR in the index of every set bit
    end
endmodule
```

For a one-hot input, exactly one `oh[i]` is set, so ORing in all the
indices of set bits yields that one index. Each output bit is an OR of
the `oh[i]` for which bit k of `i` is 1: for N=8, `bin[0] = oh[1] | oh[3]
| oh[5] | oh[7]`, and so on. That is one OR gate per output bit with N/2
inputs, and no muxes. A `casez` priority encoder builds a chain of muxes
because it must handle the case where several bits are set. If you can
guarantee one-hot (and you should, with an assertion in the testbench),
the OR form is both smaller and faster.

Note the `i[$clog2(N)-1:0]` part-select of the `int` loop variable to
avoid a width warning; some tools require `$clog2(N)'(i)` (a SystemVerilog
cast) instead. Icarus accepts both.
</details>

**H2.** Explain, in terms of the simulator's event list, why a testbench
that changes `d` with a blocking assignment at exactly the same time as
`posedge clk` may produce different results in different simulators, and
how the `@(negedge clk)` idiom in `shift_tb.v` avoids it.

<details><summary>Answer</summary>

At the rising edge, two things are scheduled in the same time step: the
testbench's `d = new_value` (a blocking assignment in an `initial` or
`always` block) and the DUT's `always_ff @(posedge clk)`, which reads
`d`. The standard does not define which of two blocks triggered at the
same time runs first. If the testbench runs first, the flop captures the
new `d`; if the DUT runs first, the flop captures the old `d`. This is a
**race condition**, and different simulators (or the same simulator with
different file orders) resolve it differently. Changing `d` at the
falling edge means that by the next rising edge, `d` has been stable for
half a period, and there is no ambiguity. Alternatively, the testbench
can drive `d` with nonblocking `<=` at the rising edge, which guarantees
the DUT's `always_ff` sees the old value (both use the NBA region; see
`05-testbenches-and-simulation.md`).
</details>

## Where this shows up in a real chip

The blocking/nonblocking rule is enforced by lint tools with a hard
error; you cannot check in RTL that uses `=` in a clocked block. Latch
inference is checked twice: by lint and again in the synthesis report,
where the "Latches inferred" count must be zero (or every latch listed
with a sign-off from the design lead). `casex` is banned outright.
Generate loops and parameters are how the same RTL becomes a 4-lane and a
16-lane version of a bus interface, or the same CPU core with a 16 KB and
a 64 KB cache; a good IP block has a dozen parameters and a test matrix
that covers the important combinations. The `initial`-in-RTL question
comes up when an FPGA prototype of an ASIC is built: the FPGA version
worked because `initial` filled in the missing resets, and the ASIC
netlist simulation shows `x` everywhere. That is one reason ASIC teams
run gate-level simulation with random initial values before tape-out.
