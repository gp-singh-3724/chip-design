# Hardware thinking: the mindset shift from software to silicon

**What you will learn**
- Why a Verilog file is a drawing of a circuit, not a list of instructions.
- What "everything happens at once" really means, and how to think in it.
- What a synthesis tool does with your text, step by step.
- What "synthesizable" means, and what can never be built as hardware.
- What RTL (register transfer level) is, and why every chip is designed there.
- The five main hardware languages, and why this course uses SystemVerilog.

**Prerequisites**
- `lessons/00-theory/README.md` (bits, transistors, gates, flip-flops).
- `lessons/01-gates/` built and run at least once.
- Some experience with any programming language (Python is enough).

---

## 1. The problem: your programming instincts will mislead you

If you have written Python, you have a mental model of a program that goes
like this:

    line 1 runs
    then line 2 runs
    then line 3 runs
    ... one thing at a time, in order, on one processor

That model is correct for software and completely wrong for hardware.
Almost every mistake a beginner makes in Verilog comes from carrying this
model across. So before learning any syntax, we spend a whole document
replacing the model.

Here is the replacement model in one sentence:

> **A Verilog file is a schematic drawn with text. Every statement adds a
> physical component to the drawing. All components exist at the same time
> and operate at the same time, forever, as long as power is on.**

Read that twice. Everything else in this document unpacks it.

## 2. Everything is concurrent

Look at the `gates.v` file from lesson 1:

```verilog
assign y_and   = a & b;
assign y_or    = a | b;
assign y_xor   = a ^ b;
assign y_not_a = ~a;
```

A programmer reads this as "first compute AND, then OR, then XOR, then NOT".
A hardware designer reads it as this picture:

```
    a ----+-----------+-----------+-----------+
          |           |           |           |
    b --+-|---------+-|---------+-|           |
        | |         | |         | |           |
       [AND]       [OR]        [XOR]        [NOT]
        |           |           |            |
      y_and       y_or        y_xor       y_not_a
```

Four separate gates, all wired to the inputs, all producing outputs at the
same time. If `a` changes, all four outputs change together (after a tiny
propagation delay, a few picoseconds in a modern chip). There is no "first"
and no "then".

The consequence is that **the order of `assign` statements does not
matter**. This file describes exactly the same circuit:

```verilog
assign y_not_a = ~a;
assign y_xor   = a ^ b;
assign y_and   = a & b;
assign y_or    = a | b;
```

Try it. Reorder the lines in `lessons/01-gates/gates.v`, run `make`, and
the truth table is identical.

### 2.1 A chain of assigns is a chain of wires, not a sequence

Consider:

```verilog
assign t = a & b;
assign y = t | c;
```

In software you would say "t is computed, then y uses it". In hardware,
`t` is a physical wire coming out of an AND gate, and that wire goes into
an OR gate. Both gates are always active. If you swap the two lines:

```verilog
assign y = t | c;
assign t = a & b;
```

it is the same circuit, because you are still describing "a wire named t
driven by an AND gate, and a wire named y driven by an OR gate whose input
is t". The text order is irrelevant. The **connections** are what matter.

### 2.2 The whole chip is a huge number of these running at once

A modern processor has billions of gates. Every single one of them is
switching at the same time, every clock cycle. There is no central "program
counter" walking through your Verilog. That is what makes hardware fast: a
CPU executes one instruction at a time, but a custom circuit does everything
in parallel.

The price is that you have to think in parallel. Every line you write is a
component that is always on.

## 3. Code describes structure, not sequence

Here is a complete, compilable example that makes the point concrete. It
computes a 4-bit sum and, at the same time, checks whether the inputs are
equal. In software these would be two steps. In hardware they are two
independent blocks of gates sitting next to each other.

```verilog
// structure_demo.v
// Two independent pieces of hardware in one module.
// They do not "run one after the other". They both exist.
module structure_demo (
    input  logic [3:0] a,
    input  logic [3:0] b,
    output logic [4:0] sum,     // 5 bits: 4-bit + 4-bit can carry out
    output logic       equal
);
    assign sum   = a + b;       // an adder: roughly 4 full adders in a row
    assign equal = (a == b);    // a comparator: 4 XNORs and an AND tree
endmodule
```

