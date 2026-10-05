# Combinational building blocks: the standard parts of a datapath

**What you will learn**
- How to derive the half adder and full adder from their truth tables, chain them into a ripple-carry adder, and speed that up with carry lookahead.
- How subtraction, comparison, and a complete 4-bit ALU (arithmetic logic unit) are built from the adder plus a handful of gates.
- How multiplexers, demultiplexers, decoders, encoders, and priority encoders work, and why the mux is a universal element.
- How logical, arithmetic, and barrel shifters are built.
- How parity generators and seven-segment decoders work, as examples of small "glue" logic.
- For every block: the truth table, a gate-level diagram, and compilable Verilog.

**Prerequisites**
- `01-number-systems.md` (binary addition, two's complement, shifting).
- `03-boolean-algebra.md` (SOP, K-maps, simplification).
- Sections 3, 6, and 9 of `lessons/00-theory/README.md`.

---

## 1. Why these blocks

Every digital chip, from a microcontroller to a GPU (graphics processing unit), is built from a small vocabulary of combinational blocks wired between registers. Adders, muxes, decoders, shifters, comparators: learn perhaps fifteen of them and you can read almost any datapath schematic. Synthesis tools recognise the Verilog operators (`+`, `?:`, `<<`, `==`) and instantiate optimised versions of exactly these blocks. Knowing how they are built lets you predict the area and delay of what you write, and lets you design the blocks that tools do not provide.

Every block below is given three ways: as a truth table or equation (what it does), as a gate diagram (how it is built), and as Verilog (how you write it). All Verilog in this document compiles with `iverilog -g2012`.

---

## 2. Half adder

**Problem**: add two 1-bit numbers. The result can be 0, 1, or 2, which needs two output bits: a sum bit and a carry bit.

### Truth table

```
   a b | sum carry
   0 0 |  0    0
   0 1 |  1    0
   1 0 |  1    0
   1 1 |  0    1
```

Reading the columns: sum is 1 when a and b differ (XOR). carry is 1 when both are 1 (AND).

```
   sum   = a XOR b
   carry = a AND b
```

### Gate diagram

```
   a ----+----|XOR|---- sum
         |    |   |
   b --+-|----|   |
       | |
       | +----|AND|---- carry
       +------|   |
```

### Verilog

```verilog
module half_adder (
    input  wire a,
    input  wire b,
    output wire sum,
    output wire carry
);
    assign sum   = a ^ b;
    assign carry = a & b;
endmodule
```

---

## 3. Full adder

**Problem**: in a multi-bit addition each column receives a carry from the column to its right. So we need to add **three** bits: a, b, and carry-in (cin). The result is 0 to 3, still two output bits: sum and carry-out (cout).

### Truth table

```
   a b cin | sum cout    (a + b + cin as a 2-bit number = cout sum)
   0 0  0  |  0   0      0
   0 0  1  |  1   0      1
   0 1  0  |  1   0      1
   0 1  1  |  0   1      2
   1 0  0  |  1   0      1
   1 0  1  |  0   1      2
   1 1  0  |  0   1      2
   1 1  1  |  1   1      3
```

### Deriving the equations

**sum**: 1 on rows 1, 2, 4, 7. Canonical SOP: a'b'cin + a'b cin' + a b'cin' + a b cin. On a K-map these four cells form a checkerboard with no adjacent pairs, so no simplification into fewer AND terms is possible. But notice the pattern: sum is 1 when an **odd number** of inputs are 1. That is a 3-input XOR:

```
   sum = a XOR b XOR cin
```

Verify row 3 (0,1,1): 0 XOR 1 = 1, 1 XOR 1 = 0. Table says 0. Correct. Row 7 (1,1,1): 1 XOR 1 = 0, 0 XOR 1 = 1. Table says 1. Correct.

**cout**: 1 on rows 3, 5, 6, 7. K-map:

```
             b cin
             00    01    11    10
           +-----+-----+-----+-----+
     a  0  |  0  |  0  |  1  |  0  |
           +-----+-----+-----+-----+
        1  |  0  |  1  |  1  |  1  |
           +-----+-----+-----+-----+
```

Three pairs, all essential: (m3, m7) = b cin, (m5, m7) = a cin, (m6, m7) = a b.

```
   cout = ab + a cin + b cin        (the majority function)
```

A second, equally valid form uses the half-adder pieces: cout = ab + (a XOR b) cin. Proof: if a = b, then a XOR b = 0 and cout = ab; if a differs from b, ab = 0 and cout = cin. Matches the table in both cases. This form lets us build a full adder from two half adders.

### Gate diagram (two half adders plus an OR)

```
                     half adder 1              half adder 2
   a ------+----|XOR|---- p ----+-----|XOR|--------------- sum
           |    |   |           |     |   |
   b ----+-|----|   |     cin --|-----|   |
         | |                    |     |
         | +----|AND|---- g     |     |
         +------|   |     |     +-----|AND|---- p.cin
                          |           |   |         |
                          |     cin --|   |         |
                          |                         |
                          +--------------|OR|-------+---- cout
                                         |  |
                          g -------------|  |
```

The signals p (propagate) and g (generate) get their names in section 5.

### Verilog

```verilog
module full_adder (
    input  wire a,
    input  wire b,
    input  wire cin,
    output wire sum,
    output wire cout
);
    assign sum  = a ^ b ^ cin;
    assign cout = (a & b) | (a & cin) | (b & cin);
endmodule
```

---

## 4. Ripple-carry adder

**Problem**: add two n-bit numbers. Chain n full adders. The carry-out of bit i is the carry-in of bit i + 1. The carry-in of bit 0 is normally 0 (or 1 for subtraction, section 6).

### Block diagram (4 bits)

```
   a3 b3       a2 b2       a1 b1       a0 b0
    |  |        |  |        |  |        |  |
   +-----+     +-----+     +-----+     +-----+
   | FA3 |<-c3-| FA2 |<-c2-| FA1 |<-c1-| FA0 |<- cin
   +-----+     +-----+     +-----+     +-----+
    |  |        |           |           |
  cout s3       s2          s1          s0
```

### Why it is slow

The carry must **ripple** from bit 0 through every stage to reach bit n-1. Each full adder adds roughly two gate delays to the carry path (an AND-OR, or in the p/g form, one AND and one OR). For a 64-bit adder that is about 128 gate delays in the worst case (for example 0xFFFF...F + 1, where the carry travels the whole way). Sum bit 63 cannot be correct until carry 63 arrives.

### Verilog: structural, then behavioural

```verilog
// 4-bit ripple carry adder built from full_adder instances
module rca4 (
    input  wire [3:0] a,
    input  wire [3:0] b,
    input  wire       cin,
    output wire [3:0] sum,
    output wire       cout
);
    wire c1, c2, c3;
    full_adder fa0 (.a(a[0]), .b(b[0]), .cin(cin), .sum(sum[0]), .cout(c1));
    full_adder fa1 (.a(a[1]), .b(b[1]), .cin(c1),  .sum(sum[1]), .cout(c2));
    full_adder fa2 (.a(a[2]), .b(b[2]), .cin(c2),  .sum(sum[2]), .cout(c3));
    full_adder fa3 (.a(a[3]), .b(b[3]), .cin(c3),  .sum(sum[3]), .cout(cout));
endmodule

// The same thing the way you would actually write it. Synthesis picks the structure.
module adder_n #(parameter N = 4) (
    input  wire [N-1:0] a,
    input  wire [N-1:0] b,
    input  wire         cin,
    output wire [N-1:0] sum,
    output wire         cout
);
    assign {cout, sum} = a + b + cin;
endmodule
```

The second form is what you will write 99 percent of the time. The concatenation `{cout, sum}` on the left makes an N+1-bit target so the carry is captured.

---

## 5. Carry-lookahead adder

**Problem**: remove the ripple. Compute all carries directly from the inputs, in parallel.

### Generate and propagate

For each bit i, define:

```
   g_i = a_i AND b_i        generate:  this bit produces a carry regardless of cin
   p_i = a_i XOR b_i        propagate: this bit passes an incoming carry through
```

(Some texts use p_i = a_i OR b_i for the carry equations; either works for carry. XOR is used because it doubles as the sum's first stage.)

Then the carry out of bit i is:

```
   c_{i+1} = g_i + p_i . c_i
```

"A carry comes out of bit i if bit i generates one, or if bit i propagates the carry that came in."

### Unrolling

Now substitute repeatedly, starting from c_0 = cin:

```
   c1 = g0 + p0.c0
   c2 = g1 + p1.c1
      = g1 + p1.(g0 + p0.c0)
      = g1 + p1.g0 + p1.p0.c0
   c3 = g2 + p2.c2
      = g2 + p2.g1 + p2.p1.g0 + p2.p1.p0.c0
   c4 = g3 + p3.c3
      = g3 + p3.g2 + p3.p2.g1 + p3.p2.p1.g0 + p3.p2.p1.p0.c0
```

Read c4: "a carry comes out of bit 3 if bit 3 generates, or bit 2 generates and bit 3 propagates, or bit 1 generates and bits 2 and 3 propagate, or bit 0 generates and bits 1 to 3 propagate, or the carry-in is propagated through all four bits."

Every carry is now a **two-level** SOP function of the p's, g's, and cin. Two gate delays, regardless of position. Plus one level to compute p and g, plus one XOR for the sum: about four gate delays total for any width.

### The cost

c4 needs a 5-input OR of terms up to 5 inputs wide. For a 64-bit adder, c64 would need a 65-input OR of a 65-input AND. That does not fit in a cell library (section 7 of `02-transistors-and-cmos.md`: too many series transistors). So in practice:

- Lookahead is done over **4-bit blocks**.
- Each block also produces a **block generate** G = g3 + p3.g2 + p3.p2.g1 + p3.p2.p1.g0 and a **block propagate** P = p3.p2.p1.p0.
- A second level of lookahead treats the blocks as bits: C_{block+1} = G + P.C_block.
- This hierarchy gives delay proportional to log(n) instead of n. A 64-bit adder is about 3 levels of 4-bit lookahead, around 10 to 12 gate delays instead of 128.

Modern synthesis tools choose among ripple, lookahead, and other parallel-prefix structures (Kogge-Stone, Brent-Kung, Sklansky) based on the timing constraint you give them. Ripple is smallest; Kogge-Stone is fastest and largest.

### Worked example: 4-bit CLA on 1011 + 0110

```
   bit:   3 2 1 0
   a:     1 0 1 1
   b:     0 1 1 0
   g:     0 0 1 0      (a AND b)
   p:     1 1 0 1      (a XOR b)
   cin = 0
```

```
   c1 = g0 + p0.c0 = 0 + 1.0 = 0
   c2 = g1 + p1.g0 + p1.p0.c0 = 1 + 0 + 0 = 1
   c3 = g2 + p2.g1 + p2.p1.g0 + p2.p1.p0.c0 = 0 + 1.1 + 0 + 0 = 1
   c4 = g3 + p3.g2 + p3.p2.g1 + p3.p2.p1.g0 + p3.p2.p1.p0.c0 = 0 + 0 + 1.1.1 + 0 + 0 = 1
   sum_i = p_i XOR c_i:  s0 = 1^0 = 1, s1 = 0^0 = 0, s2 = 1^1 = 0, s3 = 1^1 = 0
```

Result: cout = 1, sum = 0001. Check: 11 + 6 = 17 = 1 0001. Correct.

### Verilog

```verilog
module cla4 (
    input  wire [3:0] a,
    input  wire [3:0] b,
    input  wire       cin,
    output wire [3:0] sum,
    output wire       cout
);
    wire [3:0] g = a & b;
    wire [3:0] p = a ^ b;
    wire [4:0] c;
    assign c[0] = cin;
    assign c[1] = g[0] | (p[0] & c[0]);
    assign c[2] = g[1] | (p[1] & g[0]) | (p[1] & p[0] & c[0]);
    assign c[3] = g[2] | (p[2] & g[1]) | (p[2] & p[1] & g[0]) | (p[2] & p[1] & p[0] & c[0]);
    assign c[4] = g[3] | (p[3] & g[2]) | (p[3] & p[2] & g[1]) | (p[3] & p[2] & p[1] & g[0])
                | (p[3] & p[2] & p[1] & p[0] & c[0]);
    assign sum  = p ^ c[3:0];
    assign cout = c[4];
endmodule
```

---

## 6. Subtractor via two's complement

**Problem**: compute a - b. From `01-number-systems.md` section 11, a - b = a + NOT(b) + 1. So: invert b, feed 1 as carry-in, and use the adder.

To make one circuit that does both add and subtract, XOR each bit of b with a control signal `sub`. When sub = 0, b passes unchanged and cin = 0. When sub = 1, b is inverted and cin = 1.

```
   sub -----+-------------------------------+
            |                               |
   b3 ---|XOR|--+                           |
   b2 ---|XOR|--+--- b_xor ---+             |
   b1 ---|XOR|--+             |             |
   b0 ---|XOR|--+             v             v
                       +-----------------------+
   a ------------------|      n-bit adder      |---- result
                       |  a + b_xor + cin      |---- cout
                       +-----------------------+
```

### Flags

- **cout** with sub = 1 is the "no borrow" signal: 1 means a >= b (unsigned).
- **Signed overflow** = carry into the MSB XOR carry out of the MSB, or equivalently (a_msb XOR result_msb) AND NOT(a_msb XOR b_xor_msb). This is the rule from `01-number-systems.md` section 12.

### Verilog

```verilog
module addsub_n #(parameter N = 4) (
    input  wire [N-1:0] a,
    input  wire [N-1:0] b,
    input  wire         sub,       // 0: a + b,  1: a - b
    output wire [N-1:0] result,
    output wire         cout,      // carry (add) or not-borrow (sub)
    output wire         ovf        // signed overflow
);
    wire [N-1:0] b_x = b ^ {N{sub}};
    assign {cout, result} = a + b_x + sub;
    // overflow: operands (after conditional inversion) same sign, result different sign
    assign ovf = (a[N-1] == b_x[N-1]) && (result[N-1] != a[N-1]);
endmodule
```

---

## 7. Comparator

**Problem**: given a and b, produce eq (a == b), lt (a < b), gt (a > b).

### 1-bit comparator truth table

```
   a b | eq lt gt
   0 0 | 1  0  0
   0 1 | 0  1  0
   1 0 | 0  0  1
   1 1 | 1  0  0
```

```
   eq = a XNOR b = (a XOR b)'
   lt = a' b
   gt = a b'
```

### n-bit equality

a == b when every bit pair is equal: eq = AND over i of (a_i XNOR b_i). A row of XNORs into an AND tree. Depth log2(n).

### n-bit magnitude (unsigned)

Two approaches:

1. **Subtract**: compute a - b with the adder of section 6. If no borrow (cout = 1) and result nonzero, a > b. If borrow (cout = 0), a < b. Reuses hardware, but has adder delay.

2. **Direct**: scan from the MSB. a > b if a_i = 1 and b_i = 0 at the first position where they differ. As an equation for 4 bits:

```
   gt = a3 b3' + (a3 XNOR b3) a2 b2' + (a3 XNOR b3)(a2 XNOR b2) a1 b1' + (a3 XNOR b3)(a2 XNOR b2)(a1 XNOR b1) a0 b0'
```

"Bit 3 decides, or bit 3 ties and bit 2 decides, or bits 3 and 2 tie and bit 1 decides, ...". This is the same structure as carry lookahead and can be built as a tree.

### Signed comparison

For two's complement, flip the MSBs of both operands and then do an unsigned compare. Flipping the sign bit maps the range -8..7 onto 0..15 in order. Or subtract and use (result_msb XOR ovf) as the "less than" flag.

### Verilog

```verilog
module comparator_n #(parameter N = 4) (
    input  wire [N-1:0] a,
    input  wire [N-1:0] b,
    output wire         eq,
    output wire         lt,     // unsigned a < b
    output wire         gt,     // unsigned a > b
    output wire         slt     // signed a < b
);
    assign eq  = (a == b);
    assign lt  = (a < b);
    assign gt  = (a > b);
    assign slt = ($signed(a) < $signed(b));
endmodule
```

Synthesis builds the tree form for `<` and `==`.

---

## 8. Multiplexer

**Problem**: choose one of several inputs and route it to a single output, under control of a select signal. A mux is a digital switch, and the most common block in any datapath.

### 8.1 2:1 mux

```
   sel | y
    0  | a
    1  | b
```

Full truth table and K-map:

```
   sel a b | y
    0  0 0 | 0
    0  0 1 | 0
    0  1 0 | 1
    0  1 1 | 1
    1  0 0 | 0
    1  0 1 | 1
    1  1 0 | 0
    1  1 1 | 1

             a b
             00    01    11    10
           +-----+-----+-----+-----+
   sel  0  |  0  |  0  |  1  |  1  |     group: sel' a
           +-----+-----+-----+-----+
        1  |  0  |  1  |  1  |  0  |     group: sel b
           +-----+-----+-----+-----+
```

```
   y = sel' a + sel b
```

There is also an overlapping group (m3, m7) = ab, which is the consensus term. Adding it makes the mux hazard-free when sel changes while a = b = 1. Standard cells omit it; the synchronous design rule (section 12.5 of `03-boolean-algebra.md`) makes it unnecessary.

### Gate diagram

```
   a ------|AND|----+
   sel -o--|   |    |
                    +--|OR|---- y
   b ------|AND|----+  |  |
   sel ----|   |
```

(The `o` on the top AND's sel input is an inverter bubble.) In a cell library, MUX2 is usually two transmission gates and an inverter, about 6 transistors instead of 12.

### 8.2 4:1 mux

Two select bits choose among four inputs.

```
   s1 s0 | y
    0  0 | d0
    0  1 | d1
    1  0 | d2
    1  1 | d3
```

```
   y = s1's0' d0 + s1's0 d1 + s1 s0' d2 + s1 s0 d3
```

Each product term is "the select decodes to i, AND d_i". So a 4:1 mux is a 2-to-4 decoder (section 10) feeding four AND gates and a 4-input OR.

### 8.3 Mux trees

A 4:1 mux can also be built from three 2:1 muxes:

```
   d0 ---|2:1|
   d1 ---| s0|---+
                 +---|2:1|---- y
   d2 ---|2:1|---+   | s1|
   d3 ---| s0|
```

s0 selects within each pair, s1 selects between the pairs. In general an N:1 mux is a tree of N-1 2:1 muxes with depth log2(N). Wide muxes (32:1, 64:1) are built this way, or as AND-OR structures with one-hot selects, depending on what is faster in the library.

### 8.4 The mux as a universal element

A 2:1 mux can implement any 2-input function by tying its inputs to constants and signals:

```
   AND(a, b):  sel = a, in0 = 0, in1 = b        -> y = a' . 0 + a . b = ab
   OR(a, b):   sel = a, in0 = b, in1 = 1        -> y = a' b + a . 1 = a'b + a = a + b
   NOT(a):     sel = a, in0 = 1, in1 = 0        -> y = a' . 1 + a . 0 = a'
   XOR(a, b):  sel = a, in0 = b, in1 = b'       -> y = a'b + ab'
```

Since NAND is universal and a mux can make NAND (AND then NOT, two muxes), the mux is universal. This is not just a curiosity: an FPGA (field programmable gate array) lookup table is exactly a mux tree whose data inputs are the truth table bits stored in configuration memory. A 4-input LUT is a 16:1 mux with 16 configuration bits as its data inputs and the 4 logic inputs as its select. Every FPGA design you will ever build is muxes selecting truth table entries.

### Verilog

```verilog
module mux2 (
    input  wire a, b, sel,
    output wire y
);
    assign y = sel ? b : a;
endmodule

module mux4 #(parameter W = 8) (
    input  wire [W-1:0] d0, d1, d2, d3,
    input  wire [1:0]   sel,
    output reg  [W-1:0] y
);
    always @(*) begin
        case (sel)
            2'b00: y = d0;
            2'b01: y = d1;
            2'b10: y = d2;
            2'b11: y = d3;
        endcase
    end
endmodule
```

The `case` covers all four values of `sel`, so no `default` is needed and no latch is inferred. For a select that does not cover all values, always add `default`.

---

## 9. Demultiplexer

**Problem**: the reverse of a mux. Route one input to one of several outputs; the others are 0.

### 1:4 demux truth table (with data input d)

```
   s1 s0 | y3 y2 y1 y0
    0  0 |  0  0  0  d
    0  1 |  0  0  d  0
    1  0 |  0  d  0  0
    1  1 |  d  0  0  0
```

```
   y0 = s1' s0' d
   y1 = s1' s0  d
   y2 = s1  s0' d
   y3 = s1  s0  d
```

This is a decoder with d as an enable. Demuxes are rare as named blocks; you will mostly see decoders.

```verilog
module demux4 (
    input  wire       d,
    input  wire [1:0] sel,
    output wire [3:0] y
);
    assign y = d ? (4'b0001 << sel) : 4'b0000;
endmodule
```

---

## 10. Decoder

**Problem**: convert an n-bit binary code into a one-hot output: exactly one of 2^n output lines is 1, the one whose index equals the input. Used for address decoding (which memory row, which register, which peripheral), for instruction decoding, and inside muxes.

### 2-to-4 decoder truth table (with enable)

```
   en a1 a0 | y3 y2 y1 y0
    0  x  x |  0  0  0  0
    1  0  0 |  0  0  0  1
    1  0  1 |  0  0  1  0
    1  1  0 |  0  1  0  0
    1  1  1 |  1  0  0  0
```

```
   y0 = en a1' a0'
   y1 = en a1' a0
   y2 = en a1  a0'
   y3 = en a1  a0
```

### Gate diagram

```
   a1 ----+-----o|AND|---- y0
          |   +-o|   |
   a0 ----|---+  |   |
          |   |  en
          |   |
          +---|-o|AND|---- y1
          |   +--|   |
          |   |  en
          |   |
          +---|--|AND|---- y2
          |   +-o|   |
          |   |  en
          |   |
          +---|--|AND|---- y3
              +--|   |
                 en
```

Each output is one 3-input AND with the right pattern of inverters. A 3-to-8 decoder uses eight 4-input ANDs. Large decoders (say 10-to-1024 for a memory) are built as trees: a 5-to-32 predecoder on the upper bits and a 5-to-32 on the lower bits, then 1024 2-input ANDs. This is the same tree idea as the mux.

```verilog
module decoder #(parameter N = 2) (
    input  wire         en,
    input  wire [N-1:0] a,
    output wire [(1<<N)-1:0] y
);
    assign y = en ? ({{((1<<N)-1){1'b0}}, 1'b1} << a) : {(1<<N){1'b0}};
endmodule
```

---

## 11. Encoder and priority encoder

**Problem**: the reverse of a decoder. Given a one-hot input (exactly one line is 1), output its index in binary.

### 4-to-2 encoder truth table (one-hot inputs only)

```
   i3 i2 i1 i0 | y1 y0
    0  0  0  1 |  0  0
    0  0  1  0 |  0  1
    0  1  0  0 |  1  0
    1  0  0  0 |  1  1
```

```
   y0 = i1 + i3      (inputs whose index has bit 0 set)
   y1 = i2 + i3      (inputs whose index has bit 1 set)
```

Just ORs. The problem: what if two inputs are 1 at once, or none? The plain encoder gives garbage (i1 = i2 = 1 gives y = 11, which claims i3). Hence:

### Priority encoder

Output the index of the **highest** set input, and a `valid` flag that is 0 if no input is set.

```
   i3 i2 i1 i0 | y1 y0 valid
    0  0  0  0 |  x  x   0
    0  0  0  1 |  0  0   1
    0  0  1  x |  0  1   1
    0  1  x  x |  1  0   1
    1  x  x  x |  1  1   1
```

```
   y1    = i3 + i2
   y0    = i3 + i2' i1
   valid = i3 + i2 + i1 + i0
```

Derivation of y0: y0 = 1 when the winner is index 3 or index 1. Index 3 wins whenever i3 = 1. Index 1 wins when i1 = 1 and neither i3 nor i2 is set: i3' i2' i1. So y0 = i3 + i3' i2' i1. By the simplification identity (x + x'y = x + y), i3 + i3' (i2' i1) = i3 + i2' i1.

Priority encoders are everywhere: interrupt controllers (which interrupt to service first), arbiters (which requester gets the bus), leading-zero counters in floating-point units, and the "find first set bit" instruction in CPUs.

```verilog
module priority_encoder4 (
    input  wire [3:0] i,
    output reg  [1:0] y,
    output reg        valid
);
    always @(*) begin
        valid = 1'b1;
        casez (i)
            4'b1???: y = 2'd3;
            4'b01??: y = 2'd2;
            4'b001?: y = 2'd1;
            4'b0001: y = 2'd0;
            default: begin y = 2'd0; valid = 1'b0; end
        endcase
    end
endmodule
```

`casez` treats `?` as a don't-care in the patterns. The first matching item wins, which gives the priority for free.

---

## 12. Shifters

### 12.1 Fixed shifts are wiring

A shift by a constant is just renaming wires. `y = x << 2` for 8-bit x is:

```
   y[7] = x[5], y[6] = x[4], ..., y[2] = x[0], y[1] = 0, y[0] = 0
```

No gates at all.

### 12.2 Variable shifts: the barrel shifter

**Problem**: shift by an amount given on a bus, in one combinational step. A **barrel shifter** does it with log2(n) stages of 2:1 muxes. Stage k shifts by 2^k if bit k of the shift amount is set.

8-bit logical left shift by amt[2:0]:

```
   x[7:0]
     |
   +------------------------------+
   | stage 0: if amt[0], shift 1  |   8 muxes: y0[i] = amt[0] ? x[i-1] : x[i]   (x[-1] = 0)
   +------------------------------+
     |
   +------------------------------+
   | stage 1: if amt[1], shift 2  |   8 muxes: y1[i] = amt[1] ? y0[i-2] : y0[i]
   +------------------------------+
     |
   +------------------------------+
   | stage 2: if amt[2], shift 4  |   8 muxes: y2[i] = amt[2] ? y1[i-4] : y1[i]
   +------------------------------+
     |
   y[7:0]
```

Any shift from 0 to 7 is a combination of 1, 2, 4. Total: 3 stages x 8 muxes = 24 muxes, depth 3. A 32-bit barrel shifter is 5 stages x 32 muxes. Depth log2(n) regardless of shift amount.

**Worked example**: x = 0000 0110, amt = 5 = 101.

```
   stage 0 (amt[0] = 1): shift by 1 -> 0000 1100
   stage 1 (amt[1] = 0): no shift   -> 0000 1100
   stage 2 (amt[2] = 1): shift by 4 -> 1100 0000
```

Result 1100 0000. Check: 6 << 5 = 192 = 1100 0000. Correct.

### 12.3 Logical vs arithmetic right shift

- **Logical**: shift in 0s from the left.
- **Arithmetic**: shift in copies of the MSB (sign extension) so negative numbers stay negative and the shift acts as division by 2^k rounding toward negative infinity. Same barrel structure; the fill value is x[MSB] instead of 0.

### 12.4 Rotate

Bits shifted out one end come back in the other. Used in cryptography (many hash and cipher algorithms) and in some CPU instruction sets. Same barrel, with the fill coming from the bits being shifted out.

### Verilog

```verilog
module shifter #(parameter W = 8, parameter LOGW = 3) (
    input  wire [W-1:0]    x,
    input  wire [LOGW-1:0] amt,
    input  wire [1:0]      mode,   // 00: logical left, 01: logical right,
                                   // 10: arithmetic right, 11: rotate left
    output reg  [W-1:0]    y
);
    always @(*) begin
        case (mode)
            2'b00: y = x << amt;
            2'b01: y = x >> amt;
            2'b10: y = $signed(x) >>> amt;
            2'b11: y = (x << amt) | (x >> (W - amt));
        endcase
    end
endmodule
```

Synthesis builds the barrel shifter from the operators. For a rotate, when amt = 0, `x >> W` is 0 in Verilog (shift by full width gives zero), so the OR gives x. Correct.

---

## 13. A 4-bit ALU

**Problem**: one block that performs any of several operations on two operands, chosen by an opcode. This is the heart of a CPU's execution stage.

### Specification

```
   op[2:0] | operation        | result
   --------+------------------+---------------------
    000    | ADD              | a + b
    001    | SUB              | a - b
    010    | AND              | a & b
    011    | OR               | a | b
    100    | XOR              | a ^ b
    101    | SLT (set if less)| (signed a < b) ? 1 : 0
    110    | SLL (shift left) | a << b[1:0]
    111    | SRL (shift right)| a >> b[1:0]

   flags: zero (result == 0), carry, overflow, negative (result[3])
```

### Structure

```
   a ----+--------------------------------------------+
   b ----|--+-----------------------------------------|--+
         |  |                                         |  |
         |  |   +--------------------------+          |  |
         +--|-->|  add/sub (section 6)     |--- sum --|--|---+
         +--|-->|  sub = op[0] & ~op[1] & ~op[2]     |  |   |
            |   +--------------------------+  cout ovf|  |   |
            |                                         |  |   |
         +--|-->|AND|--- a&b -----------------------------|---+
         +--+-->|OR |--- a|b -----------------------------|---+     +-------+
         +--+-->|XOR|--- a^b -----------------------------|---+---->| 8:1   |--- result
            |                                             |   |     | mux   |
            +-->|SLT from sum msb and ovf|--- slt --------|---+     | (op)  |
            |                                             |   |     +-------+
            +-->|shifter|--- shl, shr ----------------------|---+
                                                          |
   zero = ~|result,  negative = result[3]
```

The adder and subtractor share hardware (the XOR-conditioned b). Every operation is computed in parallel every cycle; the mux picks the one asked for. That wastes power (unused units still toggle) but is simple; real CPUs gate the operands of unused units to hold them still.

### SLT from the subtractor

signed a < b is true when a - b is negative, which is when result_msb = 1, **except** when the subtraction overflowed, in which case the sign is wrong and the true answer is the opposite. So slt = sum[3] XOR ovf.

Check: a = -8 (1000), b = 1 (0001). a - b = -9, does not fit. Subtractor: 1000 + 1110 + 1 = 1 0111, sum = 0111 (positive), ovf = 1 (negative minus positive gave positive). slt = 0 XOR 1 = 1. Correct, -8 < 1.

### Verilog

```verilog
module alu4 (
    input  wire [3:0] a,
    input  wire [3:0] b,
    input  wire [2:0] op,
    output reg  [3:0] result,
    output wire       zero,
    output wire       carry,
    output wire       ovf,
    output wire       negative
);
    wire        sub  = (op == 3'b001) | (op == 3'b101);   // SUB and SLT both subtract
    wire [3:0]  b_x  = b ^ {4{sub}};
    wire [3:0]  sum;
    assign {carry, sum} = a + b_x + sub;
    assign ovf  = (a[3] == b_x[3]) && (sum[3] != a[3]);
    wire        slt  = sum[3] ^ ovf;

    always @(*) begin
        case (op)
            3'b000: result = sum;
            3'b001: result = sum;
            3'b010: result = a & b;
            3'b011: result = a | b;
            3'b100: result = a ^ b;
            3'b101: result = {3'b000, slt};
            3'b110: result = a << b[1:0];
            3'b111: result = a >> b[1:0];
            default: result = 4'b0000;
        endcase
    end

    assign zero     = (result == 4'b0000);
    assign negative = result[3];
endmodule
```

### Testbench

```verilog
module tb_alu4;
    reg  [3:0] a, b;
    reg  [2:0] op;
    wire [3:0] result;
    wire zero, carry, ovf, negative;
    alu4 dut (.a(a), .b(b), .op(op), .result(result), .zero(zero),
              .carry(carry), .ovf(ovf), .negative(negative));
    initial begin
        a = 4'd7;  b = 4'd5;  op = 3'b000; #1 $display("7+5   = %d c=%b v=%b", result, carry, ovf);
        a = 4'd5;  b = 4'd7;  op = 3'b001; #1 $display("5-7   = %d (%b) n=%b", result, result, negative);
        a = 4'd7;  b = 4'd1;  op = 3'b000; #1 $display("7+1   = %d v=%b (signed overflow)", result, ovf);
        a = 4'b1000; b = 4'd1; op = 3'b101; #1 $display("-8<1  slt=%0d", result);
        a = 4'd3;  b = 4'd2;  op = 3'b110; #1 $display("3<<2  = %b", result);
        a = 4'hA;  b = 4'h6;  op = 3'b010; #1 $display("A&6   = %h", result);
        a = 4'd6;  b = 4'd6;  op = 3'b001; #1 $display("6-6   = %d zero=%b", result, zero);
        $finish;
    end
endmodule
```

Expected:

```
7+5   = 12 c=0 v=1
5-7   = 14 (1110) n=1
7+1   =  8 v=1 (signed overflow)
-8<1  slt=1
3<<2  = 1100
A&6   = 2
6-6   =  0 zero=1
```

Note "7+5 = 12" reports v=1 because in 4-bit **signed** terms 7 + 5 = 12 exceeds +7. The unsigned result 12 is fine (carry = 0). Which flag matters depends on whether the program treats the values as signed. The ALU computes both and lets the instruction decide.

---

## 14. Parity generator and checker

**Problem**: detect single-bit errors in transmitted or stored data. Append one **parity bit** so that the total number of 1s is even (even parity) or odd (odd parity). The receiver recounts; a mismatch means a bit flipped.

### Truth table for 3 data bits, even parity

```
   d2 d1 d0 | p    (p makes the count of 1s in d2 d1 d0 p even)
    0  0  0 | 0
    0  0  1 | 1
    0  1  0 | 1
    0  1  1 | 0
    1  0  0 | 1
    1  0  1 | 0
    1  1  0 | 0
    1  1  1 | 1
```

p = 1 when the data has an odd number of 1s. That is XOR of all bits.

```
   p = d2 XOR d1 XOR d0
```

### Gate diagram (8-bit, as a tree)

```
   d0 --|XOR|--+
   d1 --|   |  +--|XOR|--+
   d2 --|XOR|--+  |   |  |
   d3 --|   |     |   |  +--|XOR|---- p
   d4 --|XOR|--+  |   |  |  |   |
   d5 --|   |  +--|XOR|--+  |   |
   d6 --|XOR|--+            |   |
   d7 --|   |               |   |
```

Depth 3 for 8 bits, versus depth 7 for a chain. Associativity of XOR (T9 in `03-boolean-algebra.md`) makes the tree valid.

### Checker

The receiver XORs all data bits and the parity bit. Result 0 means OK (for even parity); 1 means error. It cannot say which bit, and it cannot detect two flipped bits (they cancel). For that you need Hamming codes or ECC (error correcting code), which are several parity bits over overlapping subsets.

```verilog
module parity_gen #(parameter W = 8) (
    input  wire [W-1:0] d,
    output wire         p_even   // makes {d, p_even} have an even number of 1s
);
    assign p_even = ^d;          // unary XOR reduction
endmodule

module parity_check #(parameter W = 8) (
    input  wire [W-1:0] d,
    input  wire         p,
    output wire         error
);
    assign error = ^{d, p};
endmodule
```

---

## 15. Seven-segment decoder

**Problem**: display a hex digit on a seven-segment LED display. Each segment a to g is an LED; the decoder turns a 4-bit value into 7 segment enables.

```
        a
      -----
   f |     | b
     |  g  |
      -----
   e |     | c
     |     |
      -----
        d
```

### Truth table (1 = segment on)

```
   in  | a b c d e f g
   0   | 1 1 1 1 1 1 0
   1   | 0 1 1 0 0 0 0
   2   | 1 1 0 1 1 0 1
   3   | 1 1 1 1 0 0 1
   4   | 0 1 1 0 0 1 1
   5   | 1 0 1 1 0 1 1
   6   | 1 0 1 1 1 1 1
   7   | 1 1 1 0 0 0 0
   8   | 1 1 1 1 1 1 1
   9   | 1 1 1 1 0 1 1
   A   | 1 1 1 0 1 1 1
   b   | 0 0 1 1 1 1 1
   C   | 1 0 0 1 1 1 0
   d   | 0 1 1 1 1 0 1
   E   | 1 0 0 1 1 1 1
   F   | 1 0 0 0 1 1 1
```

### Deriving one segment by K-map

Take segment a, with inputs w x y z (w is the MSB). a = 1 for 0, 2, 3, 5, 6, 7, 8, 9, A, C, E, F. a = 0 for 1, 4, b, d.

```
                yz
                00    01    11    10
              +-----+-----+-----+-----+
      wx  00  |  1  |  0  |  1  |  1  |     0  1  3  2
              +-----+-----+-----+-----+
          01  |  0  |  1  |  1  |  1  |     4  5  7  6
              +-----+-----+-----+-----+
          11  |  1  |  0  |  1  |  1  |     C  d  F  E
              +-----+-----+-----+-----+
          10  |  1  |  1  |  0  |  1  |     8  9  b  A
              +-----+-----+-----+-----+
```

Find the largest groups first, then cover what is left:

- **w z'** (rows 11 and 10, columns 00 and 10): covers C, E, 8, A.
- **x' z'** (the four corners, wrapping): covers 0, 2, 8, A.
- **w' y** (rows 00 and 01, columns 11 and 10): covers 3, 2, 7, 6.
- **x y** (rows 01 and 11, columns 11 and 10): covers 7, 6, F, E.
- Still uncovered: 5 and 9. Digit 5 (m5) pairs with 7 to give **w' x z**. Digit 9 (m9) pairs with 8 to give **w x' y'** (its other neighbours d and b are 0).

Final: a = w z' + x' z' + w' y + x y + w' x z + w x' y'. Six terms. Check a zero: digit 4 (0100) has w = 0, x = 1, y = 0, z = 0: w z' = 0, x' z' = 0, w' y = 0, x y = 0, w' x z = 0, w x' y' = 0. Correct, segment a is off for 4. Real decoders are done by the synthesis tool from the case statement; the point here is that each segment is an ordinary 4-variable function and you now have the tools to build any of them by hand.

### Verilog

```verilog
module seven_seg (
    input  wire [3:0] in,
    output reg  [6:0] seg     // {a, b, c, d, e, f, g}, 1 = on
);
    always @(*) begin
        case (in)
            4'h0: seg = 7'b1111110;
            4'h1: seg = 7'b0110000;
            4'h2: seg = 7'b1101101;
            4'h3: seg = 7'b1111001;
            4'h4: seg = 7'b0110011;
            4'h5: seg = 7'b1011011;
            4'h6: seg = 7'b1011111;
            4'h7: seg = 7'b1110000;
            4'h8: seg = 7'b1111111;
            4'h9: seg = 7'b1111011;
            4'hA: seg = 7'b1110111;
            4'hB: seg = 7'b0011111;
            4'hC: seg = 7'b1001110;
            4'hD: seg = 7'b0111101;
            4'hE: seg = 7'b1001111;
            4'hF: seg = 7'b1000111;
            default: seg = 7'b0000000;
        endcase
    end
endmodule
```

Many physical displays are **common anode**, meaning a segment lights when driven **low**. Then invert: `assign seg_n = ~seg;`. Check the datasheet of the board.

---

## 16. Pitfalls

1. **Losing the carry.** `wire [3:0] s = a + b;` drops the carry. Use `{cout, s} = a + b`.

2. **Incomplete case without default.** In an `always @(*)` block, if some input value assigns no output, the tool infers a latch to "remember" the old value. Always cover every case or add `default`. (More on this in `05-sequential-logic.md` and `06-finite-state-machines.md`.)

3. **Plain encoder with multiple inputs set.** Gives a wrong index silently. Use a priority encoder and a valid flag.

4. **Mux select width.** A 4:1 mux needs a 2-bit select. If you write `case (sel)` with a 3-bit sel and only 4 items, add `default`.

5. **Mixing signed compare into an unsigned ALU.** `a < b` is unsigned unless both are signed. SLT needs `$signed()` or the subtractor-plus-overflow method.

6. **Shifting by the full width.** `x >> 8` on an 8-bit x is 0 in Verilog, but on some CPUs the shift amount is taken modulo the width. Know which behaviour your block needs.

7. **Assuming ripple carry is always too slow.** For narrow adders (8 bits or less) or relaxed clocks, ripple is smallest and fine. Let the tool choose, and only force a structure when timing fails.

8. **Building a comparator as a subtractor when only equality is needed.** Equality is a cheap XNOR-AND tree. A subtractor for `==` wastes area and delay.

9. **Forgetting the enable on a decoder.** A decoder without an enable always asserts one output. Address decoders in particular must be silent when no access is happening.

10. **Seven-segment polarity.** Common-anode displays need inverted outputs. A display showing the "complement" of the digit is this bug.

---

## 17. Exercises

Answers in section 18.

### Easy

**E1.** Write the truth table for a 3-input majority function and show it is the full adder's carry-out.

**E2.** Trace 0110 + 0111 through a 4-bit ripple-carry adder, listing the carry into and out of each stage and each sum bit.

**E3.** For a 2:1 mux with y = sel' a + sel b, show which constants to tie to the inputs to make it compute NOR(a, b) using two muxes.

**E4.** Write the equations for a 3-to-8 decoder's outputs y5 and y6.

**E5.** For the 4-bit ALU, give the values of result, carry, ovf, zero, and negative for a = 1100, b = 0100, op = SUB.

### Medium

**M1.** For a 4-bit CLA, compute p, g, c1 to c4, and sum for a = 1111, b = 0001, cin = 0. Then state how many gate delays this takes versus the ripple adder, counting p/g as 1 level, each carry as 2 levels (AND then OR), and sum as 1 more.

**M2.** Derive the equations for a 4-bit unsigned magnitude comparator's lt output in the "scan from MSB" style, and count the number of 2-input gate equivalents.

**M3.** Design an 8:1 mux as a tree of 2:1 muxes. Draw it, state its depth, and count the muxes. Then give the SOP form of an 8:1 mux and count its AND gate inputs.

**M4.** Design a 3-bit barrel rotator (rotate left by 0 to 7 for 8-bit data). Draw the three stages and trace x = 1000 0001, amt = 3.

**M5.** Derive the seven-segment equation for segment g (the middle bar) via K-map. It is on for 2, 3, 4, 5, 6, 8, 9, A, b, d, E, F.

**M6.** Write a Verilog module for an 8-to-3 priority encoder with a valid output, using `casez`. Then write a testbench that checks input 8'b0010_0100 gives 5.

### Hard

**H1.** Derive the block generate G and block propagate P for a 4-bit CLA block in terms of p0..p3 and g0..g3, and then write the carry equations for a 16-bit adder made of four such blocks using a second-level lookahead unit. Count the depth in gate levels.

**H2.** Show how to build a 4-bit ALU's SLT (signed less than) using only the subtractor's outputs (sum msb, ovf) and prove the formula slt = sum_msb XOR ovf is correct for all four sign combinations of a and b.

**H3.** A 4-input LUT in an FPGA is a 16:1 mux whose data inputs are configuration bits. Show the configuration bits (as a 16-bit hex value, with bit i corresponding to input combination i = {d, c, b, a}) needed to implement (a) a 4-input AND, (b) the full adder's carry-out with the fourth input unused, (c) a 2:1 mux with select on input a, data on b and c, d unused.

**H4.** Design a 4-bit "leading zero counter": output the number of leading zeros (0 to 4) in a 4-bit input. Give the truth table, use a K-map or priority-encoder reasoning to derive the outputs, and write the Verilog. Explain why this is essentially a priority encoder.

**H5.** A ripple-carry adder's worst-case delay grows linearly with width; a CLA's grows logarithmically but has fanout problems (p and g signals drive many gates). Explain, using the fanout model from `02-transistors-and-cmos.md` section 10, why for a 64-bit adder the parallel-prefix structures (Kogge-Stone, Brent-Kung) exist and what each trades off. You do not need to draw them; describe the principle.

---

## 18. Answers

<details>
<summary>Click to expand answers</summary>

### Easy

**E1.**
```
   a b c | maj
   0 0 0 |  0
   0 0 1 |  0
   0 1 0 |  0
   0 1 1 |  1
   1 0 0 |  0
   1 0 1 |  1
   1 1 0 |  1
   1 1 1 |  1
```
Compare with the full adder's cout column (rows 3, 5, 6, 7 are 1): identical. maj = ab + ac + bc.

**E2.** a = 0110, b = 0111, cin = 0.
```
   stage 0: 0 + 1 + 0 = 1, c1 = 0, s0 = 1
   stage 1: 1 + 1 + 0 = 2, c2 = 1, s1 = 0
   stage 2: 1 + 1 + 1 = 3, c3 = 1, s2 = 1
   stage 3: 0 + 0 + 1 = 1, c4 = 0, s3 = 1
```
sum = 1101 = 13, cout = 0. Check: 6 + 7 = 13.

**E3.** OR(a, b): mux1 with sel = a, in0 = b, in1 = 1, output t = a + b. NOT(t): mux2 with sel = t, in0 = 1, in1 = 0, output t'. So NOR = mux2(sel = mux1(sel = a, in0 = b, in1 = 1), in0 = 1, in1 = 0).

**E4.** y5 = en a2 a1' a0 (5 = 101). y6 = en a2 a1 a0' (6 = 110).

**E5.** a = 1100 (12 unsigned, -4 signed), b = 0100 (4). SUB: b_x = 1011, cin = 1. 1100 + 1011 + 1 = 1 1000. result = 1000, carry = 1 (no borrow, a >= b unsigned: 12 >= 4). ovf: a[3] = 1, b_x[3] = 1 (same), result[3] = 1 (same as a), so ovf = 0. Signed: -4 - 4 = -8 = 1000, fits. zero = 0, negative = 1.

### Medium

**M1.** a = 1111, b = 0001. g = 0001, p = 1110. cin = 0.
c1 = g0 + p0.c0 = 1 + 0 = 1.
c2 = g1 + p1.g0 + p1.p0.c0 = 0 + 1.1 + 0 = 1.
c3 = g2 + p2.g1 + p2.p1.g0 + ... = 0 + 0 + 1.1.1 + 0 = 1.
c4 = g3 + p3.g2 + p3.p2.g1 + p3.p2.p1.g0 + ... = 0 + 0 + 0 + 1.1.1.1 + 0 = 1.
sum = p XOR c[3:0] = 1110 XOR 1111 = 0001. cout = 1. Result 1 0000 = 16 = 15 + 1. Correct.
Delay: p/g 1 level, carry 2 levels (AND then OR, all carries in parallel), sum XOR 1 level: 4 levels. Ripple: p/g 1 level, then 4 stages x 2 levels for the carry chain = 8, plus 1 for the final sum: 10 levels. For 4 bits the gain is modest; for 32 bits it is 4 versus 66.

**M2.** Let e_i = a_i XNOR b_i. lt = a3' b3 + e3 a2' b2 + e3 e2 a1' b1 + e3 e2 e1 a0' b0. Gate count: 4 XNORs (e3, e2, e1; e0 not needed), 4 "a_i' b_i" ANDs (each with an inverter), the products e3 a2'b2 (1 AND), e3 e2 a1'b1 (2 ANDs), e3 e2 e1 a0'b0 (3 ANDs, though e3 e2 can be shared, so 2 new), a 4-input OR (3 two-input equivalents). Roughly 3 XNOR + 4 inverters + 4 + 1 + 2 + 2 ANDs + 3 ORs, about 19 two-input gate equivalents.

**M3.** 8:1 tree: level 1 has four 2:1 muxes controlled by s0 (pairs d0/d1, d2/d3, d4/d5, d6/d7). Level 2 has two muxes controlled by s1. Level 3 has one mux controlled by s2. Total 7 muxes, depth 3. SOP: y = OR over i of (decode_i AND d_i), 8 product terms each with 4 literals (3 select literals plus d_i), so 32 AND inputs plus an 8-input OR.

**M4.** Rotate left stages: stage k rotates by 2^k if amt[k]. y0[i] = amt[0] ? x[(i-1) mod 8] : x[i]. Trace x = 1000 0001, amt = 3 = 011.
Stage 0 (amt[0] = 1): rotate by 1: 0000 0011.
Stage 1 (amt[1] = 1): rotate by 2: 0000 1100.
Stage 2 (amt[2] = 0): no change: 0000 1100.
Check: rotating 1000 0001 left by 3: bits move 3 positions left, the top three bits (100) wrap to the bottom: 0000 1 100 -> 0000 1100. Correct.

**M5.** g = 1 for 2, 3, 4, 5, 6, 8, 9, A, b, d, E, F; g = 0 for 0, 1, 7, C.
```
                yz
                00    01    11    10
              +-----+-----+-----+-----+
      wx  00  |  0  |  0  |  1  |  1  |     0  1  3  2
              +-----+-----+-----+-----+
          01  |  1  |  1  |  0  |  1  |     4  5  7  6
              +-----+-----+-----+-----+
          11  |  0  |  1  |  1  |  1  |     C  d  F  E
              +-----+-----+-----+-----+
          10  |  1  |  1  |  1  |  1  |     8  9  b  A
              +-----+-----+-----+-----+
```
Groups: row 10 (all): w x'. Column 10 (all): y z'. m4, m5 pair with... rows 01, and 11 col 01: m5, m13: x y' z. m4, m5: w' x y'. m3, m2: w' x' y. m13, m15, m9, m11: w z. m15, m14: w x y.
Cover: w x' (8,9,A,b) + y z' (2,6,E,A) + w' x y' (4,5) + w' x' y (3,2) + w z (9,b,d,F). Check every 1: 2 ok, 3 ok, 4 ok, 5 ok, 6 ok, 8 ok, 9 ok, A ok, b ok, d ok (w z), E ok, F ok (w z). Check 0s: 0: none. 1: none. 7 (0111): w'x y' no, y z' no, w' x' y no (x=1), w z no. C (1100): w x' no, y z' no (y=0), w z no. Good. g = w x' + y z' + w' x y' + w' x' y + w z.

**M6.**
```verilog
module priority_encoder8 (
    input  wire [7:0] i,
    output reg  [2:0] y,
    output reg        valid
);
    always @(*) begin
        valid = 1'b1;
        casez (i)
            8'b1???????: y = 3'd7;
            8'b01??????: y = 3'd6;
            8'b001?????: y = 3'd5;
            8'b0001????: y = 3'd4;
            8'b00001???: y = 3'd3;
            8'b000001??: y = 3'd2;
            8'b0000001?: y = 3'd1;
            8'b00000001: y = 3'd0;
            default: begin y = 3'd0; valid = 1'b0; end
        endcase
    end
endmodule

module tb_pe8;
    reg  [7:0] i;
    wire [2:0] y;
    wire       valid;
    priority_encoder8 dut (.i(i), .y(y), .valid(valid));
    initial begin
        i = 8'b0010_0100; #1;
        if (y == 3'd5 && valid) $display("PASS y=%d", y);
        else                    $display("FAIL y=%d valid=%b", y, valid);
        i = 8'b0000_0000; #1;
        if (!valid) $display("PASS valid=0"); else $display("FAIL");
        $finish;
    end
endmodule
```

### Hard

**H1.** G = g3 + p3 g2 + p3 p2 g1 + p3 p2 p1 g0. P = p3 p2 p1 p0. For 16 bits with blocks 0 to 3 (block k covers bits 4k to 4k+3), let C0 = cin and:
C1 = G0 + P0 C0
C2 = G1 + P1 G0 + P1 P0 C0
C3 = G2 + P2 G1 + P2 P1 G0 + P2 P1 P0 C0
C4 = G3 + P3 G2 + P3 P2 G1 + P3 P2 P1 G0 + P3 P2 P1 P0 C0
Each block then computes its internal carries from its own p, g and its C_k, and its sums. Depth: p/g (1) + block G/P (2) + second-level C (2) + internal carries from C_k (2) + sum XOR (1) = 8 levels for 16 bits. A 64-bit adder adds one more level of lookahead: about 10 levels.

**H2.** Let d = a - b computed in n bits. Four cases:
- a >= 0, b >= 0: no overflow possible (|d| <= max), ovf = 0, and sign of d is correct: slt = d_msb. Formula gives d_msb XOR 0 = d_msb. Correct.
- a < 0, b < 0: same, no overflow, slt = d_msb. Correct.
- a < 0, b >= 0: true answer is a < b, slt = 1. If no overflow, d is negative, d_msb = 1, formula gives 1. If overflow (d too negative to fit), d_msb reads 0 (wrong sign), ovf = 1, formula gives 0 XOR 1 = 1. Correct in both.
- a >= 0, b < 0: true answer a > b, slt = 0. If no overflow, d positive, d_msb = 0, formula 0. If overflow (d too positive), d_msb reads 1, ovf = 1, formula 1 XOR 1 = 0. Correct.
So slt = d_msb XOR ovf in every case.

**H3.** Bit i of the configuration is the function value for input combination i, where i = {d, c, b, a} as a 4-bit number (d is bit 3).
(a) 4-input AND: only combination 1111 = 15 gives 1. Config = bit 15 only = 16'h8000.
(b) carry-out = majority(a, b, c), d unused. For each i, output is 1 when at least two of a, b, c are 1, regardless of d. Combinations with {c,b,a} in {3, 5, 6, 7}: i = 3, 5, 6, 7 (d = 0) and 11, 13, 14, 15 (d = 1). Bits: 3, 5, 6, 7, 11, 13, 14, 15. Low byte: bits 3,5,6,7 = 1110 1000 = 0xE8. High byte: bits 11,13,14,15 relative to bit 8: 3,5,6,7 again = 0xE8. Config = 16'hE8E8.
(c) y = a ? c : b. For each i: if a = 0, y = b; if a = 1, y = c. Enumerate {d,c,b,a}: i=0 (0000): a=0,b=0: 0. i=1 (0001): a=1,c=0: 0. i=2 (0010): a=0,b=1: 1. i=3 (0011): a=1,c=0: 0. i=4 (0100): a=0,b=0: 0. i=5 (0101): a=1,c=1: 1. i=6 (0110): a=0,b=1: 1. i=7 (0111): a=1,c=1: 1. Low byte bits 2,5,6,7 = 1110 0100 = 0xE4. d unused so high byte identical: 0xE4. Config = 16'hE4E4.

**H4.** Truth table (x3 is MSB):
```
   x3 x2 x1 x0 | lzc
   1  ?  ?  ?  |  0
   0  1  ?  ?  |  1
   0  0  1  ?  |  2
   0  0  0  1  |  3
   0  0  0  0  |  4
```
Output needs 3 bits (0 to 4). Reasoning: this is a priority encoder that finds the highest set bit at position p and outputs 3 - p, with the all-zero case giving 4. So lzc[2] = x3' x2' x1' x0' (the only case giving 4). For the other cases, index = 3 - p: p = 3 -> 0 (000), p = 2 -> 1 (001), p = 1 -> 2 (010), p = 0 -> 3 (011). lzc[1] = x3' x2' (x1 + x0) = x3' x2' (x1 + x0). lzc[0] = x3' x2 + x3' x2' x1' x0 = x3'(x2 + x2' x1' x0) = x3' (x2 + x1' x0).
```verilog
module lzc4 (input wire [3:0] x, output reg [2:0] lzc);
    always @(*) begin
        casez (x)
            4'b1???: lzc = 3'd0;
            4'b01??: lzc = 3'd1;
            4'b001?: lzc = 3'd2;
            4'b0001: lzc = 3'd3;
            default: lzc = 3'd4;
        endcase
    end
endmodule
```

**H5.** In the flat CLA, the signal p0 appears in every carry equation c1 to c64, and so must drive a huge number of gate inputs. From the fanout model, delay grows linearly with the number of loads, so a "two-level" carry is not really two gate delays: the driver of p0 sees fanout in the hundreds and is very slow, and buffering it adds levels back. Also the 65-input gates do not exist. Parallel-prefix adders solve both problems by computing (G, P) pairs over ranges of bits in a tree, where each node combines two adjacent ranges with a fixed small operator: (G_hi, P_hi) o (G_lo, P_lo) = (G_hi + P_hi G_lo, P_hi P_lo). Kogge-Stone uses log2(n) levels with every node having fanout 2 and every carry available at the end, but needs about n log2(n) nodes and lots of wiring: fastest, biggest, most power. Brent-Kung uses about 2n nodes in 2 log2(n) - 1 levels with minimal fanout and wiring: smaller and lower power but roughly twice the depth. Sklansky is log2(n) levels with fewer nodes than Kogge-Stone but some nodes have high fanout, so it sits in between. Synthesis tools pick among these by the timing target; a designer only needs to know that a faster adder costs area and power, and that the reason is fanout and wiring, not just gate count.

</details>

---

## 19. Where this shows up in a real chip

Open the block diagram of any CPU core and you will see these blocks by name. The execute stage contains an ALU that is exactly section 13 scaled to 32 or 64 bits, with the adder implemented as a parallel-prefix structure chosen by synthesis, a barrel shifter from section 12, and comparators from section 7 feeding the branch unit. The register file's read ports are wide muxes (32:1 or 64:1, one per port) selected by the register number, and its write port is a decoder that enables exactly one row. The instruction decoder is a large set of AND terms over the opcode bits, which is section 10 generalised. The interrupt controller and the bus arbiter are priority encoders from section 11. The memory controller's address decoding is a tree of decoders. Floating-point units use leading-zero counters (exercise H4) to normalise results, and the bit-serial parts of cryptographic accelerators are rotators. Even a simple microcontroller peripheral like a UART (universal asynchronous receiver transmitter) is a shift register plus a parity generator from section 14.

Synthesis tools ship with libraries of these blocks (often called "DesignWare" or "ChipWare" in commercial tools) that are pre-optimised for each structure and width, and when you write `a + b` or `a < b` the tool selects among them based on your timing constraints. That is why you write the operator and not the gates. But when the tool's choice does not meet timing, or when the block does not exist (a custom saturating adder, a specialised comparator, a mux with unusual encoding), you build it from the pieces in this document, and you reason about its delay in terms of gate levels and fanout exactly as in the worked examples above.
