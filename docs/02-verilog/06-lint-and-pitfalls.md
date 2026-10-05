# Lint and pitfalls: the 30 mistakes everyone makes

**What you will learn**
- The thirty most common Verilog mistakes, each with the broken code,
  what goes wrong in simulation, what goes wrong in synthesis (they are
  often different), and the fix.
- How to run Verilator as a lint tool and read its warnings.
- Which warnings to fix, which to waive, and how to waive them properly.

**Prerequisites**
- All of `docs/02-verilog/01-` through `05-`. This document assumes you
  know what the correct forms look like and shows you the wrong ones.
- Verilator installed (`verilator --version` prints a version).

---

## How to read this document

Each mistake has four parts: the broken snippet, **Simulation** (what
you see in Icarus), **Synthesis** (what the tool builds, or refuses to
build), and **Fix**. The gap between the simulation and synthesis
columns is the dangerous part: a mistake that simulates fine and
synthesizes wrong ships in silicon.

The mistakes are grouped: widths and values (1 to 8), procedural blocks
(9 to 16), reset and clocking (17 to 21), structure and connectivity
(22 to 26), and things that are not hardware (27 to 30).

## Widths and values

### 1. Width mismatch in assignment

```verilog
logic [7:0] a, b;
logic [7:0] sum;
assign sum = a + b;          // 9-bit result into 8 bits
```

**Simulation:** the carry is silently dropped. `200 + 100` gives 44.
**Synthesis:** builds an 8-bit adder, drops the carry, no error. Some
tools warn.
**Fix:** decide. Either `logic [8:0] sum` to keep the carry, or
`assign sum = a[7:0] + b[7:0]` with a comment that wrap-around is
intended, or `assign {carry, sum} = a + b`.

### 2. Unsized literal in concatenation and arithmetic

```verilog
assign y = {a, 1};             // 1 is 32 bits wide
assign z = count + 1;          // adder is 32 bits wide
```

**Simulation:** `{a, 1}` is 40 bits if `a` is 8; assigned to a narrower
target, the top bits are cut and `y` may just equal `1`. `count + 1`
works, but comparisons involving it are evaluated at 32 bits (see
`02-language-basics.md` 7.2).
**Synthesis:** for `{a, 1}` an error or a truncation warning. For
`count + 1`, a 32-bit adder that is then trimmed; usually harmless, but
lint flags it.
**Fix:** `{a, 1'b1}` and `count + 1'b1`.

### 3. Integer overflow in a counter or accumulator

```verilog
logic [7:0] total;
always_ff @(posedge clk) total <= total + sample;    // 256 samples of 255 overflow
```

**Simulation:** wraps silently at 256.
**Synthesis:** same. The hardware is exactly what you wrote.
**Fix:** size the accumulator for the worst case:
`$clog2(N_SAMPLES * MAX_SAMPLE + 1)` bits. Or saturate explicitly: `if
(total + sample > MAX) total <= MAX;` with the comparison done at a
wider width.

### 4. Signed and unsigned mixed

```verilog
logic signed [7:0] a = -8'sd1;
logic        [7:0] b = 8'd2;
assign lt = (a < b);           // unsigned compare: 255 < 2 is false
```

**Simulation:** `lt = 0`. Silently wrong for every negative `a`.
**Synthesis:** builds an unsigned comparator. Same wrong answer.
**Fix:** `(a < $signed({1'b0, b}))`. Never mix; cast explicitly.

### 5. Comparing with x

```verilog
if (data == 8'bxxxxxxxx) error = 1;     // "detect uninitialised"
```

**Simulation:** `==` with `x` yields `x`; the `if` is never taken. The
check does nothing. `===` would work in simulation only.
**Synthesis:** `x` in a comparison is "don't care", so the tool may
build `error = 1` always, or never, or delete the logic. Undefined.
**Fix:** there is no `x` in hardware. Remove the check; add a reset.
In a testbench, use `$isunknown(data)` or `===`.

### 6. Using == with z, or relying on z internally

```verilog
assign y = (bus == 1'bz) ? default_val : bus;    // "if nobody drives it"
```

**Simulation:** `bus == 1'bz` is `x`, never true.
**Synthesis:** a wire cannot be compared with "undriven". The tool
ignores the compare or errors.
**Fix:** track the "driven" condition as a real signal (an enable bit)
and mux on that. `z` exists only at pads.