And a testbench that proves both outputs are live at once:

```verilog
// structure_demo_tb.v
`timescale 1ns/1ps
module structure_demo_tb;
    logic [3:0] a, b;
    logic [4:0] sum;
    logic       equal;

    structure_demo dut (.a(a), .b(b), .sum(sum), .equal(equal));

    initial begin
        a = 4'd3;  b = 4'd3;  #10 $display("a=%0d b=%0d sum=%0d equal=%b", a, b, sum, equal);
        a = 4'd9;  b = 4'd8;  #10 $display("a=%0d b=%0d sum=%0d equal=%b", a, b, sum, equal);
        a = 4'd15; b = 4'd15; #10 $display("a=%0d b=%0d sum=%0d equal=%b", a, b, sum, equal);
        $finish;
    end
endmodule
```

Compile and run:

    iverilog -g2012 -o sim.out structure_demo.v structure_demo_tb.v
    vvp sim.out

Expected output:

    a=3 b=3 sum=6 equal=1
    a=9 b=8 sum=17 equal=0
    a=15 b=15 sum=30 equal=1

The picture the synthesis tool builds:

```
  a[3:0] ---+------------------+
            |                  |
  b[3:0] ---|----+-------------|-----+
            |    |             |     |
         +--v----v--+       +--v-----v--+
         |  ADDER   |       | COMPARE   |
         | (4 FAs)  |       | (== )     |
         +----+-----+       +-----+-----+
              |                   |
           sum[4:0]             equal
```

Two boxes. No arrow between them. No ordering.

## 4. You are drawing a schematic with text

Before hardware description languages existed (before the late 1980s),
engineers designed chips by literally drawing schematics: gate symbols
joined by lines, on paper or in a graphical editor. That worked for
thousands of gates. It does not work for billions.

Verilog was invented so that the schematic could be typed. It is much faster
to type `assign sum = a + b;` than to draw 4 full adders and 20 wires. But
the **meaning** is still the drawing. Whenever you write a line of Verilog,
you should be able to answer the question:

> "What physical thing did I just add to the circuit?"

Here is a translation table to build that habit.

| You write | The hardware you added |
|---|---|
| `assign y = a & b;` | One AND gate. |
| `assign y = a + b;` | An adder (a row of full adders, or a faster tree). |
| `assign y = sel ? a : b;` | A 2-to-1 multiplexer (mux). |
| `assign y = (a == b);` | A comparator. |
| `always_ff @(posedge clk) q <= d;` | One D flip-flop per bit of `q`. |
| `always_ff @(posedge clk) if (en) q <= d;` | Flip-flop plus a mux on its input (an enable). |
| `module foo(...)` instantiated 3 times | Three physical copies of that circuit. |
| `logic [31:0] x;` | Thirty-two wires (or 32 flip-flops, depending on how it is driven). |
| `for (i = 0; i < 8; i++) y[i] = a[i] & b[i];` | Eight AND gates, side by side. |

If you cannot answer the question for a line you wrote, that line is
probably not hardware, and the synthesis tool will either reject it or build
something you did not intend.

### 4.1 Signals are wires, not variables

In Python, `x = 5` stores 5 in a box named x. Later `x = 7` overwrites it.
The box has one value at a time, and it changes only when you assign.

In Verilog, a signal is a **wire**. A wire has a value at every instant of
time, determined by whatever is driving it. `assign y = a & b;` does not
"put a value in y once". It welds y to the output of an AND gate forever.
If a changes at time 37.2 ns, y changes at time 37.2 ns (plus gate delay).
You never "call" it again.

This is why you cannot write two `assign` statements to the same wire:

```verilog
assign y = a;
assign y = b;   // ERROR in hardware: two gates fighting over one wire
```

In software the second line would simply overwrite. In hardware it means
two drivers shorted together. The tool will report "multiple drivers" and
if it did build it, the wire would sit at some in-between voltage and
possibly burn out the transistors.

## 5. What a synthesis tool does with your code

A **synthesis tool** (Yosys is the open source one; Synopsys Design Compiler
and Cadence Genus are the commercial ones) reads your Verilog and produces a
**netlist**: a list of real gates from a library, and the wires between
them. The stages are:

```
   your .v files
        |
        v
   [1] Parse       : check the syntax, build a tree of the text
        |
        v
   [2] Elaborate   : resolve parameters, expand generate blocks,
        |            build the module hierarchy, unroll loops
        v
   [3] Infer       : recognise patterns: "this always_ff is 8 flip-flops",
        |            "this + is an adder", "this if/else is a mux",
        |            "this case is a 4:1 mux"
        v
   [4] Optimise    : boolean minimisation, remove unused logic,
        |            share identical logic, constant propagation
        v
   [5] Technology  : replace generic gates with real cells from the
        |  map        foundry library (NAND2_X1, DFFR_X1, ...), pick sizes
        v
   [6] Netlist     : write out a gate-level .v file plus timing reports
