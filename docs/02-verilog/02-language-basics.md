# Language basics: modules, signals, vectors, literals and operators

**What you will learn**
- How to declare a module and its ports, and how to connect modules together.
- The difference between `wire`, `reg` and `logic`, and which one to use.
- How vectors are numbered, sliced, joined and repeated.
- How to write a number literal so that it has the width you intend.
- Every operator, with a precedence table, and the width and sign rules
  that decide what an expression actually computes.
- What the values `x` and `z` mean and where tristate buffers are allowed.

**Prerequisites**
- `docs/02-verilog/01-hardware-thinking.md`.
- `lessons/01-gates/` built and run.

Every snippet marked "compilable" in this document builds with
`iverilog -g2012`. Constructs are tagged **[RTL]** if they are synthesizable
and belong in a design, **[TB]** if they belong only in a testbench, or
**[both]**.

---

## 1. Modules

A **module** is the unit of hardware. It has a name, a list of ports (its
pins), and a body describing what is inside. Every design is a tree of
modules: a top module contains sub-modules, which contain sub-modules, down
to leaves made of `assign` and `always` statements.

```
   +-------------------------- top --------------------------+
   |   +--------- cpu ----------+     +------ uart ------+   |
   |   |  +-- alu --+  +-regs-+ |     |  +-tx-+  +-rx-+  |   |
   |   |  |         |  |      | |     |  |    |  |    |  |   |
   |   |  +---------+  +------+ |     |  +----+  +----+  |   |
   |   +------------------------+     +------------------+   |
   +---------------------------------------------------------+
```

### 1.1 ANSI style port declaration [both]

The modern (Verilog-2001 and later, called "ANSI style") way declares
direction, type and width inside the port list:

```verilog
module and_or (
    input  logic       a,
    input  logic       b,
    input  logic [3:0] c,        // a 4-bit input
    output logic       y_and,
    output logic [3:0] y_or
);
    assign y_and = a & b;
    assign y_or  = c | {4{a}};   // OR each bit of c with a
endmodule
```

You will also see the old (Verilog-1995, "non-ANSI") style in textbooks
and legacy code: `module and_or_old (a, b, c, y_and, y_or);` followed by
separate `input a, b;`, `input [3:0] c;`, `output y_and;` lines inside the
body. Use ANSI style. It is shorter, and it is impossible to forget to
declare a port's direction.

### 1.2 Port directions

| Direction | Meaning | Default type |
|---|---|---|
| `input` | Driven from outside, read inside. | `wire` |
| `output` | Driven inside, read outside. | `wire` unless you write `output logic` or `output reg` |
| `inout` | Bidirectional. Only for tristate pins (section 9). | `wire` (must be a net) |

An `input` may not be assigned inside the module. An `output` may not be
assigned outside it. Writing `output logic` lets you drive the output from
an `always` block; without `logic` or `reg` you may only use `assign`.

### 1.3 Instantiation: by name versus by position [both]

To use a module inside another, you **instantiate** it. This creates a
physical copy. Two syntaxes:

```verilog
module top (
    input  logic       p, q,
    input  logic [3:0] r,
    output logic       o1,
    output logic [3:0] o2
);
    // (a) Named connection: .port_name(signal). Order does not matter.
    and_or u_named (
        .a     (p),
        .b     (q),
        .c     (r),
        .y_and (o1),
        .y_or  (o2)
    );

    // (b) Positional connection: signals in the order the ports were declared.
    logic       o1_b;
    logic [3:0] o2_b;
    and_or u_positional (p, q, r, o1_b, o2_b);
endmodule
```

Positional connection is fragile: if someone reorders the ports of `and_or`
or adds one in the middle, every positional instantiation silently
connects the wrong wires, and the tool may not warn because the widths
happen to match. **Always use named connection in real code.** Positional
is acceptable only for tiny modules such as a single gate, and even then
most companies forbid it in their coding standard.

SystemVerilog adds two shortcuts for named connection:

```verilog
and_or u_dot_name (.a, .b, .c, .y_and, .y_or);   // .a means .a(a); needs local signal named a
and_or u_dot_star (.*);                            // connect every port to the same-named signal
```

`.*` is popular for connecting large modules where every port has the same
name at both levels. It is convenient but hides the connections from a
reader, so many teams allow it only in testbenches.

The instance name (`u_named`, `u_positional`) is required and must be
unique within the module. Convention: prefix with `u_` (for "unit") or
`i_` so that instances are visually distinct from signals in a waveform
viewer.

### 1.4 Unconnected ports

You may leave an output unconnected by writing `.y_or()`. An unconnected
input floats to `z` in simulation, which will turn into `x` as soon as it
is used, so never leave an input unconnected: tie it to a constant,
`.c(4'b0000)`.

## 2. wire, reg and logic

This is the most confusing naming in the whole language, for historical
reasons. Here is the truth.

**`wire`** is a **net**. A net has no memory of its own; its value is
whatever is driving it right now. Nets are driven by `assign` statements,
by output ports of instantiated modules, or by input ports. If nothing
drives a net, its value is `z`. Nets may have multiple drivers (that is
how tristate buses are modelled), and the language resolves the conflict
(two different strong values give `x`).

**`reg`** is a **variable**. A variable holds its value until something
assigns a new one. Variables are assigned inside `always` and `initial`
blocks. The name `reg` is a historical accident: it does **not** mean the
signal becomes a register. A `reg` assigned in `always_comb` becomes gates;
a `reg` assigned in `always_ff` becomes flip-flops. In Verilog-2001 you
had to choose `reg` or `wire` based purely on how you wrote the driver,
which was a constant source of "cannot assign to a wire" errors.