### 7. Case items narrower than the expression, or partial constants

```verilog
logic [3:0] op;
always_comb
    case (op)
        2'b00: y = a;          // 2-bit items compared with a 4-bit op
        2'b01: y = b;
        default: y = c;
    endcase
```

**Simulation:** the items are zero-extended to 4 bits, so `2'b00`
matches only `4'b0000`; `op = 4'b0100` falls to default. Probably not
what you meant.
**Synthesis:** same, with a width warning.
**Fix:** write every item at the full width, `4'b0000`, or use `casez`
with `4'b??00` if the top bits really are don't-care.

### 8. Reading an array element out of range

```verilog
logic [7:0] mem [16];
logic [4:0] addr;                // can reach 31
assign y = mem[addr];
```

**Simulation:** an out-of-range read returns `x`; an out-of-range write
is ignored.
**Synthesis:** the mux is built from the low 4 bits; `addr = 20` reads
`mem[4]`. Silicon and simulation disagree.
**Fix:** make `addr` `[$clog2(DEPTH)-1:0]`, or guard: `assign y = (addr <
16) ? mem[addr[3:0]] : '0;`.

## Procedural blocks

### 9. Missing default in case

```verilog
always_comb
    case (sel)
        2'b00: y = a;
        2'b01: y = b;
        2'b10: y = c;
    endcase                      // 2'b11: y holds
```

**Simulation:** `y` keeps its previous value for `sel = 3`. Looks like
memory.
**Synthesis:** a latch. Warning "latch inferred for y".
**Fix:** `default: y = '0;` or a default assignment before the `case`.

### 10. Latch from incomplete if

```verilog
always_comb
    if (en) y = d;
```

**Simulation:** `y` holds when `en` is 0.
**Synthesis:** a latch.
**Fix:** `else y = '0;` or `y = '0;` before the `if`. If you truly want a
latch, write `always_latch` and be prepared to justify it.

### 11. Blocking in sequential logic

```verilog
always_ff @(posedge clk) begin
    a = d;
    b = a;                       // b gets the NEW a
end
```

**Simulation:** `b` equals `d` one cycle after `d`, not two.
**Synthesis:** one flop, not two. The chain is collapsed.
**Fix:** `<=` in `always_ff`, always.

### 12. Nonblocking in combinational logic

```verilog
always_comb begin
    t <= a & b;
    y <= t | c;                  // reads the OLD t
end
```

**Simulation:** `y` lags `t` by a delta cycle; the block re-triggers
when `t` updates, so it usually settles, but glitchy and slow. In some
patterns it never settles (infinite delta loop).
**Synthesis:** usually the intended gates, because synthesis ignores
timing. Lint error in Verilator (`COMBDLY`).
**Fix:** `=` in `always_comb`, always.

### 13. Same signal written in two always blocks

```verilog
always_ff @(posedge clk) if (rst) q <= 0;
always_ff @(posedge clk) if (en)  q <= d;
```

**Simulation:** both blocks run; when both conditions are true, the
last one scheduled wins, which is undefined. Different simulators
differ.
**Synthesis:** "multiple drivers for q". Error.
**Fix:** one block per signal, with the priority spelled out:
`if (rst) q <= 0; else if (en) q <= d;`.

### 14. Multiple continuous drivers

```verilog
assign y = a;
assign y = b;
```

**Simulation:** `y` is `x` whenever `a != b` (net resolution of two
strong drivers). If `y` is `logic`, a compile error.
**Synthesis:** error, or in the worst case two gates shorted together.
**Fix:** one driver. If you wanted a mux, write a mux.

### 15. Hand-written sensitivity list missing a signal

```verilog
always @(a or b)
    y = a & b & c;               // c is not in the list
```

**Simulation:** `y` does not update when only `c` changes. Stale
outputs.
**Synthesis:** ignores the list and builds `a & b & c`. Silicon is
correct, simulation is wrong: your testbench passes or fails for the
wrong reasons.
**Fix:** `always_comb`. Never write a list for combinational logic.

### 16. Non-constant loop bound

```verilog
always_comb begin
    count = 0;
    for (int i = 0; i < n; i++)     // n is a signal
        count = count + x[i];
end
```