```

### 5.1 A worked example of inference

Take this code:

```verilog
module infer_demo (
    input  logic       clk,
    input  logic       sel,
    input  logic [7:0] a,
    input  logic [7:0] b,
    output logic [7:0] q
);
    always_ff @(posedge clk) begin
        if (sel)
            q <= a;
        else
            q <= b;
    end
endmodule
```

Step 3 (infer) looks at this and says:

- `always_ff @(posedge clk)` with `q <=` means `q` is a bank of flip-flops,
  8 of them, clocked by `clk`.
- The `if (sel) ... else ...` choosing what goes into `q` is a 2-to-1 mux,
  8 bits wide, with `sel` as the select.

The picture:

```
   a[7:0] ---->|\
               | \ 8-bit
               |  |------> D   Q ------> q[7:0]
   b[7:0] ---->| /         |
               |/       [8 DFFs]
                ^          ^
                |          |
               sel        clk
```

Step 5 then replaces the "8-bit mux" with 8 copies of a MUX2 cell and the
"8 DFFs" with 8 copies of a DFF cell from the library. Step 6 writes that
out. Nowhere in this process did anything "execute".

### 5.2 Optimisation can delete your code

If you write:

```verilog
assign y = a & 1'b0;
```

the tool computes that y is always 0, replaces the AND gate with a constant
ground connection, and deletes the gate. If nothing reads a signal, the
tool deletes the logic that drives it. This surprises beginners: "I wrote a
counter but the netlist has no flip-flops". Check whether the counter output
goes anywhere. If it does not, it does not exist.

## 6. Simulation semantics versus the real hardware

A **simulator** (Icarus Verilog, Verilator, and the commercial VCS, Xcelium
and Questa) is a program that pretends to be your circuit. It is essential:
you cannot make a chip to find out if it works, that costs millions of
dollars and three months. But it is a pretend, and you must know where the
pretend differs from reality.

| Simulation | Real hardware |
|---|---|
| Time is an integer counter that advances in steps. | Time is continuous. |
| A gate output changes in zero time (unless you add `#delay`). | Every gate has a propagation delay, 5 to 50 ps. |
| Signals can be `x` (unknown). | A wire is always at some voltage. `x` does not exist. |
| Signals can be `z` (not driven). | A floating wire drifts to a random voltage. |
| Events are processed one at a time by the simulator program. | Everything switches at once. |
| An `initial` block runs at time 0. | Nothing "runs at time 0"; power comes up and flip-flops hold garbage. |
| `$display` prints text. | There is no printer inside a chip. |
| Uninitialised registers are `x`. | Uninitialised flip-flops hold a random 0 or 1. |

The most important row is the delay row. In simulation, this circuit
produces a clean output:

```verilog
assign y = a ^ a;   // always 0 in simulation, instantly
```

In real hardware, `a` fans out on two wires of slightly different length,
so for a few picoseconds after `a` changes, the XOR sees the old value on
one input and the new value on the other, and `y` briefly pulses to 1. That
pulse is called a **glitch**. Combinational glitches are harmless as long as
the signal settles before the next clock edge, which is the whole reason we
use clocks and flip-flops. But it means "the simulation shows a clean
signal" is not proof that the physical signal is clean.

### 6.1 The simulator runs your design AND your testbench

The testbench (`gates_tb.v`) uses `initial`, `#10`, `$display`, `$finish`.
None of these are hardware. The simulator happily runs them because it is a
program and can do anything. The synthesis tool would reject them all. A
large part of learning Verilog is keeping two lists in your head:

- Things I may write in the **design** (must be synthesizable).
- Things I may write in the **testbench** (anything the simulator supports).

The next document, `02-language-basics.md`, marks each construct with which
list it belongs to.

## 7. What "synthesizable" means

A construct is **synthesizable** if the synthesis tool knows a physical
circuit that implements it. There is no formal standard for the full list
(the IEEE 1364.1 attempt was withdrawn) but in practice every tool agrees on
the following.

### 7.1 Synthesizable

| Construct | Becomes |
|---|---|
| `assign` with `& | ^ ~ + - * == < > ?:` and shifts by constants | Gates, adders, multipliers, comparators, muxes, wiring |
| `always_comb` with `if`, `case`, blocking `=` | Gates and muxes |
| `always_ff @(posedge clk)` with nonblocking `<=` | Flip-flops with input logic |
| `always_ff` with `posedge rst` in the sensitivity list | Flip-flops with asynchronous reset pins |
| Module instantiation | A copy of that sub-circuit |
| `parameter`, `localparam`, `generate` | Nothing directly; they control how much hardware is built |
| `for` loops with constant bounds | The body copied N times |
| Functions with no timing, called from `assign` or `always` | Inlined gates |
| Arrays of `logic` read and written in `always_ff` | Memory (RAM) blocks or flip-flop arrays |
| Constant arrays / `case` with constant outputs | ROM (read only memory) |
| `/` and `%` by a power of two | Wiring (a shift) |

### 7.2 Not synthesizable

| Construct | Why |
|---|---|
| `#10` delays | There is no "wait 10 ns" component. Timing comes from the physics. |
| `initial` blocks (in ASIC flows) | Nothing runs at time 0 in silicon. FPGAs are a special case, see `03-always-blocks-and-procedural-code.md`. |
| `$display`, `$monitor`, `$finish`, `$readmemh` in the design | No printer, no file system. |
| `while` loops, `forever`, loops with non-constant bounds | The tool must know how many copies to build. |
| Recursion (a module instantiating itself without a bound) | Infinite hardware. |
| Dynamic memory: `new`, dynamic arrays, queues, classes | Hardware cannot grow at runtime. Every wire exists from the day it is made. |
| `real` (floating point) arithmetic | No standard floating point gate. You build it yourself from integers. |
| `/` and `%` by a non-constant | Actually synthesizable, but produces a huge slow divider. Treated as forbidden in practice. |
| String variables | Strings are just wide vectors; the tool may accept them but you almost never want it. |
| `wait`, `fork`/`join`, event triggers `->` | Testbench control flow. |
| `x` and `z` on the right-hand side of an assignment | `x` may be used to mean "don't care" in `case` items and some tools accept `= 'x` as "don't care"; `z` on an output is a tristate buffer. Both are special cases, not general values. |

### 7.3 The three big "why not"s

**No dynamic memory allocation.** A Python list can grow. A chip is a fixed
pattern of metal and silicon etched at the factory. The number of flip-flops
is decided before the mask is made. If you need to store up to 1024 items,
you build 1024 storage locations, and they exist whether you use them or
not. This is why hardware designers obsess over "how big is the buffer": it
is a direct cost in silicon area.

**No recursion.** Recursion in software works because each call gets a new
stack frame, allocated dynamically. In hardware there is no stack. A module
that instantiates itself would need infinite copies. (Bounded recursion
through `generate` with a parameter that decreases is allowed, because the
tool can unroll it, but that is an advanced trick, not real recursion.)

**Loops unroll.** A `for` loop does not "loop" in hardware. The tool copies
the loop body once per iteration and lays all the copies out side by side.
This is a compilable example:

```verilog
// popcount.v  : count how many bits of an 8-bit input are 1
module popcount (
    input  logic [7:0] x,
    output logic [3:0] count      // 0 to 8 needs 4 bits
);
    always_comb begin
        count = 4'd0;
        for (int i = 0; i < 8; i++)
            count = count + x[i];   // 8 iterations -> 8 adders in a chain
    end
endmodule
```

What the synthesizer builds (simplified):