**`logic`** (SystemVerilog) is a variable like `reg`, but with one
addition: it may also be driven by a single `assign` or a single module
output port. So you can declare everything as `logic` and stop thinking
about it. The only thing `logic` cannot do is have multiple drivers, which
you only need for tristate buses at chip pins, where you use `wire`.

| Declaration | Can be driven by `assign`? | Can be driven in `always`? | Multiple drivers? |
|---|---|---|---|
| `wire` | Yes | No | Yes (resolved) |
| `reg` | No | Yes | No (error) |
| `logic` | Yes (exactly one) | Yes | No (error) |

**Rule for this course:** declare everything as `logic`. Use `wire` only
for `inout` ports and tristate buses. Never use `reg`. The lesson 1 files
use `reg` and `wire` so that you recognise them in older code. A module
with `output logic y1` driven by `assign` and `output logic y2` driven by
`always_comb` is legal SystemVerilog; the same module in Verilog-2001
would need `output wire y1` and `output reg y2`.

## 3. Vectors

### 3.1 Declaration and bit ordering

A **vector** is a group of bits with a single name. The declaration gives
the index of the leftmost bit and the index of the rightmost bit:

```verilog
logic [7:0] byte_le;    // 8 bits, bit 7 on the left (MSB), bit 0 on the right (LSB)
logic [0:7] byte_be;    // 8 bits, bit 0 on the left, bit 7 on the right
```

```
   byte_le:   [7] [6] [5] [4] [3] [2] [1] [0]      <- index
              MSB                         LSB

   byte_be:   [0] [1] [2] [3] [4] [5] [6] [7]      <- index
              MSB                         LSB
```

In both cases the leftmost bit is the most significant when the vector is
treated as a number. The only difference is what index that bit has.

**Always use `[N-1:0]`.** This is the universal convention: bit 0 is the
least significant bit, and bit index equals the power of two it
represents. `[0:N-1]` exists for compatibility with some old bus standards
and is a reliable source of bugs when you slice. In this whole
curriculum, `[0:N-1]` appears only in this section.

The width is `left - right + 1` whichever way round. `logic [7:0]` and
`logic [0:7]` are both 8 bits. `logic [15:8]` is also 8 bits, indexed 8 to
15, which is occasionally useful for describing a field within a wider
word.

### 3.2 Bit-select and part-select

```verilog
logic [7:0] v;
logic       one_bit;
logic [3:0] nibble;

assign one_bit = v[3];        // bit-select: bit 3
assign nibble  = v[7:4];      // part-select: bits 7 down to 4, the upper nibble
```

The part-select must be written in the same direction as the declaration.
For a `[7:0]` vector, `v[7:4]` is legal and `v[4:7]` is an error.

**Indexed part-select** lets the start bit be a variable while the width
stays constant:

```verilog
v[i +: 4]     // 4 bits starting at i, going UP:   bits i+3 down to i
v[i -: 4]     // 4 bits starting at i, going DOWN: bits i down to i-3
```

For `v[7:0]`: `v[4 +: 4]` is `v[7:4]`, and `v[7 -: 4]` is also `v[7:4]`.
The `+:` form is the one you want when picking byte `k` out of a word:
`word[8*k +: 8]`.

The synthesis tool builds a mux for a variable bit-select. `v[i]` with a
3-bit `i` is an 8-to-1 mux. `v[i +: 8]` from a 64-bit word is eight
8-to-1 muxes. This is fine for small widths; see
`06-lint-and-pitfalls.md` for when it explodes.

### 3.3 Concatenation and replication

Curly braces join vectors end to end. The leftmost item becomes the most
significant bits:

```verilog
logic [3:0] hi = 4'hA, lo = 4'h5;
logic [7:0] joined;
assign joined = {hi, lo};      // 8'hA5
```

Replication repeats an item a constant number of times:

```verilog
logic [7:0] pattern;
assign pattern = {4{2'b10}};   // 8'b10101010
```

Nested and mixed:

```verilog
logic [15:0] ext;
logic [7:0]  x;
assign ext = {{8{x[7]}}, x};   // sign-extend 8-bit x to 16 bits by copying its MSB 8 times
```

Concatenation also works on the left-hand side of an assignment, which is
the idiomatic way to split a result:

```verilog
logic [7:0] a, b;
logic       carry;
logic [7:0] sum;
assign {carry, sum} = a + b;   // 9-bit result: carry gets bit 8, sum gets bits 7:0
```

Every operand of a concatenation must have a known width. `{a, 1}` is
illegal because an unsized literal is 32 bits, which is probably not what
you meant, and the tool will reject or warn. Write `{a, 1'b1}`.

### 3.4 Arrays

A vector is one dimension of bits. An **array** is a collection of
vectors:

```verilog
logic [7:0] mem [0:15];        // 16 entries, each 8 bits wide (Verilog-2001 style)
logic [7:0] mem2 [16];         // same thing, SystemVerilog shorthand: 16 entries indexed 0..15
```

The dimension after the name is the array dimension (which entry); the
dimension before the name is the vector dimension (which bit). `mem[3]`
is the fourth 8-bit entry; `mem[3][7]` is its top bit. Arrays are how you
describe memories and register files (see `04-design-patterns.md`).

## 4. Literals