**Simulation:** works; the loop runs `n` times.
**Synthesis:** error, "loop bound not constant". The tool cannot know
how many adders to build.
**Fix:** loop to the maximum (`i < N_MAX`) and mask inside:
`if (i < n) count = count + x[i];`. This builds N_MAX adders with
enables, which is the hardware you actually need.

## Reset and clocking

### 17. Missing reset

```verilog
always_ff @(posedge clk)
    state <= next_state;         // no reset anywhere
```

**Simulation:** `state` is `x` forever; `case (state)` goes to default
forever; everything downstream is `x`. Or, if `next_state` happens to
not depend on `state`, it looks fine.
**Synthesis:** a flop with a random power-up value. In silicon, the
state machine starts in a random state, possibly an illegal one.
**Fix:** reset every control register. `if (!rst_n) state <= ST_IDLE;`.

### 18. initial as a reset in ASIC RTL

```verilog
logic [7:0] count = 8'd0;        // or: initial count = 0;
always_ff @(posedge clk) count <= count + 1'b1;
```

**Simulation:** works perfectly.
**Synthesis:** ASIC tools ignore the initialiser (warning), and `count`
powers up random. FPGA tools honour it. So the design works on the FPGA
prototype and fails in the ASIC.
**Fix:** a real reset. Keep `initial` out of RTL.

### 19. Asynchronous reset released without a synchroniser

```verilog
// rst_n_pin comes straight from a package pin into every always_ff
always_ff @(posedge clk or negedge rst_n_pin) ...
```

**Simulation:** works; the testbench releases reset at a tidy time.
**Synthesis:** the netlist is fine; the **timing tool** flags recovery/
removal violations on the reset pin, or worse, does not check them
because the pin was never declared as a reset. In silicon, flops leave
reset on different cycles.
**Fix:** a reset synchroniser (`04-design-patterns.md` 6.2). Every
`rst_n` comes from one.

### 20. Wrong or mixed edges in the sensitivity list

```verilog
always_ff @(posedge clk or posedge rst_n)     // active-low reset, but posedge
    if (!rst_n) q <= 0; else q <= d;

always_ff @(posedge clk or negedge clk)       // both edges
    q <= d;
```

**Simulation:** the first resets only when `rst_n` rises, and then
immediately leaves reset because `!rst_n` is false; effectively no
async reset, but the synchronous `if (!rst_n)` still works, so it looks
fine. The second toggles `q` twice per cycle.
**Synthesis:** the first builds a flop whose async reset pin is
connected to an inverted `rst_n` with the wrong polarity, or errors.
The second is "double data rate" which no ordinary flop supports;
error.
**Fix:** edge polarity must match the test: `negedge rst_n` with `if
(!rst_n)`, `posedge rst` with `if (rst)`. One clock edge only.

### 21. Gated clock

```verilog
assign clk_en = clk & enable;
always_ff @(posedge clk_en) q <= d;
```

**Simulation:** works, unless `enable` changes while `clk` is high, in
which case you may or may not see an extra edge depending on delays.
**Synthesis:** an AND gate in the clock path. Glitches, skew, and a
clock the timing tool does not know about.
**Fix:** `always_ff @(posedge clk) if (enable) q <= d;`.

### 22. Delays in RTL

```verilog
assign #2 y = a & b;
always_ff @(posedge clk) q <= #1 d;
```

**Simulation:** works, and the `#1` on the flop even hides races.
**Synthesis:** delays are ignored (with a warning). The design that
depended on them to avoid races now has races. Also, a testbench tuned
to the delays fails against the gate-level netlist.
**Fix:** no `#` in RTL. Fix races with correct nonblocking usage and a
disciplined testbench.

## Structure and connectivity

### 23. Unconnected or floating ports

```verilog
sub u_sub (.clk(clk), .a(a));    // .b left out, .y left out
```

**Simulation:** input `b` is `z`, becomes `x` in the first gate; output
`y` is discarded. Any logic reading `b` shows `x`.
**Synthesis:** unconnected input is tied to `x`, which the optimiser
treats as "don't care" and may tie either way. Unconnected outputs are
deleted along with the logic that drove them (which can delete more
than you expect if that logic was shared).
**Fix:** connect every port. Tie unused inputs to constants:
`.b(1'b0)`. Mark unused outputs explicitly: `.y()` with a comment.
Verilator flags both (`PINMISSING`, `PINCONNECTEMPTY`).

### 24. Port width mismatch

