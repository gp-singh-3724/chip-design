# Project 02: Adders, multiplexers, and a small ALU

**What you will learn**
- How to describe multi-bit signals, buses, and arithmetic in Verilog.
- How a half adder, full adder, and ripple-carry adder are built from gates.
- How a multiplexer (mux) selects between signals, and why every CPU is full of them.
- How to assemble an 8-bit Arithmetic Logic Unit (ALU) and test it exhaustively.
- Why ripple-carry adders are slow and how carry-lookahead fixes it.

**Prerequisites**
- Lesson 01 (gates, `assign`, a simple testbench) in `../../lessons/01-gates/`.
- Binary addition from `../01-foundations/01-number-systems.md`.
- Boolean algebra from `../01-foundations/03-boolean-algebra.md`.
- Combinational building blocks from `../01-foundations/04-combinational-building-blocks.md`.
- Always blocks and `case` from `../02-verilog/03-always-blocks-and-procedural-code.md`.

## 1. Goal

Build, in `../../lessons/02-adders/`, a set of combinational modules that a
processor needs every single cycle: adders of increasing width, multiplexers,
and an 8-bit ALU that can add, subtract, AND, OR, XOR, and compare. Prove each
one correct with a testbench that checks every output automatically rather
than by eye.

By the end you will have a directory a recruiter can open and immediately see
that you understand arithmetic hardware and know how to verify it.

## 2. Background

Lesson 01 used one-bit signals. Real hardware moves bytes and words, so the
first new idea is the **bus**: a group of wires treated as one value, written
`wire [7:0] x;` in Verilog. `x[7]` is the most significant bit (MSB) and
`x[0]` the least significant bit (LSB).

The second idea is that addition is just gates. Adding two one-bit numbers
gives a sum bit and a carry bit; adding three bits (two inputs plus a carry
in) is a full adder; chaining full adders gives a multi-bit adder. Section 9
of `../../lessons/00-theory/README.md` introduced this; the full derivation
is in `../01-foundations/04-combinational-building-blocks.md`.

The third idea is selection. A multiplexer copies one of several inputs to
its output based on a select signal. A CPU decides "does the ALU get the
register value or the immediate?" with a mux. "Does the result come from the
ALU or from memory?" Another mux.

Why an ALU? Because it is the first module where all these pieces meet and
where an `always @(*)` block with a `case` statement earns its keep.

## 3. Specification

### 3.1 Half adder

Module `half_adder`.

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| a    | in  | 1     | first bit |
| b    | in  | 1     | second bit |
| sum  | out | 1     | a XOR b |
| cout | out | 1     | a AND b |

```
    a b | sum cout
    ----+---------
    0 0 |  0   0
    0 1 |  1   0
    1 0 |  1   0
    1 1 |  0   1
```

### 3.2 Full adder

Module `full_adder`.

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| a    | in  | 1     | first bit |
| b    | in  | 1     | second bit |
| cin  | in  | 1     | carry in from the lower bit |
| sum  | out | 1     | a XOR b XOR cin |
| cout | out | 1     | (a AND b) OR (cin AND (a XOR b)) |

Worked derivation of `cout`: the carry out is 1 when at least two of the
three inputs are 1. Write the sum-of-products from the truth table rows with
two or more ones: `ab'cin + a'b cin + ab cin' + ab cin`. Group the last two
terms: `ab(cin' + cin) = ab`. Group the first two: `cin(ab' + a'b) = cin(a^b)`.
So `cout = ab + cin(a^b)`. That is exactly the expression above, and it uses
one fewer gate than the raw table.

Gate-level structure (two half adders and an OR):

```
   a ----+----[XOR]---- p ----[XOR]---- sum
   b ----+     |               |
         |     |        cin ---+-------+
         |     |                       |
         +--[AND]-- g                [AND]-- (p & cin)
                     |                 |
                     +------[OR]-------+---- cout
```

### 3.3 Ripple-carry adder

Module `ripple_adder` with a parameter `WIDTH` (default 8).

| Port | Dir | Width   | Meaning |
|------|-----|---------|---------|
| a    | in  | WIDTH   | operand |
| b    | in  | WIDTH   | operand |
| cin  | in  | 1       | carry in |
| sum  | out | WIDTH   | a + b + cin, low WIDTH bits |
| cout | out | 1       | carry out of the top bit |