A literal is a constant number written in the code. The full form is:

```
    <width>'<base><digits>

    8'hFF        8 bits, hexadecimal, value 255
    8'b1010_1010 8 bits, binary, underscores ignored
    8'd200       8 bits, decimal
    8'o377       8 bits, octal
    4'b1         4 bits, binary, value 1 (padded to 0001)
    1'b0         1 bit
```

### 4.1 Sizing rules

1. If the digits need fewer bits than the width, the value is padded on
   the left with 0. `4'b1` is `4'b0001`.
2. Exception: if the leftmost digit is `x` or `z`, the padding is `x` or
   `z`. `4'bx` is `4'bxxxx`; `4'bz` is `4'bzzzz`.
3. If the digits need more bits than the width, the value is truncated
   from the left, usually with a warning. `4'd20` is 20 = 10100, truncated
   to 0100 = 4. Never rely on this.
4. A literal with no width (`20`, `'d20`, `'hFF`) is **32 bits wide** and
   signed (for a plain decimal) or unsigned (with a base). This matters in
   width and sign calculations (sections 6 and 7).
5. A literal with a base but no width (`'hFF`) is 32 bits, unsigned.
6. SystemVerilog fill literals: `'0` is all zeros, `'1` is all ones,
   `'x` is all x, `'z` is all z, at whatever width the context requires.
   These are the safest way to write "all ones" for a vector of unknown
   width: `assign mask = '1;`.
7. Sized literals are **unsigned** by default. Add `s` for signed:
   `8'sd5`, `8'shFF` (which is -1 as a signed 8-bit number).
8. Negative literals: `-8'sd5` is the negation of `8'sd5`, giving
   `8'b11111011`. `-8'd5` is the same bit pattern but unsigned, so it
   equals 251.

A compilable testbench [TB] showing these:

```verilog
// literals_tb.v
`timescale 1ns/1ps
module literals_tb;
    logic [3:0] w4;
    logic [7:0] w8;
    initial begin
        w4 = 4'b1;       $display("4'b1     = %b", w4);   // 0001
        w4 = 4'bx;       $display("4'bx     = %b", w4);   // xxxx
        w4 = 'd20;       $display("'d20     = %b (truncated)", w4);   // 0100
        w8 = '1;         $display("'1       = %b", w8);   // 11111111
        w8 = -8'sd5;     $display("-8'sd5   = %b = %0d unsigned", w8, w8);  // 11111011 = 251
        w8 = 8'hA5;      $display("8'hA5    = %b = %h = %0d", w8, w8, w8);  // 10100101 = a5 = 165
        $finish;
    end
endmodule
```

## 5. integer, int, parameter and localparam

### 5.1 integer and int

`integer` (Verilog) is a 32-bit signed 4-state variable. `int`
(SystemVerilog) is a 32-bit signed **2-state** variable: it can never be
`x` or `z`. Both are synthesizable; they become 32 wires or 32
flip-flops. Their main use is as loop counters and in constant
arithmetic:

```verilog
always_comb begin
    parity = 1'b0;
    for (int i = 0; i < 8; i++)     // i exists only at elaboration; no hardware
        parity = parity ^ data[i];
end
```

Do not use `integer` for real signals. A signal should always have an
explicit width, so that you and the tool know how many wires it is.

### 5.2 parameter and localparam [RTL]

A **parameter** is a constant that can be overridden when the module is
instantiated. This is how one piece of code describes an 8-bit register
and a 64-bit register:

```verilog
module reg_en #(
    parameter int WIDTH = 8               // default 8; may be overridden
) (
    input  logic             clk,
    input  logic             en,
    input  logic [WIDTH-1:0] d,
    output logic [WIDTH-1:0] q
);
    always_ff @(posedge clk)
        if (en) q <= d;
endmodule
```

Overriding:

```verilog
reg_en #(.WIDTH(32)) u_wide (.clk(clk), .en(en), .d(d32), .q(q32));
reg_en              u_default (.clk(clk), .en(en), .d(d8), .q(q8));   // WIDTH = 8
```

A **localparam** is a constant that cannot be overridden. Use it for values
derived from parameters, so that a user cannot override them into an
inconsistent state:

```verilog
module fifo #(
    parameter int DEPTH = 16
) (
    /* ports */
);
    localparam int ADDR_W = $clog2(DEPTH);   // 4 for DEPTH=16; the user must not change this independently
    logic [ADDR_W-1:0] wr_ptr;