```verilog
sub u_sub (.data(wide_bus));     // sub.data is [7:0], wide_bus is [15:0]
```

**Simulation:** the low 8 bits connect; the top 8 are ignored (or, for
an output, zero-padded). No error.
**Synthesis:** same, usually with a warning that is lost in a thousand
other warnings.
**Fix:** connect exactly the bits: `.data(wide_bus[7:0])`. Lint with
`-Wall` and treat `WIDTH` as an error.

### 25. Combinational loop

```verilog
assign a = b & c;
assign b = a | d;                // a depends on b depends on a
```

**Simulation:** if the loop is logically stable it settles; if not, an
infinite delta loop and the simulator hangs at one time step.
**Synthesis:** a ring of gates with no register. Timing analysis cannot
handle it (no start and end point); the tool reports "combinational
loop" and may break it arbitrarily. In silicon it oscillates or holds
state unpredictably.
**Fix:** every loop in a design goes through a register. Usually the
loop is accidental: two `always_comb` blocks that each use the other's
output. Draw the block diagram and find the cycle.

### 26. Huge muxes from variable array indexing

```verilog
logic [31:0] table [1024];
assign y = table[idx];           // combinational read of a 1024-entry array
assign z = big_word[idx2 * 8 +: 8];   // 8 bits out of 2048
```

**Simulation:** instant.
**Synthesis:** a 1024:1 mux of 32 bits, roughly 32,000 mux2 cells, 10
levels deep. Not what you wanted from a "table lookup". The second is a
256:1 mux of 8 bits, also large.
**Fix:** register the read so that the tool can infer a RAM
(`rdata <= table[idx];`), or restructure so the index is smaller, or
accept the mux if it is genuinely small (up to 16:1 or 32:1 is normal).

## Things that are not hardware

### 27. Division and modulo

```verilog
assign q = a / b;                // b is a signal
assign r = a % 10;
```

**Simulation:** instant, exact.
**Synthesis:** `a / b` builds a combinational divider: for 32 bits,
thousands of gates and a delay longer than any reasonable clock period.
`a % 10` is a divider too (by a non-power-of-two constant, the tool can
use multiply-by-reciprocal tricks, still big). Both synthesize, which
is the problem: no error, just a monstrous netlist.
**Fix:** divide by powers of two only (`>>`), or write a multi-cycle
sequential divider, or restructure the algorithm. For `% 10`, use a
counter that wraps at 10 rather than computing the modulo.

### 28. Floating point

```verilog
real gain = 0.75;
assign y = a * gain;
```

**Simulation:** works, with double precision.
**Synthesis:** `real` is not synthesizable. Error.
**Fix:** fixed point. Represent 0.75 as `8'd192` in a Q0.8 format
(192/256 = 0.75), multiply as integers, shift the result right by 8. If
you need genuine floating point, you instantiate an IEEE-754 unit,
which is a large block in its own right.

### 29. Strings

```verilog
string state_name;
always_comb state_name = (state == ST_IDLE) ? "IDLE" : "BUSY";
```

**Simulation:** fine, and useful for waveform readability.
**Synthesis:** `string` is not synthesizable. A string literal assigned
to a wide `logic` is technically synthesizable (it is just a vector of
ASCII codes) but is almost never what you want.
**Fix:** keep string debug in the testbench, or guard it with
`` `ifndef SYNTHESIS `` ... `` `endif ``, which every synthesis tool
defines. For readable state names in waveforms, use an `enum` type for
the state register; GTKWave and Verilator show enum names.

### 30. Declaration initialiser mistaken for a continuous assignment

```verilog
logic full = (wr_ptr == rd_ptr);    // looks like an assign; is not
```

**Simulation:** evaluated **once**, at time 0. `full` is stuck at its
initial value forever. (`wire full = ...;` would be continuous. `logic`
is a variable, so `=` in a declaration is an initialiser.)
**Synthesis:** ASIC: ignored, `full` is undriven. FPGA: a constant.
**Fix:** `logic full; assign full = (wr_ptr == rd_ptr);`.

## Running Verilator as a lint tool

Verilator's lint mode parses and elaborates your RTL with the same
front end it uses for simulation, and reports everything suspicious. It
is free, fast (a second for a small design) and catches most of the
thirty items above.

### The command

    verilator --lint-only -Wall --top-module counter counter.v