```
 x[0] --+
        |   +---+      +---+      +---+             +---+
 0 -----+-->| + |----->| + |----->| + |--- ... ---->| + |----> count
            +---+      +---+      +---+             +---+
              ^          ^          ^                 ^
             x[0]       x[1]       x[2]              x[7]
```

Eight adders. Not one adder used eight times. If you wrote `i < 1000`, you
would get 1000 adders. The loop bound must be a constant so the tool knows
how many to build.

Testbench for it:

```verilog
// popcount_tb.v
`timescale 1ns/1ps
module popcount_tb;
    logic [7:0] x;
    logic [3:0] count;
    popcount dut (.x(x), .count(count));
    initial begin
        x = 8'b0000_0000; #1 $display("%b -> %0d", x, count);
        x = 8'b0000_0001; #1 $display("%b -> %0d", x, count);
        x = 8'b1010_1010; #1 $display("%b -> %0d", x, count);
        x = 8'b1111_1111; #1 $display("%b -> %0d", x, count);
        $finish;
    end
endmodule
```

Expected:

    00000000 -> 0
    00000001 -> 1
    10101010 -> 4
    11111111 -> 8

## 8. RTL: register transfer level

Every real chip is written at a level of abstraction called **RTL**,
register transfer level. It means:

> The design is a set of **registers** (flip-flops that hold state) and
> **combinational logic** that computes, from the current register values
> and inputs, what the registers should hold next. Every clock edge, all
> registers update at once.

The universal picture of any RTL design:

```
                 +------------------------------------------+
                 |                                          |
                 |    +-----------------------+             |
   inputs -------+--->|                       |             |
                      |   combinational logic |----> outputs
        +------------>|   (gates, muxes,      |             
        |             |    adders, compares)  |-----+       
        |             +-----------------------+     |       
        |                                           | next state
        |             +-----------------------+     |
        |             |      registers        |<----+
        +-------------|     (flip-flops)      |
          current     +-----------+-----------+
          state                   ^
                                  |
                                 clk