endmodule
```

`$clog2(n)` is the ceiling of log base 2 of n: the number of bits needed
to count from 0 to n-1. `$clog2(16) = 4`, `$clog2(17) = 5`,
`$clog2(1) = 0`. It is a constant function, allowed in synthesis, and you
will use it constantly.

Give parameters a type (`parameter int WIDTH = 8`). Untyped parameters
take the type of their default value, which occasionally produces a
surprising width or signedness.

## 6. Operators

### 6.1 The full table, highest precedence first

| Level | Operators | Kind | Notes |
|---|---|---|---|
| 1 | `()` `[]` `.` | grouping, select, hierarchy | |
| 2 | `+ - ! ~ & ~& \| ~\| ^ ~^ ^~` (unary) | unary sign, logical not, bitwise not, reductions | |
| 3 | `**` | power | Synthesizable only with constant operands, or base 2. |
| 4 | `* / %` | multiply, divide, modulo | `/` and `%` by non-constant build huge slow logic. |
| 5 | `+ -` (binary) | add, subtract | |
| 6 | `<< >> <<< >>>` | shift | `<<<` `>>>` are arithmetic (sign-preserving) shifts. |
| 7 | `< <= > >=` | relational | Result is 1 bit. |
| 8 | `== != === !== ==? !=?` | equality | `===` compares x and z exactly; `==?` is wildcard. |
| 9 | `&` (binary) | bitwise AND | |
| 10 | `^ ~^ ^~` (binary) | bitwise XOR, XNOR | |
| 11 | `\|` (binary) | bitwise OR | |
| 12 | `&&` | logical AND | Result is 1 bit. |
| 13 | `\|\|` | logical OR | Result is 1 bit. |
| 14 | `?:` | conditional (ternary) | Right associative. |
| 15 | `->` `<->` | implication, equivalence | SystemVerilog, rarely used in RTL. |
| 16 | `= += -= *= /= %= &= \|= ^= <<= >>=` | assignment | Compound forms are SystemVerilog. |
| 17 | `{}` `{{}}` | concatenation, replication | Lowest: always add braces around the operands. |

The two things beginners get wrong most often:

- `&` binds **looser** than `==`. So `a & b == c` means `a & (b == c)`, not
  `(a & b) == c`. Always parenthesise.
- `?:` binds very loosely. `a + b ? c : d` means `(a + b) ? c : d`.

The habit that saves you: **parenthesise every mixed expression**. There is
no runtime cost, and no reviewer will complain.

### 6.2 Arithmetic: `+ - * / % **`

Build adders, subtractors, multipliers. Width rules in section 7.
Division and modulo synthesize (Yosys and commercial tools accept them)
but produce a combinational divider that is large and slow: a 32-bit
divider is around 5000 gates with a delay of tens of nanoseconds. Only use
`/` and `%` with a constant power of two (which the tool turns into a
shift and a mask, free) or in a testbench.

### 6.3 Bitwise: `& | ^ ~ ~^`

Operate bit by bit on two vectors of the same width (if widths differ,
the narrower is zero-extended, see section 7). `~` inverts every bit.
`~^` (or `^~`) is XNOR, 1 when bits are equal.

### 6.4 Reduction: unary `& | ^ ~& ~| ~^`

Apply an operator across all bits of one vector, producing one bit:

```verilog
logic [3:0] v = 4'b1010;
&v      // 1 & 0 & 1 & 0 = 0        "are all bits 1?"
|v      // 1 | 0 | 1 | 0 = 1        "is any bit 1?"
^v      // 1 ^ 0 ^ 1 ^ 0 = 0        "odd number of 1s?"  (parity)
~&v     // NAND of all bits = 1
~|v     // NOR of all bits = 0      "are all bits 0?"
```

These are extremely common: `|v` is the idiomatic "v is non-zero" test
and `&v` is "v is all ones". The synthesizer builds a tree of gates.

### 6.5 Logical: `! && ||`

Treat their operands as true (non-zero) or false (zero) and produce one
bit. `!v` is 1 when `v` is all zeros. Note the difference from bitwise:

```verilog
logic [3:0] p = 4'b1100, q = 4'b0011;
p & q     // 4'b0000  bitwise
p && q    // 1'b1     both non-zero, so true
~p        // 4'b0011  bitwise not
!p        // 1'b0     p is non-zero, so "not p" is false
```

Using `&&` where you meant `&` on multi-bit signals is a classic bug that
the tool will not catch, because both are legal.

### 6.6 Relational and equality: `< <= > >= == != === !==`

Produce one bit. `==` and `!=` return `x` if any compared bit is `x` or
`z`. `===` and `!==` compare all four values literally, so `4'b10xz ===
4'b10xz` is 1. `===` is not synthesizable and belongs in testbenches. The
signedness of the comparison depends on both operands (section 7.3).

`==?` and `!=?` (SystemVerilog wildcard equality) treat `x` and `z` bits
in the **right-hand** operand as "don't care": `4'b1010 ==? 4'b10??` is 1.
Synthesizable, and the clean replacement for `casex`.

### 6.7 Shift: `<< >> <<< >>>`

`a << n` moves bits left and fills with zeros on the right. `a >> n`
moves right and fills zeros on the left. `a >>> n` is an arithmetic right
shift: if `a` is signed it fills with copies of the sign bit; if `a` is
unsigned it behaves like `>>`. `<<<` is identical to `<<` (kept for
symmetry).

With a constant shift amount, a shift is pure wiring (free). With a
variable shift amount, the tool builds a **barrel shifter**, which is
`log2(width)` levels of muxes: cheap but not free.

Shifting by a power of two is the correct way to multiply or divide by a
power of two: `x << 3` is `x * 8` with no multiplier.

### 6.8 Conditional: `sel ? a : b`

A 2-to-1 mux. If `sel` is `x`, the simulator merges `a` and `b` bit by
bit: bits that agree keep their value, bits that differ become `x`. Nests
right to left, so a priority chain reads naturally:

```verilog
assign y = (a > b) ? a :
           (c > b) ? c :
                     b;
```

### 6.9 Concatenation `{}` and replication `{n{}}`

Covered in section 3.3. Remember it has the lowest precedence and the
operands must be sized.

### 6.10 A compilable operators demo [TB]