- `--lint-only`: do not generate C++, just check.
- `-Wall`: enable every warning, including style warnings. Without it,
  only the serious ones show.
- `--top-module`: which module is the root. Without it Verilator picks
  the one that is not instantiated, and complains if there are several.
- List every RTL file. Do not include the testbench (it would report
  every `#` and `$display` as an issue). Use `-I<dir>` for include
  paths and `-y <dir>` for library directories.

A clean run prints nothing and exits 0. Any warning exits non-zero,
which makes `make lint` fail, which is what you want in a script.

### Reading a warning

```
%Warning-WIDTH: counter.v:18:31: Operator ADD expects 32 bits on the RHS, but RHS's CONST '1' generates 32 bits.
                                : ... In instance counter
   18 |             else           count <= count + 1;
      |                               ^
                ... For warning description see https://verilator.org/warn/WIDTH?v=5.020
%Error: Exiting due to 1 warning(s)
```

Reading it: the category is `WIDTH`; the file, line and column are
`counter.v:18:31`; the caret shows the operator; the text says the
32-bit literal is being added to an 8-bit signal. The URL gives the full
explanation. Fix: `count + 1'b1`.

### The warnings you will see most

| Warning | Meaning | Usual fix |
|---|---|---|
| `WIDTH` | Operand or assignment widths differ. | Size literals; match widths explicitly; part-select. Do not waive globally. |
| `UNUSED` | A signal or a port bit is never read. | Delete it, or connect it. If intentional, `/* verilator lint_off UNUSED */` around it. |
| `UNDRIVEN` | A signal is read but nothing drives it. | Missing `assign` or connection. Real bug. |
| `LATCH` | Latch inferred in a combinational block. | Add default / else. |
| `CASEINCOMPLETE` | `case` does not cover every value and has no default. | Add `default`. |
| `CASEOVERLAP` | Two `case` items match the same value. | Fix the items; you probably meant `casez` priority. |
| `BLKSEQ` | Blocking assignment in a sequential block. | Use `<=`. |
| `COMBDLY` | Nonblocking assignment in a combinational block. | Use `=`. |
| `MULTIDRIVEN` | Signal driven from more than one block. | One driver. |
| `IMPLICIT` | A net used without being declared (Verilog creates a 1-bit wire silently). | Declare it. Also add `` `default_nettype none `` at the top of every file to make this an error. |
| `PINMISSING` | Instantiation omits a port. | Connect it. |
| `PINCONNECTEMPTY` | Port connected as `.y()`. | Fine if intentional; waive on that line. |
| `UNOPTFLAT` | Combinational loop (Verilator cannot order the logic). | Find the loop. |
| `ALWCOMBORDER` | A signal is read in `always_comb` before it is assigned in the same block. | Reorder statements, or assign a default first. |
| `SYNCASYNCNET` | A reset is used both synchronously and asynchronously. | Pick one. |
| `DECLFILENAME` | Module name does not match file name. | Rename one of them. |
| `UNSIGNED` / `CMPCONST` | A comparison is always true or false (e.g. an unsigned value `< 0`). | Fix the logic. |
| `BLKANDNBLK` | A signal is assigned with both `=` and `<=`. | One style per signal. |

### Waiving a warning

Sometimes a warning is wrong for your situation: an unused parameter
kept for interface compatibility, an intentionally unconnected output.
Waive it in the narrowest possible scope, with a comment saying why:

```verilog
/* verilator lint_off UNUSED */
logic [7:0] reserved;            // kept for register map compatibility, never read
/* verilator lint_on UNUSED */
```

Never use `-Wno-WIDTH` or `-Wno-fatal` on the command line to make the
build pass. That silences every instance, including the ones that are
bugs. The rule in most teams: a lint waiver needs a reviewer's sign-off,
and the number of waivers in a block is tracked.

### A lint-clean checklist

Before you call a module done:

1. `verilator --lint-only -Wall` prints nothing.
2. `` `default_nettype none `` is at the top of the file and
   `` `default_nettype wire `` at the bottom (so that other files are
   not affected).
3. Every `always_comb` output has a default.
4. Every `always_ff` has a reset (or a written justification for not
   having one).
5. Every port of every instance is connected by name.
6. Every literal in an expression is sized.
7. No `casex`, no `#`, no `initial`, no `/` by a signal, no `real`.

## Pitfalls (of linting itself)