```

"Register transfer" means: on each clock edge, a value is transferred from
one register, through some logic, into another register. That is all a
chip does, billions of times per second.

The two halves have completely different rules:

| Combinational logic | Registers |
|---|---|
| No memory. Output is a pure function of current inputs. | Memory. Output is what was captured at the last clock edge. |
| Written with `assign` or `always_comb`. | Written with `always_ff @(posedge clk)`. |
| Uses blocking `=`. | Uses nonblocking `<=`. |
| Must not depend on the clock. | Must depend only on the clock (and reset). |
| Has a delay that must fit in one clock period. | Defines where clock periods begin and end. |

A design where every path from a register output goes through
combinational logic and into a register input, with no loops in the
combinational part, is called **synchronous**, and it is the only kind of
design we will build. It is the only kind that can be reliably analysed for
timing, and it is what every CPU, GPU and modem is.

### 8.1 Why registers exist at all

Combinational logic has delays. If `sum = a + b` takes 800 ps to settle,
and something downstream reads `sum` 300 ps after `a` changed, it reads
garbage. Registers solve this by saying: "nobody looks at anything except
at the clock edge, and we set the clock period long enough (say 1 ns) that
everything has settled by then". The register is a sampling point. Between
edges, the logic can glitch and thrash all it wants.

This is also why "clock frequency" is the headline number for a chip. A
3 GHz clock means a 333 ps period, meaning every piece of combinational
logic between two registers must settle in under 333 ps. Faster clock means
shorter logic between registers, which means more registers, which is what
"pipelining" is about (see `04-design-patterns.md`).

## 9. The hardware description languages

### 9.1 Verilog

Created in 1984 by Gateway Design Automation, standardised as IEEE 1364 in
1995, updated in 2001 and 2005. C-like syntax, loosely typed, terse. It won
the market in the USA and Asia. Verilog-2001 is what most textbooks teach,
and the `gates.v` file in lesson 1 is pure Verilog-2001. Its weaknesses:
the `reg` keyword is misleading (it does not mean register), the same
`always` keyword is used for combinational and sequential logic so the tool
has to guess your intent, and there is no way to declare an interface or
a struct.

### 9.2 VHDL

VHSIC Hardware Description Language, developed for the US Department of
Defense in 1983, standardised as IEEE 1076. Ada-like syntax, strongly
typed, verbose. It is popular in Europe, in defence and aerospace, and in
some FPGA (field programmable gate array) shops. A VHDL file for the four
gates is roughly three times as long as the Verilog one, but the type
system catches more mistakes at compile time. Learning VHDL after Verilog
takes about a week; the concepts are identical, only the spelling differs.
We do not use it here because the Indian and US ASIC (application specific
integrated circuit) industry is overwhelmingly Verilog-based.

### 9.3 SystemVerilog

IEEE 1800, first released 2005, which absorbed Verilog-2005 as a subset and
added a large amount on top. The additions split into two groups. For
**design**: `logic` (replaces the confusing `wire`/`reg` pair),
`always_comb` / `always_ff` / `always_latch` (say what you mean and let the
tool check it), `enum`, `struct`, `typedef`, `interface`, packages, and
`int`-style loop variables. For **verification**: classes, constrained
random stimulus, assertions, coverage, and the UVM (Universal Verification
Methodology) library built on them. In industry, all new RTL is written in
the design subset of SystemVerilog, and all new testbenches in the
verification subset. When a job advert says "Verilog", it means this.

### 9.4 Chisel, SpinalHDL, Amaranth (hardware construction languages)

These embed a hardware description in a general purpose language (Scala for
Chisel, Python for Amaranth). You write a Scala program that, when run,
**generates** Verilog. The benefit is that you can use the full power of a
modern language to parameterise and compose hardware: for loops that
generate arbitrary structures, type checked interfaces, functional
programming to build pipelines. The RISC-V Rocket and BOOM cores are
written in Chisel. The cost is a second language, a bigger toolchain, and
generated Verilog that is hard to read when you debug it in a waveform.
The output is still RTL. Everything in this course applies to what these
languages produce.

### 9.5 High level synthesis (HLS)

Vitis HLS, Catapult, and Stratus take C or C++ and try to produce RTL. You
write `for (i = 0; i < N; i++) sum += a[i] * b[i];` and the tool decides
how many multipliers to build and how to pipeline the loop, guided by
pragmas you add. It works well for datapath-heavy blocks (video codecs,
signal processing, some machine learning accelerators) and poorly for
control-heavy blocks (bus interfaces, processors, anything with a complex
state machine). Even with HLS, the person writing the C has to think in
hardware or the result is terrible. HLS is a productivity tool for people
who already know RTL, not a way to avoid learning it.

### 9.6 Why this course uses SystemVerilog

- It is what the industry uses for design. Every RTL job requires it.
- `logic`, `always_comb`, `always_ff` remove three whole categories of
  beginner mistakes that plain Verilog allows.
- Icarus Verilog supports the design subset with `-g2012`, and Verilator
  supports it fully, so the open source tools are enough.
- Everything you learn transfers to plain Verilog-2001 by mechanical
  substitution (`logic` becomes `wire` or `reg`, `always_ff @(posedge clk)`
  becomes `always @(posedge clk)`), so you can read the older textbooks and
  older code.

We use the `.v` file extension in the lessons (Icarus does not care), but
`.sv` is the industry convention for SystemVerilog and you may use it.

## 10. A checklist for thinking in hardware

Before you write any line, ask:

1. **What component is this?** A gate, a mux, a flop, an adder, a wire?
   If you cannot name it, stop.
2. **Is it combinational or a register?** Combinational goes in `assign`
   or `always_comb`. Registers go in `always_ff`.
3. **Who drives this signal?** Exactly one `assign` or one `always` block.
   Never two.
4. **How wide is it?** Every signal has a fixed width. `a + b` where both
   are 8 bits produces a 9-bit result; where does the ninth bit go?
5. **How many copies?** Inside a `for` loop or a `generate`, every
   iteration is a copy. Inside a module instantiated 16 times, everything
   is 16 copies.
6. **What happens at reset?** Every register needs a known starting value,
   or it starts as garbage.
7. **Does the simulator model what I think it does?** Zero delay is a
   simplification. `x` is a simulation fiction.

## Pitfalls

**Thinking the order of statements matters.** Between `assign` statements
and between `always` blocks it never does. Inside one `always` block it does
matter for blocking `=`, but only for how the tool derives the logic, not
for any runtime sequence. See `03-always-blocks-and-procedural-code.md`.

**Writing a "variable" that is updated in two places.** In software, fine.
In hardware, two drivers on one wire. The tool will complain about
multiple drivers or, worse, silently pick one.

**Expecting a loop to save hardware.** A `for` loop with 64 iterations
around a multiplier builds 64 multipliers. If you want one multiplier used
64 times, you need a register, a counter, and 64 clock cycles: that is a
state machine, and you must write it explicitly.

**Using `initial` to set up a register in an ASIC design.** Silicon does
not run `initial`. Use a reset. (FPGAs can honour `initial` because their
configuration bitstream loads the flip-flops; do not rely on this if you
ever want the design to become an ASIC.)

**Trusting the simulation to reflect timing.** Zero-delay simulation
proves logical correctness, not timing. Timing is checked by a separate
tool, static timing analysis, after synthesis. A design can simulate
perfectly and fail in silicon because a path is too slow.

**Thinking `x` is a real value.** In the simulator, `x` means "I do not
know". In silicon, the flip-flop holds a 0 or a 1, you just do not know
which. Designs that "work because it was x and the compare failed" will
behave randomly in silicon.

**Believing a signal you do not use still exists.** Synthesis deletes
unused logic. Debug signals you want to see must go to an output.

## Exercises

### Easy

**E1.** For each line, name the hardware component it creates.

```verilog
assign p = a | b;
assign q = a ? b : c;
assign r = a + 1'b1;
always_ff @(posedge clk) s <= p;
```

<details><summary>Answer</summary>

`p`: one OR gate. `q`: a 2-to-1 mux (as many bits wide as b and c).
`r`: an incrementer (an adder with one input constant; the tool simplifies
it to a chain of half adders). `s`: a D flip-flop capturing `p` on each
rising clock edge.
</details>

**E2.** The two files below describe the same circuit or different
circuits?

```verilog
// A
assign y = a & b;
assign z = y | c;
// B
assign z = y | c;
assign y = a & b;
```

<details><summary>Answer</summary>

The same circuit. `assign` order is irrelevant. Both say: y is an AND of
a and b; z is an OR of y and c.
</details>

**E3.** Which of these can be synthesized into an ASIC? `#5`, `assign`,
`$display`, `always_ff`, a `for` loop from 0 to 7, a `while (x != 0)`
loop, a 4-element array of 8-bit `logic`.