Behaviour: `{cout, sum} = a + b + cin` treated as unsigned. The carry ripples
from bit 0 to bit WIDTH-1.

```
   cin --> FA0 --> FA1 --> FA2 --> ... --> FA7 --> cout
            ^      ^       ^               ^
          a0,b0  a1,b1   a2,b2           a7,b7
            |      |       |               |
           s0     s1      s2              s7
```

### 3.4 Multiplexers

Module `mux2` with parameter `WIDTH` (default 8): output `y = sel ? b : a`.

Module `mux4` with parameter `WIDTH` (default 8):

| sel | y  |
|-----|----|
| 00  | d0 |
| 01  | d1 |
| 10  | d2 |
| 11  | d3 |

### 3.5 ALU

Module `alu`, 8 bits wide.

| Port   | Dir | Width | Meaning |
|--------|-----|-------|---------|
| a      | in  | 8     | operand A |
| b      | in  | 8     | operand B |
| op     | in  | 3     | operation select |
| y      | out | 8     | result |
| zero   | out | 1     | 1 when y == 0 |
| cout   | out | 1     | carry out for add, borrow-not for sub, else 0 |

| op  | name | y |
|-----|------|---|
| 000 | ADD  | a + b |
| 001 | SUB  | a - b |
| 010 | AND  | a & b |
| 011 | OR   | a \| b |
| 100 | XOR  | a ^ b |
| 101 | SLT  | (a < b) as signed, result is 8'd1 or 8'd0 |
| 110 | SLTU | (a < b) as unsigned |
| 111 | reserved | 0 |

Timing: all combinational. In simulation the output settles a delta cycle
after the inputs change. On real silicon the propagation delay through an
8-bit ripple adder is about eight full-adder delays.

```
   a    ====< 0x05 >====< 0xFF >====
   b    ====< 0x03 >====< 0x01 >====
   op   ====<  ADD >====<  ADD >====
   y    ====< 0x08 >====< 0x00 >====
   cout ____________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾
   zero ____________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾
```

## 4. Step-by-step build plan

### Step 1: half adder and full adder

```verilog
module half_adder (
    input  a,
    input  b,
    output sum,
    output cout
);
    assign sum  = a ^ b;
    assign cout = a & b;
endmodule

module full_adder (
    input  a,
    input  b,
    input  cin,
    output sum,
    output cout
);
    wire p, g, c2;
    half_adder ha0 (.a(a), .b(b),   .sum(p),   .cout(g));
    half_adder ha1 (.a(p), .b(cin), .sum(sum), .cout(c2));
    assign cout = g | c2;
endmodule
```

Build the full adder structurally, from two half adders, so you practise
instantiating modules and wiring them together. This is how every large chip
is built: small modules inside larger ones.

### Step 2: ripple-carry adder with `generate`

```verilog
module ripple_adder #(
    parameter WIDTH = 8
) (
    input  [WIDTH-1:0] a,
    input  [WIDTH-1:0] b,
    input              cin,
    output [WIDTH-1:0] sum,
    output             cout
);
    wire [WIDTH:0] c;
    assign c[0] = cin;

    genvar i;
    generate
        for (i = 0; i < WIDTH; i = i + 1) begin : bit
            full_adder fa (
                .a(a[i]), .b(b[i]), .cin(c[i]),
                .sum(sum[i]), .cout(c[i+1])
            );
        end
    endgenerate

    assign cout = c[WIDTH];
endmodule
```

The `c` wire is one bit wider than the data: `c[0]` is the carry in and
`c[WIDTH]` is the carry out. The `generate` loop stamps out one full adder
per bit. Try `WIDTH = 4` and `WIDTH = 32` in the testbench to confirm the
parameter works.

### Step 3: muxes

```verilog
module mux2 #(parameter WIDTH = 8) (
    input  [WIDTH-1:0] a,
    input  [WIDTH-1:0] b,
    input              sel,
    output [WIDTH-1:0] y
);
    assign y = sel ? b : a;
endmodule

module mux4 #(parameter WIDTH = 8) (
    input  [WIDTH-1:0] d0, d1, d2, d3,
    input  [1:0]       sel,
    output reg [WIDTH-1:0] y
);
    always @(*) begin
        case (sel)
            2'b00: y = d0;
            2'b01: y = d1;
            2'b10: y = d2;
            2'b11: y = d3;
            default: y = {WIDTH{1'bx}};
        endcase
    end
endmodule
```