**Linting the testbench.** Hundreds of irrelevant complaints. Lint RTL
only.

**Waiving globally.** `-Wno-WIDTH` hides the real width bugs among the
noise.

**Treating lint-clean as verified.** Lint finds structural mistakes,
not logical ones. A lint-clean adder that subtracts is still wrong.
Lint is the first gate, not the last.

**Ignoring warnings because the simulation passes.** Items 15, 18, 19,
21 and 22 in this document all simulate correctly. The warning is the
only thing standing between you and a silicon bug.

**Running an old Verilator.** Versions before 4.0 lack many checks and
some SystemVerilog support. Use 5.x if you can.

## Exercises

### Easy

**E1.** Identify the mistake number(s) in each snippet.

```verilog
// (a)
always @(posedge clk) if (rst) q = 0; else q = d;
// (b)
always_comb case (s) 1'b0: y = a; endcase
// (c)
logic [3:0] n; assign n = 4'd9 + 4'd9;
```

<details><summary>Answer</summary>

(a) 11 (blocking in sequential). Also, with `rst` tested synchronously
there is no async reset, which may be intended. (b) 9 (missing
default; `s = 1` latches `y`). (c) 1 (18 does not fit in 4 bits; the
result is 2).
</details>

**E2.** Run Verilator lint on `lessons/01-gates/gates.v`. Does it pass?
Add `` `default_nettype none `` at the top and run again. What changes,
and why is it still clean?

<details><summary>Answer</summary>

It passes: the module uses implicit `wire` ports which are declared in
the port list, and every signal is driven and read. With
`default_nettype none` it still passes because there are no undeclared
nets; the directive only affects identifiers that were never declared.
If you now introduce a typo (`assign y_nad = a & b;`), the plain run
silently creates a 1-bit wire `y_nad` and warns `UNUSED`/`IMPLICIT`;
with `default_nettype none` it is a hard error.
</details>

**E3.** Which of the thirty mistakes cause simulation and synthesis to
**disagree** (simulation looks right, silicon is wrong, or the
reverse)? List the numbers.

<details><summary>Answer</summary>

5, 6, 8, 15, 18, 19, 21, 22, 23, 30, and arguably 12 and 20. These are
the most dangerous category because the testbench cannot catch them.
</details>

### Medium

**M1.** This module has at least five of the thirty mistakes. Find
them and rewrite it clean.

```verilog
module bad (input clk, input rst, input [7:0] a, b, input sel, output [7:0] y);
    reg [7:0] y;
    reg [7:0] t;
    initial t = 0;
    always @(a or sel) begin
        if (sel) t = a;
    end
    always @(posedge clk) begin
        if (rst) y = 0;
        y = t + b;
    end
    always @(posedge clk) if (sel) y <= a;
endmodule
```

<details><summary>Answer</summary>

Mistakes: `initial t = 0` (18); the sensitivity list omits `b` (not
used there, but `t` is a latch, 10); missing else on `if (sel)` (10);
blocking in sequential (11); `y` written in two always blocks (13);
`if (rst) y = 0;` immediately overwritten by `y = t + b` so the reset
does nothing (a logic error, effectively 17); `t + b` is 9 bits into 8
(1).

Clean version:

```verilog
module good (
    input  logic       clk,
    input  logic       rst,
    input  logic [7:0] a, b,
    input  logic       sel,
    output logic [7:0] y
);
    logic [7:0] t;
    always_comb begin
        t = '0;
        if (sel) t = a;
    end
    always_ff @(posedge clk) begin
        if (rst)      y <= '0;
        else if (sel) y <= a;
        else          y <= t + b;      // 8-bit result, wrap intended
    end