<details><summary>Answer</summary>

Synthesizable: `assign`, `always_ff`, the `for` loop (constant bound), the
array (becomes 32 flip-flops or a small memory). Not synthesizable: `#5`
(no delay element), `$display` (no printer), `while (x != 0)` (the tool
cannot know how many iterations to build).
</details>

### Medium

**M1.** A friend writes this and expects `count` to end up as 3 after
"running":

```verilog
always_comb begin
    count = 0;
    count = count + 1;
    count = count + 1;
    count = count + 1;
end
```

Does `count` equal 3? What hardware was built? Is there anything wrong
with it?

<details><summary>Answer</summary>

Yes, `count` is always 3. But no adders are built: the synthesizer
constant-propagates `0 + 1 + 1 + 1` and ties `count` to the constant 3
(the wires for `count` are connected to VDD and ground in the pattern
`...0011`). There is nothing wrong, it is just pointless. It shows that a
sequence of blocking assignments in `always_comb` describes a chain of
logic that is then simplified, not a sequence of runtime steps.
</details>

**M2.** Write a module `max4` that takes four 8-bit unsigned inputs and
outputs the largest. Draw the block diagram of what synthesis builds. How
many comparators and how many muxes?

<details><summary>Answer</summary>

```verilog
module max4 (
    input  logic [7:0] a, b, c, d,
    output logic [7:0] y
);
    logic [7:0] ab, cd;
    assign ab = (a > b) ? a : b;
    assign cd = (c > d) ? c : d;
    assign y  = (ab > cd) ? ab : cd;
endmodule
```

Three comparators and three 8-bit muxes, in a tree two levels deep:

```
  a --+--[>]--+
  b --+       |--[mux]-- ab --+
              |               +--[>]--+
  c --+--[>]--+               |       |--[mux]-- y
  d --+       |--[mux]-- cd --+
```