Two styles on purpose. The ternary operator is perfect for two-way choice.
The `case` inside `always @(*)` scales to many inputs and is the pattern the
ALU will use. Note the `default`: even though all four cases are covered, a
default protects you if `sel` is ever X in simulation and makes lint tools
happy.

### Step 4: the ALU

```verilog
module alu (
    input      [7:0] a,
    input      [7:0] b,
    input      [2:0] op,
    output reg [7:0] y,
    output           zero,
    output reg       cout
);
    wire [8:0] add_full = {1'b0, a} + {1'b0, b};
    wire [8:0] sub_full = {1'b0, a} - {1'b0, b};

    always @(*) begin
        cout = 1'b0;
        case (op)
            3'b000: begin y = add_full[7:0]; cout = add_full[8]; end
            3'b001: begin y = sub_full[7:0]; cout = ~sub_full[8]; end
            3'b010: y = a & b;
            3'b011: y = a | b;
            3'b100: y = a ^ b;
            3'b101: y = {7'b0, ($signed(a) < $signed(b))};
            3'b110: y = {7'b0, (a < b)};
            default: y = 8'd0;
        endcase
    end

    assign zero = (y == 8'd0);
endmodule
```

Points to notice:
- `{1'b0, a} + {1'b0, b}` widens both operands to 9 bits so the carry lands
  in bit 8. Without the widening, Verilog would compute an 8-bit sum and
  throw the carry away.
- For subtraction, bit 8 of `a - b` is 1 when a borrow happened (a < b).
  We invert it so `cout` follows the RISC-V convention where "no borrow"
  reads as carry set.
- `$signed()` is how you ask Verilog to compare as two's complement. Without
  it, `8'hFF < 8'h01` is false (255 < 1); with it, it is true (-1 < 1).
- `cout = 1'b0` at the top of the block is a default assignment. Every
  output of a combinational always block must be assigned on every path or
  the synthesiser infers a latch. See `../02-verilog/06-lint-and-pitfalls.md`.

### Step 5: Makefile

Copy `../../lessons/01-gates/Makefile` and change `SRC`. Use
`iverilog -g2012 -Wall` so that `$signed` and `always @(*)` are handled and
width warnings are printed. The full flag reference is in
`../06-tools/02-tool-reference.md`.

## 5. Testbench plan

Every test in this project is **self-checking**: the testbench computes the
expected value in plain Verilog behavioural code and compares, counting
failures. Printing a table and reading it by eye was fine for four rows in
Lesson 01. It does not scale to 65536 rows.

Reference pattern:

```verilog
`timescale 1ns/1ps
module alu_tb;
    reg  [7:0] a, b;
    reg  [2:0] op;
    wire [7:0] y;
    wire       zero, cout;
    integer errors = 0;
    integer i, j;

    alu dut (.a(a), .b(b), .op(op), .y(y), .zero(zero), .cout(cout));

    task check(input [7:0] exp_y, input exp_cout);
        begin
            #1;
            if (y !== exp_y || cout !== exp_cout) begin
                errors = errors + 1;
                $display("FAIL op=%b a=%h b=%h got y=%h cout=%b exp y=%h cout=%b",
                         op, a, b, y, cout, exp_y, exp_cout);
            end
        end
    endtask

    initial begin
        $dumpfile("alu.vcd");
        $dumpvars(0, alu_tb);

        // T1: exhaustive ADD
        op = 3'b000;
        for (i = 0; i < 256; i = i + 1)
            for (j = 0; j < 256; j = j + 1) begin
                a = i; b = j;
                check((i + j) & 8'hFF, ((i + j) >> 8) & 1);
            end

        // T2: exhaustive SUB
        op = 3'b001;
        for (i = 0; i < 256; i = i + 1)
            for (j = 0; j < 256; j = j + 1) begin
                a = i; b = j;
                check((i - j) & 8'hFF, (i >= j));
            end

        // T3: SLT signed corner cases
        op = 3'b101;
        a = 8'h80; b = 8'h7F; check(8'd1, 0);  // -128 < 127
        a = 8'h7F; b = 8'h80; check(8'd0, 0);
        a = 8'hFF; b = 8'h00; check(8'd1, 0);  // -1 < 0
        a = 8'h00; b = 8'h00; check(8'd0, 0);

        if (errors == 0) $display("PASS: all tests");
        else             $display("FAIL: %0d errors", errors);
        $finish;
    end
endmodule
```

Note `!==` rather than `!=`. The four-state inequality treats X and Z as
distinct values, so an output stuck at X is caught. With `!=`, a comparison
involving X evaluates to X, which is false, and the bug hides.

### Named test cases

| Test | Module | What it checks |
|------|--------|----------------|
| HA_ALL | half_adder | all 4 input rows against the table |
| FA_ALL | full_adder | all 8 input rows |
| RCA4_EXH | ripple_adder WIDTH=4 | all 16 x 16 x 2 = 512 combinations, sum and cout |
| RCA8_EDGES | ripple_adder WIDTH=8 | 0+0, 0xFF+0x01 (cout), 0xFF+0xFF+1, 0x80+0x80 |
| RCA32_RANDOM | ripple_adder WIDTH=32 | 1000 `$random` pairs against `+` |
| MUX2_ALL | mux2 | sel=0 passes a, sel=1 passes b, with a and b distinct patterns |
| MUX4_ALL | mux4 | each sel value passes exactly the matching input |
| ALU_ADD_EXH | alu | 65536 ADD cases, y and cout |
| ALU_SUB_EXH | alu | 65536 SUB cases, y and cout |
| ALU_LOGIC | alu | AND/OR/XOR on 0x00, 0xFF, 0xAA, 0x55, 0x0F, 0xF0 |
| ALU_SLT_SIGNED | alu | the four corner cases above plus 200 random pairs |
| ALU_SLTU | alu | 200 random pairs against unsigned `<` |
| ALU_ZERO | alu | zero is 1 for 5-5, 0 AND 0xFF, 0xAA XOR 0xAA; 0 for 1+0 |
| ALU_RESERVED | alu | op=111 gives y=0, cout=0 |

## 6. Acceptance criteria

- [ ] `make` compiles with `iverilog -g2012 -Wall` and prints no warnings.
- [ ] Every module has its own testbench that prints `PASS` and exits with `$finish`.
- [ ] `ripple_adder` passes with `WIDTH` of 4, 8, and 32 without editing the RTL.
- [ ] ALU ADD and SUB are tested exhaustively (65536 cases each).
- [ ] SLT gives the right answer for 0x80 vs 0x7F and 0xFF vs 0x00.
- [ ] No inferred latches: `yosys -p "read_verilog -sv alu.v; proc; opt; stat"` reports no `$dlatch` cells.
- [ ] `verilator --lint-only -Wall alu.v` is clean.
- [ ] A waveform (`make wave`) shows y changing in the same time step as the inputs.
- [ ] README written per section 9.

## 7. Stretch goals

1. **Carry-lookahead adder.** In a ripple adder bit 7 cannot finish until
   bit 6 has, and so on: the delay grows linearly with width. A
   carry-lookahead adder (CLA) computes every carry directly from
   "generate" (`g = a & b`) and "propagate" (`p = a ^ b`) signals:

   ```
   c1 = g0 | (p0 & c0)
   c2 = g1 | (p1 & g0) | (p1 & p0 & c0)
   c3 = g2 | (p2 & g1) | (p2 & p1 & g0) | (p2 & p1 & p0 & c0)
   c4 = g3 | (p3 & g2) | (p3 & p2 & g1) | (p3 & p2 & p1 & g0) | (p3 & p2 & p1 & p0 & c0)
   ```

   Each carry is a two-level AND-OR expression, so all carries arrive after
   roughly the same delay regardless of position. The cost is more gates:
   the c4 term above needs 5 AND gates and a 5-input OR, and the pattern
   grows quadratically, which is why real designs use 4-bit CLA blocks
   chained or tree-structured (Kogge-Stone, Brent-Kung). Build a 4-bit CLA
   block, then an 8-bit adder from two of them, and check it against
   `ripple_adder` with the same exhaustive test.

2. **Overflow flag.** Add a `v` output: for ADD, overflow when a and b have
   the same sign and y has a different sign. For SUB, when a and b differ in
   sign and y's sign differs from a's.

3. **Shifter.** Add SLL, SRL, SRA operations using `<<`, `>>`, and `>>>` on
   a `$signed` value. You will need op to become 4 bits.

4. **Parameterise the ALU width** and instantiate it at 32 bits, which is
   what Project 08 needs.

5. **Yosys gate count.** Synthesise `ripple_adder` and your CLA with
   `yosys -p "read_verilog -sv rca.v; synth; stat"` and compare cell counts.
   Then read `../05-physical-design/02-synthesis.md` to understand the
   numbers.

## 8. Common mistakes

- **Losing the carry.** `assign {cout, sum} = a + b + cin;` works because
  the left side is WIDTH+1 bits, so Verilog computes at that width. But
  `assign sum = a + b; assign cout = ...` cannot recover the carry after
  the fact.
- **Forgetting `$signed`.** Unsigned comparison is the default. SLT on
  0xFF and 0x00 will silently give 0.
- **Mixing blocking and non-blocking.** Combinational always blocks use `=`.
  Never `<=` here. Reason and details in
  `../02-verilog/03-always-blocks-and-procedural-code.md`.
- **Missing default assignment** so one branch of the `case` leaves `cout`
  untouched. Result: a latch, and a synthesis warning that people ignore.
- **Comparing with `!=` in the testbench** and never noticing an X output.
- **Testing only the values you expect to work.** 0x00, 0xFF, 0x80, 0x7F
  are the values that find bugs.
- **Declaring `output y` without `reg`** and then assigning it inside an
  always block. iverilog will complain that y is not a variable.
- **`for` loop variable declared inside the loop.** Verilog-2001 needs
  `integer i;` declared at module scope. `-g2012` allows `for (int i...)`
  but stay with the portable style.

## 9. What to write in the README for the portfolio

Your `lessons/02-adders/README.md` should let a stranger understand and run
the work in two minutes. Include:

1. **One-paragraph summary**: what modules exist and what they do.
2. **Block diagram** of the ALU in ASCII, showing the adder, logic unit, and
   the output mux.
3. **How to run**: `make`, `make wave`, `make lint`, and what output to
   expect.
4. **Test summary table**: the test names from section 5 and PASS/FAIL,
   with the total number of vectors ("131,072 exhaustive ALU vectors").
5. **Design decisions**: why the full adder is structural, why the ALU
   widens to 9 bits, why `$signed` is needed.
6. **Synthesis results** if you did stretch goal 5: a table of cell counts
   for ripple versus CLA.
7. **What I would do differently**, one honest paragraph. Recruiters read
   this section first.

## 10. Exercises

**Easy**
1. Write the truth table of the full adder by hand, then confirm it with a
   simulation that prints all 8 rows.
2. Change `WIDTH` to 16 in the testbench for `ripple_adder` and add a test
   that adds 0x8000 + 0x8000 and checks cout.
3. Rewrite `mux2` using an `always @(*)` block and `if`, and confirm the
   two versions synthesise to the same cell count in Yosys.

**Medium**
4. Build an 8:1 mux from seven `mux2` instances arranged as a tree. Draw
   the tree first.
5. Add a `sub` control input to `ripple_adder` that, when 1, computes
   `a - b` by inverting b and setting cin to 1. Explain in a comment why
   this works (two's complement: `-b = ~b + 1`).
6. Write a testbench that uses `$random` to generate 10000 (a, b, op)
   triples and checks the ALU against a behavioural model function.

**Hard**
7. Implement the 4-bit carry-lookahead block from stretch goal 1 and
   measure its depth: count the longest chain of gates from any input to
   `c4` and compare with the ripple adder's chain of 8 gates.
8. Build an 8-bit multiplier from shift and add using only your
   `ripple_adder` and `mux2` modules (no `*` operator). Verify it against
   `*` for all 65536 inputs.
9. Write a `carry_select` adder: two 4-bit ripple adders for the upper
   half computing with cin=0 and cin=1 in parallel, and a mux picking the
   right one. Explain the speed versus area trade.

## 11. Where this shows up in a real chip

Every processor executes an add on almost every cycle: for the instruction
itself, for the program counter increment, and for address calculation in
loads and stores. In a modern core the 64-bit integer adder is a carefully
hand-tuned parallel-prefix structure (Kogge-Stone or a sparse variant)
because it sits on the critical path that decides the clock frequency.
Multiplexers are even more numerous: bypass networks in a pipelined CPU
(Project 09) are essentially giant muxes selecting the freshest value of a
register, and a register file read port is a 32:1 mux. When a physical
design engineer opens a timing report on a CPU, the failing paths very often
run through an adder or a wide mux. The parameterised, generate-based style
you used here is exactly how production Register Transfer Level (RTL) is
written so that one source file serves 32-bit and 64-bit variants.