endmodule
```

The intended priority between "sel loads a" and "add t and b" was
ambiguous in the original; the clean version chooses one and makes it
explicit.
</details>

**M2.** Verilator reports `UNOPTFLAT` on a design with two
`always_comb` blocks. One computes `grant = req & ~busy;` and the other
computes `busy = |grant_q | grant;`. Explain the loop and fix it.

<details><summary>Answer</summary>

`grant` depends on `busy`, and `busy` depends on `grant`, with no
register in between: a combinational loop. Whether it is logically
stable (it is, for these functions) does not matter; timing analysis
cannot handle it and Verilator cannot order the evaluation. Fix by
deciding what `busy` should mean: probably "a grant was issued in a
previous cycle", which is `busy = |grant_q` (registered only), so
`grant` this cycle does not feed back into itself. If the design really
needs "busy including this cycle", then that signal is a different
signal used only downstream, not fed back into `grant`.
</details>

**M3.** Explain why `-Wno-fatal` is worse than `-Wno-WIDTH`, and why
both are worse than a per-line waiver.

<details><summary>Answer</summary>

`-Wno-fatal` downgrades every warning to non-fatal: the build passes
no matter what, and warnings scroll by unread. `-Wno-WIDTH` disables
one category everywhere, which hides real width bugs in the same
category. A per-line waiver hides one instance, documented with a
reason, so that any new warning of the same kind anywhere else still
fails the build. The goal is that a passing lint means "every warning
was looked at by a human".
</details>

### Hard

**H1.** Item 8 says out-of-range reads return `x` in simulation but
read the low bits in synthesis. Write a small module and testbench that
demonstrates the simulation half (an `x` appears), and explain how you
would demonstrate the synthesis half without a synthesis tool.

<details><summary>Answer</summary>

```verilog
module oob (input logic [4:0] addr, output logic [7:0] y);
    logic [7:0] mem [16];
    initial for (int i = 0; i < 16; i++) mem[i] = i[7:0];   // testbench-style init, sim only
    assign y = mem[addr];
endmodule

`timescale 1ns/1ps
module oob_tb;
    logic [4:0] addr; logic [7:0] y;
    oob dut (.addr(addr), .y(y));
    initial begin
        addr = 5'd4;  #1 $display("addr=%0d y=%h", addr, y);   // 04
        addr = 5'd20; #1 $display("addr=%0d y=%h", addr, y);   // xx
        $finish;
    end
endmodule
```

To see the synthesis behaviour without a synthesis tool, run Verilator
(which is 2-state and models hardware-like behaviour): with
`--x-assign 0` or by default, Verilator's out-of-range read returns 0
or the low-bits element depending on version, and in any case not `x`.
The disagreement between the two simulators is itself the
demonstration. The real lesson is to make `addr` 4 bits wide so the
question cannot arise.
</details>

**H2.** A team's lint policy says `WIDTH` warnings are fatal. A
colleague writes `count <= count + 1'b1;` for a 16-bit counter and gets
no warning, but `count <= count + 2'd1;` gives one. Then they write
`sum <= a + b;` where all three are 16 bits and get no warning even
though the true result is 17 bits. Explain the tool's reasoning in each
case, and why lint cannot catch the third case.

<details><summary>Answer</summary>

`count + 1'b1`: the 1-bit literal is narrower than `count`; extending a
narrower operand to the wider width is always safe (no information
lost), so no warning. `count + 2'd1`: also narrower, but some Verilator
versions warn that a 2-bit constant could have been 1 bit, which is a
style nit (`WIDTHEXPAND`/`WIDTHTRUNC` sub-categories in Verilator 5).
`sum <= a + b`: all operands and the target are 16 bits, so the
expression width is 16 and the tool sees a consistent 16-bit add; the
carry is discarded, but that is a **semantic** decision (wrap-around
arithmetic is often intended, as in a counter). Lint checks declared
widths against each other, not the mathematical range of the result.
Only a designer, an assertion (`assert (a + b < 2**16)`) or formal
analysis can decide whether dropping the carry is a bug.
</details>

## Where this shows up in a real chip

Lint is the first sign-off gate in every ASIC flow. The commercial
tools (Synopsys SpyGlass, Cadence JasperLint, Real Intent Ascent) run
a rule set of several hundred checks derived from exactly the mistakes
in this document, plus company-specific rules, and the result is a
report reviewed at every milestone. A block cannot enter synthesis with
open lint violations. The reason is economic: a width bug found by
lint costs a minute; the same bug found in simulation costs a day (find
it in the waveform, fix, re-run the regression); found in the
gate-level netlist it costs a week; found in silicon it costs a
re-spin, several million dollars and three months of schedule. The
thirty items here are also, almost verbatim, the content of a typical
RTL design interview's "what is wrong with this code" section, because
they separate people who have debugged real hardware from people who
have read about it. Verilator lint is used directly in many open source
and some commercial flows (the OpenTitan project runs it on every pull
request), and its warning categories map closely onto the commercial
tools' rule names.