```verilog
// operators_tb.v
`timescale 1ns/1ps
module operators_tb;
    logic [3:0] v = 4'b1010;
    logic [3:0] p = 4'b1100, q = 4'b0011;
    initial begin
        $display("~v   = %b", ~v);      // 0101
        $display("!v   = %b", !v);      // 0
        $display("&v   = %b", &v);      // 0
        $display("|v   = %b", |v);      // 1
        $display("^v   = %b", ^v);      // 0
        $display("p&q  = %b", p & q);   // 0000
        $display("p&&q = %b", p && q);  // 1
        $display("v<<1 = %b", v << 1);  // 0100  (top bit falls off)
        $display("v>>1 = %b", v >> 1);  // 0101
        $display("{p,q}= %b", {p, q});  // 11000011
        $display("rep  = %b", {2{v}});  // 10101010
        $display("mux  = %b", v[3] ? p : q);   // v[3]=1 -> p -> 1100
        $display("x-mux= %b", 1'bx ? p : q);   // 1100 vs 0011, all differ -> xxxx
        $finish;
    end
endmodule
```

## 7. Width and sign rules

This is the section that separates people who write correct arithmetic
from people who debug it for a week. Read it slowly.

### 7.1 Every expression has a width

The width of an expression is computed **before** it is evaluated, from
the widths of its operands and, crucially, from the width of the place
the result is going. The rules (from the IEEE standard) for the common
operators:

| Expression | Width |
|---|---|
| `a + b`, `a - b`, `a * b`, `a & b`, `a \| b`, `a ^ b` | max(width(a), width(b)), **and** the width of the assignment target if larger |
| `~a`, `-a` | width(a), and the target if larger |
| `a << b`, `a >> b` | width(a) and the target; `b` is self-determined (its width does not spread) |
| `a == b`, `a < b`, etc. | Operands are extended to max(width(a), width(b)); result is 1 bit |
| `&a`, `\|a`, `^a`, `!a`, `a && b` | 1 bit; operands self-determined |
| `sel ? a : b` | max(width(a), width(b)), and the target; `sel` self-determined |
| `{a, b}` | width(a) + width(b); operands self-determined |
| `{n{a}}` | n * width(a) |
| `a[i]` | 1 |
| `a[hi:lo]` | hi - lo + 1 |
| `f(a)` (function call) | the declared return width |
| unsized literal `5` | 32 |

The phrase "and the target" is the key. In `sum = a + b;` where `a` and
`b` are 8 bits and `sum` is 9 bits, the addition is performed at 9 bits,
so the carry is kept. If `sum` is 8 bits, the addition is performed at 8
bits and the carry is lost.

This propagation also goes **into** sub-expressions. In
`sum9 = (a + b) >> 1;` the addition is done at 9 bits because the whole
expression is 9 bits, so the carry survives the shift. But in
`sum8 = (a + b) >> 1;` the addition is done at 8 bits, so `8'd200 + 8'd100`
overflows to 44 before the shift, giving 22 instead of 150. This bug
(averaging two numbers) has appeared in real products.

Worked example: `logic [7:0] a = 200, b = 100;`

| Target | Expression width | Computed | Result |
|---|---|---|---|
| `logic [7:0] s` | 8 | 300 mod 256 | 44 |
| `logic [8:0] s` | 9 | 300 | 300 |
| `logic [7:0] s = (a + b) >> 1` | 8 | (300 mod 256) >> 1 = 44 >> 1 | 22 (wrong) |
| `logic [8:0] s = (a + b) >> 1` | 9 | 300 >> 1 | 150 (correct) |
| `logic [7:0] s = (a + b) / 2` | 8 | same as above | 22 (wrong) |

Fix for the averaging bug: extend explicitly, `s = ({1'b0, a} + {1'b0, b}) >> 1;`.

### 7.2 Comparisons and the 32-bit trap

Because an unsized literal is 32 bits, `if (counter == 255)` compares an
8-bit `counter` extended to 32 bits with 32-bit 255. That is fine. But:

```verilog
logic [7:0] p = 8'hFF;
(p + 1)    == 0        // 0 (false): p + 1 is 32 bits = 256, and 256 != 0
(p + 8'd1) == 8'd0     // 1 (true):  computed at 8 bits, 255 + 1 wraps to 0
```

Both are legal. They give opposite answers. The width of a comparison's
operands is the max over **both** sides, so a 32-bit literal anywhere
makes everything 32 bits. Write sized literals in arithmetic:
`p + 8'd1`.

### 7.3 Signedness

An expression is **signed** only if **every** operand is signed. If any
operand is unsigned, the whole expression is unsigned, and every signed
operand is reinterpreted as an unsigned bit pattern. This is the rule
that causes the most bugs.

What is signed:
- `logic signed [7:0] a;`, `integer`, `int`, `byte`, `shortint`, `longint`.
- Unsized decimal literals: `5`, `-3`. (`'d5` is unsigned.)
- Literals with `s`: `8'sd5`.
- The result of `$signed(x)`.

What is unsigned:
- `logic [7:0] a;` (the default), `wire`, `reg`, `bit`.
- Sized literals without `s`: `8'd5`, `8'hFF`.
- Any part-select or bit-select, even of a signed vector: `a[3:0]` is
  unsigned.
- Any concatenation `{a, b}`.
- The result of `$unsigned(x)`.
- Any expression with at least one unsigned operand.

Effects of signedness:
- Comparisons: signed compares as two's complement. `8'sd-5 < 8'sd3`.
- Arithmetic right shift `>>>` fills with the sign bit only if signed.
- **Extension**: when a signed operand is widened to the expression width
  it is sign-extended (MSB copied); an unsigned operand is zero-extended.

Worked example [TB]:

```verilog
// signed_tb.v
`timescale 1ns/1ps
module signed_tb;
    logic signed [7:0] sa = -8'sd5;     // 11111011
    logic        [7:0] ua = 8'd3;       // 00000011
    logic signed [7:0] sb = 8'sd3;
    logic signed [7:0] n  = -8'sd16;    // 11110000
    logic signed [3:0] s4 = -4'sd3;     // 1101
    logic signed [7:0] s8;
    logic        [7:0] u8;
    initial begin
        $display("sa < ua : %b", sa < ua);      // 0 : ua unsigned -> both unsigned: 251 < 3 is false
        $display("sa < sb : %b", sa < sb);      // 1 : both signed: -5 < 3
        $display("sa < $signed(ua) : %b", sa < $signed(ua));   // 1
        $display("n >>> 2 = %b (%0d)", n >>> 2, n >>> 2);     // 11111100 (-4)
        $display("n >>  2 = %b (%0d)", n >> 2,  n >> 2);      // 00111100 (60)
        s8 = s4;  $display("s4 -> s8 : %b (%0d)", s8, s8);    // 11111101 (-3) sign-extended
        u8 = s4;  $display("s4 -> u8 : %b (%0d)", u8, u8);    // 11111101 (253) also sign-extended!
        u8 = {4'b0, s4}; $display("zero-ext : %b (%0d)", u8, u8);   // 00001101 (13)
        $display("$signed(8'hF0) = %0d", $signed(8'hF0));    // -16
        $finish;
    end
endmodule
```

Notice the seventh line: assigning a signed 4-bit `-3` to an **unsigned**
8-bit variable still sign-extends. The target's signedness does not affect
how the right-hand side is evaluated, only its width. To zero-extend a
signed value, concatenate explicitly or cast with `$unsigned`.

### 7.4 Practical rules

1. Declare a signal `signed` only if it holds a two's complement number
   and you do signed comparisons or arithmetic shifts on it.
2. Never mix signed and unsigned in one expression. Cast the unsigned one
   with `$signed()` (after zero-extending it by one bit if it can be
   large enough to look negative).
3. Size every literal in arithmetic and comparisons.
4. Make the target one bit wider than the widest operand for `+` and `-`,
   or explicitly discard the carry with a part-select on the result.
5. Multiplying an N-bit by an M-bit number needs N + M bits.
6. When in doubt, extend the operands by hand with `{}` before the
   operator. Explicit is always safe.

## 8. The values x and z

Verilog signals have four values, not two:

| Value | Meaning | Where it comes from |
|---|---|---|
| `0` | Logic low | |
| `1` | Logic high | |
| `x` | Unknown | Uninitialised variables at time 0; conflicting drivers; any operation with an `x` input where the result depends on it. |
| `z` | High impedance, undriven | A `wire` with no driver; a tristate buffer that is disabled; an unconnected input port. |

### 8.1 How x propagates

Operators are defined on `x` in the way a real gate would behave:

| Expression | Result | Reason |
|---|---|---|
| `0 & x` | `0` | An AND with a 0 input is 0 regardless. |
| `1 & x` | `x` | Depends on the unknown. |
| `1 \| x` | `1` | An OR with a 1 input is 1 regardless. |
| `0 \| x` | `x` | |
| `~x` | `x` | |
| `x == 0` | `x` | Cannot tell. |
| `x === x` | `1` | Case equality: literal match. |
| `if (x)` | takes the `else` branch | Any non-1 condition is treated as false. |
| `case (x)` | matches `default` (or a `casez`/`casex` item with `?`) | |
| `x ? a : b` | bit-merge of a and b | Section 6.8. |
| `x + 1` | `x` (all bits) | Arithmetic with any x input gives all x. |

`z` behaves like `x` in every operator except that a `z` on a wire with
another driver is overridden by that driver (that is what "high
impedance" means: the disabled driver does not fight).

### 8.2 What x is for

`x` is a **simulation tool**. It tells you that a register was never
reset, or that two drivers conflict, or that you read a memory location
that was never written. When you see `x` in a waveform, it is almost
always a bug in the design (missing reset) or the testbench (input driven
too late). Chase every `x` to its source.

In silicon, there is no `x`. Every flip-flop powers up as a 0 or 1, at
random. A design that simulates with `x` on a signal and "works" because
`if (x)` took the else branch will, in silicon, take the if branch about
half the time. This is why resets are not optional.

### 8.3 x in synthesis

Synthesis tools accept `x` on the right-hand side of an assignment as
"don't care" and use it to simplify logic. `default: y = 'x;` in a case
statement tells the tool "I never expect this, build whatever is
cheapest". Some companies forbid this because it makes simulation and
silicon differ (simulation shows x, silicon shows some specific value);
others require it for area. In this course: avoid it, assign a real
value.

## 9. Tristate and inout [RTL, chip pins only]

A **tristate buffer** has three output states: 0, 1, and z (disconnected).
It is how several devices share one physical wire: only one drives at a
time, the rest are at z.

```
   data ----->|\
              | >-----+----- pad (shared wire)
   oe   ----->|/      |
                      |
   din  <-------------+
```

In Verilog:

```verilog
// tri_pin.v : a bidirectional chip pin
module tri_pin (
    input  logic oe,      // output enable: 1 = drive the pad, 0 = release it
    input  logic dout,    // value to drive out
    output logic din,     // value seen on the pad (from outside, when not driving)
    inout  wire  pad      // the physical pin; must be a wire, may have several drivers
);
    assign pad = oe ? dout : 1'bz;   // this is the tristate buffer
    assign din = pad;                // always listen
endmodule
```

Rules:
- Tristate is used **only at the boundary of the chip** (I/O pads) or, in
  an FPGA, at the pins. Inside a modern ASIC there are no tristate buses;
  shared resources use muxes. A `z` on an internal signal is a lint error
  in every company coding standard.
- An `inout` port must be a `wire` (or an unqualified net), because it
  needs multiple drivers.
- In the testbench, you drive the pad from the other side with another
  tristate: `assign pad = tb_drive ? tb_val : 1'bz;`.

A testbench for it [TB]:

```verilog
// tri_pin_tb.v
`timescale 1ns/1ps
module tri_pin_tb;
    logic oe, dout, din;
    wire  pad;
    logic ext_drive, ext_val;

    tri_pin dut (.oe(oe), .dout(dout), .din(din), .pad(pad));
    assign pad = ext_drive ? ext_val : 1'bz;   // the "outside world"

    initial begin
        ext_drive = 0; ext_val = 0;
        oe = 1; dout = 1; #1 $display("chip drives 1 : pad=%b din=%b", pad, din);   // 1 1
        oe = 1; dout = 0; #1 $display("chip drives 0 : pad=%b din=%b", pad, din);   // 0 0
        oe = 0;           #1 $display("nobody drives : pad=%b din=%b", pad, din);   // z z
        ext_drive = 1; ext_val = 1;
                          #1 $display("outside drives: pad=%b din=%b", pad, din);   // 1 1
        oe = 1; dout = 0; #1 $display("CONFLICT      : pad=%b din=%b", pad, din);   // x x
        $finish;
    end
endmodule
```

The last line shows what happens when both sides drive at once: `x`. In a
real chip this is a short circuit between two output drivers and can
damage the pad. The `oe` control logic must guarantee it never happens.

## Pitfalls

**Using `reg` and expecting a flip-flop.** `reg` means "assigned in a
procedural block". Whether it becomes a flip-flop depends entirely on the
`always` block. Use `logic` and stop thinking about it.

**Positional port connection.** Silent miswiring when the module changes.
Use named connection.

**`[0:7]` declarations.** Slicing and concatenation behave "backwards"
relative to every other vector in the design. Use `[7:0]`.

**Unsized literals in concatenation.** `{a, 0}` is `{a, 32'd0}`. Size it.

**`&` versus `&&`, `|` versus `||`, `~` versus `!`.** On one-bit signals
they coincide, which is how the habit forms. On vectors they are
completely different, and both compile.

**Precedence of `&` below `==`.** `a & b == c` is `a & (b == c)`.
Parenthesise.

**Averaging by `(a + b) >> 1` into a same-width target.** The add is
performed at the target width and overflows. Extend first.

**Mixing signed and unsigned.** One unsigned operand makes the whole
expression unsigned, and negative numbers become large positives. Cast.

**Assuming an unsigned target zero-extends a signed source.** It does not;
the source's signedness wins. Concatenate `{1'b0, ...}` or cast.

**A part-select of a signed vector is unsigned.** `a[7:0]` of a signed
16-bit `a` is not signed. Cast if you need it signed.

**Reading an `x` as "zero".** `if (x)` goes to `else`, which looks like
"x behaved as 0". In silicon it is a coin toss. Find the missing reset.

**Tristate inside the chip.** Not allowed in ASIC flows. Use a mux.

## Exercises

### Easy

**E1.** Give the width and value (in decimal) of each: `4'b101`, `'hFF`,
`{2'b10, 3'b011}`, `{3{1'b1}}`, `8'sd5`, `-4'sd1` (as a bit pattern).

<details><summary>Answer</summary>

`4'b101` is 4 bits, value 5 (padded to 0101). `'hFF` is 32 bits, value
255. `{2'b10, 3'b011}` is 5 bits, `10011` = 19. `{3{1'b1}}` is 3 bits,
`111` = 7. `8'sd5` is 8 bits signed, 5. `-4'sd1` is `1111` (4 bits,
signed, equals -1).
</details>

**E2.** For `logic [7:0] v = 8'b1100_0101;`, what are `v[7]`, `v[3:0]`,
`v[2 +: 3]`, `v[6 -: 3]`, `&v`, `|v`, `^v`, `~v[0]`, `!v`?

<details><summary>Answer</summary>

`v[7]` = 1. `v[3:0]` = `0101`. `v[2 +: 3]` = `v[4:2]` = `001`.
`v[6 -: 3]` = `v[6:4]` = `100`. `&v` = 0 (not all ones). `|v` = 1.
`^v` = 0 (the bits are 1,1,0,0,0,1,0,1: four 1s, an even count, so the
parity is 0). `~v[0]` = 0 (v[0] is 1). `!v` = 0 (v is non-zero).
</details>

**E3.** Instantiate `and_or` from section 1.1 in a module `wrap` using
named connection, driving `c` with the constant 4'b0110.

<details><summary>Answer</summary>

```verilog
module wrap (
    input  logic       a, b,
    output logic       y_and,
    output logic [3:0] y_or
);
    and_or u_and_or (
        .a     (a),
        .b     (b),
        .c     (4'b0110),
        .y_and (y_and),
        .y_or  (y_or)
    );
endmodule
```
</details>

### Medium

**M1.** `logic [7:0] a = 8'd250, b = 8'd10; logic [7:0] r8; logic [8:0] r9;`
Compute `r8 = a + b;`, `r9 = a + b;`, `r8 = (a + b) - 8'd5;`,
`r9 = (a + b) - 8'd5;`, and `r8 = a - b;`.

<details><summary>Answer</summary>

`r8 = a + b` is 260 mod 256 = 4. `r9 = a + b` = 260. `r8 = (a + b) -
8'd5` is computed at 8 bits throughout: 260 mod 256 = 4, then 4 - 5 = -1
mod 256 = 255. `r9 = (a + b) - 8'd5` is computed at 9 bits: 260 - 5 =
255. (Same answer by coincidence, but for different reasons; try `- 8'd3`
and the 8-bit version gives 1 while the 9-bit gives 257.) `r8 = a - b` =
240.
</details>

**M2.** This is meant to flag "temperature below the limit". Explain why
it gives the wrong answer for negative temperatures, and fix it.

```verilog
logic signed [7:0] temp;     // a temperature, may be negative
logic        [7:0] limit;    // an unsigned limit, 0 to 255
assign too_cold = (temp < limit);
```

<details><summary>Answer</summary>

`temp < limit` has one unsigned operand (`limit`), so the whole
comparison is unsigned. A negative `temp` such as -5 (bit pattern
`11111011`) is treated as 251, and 251 is not less than any `limit` below
252, so `too_cold` is 0 exactly when it should be 1. Positive
temperatures happen to compare correctly, which is why this bug survives
a testbench that never tries a negative value. The fix is to make both
operands signed, with one extra bit so that `limit` stays positive:

```verilog
assign too_cold = (temp < $signed({1'b0, limit}));
```

`{1'b0, limit}` is 9 bits unsigned with a 0 sign bit; `$signed` makes it
signed; `temp` is sign-extended to 9 bits; the compare is now signed and
correct for all values.
</details>

**M3.** Write a module `byte_select` with inputs `logic [31:0] word`,
`logic [1:0] sel` and output `logic [7:0] b` that outputs byte number
`sel` (byte 0 is bits 7:0). Use an indexed part-select. What hardware is
built?

<details><summary>Answer</summary>

```verilog
module byte_select (
    input  logic [31:0] word,
    input  logic [1:0]  sel,
    output logic [7:0]  b
);
    assign b = word[8*sel +: 8];
endmodule
```

Hardware: eight 4-to-1 muxes (one per output bit), each selecting between
the four bytes' corresponding bit, all controlled by `sel`. The `8*sel`
is not a multiplier; the tool sees that `sel` picks one of four
constant-offset slices.
</details>

### Hard

**H1.** Multiply a signed 8-bit `a` by an unsigned 8-bit `b` and produce a
correct signed 16-bit result. Show why the naive `p = a * b` is wrong and
give a correct version. Test with `a = -2`, `b = 200`.

<details><summary>Answer</summary>

Naive: `logic signed [15:0] p; assign p = a * b;`. Because `b` is
unsigned, the multiply is unsigned: `a = -2` is treated as 254, and the
product is 254 * 200 = 50800, not -400.

Correct: make `b` signed without changing its value by adding a zero
sign bit, then multiply:

```verilog
module smul (
    input  logic signed [7:0]  a,
    input  logic        [7:0]  b,
    output logic signed [15:0] p
);
    logic signed [8:0] b_s;
    assign b_s = $signed({1'b0, b});   // 9-bit signed, always non-negative
    assign p   = a * b_s;              // signed 8 x signed 9 -> evaluated at 16 bits (target)
endmodule
```

Now `a` is sign-extended to 16 bits (-2 = 16'hFFFE), `b_s` is
sign-extended to 16 bits (200 = 16'h00C8), and the signed product is
-400 = 16'hFE70. Note the product of a 9-bit and an 8-bit signed number
fits in 17 bits in general, but since `b_s` is at most 255 and `a` is at
least -128, the true range is -32640 to 32385, which fits in 16 bits.
</details>

**H2.** A 32-bit register `r` holds four packed 8-bit fields. Write
assign statements that (a) extract field 2 (bits 23:16) as a signed 8-bit
value, and (b) build a new 32-bit value with field 2 replaced by `new_f`
and every other field unchanged.

<details><summary>Answer</summary>

```verilog
assign f2_s  = $signed(r[23:16]);              // (a) a part-select is unsigned; cast it
assign r_new = {r[31:24], new_f, r[15:0]};     // (b) pure wiring, no gates
```
</details>

## Where this shows up in a real chip

Every company has a coding standard document, typically 30 to 60 pages,
and a large fraction of it is this document's content turned into rules:
ANSI ports only, named connections only, `logic` everywhere, `[N-1:0]`
only, no unsized literals, no signed/unsigned mixing, every parameter
typed, `$clog2` for address widths, no tristate below the pad ring. A
lint tool (Verilator, Spyglass, Ascent Lint) enforces the rules
automatically on every check-in, and a file with a width-mismatch warning
cannot be merged. The reason for the strictness is that these rules
catch bugs that simulation does not: a signed/unsigned mismatch in a
comparator gives the wrong answer only for negative inputs, which the
testbench may never generate, and the bug ships. Silicon bugs cost a
re-spin, which is several million dollars and three months. The width
and sign rules in section 7 are asked in almost every RTL design
interview, usually as "what does this expression evaluate to and why".