All three comparators work at the same time on the first level, then the
third works on their results. The delay is two comparator delays plus two
mux delays, not the sum of all six.
</details>

**M3.** Explain, in terms of the picture in section 8, why a design with
a longer chain of gates between two registers must run at a lower clock
frequency.

<details><summary>Answer</summary>

The register at the end of the chain samples its input at every clock
edge. The signal at that input is only correct after every gate in the
chain has propagated the change from the previous edge. If the chain takes
900 ps and the clock period is 800 ps, the register samples a value that
is still changing, which is wrong. So the period must be at least the
longest chain delay (plus the flip-flop's own setup time and clock-to-Q
delay). Longer chain means longer minimum period means lower frequency.
</details>

### Hard

**H1.** You need to compute the dot product of two 64-element vectors of
16-bit numbers. Describe two hardware architectures: one that finishes in
one clock cycle and one that uses a single multiplier. For each, estimate
the number of multipliers and adders, and the number of clock cycles.
Which is "faster"? Which is smaller? Why might the one-cycle version
actually run at a lower clock frequency?

<details><summary>Answer</summary>

Architecture A (fully parallel): 64 multipliers feeding a 63-adder tree
(6 levels deep, since 64 = 2^6). One clock cycle to produce the result,
but the combinational path is one multiplier plus six adders in series,
perhaps 3 to 4 ns in a typical process, so the clock cannot be faster than
about 250 to 300 MHz unless you pipeline it (insert registers between
levels, which then takes 7 cycles of latency but allows a fast clock).

Architecture B (sequential): one multiplier, one adder, one accumulator
register, and a 6-bit counter that indexes the vectors. 64 clock cycles.
Silicon area roughly 1/64th of A for the arithmetic. The combinational
path is one multiplier plus one adder, so the clock can be faster than A.

A is faster in throughput (one result per cycle if pipelined). B is
smaller. The one-cycle version has a lower maximum clock frequency because
its unpipelined path is longer. Real designs pick a point in between (say
8 multipliers and 8 cycles) based on the throughput required and the area
budget. The point of the exercise: in hardware, "how fast" and "how big"
are design decisions you make explicitly by choosing how much to build.
</details>

**H2.** A colleague argues that because Verilog `for` loops unroll, and a
loop of 1000 iterations makes 1000 copies, loops are useless in hardware
design. Give three legitimate uses of `for` loops in synthesizable RTL.

<details><summary>Answer</summary>

1. Bitwise operations across a vector where each iteration is one gate:
   `for (i = 0; i < 32; i++) y[i] = a[i] & en;` builds 32 AND gates, which
   is exactly the hardware you want and is tedious to write by hand.
2. Building regular structures: a priority encoder, a one-hot to binary
   converter, a parity tree, a bit reversal. Each iteration is small.
3. Reset or initialisation of an array of registers in `always_ff`:
   `for (i = 0; i < DEPTH; i++) mem[i] <= '0;` produces one reset
   connection per flip-flop, which is what you want (though for large
   memories you usually omit reset entirely).
The loop is a text-saving device for describing N parallel copies. It is
useless only if you expect it to save hardware, which it never does.
</details>

## Where this shows up in a real chip

On a real design team, the phrase "think in hardware" is heard constantly
in code review. A reviewer looks at a block of RTL and mentally draws the
schematic; if the drawing is unclear, the code is sent back. The synthesis
report is read line by line: the number of flip-flops must match what the
designer expected (if a 32-bit register shows up as 5 flip-flops, 27 bits
were optimised away because something was never read, and that is
usually a bug). Area reports are quoted in gate counts and square
micrometres, and a designer who writes a `for` loop around a divider and
produces a block three times larger than budget will be asked to
redesign it as a multi-cycle state machine. Verification engineers are
taught the opposite lesson in the same breath: the testbench is software,
may use anything, and its job is to catch the places where the designer's
mental schematic and the actual RTL disagree. The division between
synthesizable RTL and non-synthesizable testbench is enforced by tooling:
the RTL directory is compiled with a lint tool that rejects `#`, `initial`
and `$display`, and a file that fails lint cannot be checked in.
