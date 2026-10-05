# Design patterns: the building blocks every chip is made of

**What you will learn**
- The dozen RTL idioms that make up almost every synchronous design:
  registers, counters, edge detectors, debouncers, muxes, pipelines,
  handshakes, FIFOs, memories and register files.
- How to write each one so that synthesis builds exactly what you mean.
- Reset strategy: synchronous versus asynchronous, and why you never gate a
  clock by hand.
- How to organise a design into files and modules, and how to name things.

**Prerequisites**
- `docs/02-verilog/03-always-blocks-and-procedural-code.md`.
- Comfortable with `always_ff`, `always_comb`, parameters and generate.

All examples build with `iverilog -g2012`. Every module here is
synthesizable.

---

## 1. The register

The single most common structure. A bank of D flip-flops with a reset and
an enable.

```verilog
// reg_re.v : register with reset and enable
module reg_re #(
    parameter int W = 8
) (
    input  logic         clk,
    input  logic         rst_n,     // active-low asynchronous reset
    input  logic         en,        // clock enable
    input  logic [W-1:0] d,
    output logic [W-1:0] q
);
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)   q <= '0;
        else if (en)  q <= d;
        // no final else: q holds. This is NOT a latch, because we are in
        // always_ff: "hold" is what a flip-flop does by definition.
    end
endmodule
```

Hardware per bit:

```
          +-----+        +----------+
   d ---->| 1   |        |  D    Q  |----+----> q
          | mux |------->|          |    |
     +--->| 0   |        |  >  RSTn |    |
     |    +-----+        +--+----+--+    |
     |       ^              |    |       |
     |      en             clk  rst_n    |
     +-----------------------------------+
```

The enable is a mux in front of the D input feeding back Q. In a real
cell library there is often a dedicated "DFF with enable" cell that
absorbs the mux. Either way, this is what `else if (en)` means.

"Hold" is free in `always_ff` and forbidden in `always_comb`. That
asymmetry is the whole difference between a flop and a latch.

## 2. The counter

```verilog
// counter.v : up counter with synchronous clear, enable, and wrap at a limit
module counter #(
    parameter int W = 8
) (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         clr,       // synchronous clear, higher priority than en
    input  logic         en,
    input  logic [W-1:0] limit,     // counts 0..limit then wraps
    output logic [W-1:0] count,
    output logic         wrap       // 1 for one cycle when the counter wraps
);
    logic at_limit;
    assign at_limit = (count == limit);

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n)        count <= '0;
        else if (clr)      count <= '0;
        else if (en) begin
            if (at_limit)  count <= '0;
            else           count <= count + 1'b1;
        end
    end

    assign wrap = en && at_limit;      // combinational: true in the cycle the wrap happens
endmodule
```

Points to notice:

- `count + 1'b1`, not `count + 1`. The literal `1` is 32 bits, which makes
  the adder 32 bits wide before truncation. Synthesis would optimise it
  away, but lint tools warn, and the sized version says what you mean.
- Priority order inside the block: reset, then clear, then enable. The
  first true condition wins. This is exactly the `if/else if` priority
  chain, and it is what you want here.
- The `wrap` pulse is combinational from the current state. If you need
  it registered (it usually should be, so that it is glitch-free), add a
  flop: `always_ff ... wrap_q <= en && at_limit;`.

A down counter is `count - 1'b1` with `at_limit` becoming `(count == 0)`.
A counter that stops instead of wrapping omits the `at_limit` branch and
uses `else if (en && !at_limit)`.

## 3. Edge detector

Detect the cycle in which a signal goes from 0 to 1. Fundamental for
turning a level (button held down) into a single event (button pressed).

```verilog
// edge_det.v
module edge_det (
    input  logic clk,
    input  logic rst_n,
    input  logic sig,
    output logic rise,     // 1 for one cycle after sig goes 0 -> 1
    output logic fall      // 1 for one cycle after sig goes 1 -> 0
);
    logic sig_q;
    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n) sig_q <= 1'b0;
        else        sig_q <= sig;

    assign rise =  sig & ~sig_q;
    assign fall = ~sig &  sig_q;
endmodule
```

```
   clk    _|~|_|~|_|~|_|~|_|~|_|~|_
   sig    ____/~~~~~~~~~~~\________
   sig_q  ________/~~~~~~~~~~~\____      (sig delayed one cycle)
   rise   ____/~~~\________________      sig & ~sig_q
   fall   ______________/~~~\______      ~sig & sig_q
```

One flop and two gates. The input `sig` must already be synchronous to
`clk` (it must come from a flop clocked by `clk`, or through a
synchroniser). If it comes straight from a pin, see section 4.

## 4. Debouncer (and synchroniser)

A mechanical button bounces: for a few milliseconds after you press it,
the contact opens and closes dozens of times. A debouncer waits until the
input has been stable for a fixed time before passing the change on.

An external signal also has a second problem: it is not aligned to the
clock, so it can change right at the edge and put a flop into a
**metastable** state (output neither 0 nor 1 for a while). The cure is
two flops in series (a **synchroniser**), which gives the first flop a
whole cycle to resolve. Every signal that enters the clock domain from
outside goes through one.

```verilog
// debounce.v : 2-flop synchroniser + stability counter
module debounce #(
    parameter int STABLE_CYCLES = 1000    // e.g. 10 ms at 100 kHz, or set from clock freq
) (
    input  logic clk,
    input  logic rst_n,
    input  logic btn_in,       // raw, asynchronous, bouncy
    output logic btn_out       // clean, synchronous
);
    // Synchroniser: never use btn_in directly after this.
    logic sync1, sync2;
    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n) {sync2, sync1} <= 2'b00;
        else        {sync2, sync1} <= {sync1, btn_in};

    // Count how long sync2 has differed from the output.
    localparam int CW = $clog2(STABLE_CYCLES + 1);
    logic [CW-1:0] stable_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            stable_cnt <= '0;
            btn_out    <= 1'b0;
        end else if (sync2 == btn_out) begin
            stable_cnt <= '0;                         // no change pending
        end else if (stable_cnt == STABLE_CYCLES - 1) begin
            btn_out    <= sync2;                      // stable long enough: accept
            stable_cnt <= '0;
        end else begin
            stable_cnt <= stable_cnt + 1'b1;
        end
    end
endmodule
```

The `{sync2, sync1} <= {sync1, btn_in}` line is a two-stage shift
register written as a single concatenated assignment. It is a common
idiom; make sure you can read it.

## 5. Clock enables versus gated clocks

You will be tempted to write "only clock this register when needed":

```verilog
// WRONG. Do not do this.
logic gated_clk;
assign gated_clk = clk & en;
always_ff @(posedge gated_clk) q <= d;
```

Why this is wrong:

1. `en` changes at some arbitrary time relative to `clk`. If `en` goes
   high while `clk` is high, `gated_clk` produces a short pulse, a
   **glitch**, and the flop may capture garbage.
2. The AND gate adds delay to the clock, so this flop's clock arrives
   later than every other flop's. The timing tool now has to analyse
   **clock skew** between domains you did not intend to create.
3. Every clock in the design must be identified to the timing tool and
   the clock tree synthesis tool. A clock made from an AND gate in the
   middle of the logic is invisible to them until it causes a failure.

Instead, use a **clock enable**: the `else if (en)` from section 1. The
clock reaches every flop unchanged, and `en` controls a mux on the data.

```
   WRONG:  clk --[AND]-- gated_clk --> flop clock       (glitchy, unanalysable)
             en --+

   RIGHT:  clk ------------------------> flop clock     (clean)
           en ---> mux select on D      (ordinary logic, timed normally)
```

Real chips do gate clocks, for power: an idle block's clock is stopped so
its flops do not toggle. But this is done by the **synthesis tool**, which
recognises the `if (en)` pattern on a bank of registers and inserts a
special glitch-free "integrated clock gating" cell, or by a dedicated
clock-control module written by the clocking expert on the team. Never by
an `&` in RTL.

## 6. Reset: synchronous versus asynchronous

### 6.1 The two forms in code

```verilog
// Asynchronous, active-low. Reset takes effect immediately, without a clock.
always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) q <= '0;
    else        q <= d;

// Synchronous, active-high. Reset takes effect at the next clock edge.
always_ff @(posedge clk)
    if (rst)    q <= '0;
    else        q <= d;
```

The hardware differs: an asynchronous reset uses the flip-flop's dedicated
reset pin (every library has DFFs with async clear). A synchronous reset
is just a mux in front of D that selects the reset value, using an
ordinary flop.

| | Asynchronous | Synchronous |
|---|---|---|
| Works without a clock | Yes. Essential at power-up when the clock may not be running. | No. |
| Reset is in the data path | No, so no extra logic delay. | Yes, one mux level. |
| Glitch on the reset net | Resets the chip. Dangerous. | Filtered by the clock: harmless unless present at the edge. |
| Reset **release** timing | Must be synchronised (section 6.2). | Automatically synchronous. |
| Timing analysis | Extra "recovery/removal" checks on the reset pin. | Ordinary setup/hold on the mux. |
| Area | Async-reset flops are slightly larger. | Ordinary flops, plus a mux (usually absorbed). |

### 6.2 Reset release and the reset synchroniser

An asynchronous reset asserts immediately, which is fine: everything goes
to its reset state regardless of the clock. But when it **releases**, if
the release happens close to a clock edge, some flops see the edge with
reset gone and some see it with reset still on. The chip comes out of
reset with half its state one cycle ahead of the other half. This is a
genuine, common silicon bug.

The fix is universal: **assert asynchronously, release synchronously**.

```verilog
// rst_sync.v : reset synchroniser. Input: raw async reset. Output: clean reset.
module rst_sync (
    input  logic clk,
    input  logic rst_n_in,      // asynchronous, from the pin or power-on circuit
    output logic rst_n_out      // asserts immediately, releases on a clock edge
);
    logic r1;
    always_ff @(posedge clk or negedge rst_n_in)
        if (!rst_n_in) {rst_n_out, r1} <= 2'b00;      // assert: instant
        else           {rst_n_out, r1} <= {r1, 1'b1}; // release: 2 clocks after input releases
endmodule
```

Every clock domain has one of these; every `rst_n` used by `always_ff`
blocks comes from one. The raw pin is never used directly.

### 6.3 Reset strategy for this course

- Asynchronous active-low reset, named `rst_n`, on every register that
  holds control state (counters, state machines, valid flags, pointers).
- Data registers that are always written before they are read (a
  pipeline data register whose `valid` is reset) may omit reset. This
  saves area and, more importantly, reduces the fan-out of the reset
  net. Beginners should reset everything until they can prove otherwise.
- Memories (arrays) are never reset. Resetting a 1024-entry array means
  1024 reset connections into what should be a compact RAM block, and
  the RAM will not be inferred.
- Reset is always the first `if` in the block. Nothing else is inside the
  reset branch except constant assignments.

## 7. Mux styles

Four ways to write a mux, each producing a different structure.

```verilog
// (a) Ternary: 2:1. Chain for priority.
assign y = sel ? a : b;

// (b) case: N:1 parallel mux, balanced tree of 2:1 muxes.
always_comb
    case (sel)
        2'd0: y = a;  2'd1: y = b;  2'd2: y = c;  default: y = d;
    endcase

// (c) Array indexing: same as case, when inputs are in an array.
logic [7:0] src [4];
assign y = src[sel];

// (d) AND-OR with a one-hot select: no mux tree, one AND per input and one wide OR.
//     Fastest and smallest when sel is already one-hot (e.g. from a state machine).
assign y = ({8{sel_oh[0]}} & a) |
           ({8{sel_oh[1]}} & b) |
           ({8{sel_oh[2]}} & c) |
           ({8{sel_oh[3]}} & d);
```

Use (a) for two inputs, (b) or (c) for a binary-encoded select, and (d)
when the select is one-hot. Do not use a chain of ternaries for a large
mux; it becomes a priority chain N deep.

## 8. Priority versus parallel logic

When several conditions could be true at once, the code must say which
wins. `if / else if` chains and `casez` are **priority**: first true
wins, and the hardware is a chain. `case` with exclusive constant items
and AND-OR with one-hot selects are **parallel**: the hardware is flat
and fast, but the code is only correct if the conditions really are
exclusive.

```
   Priority (if/else if):           Parallel (case, one-hot):

   cond0 --> mux --+                cond0 --> AND --+
   cond1 --> mux --+--> ... --> y   cond1 --> AND --+--> OR --> y
   cond2 --> mux --+                cond2 --> AND --+
   (depth grows with N)             (depth is log N)
```

Rule: write priority logic when the inputs can overlap and you care
which wins (interrupt priority, a bus arbiter). Write parallel logic
when they cannot overlap (a decoded opcode, a one-hot state). If you
write `if/else if` for something that is exclusive, you get an
unnecessarily deep chain; if you write a parallel form for something
that can overlap, you get the OR of two answers, which is garbage.

## 9. Pipelining a datapath

A **pipeline** splits a long combinational path into stages separated
by registers, so that the clock period only has to cover one stage.
Throughput goes up (one result per cycle); latency goes up (N cycles
from input to output).

Unpipelined multiply-accumulate: one stage, slow clock.

```verilog
// mac_1stage.v
module mac_1stage (
    input  logic        clk, rst_n,
    input  logic [7:0]  a, b,
    input  logic [15:0] c,
    output logic [16:0] y          // a*b + c : 16 bits + 16 bits needs 17
);
    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n) y <= '0;
        else        y <= a * b + c;      // multiplier AND adder in one cycle
endmodule
```

Two-stage version: multiply in stage 1, add in stage 2.

```verilog
// mac_2stage.v
module mac_2stage (
    input  logic        clk, rst_n,
    input  logic        in_valid,
    input  logic [7:0]  a, b,
    input  logic [15:0] c,
    output logic        out_valid,
    output logic [16:0] y
);
    // Stage 1 registers
    logic [15:0] prod_s1;
    logic [15:0] c_s1;          // c must be delayed to stay aligned with its product
    logic        valid_s1;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_s1 <= 1'b0;
        end else begin
            valid_s1 <= in_valid;
        end
    end
    always_ff @(posedge clk) begin           // data: no reset needed, valid guards it
        prod_s1 <= a * b;
        c_s1    <= c;
    end

    // Stage 2 registers
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) out_valid <= 1'b0;
        else        out_valid <= valid_s1;
    end
    always_ff @(posedge clk) begin
        y <= prod_s1 + c_s1;
    end
endmodule
```

```
   a,b --->[ * ]---> prod_s1 --->[ + ]---> y
   c ----------------> c_s1 -------^
   in_valid ---------> valid_s1 ----------> out_valid

   stage 1 (one cycle)   |   stage 2 (one cycle)
```

The rules of pipelining:

1. Every piece of data that a later stage needs must be **registered
   along** with the rest (`c_s1`). Forgetting this is the most common
   pipeline bug: stage 2 adds the current `c` to the previous cycle's
   product.
2. A `valid` bit travels with the data, so the consumer knows which
   output cycles carry real results.
3. Stage boundaries are chosen to balance delay. If the multiplier
   takes 3 ns and the adder 1 ns, the clock is limited by 3 ns; splitting
   the multiplier itself would be the next step.
4. If the pipeline can be stalled (the consumer is not ready), every
   stage needs an enable, which is the handshake in section 10.

## 10. The valid/ready handshake

The standard way to move data between two blocks that may each be busy.
The producer raises `valid` when it has data; the consumer raises `ready`
when it can accept; a **transfer** happens on any clock edge where both
are high.

```
   clk    _|~|_|~|_|~|_|~|_|~|_|~|_|~|_
   valid  ____/~~~~~~~~~~~~~~~\________
   ready  ________/~~~\___/~~~~~~~\____
   data   ----<   D0    X D1 >---------
   xfer            ^        ^              (two transfers: D0, D1)
```

The rules (from the AXI standard, which everybody copies):

- `valid` must not depend on `ready` in the same cycle (no combinational
  path from ready to valid). Otherwise two blocks that both wait for the
  other deadlock.
- `ready` **may** depend on `valid` combinationally.
- Once `valid` is high, it must stay high, with the same `data`, until
  `ready` is seen. The producer may not withdraw an offer.

A register slice (one pipeline stage with handshake) is the most reused
module in any bus-based design:

```verilog
// vr_reg.v : one-entry buffer with valid/ready on both sides
module vr_reg #(
    parameter int W = 8
) (
    input  logic         clk, rst_n,
    // upstream
    input  logic         in_valid,
    output logic         in_ready,
    input  logic [W-1:0] in_data,
    // downstream
    output logic         out_valid,
    input  logic         out_ready,
    output logic [W-1:0] out_data
);
    // We can accept a new word if the buffer is empty, or if it is being drained this cycle.
    assign in_ready = !out_valid || out_ready;

    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)        out_valid <= 1'b0;
        else if (in_ready) out_valid <= in_valid;   // load or clear

    always_ff @(posedge clk)
        if (in_valid && in_ready) out_data <= in_data;
endmodule
```

Trace it: buffer empty (`out_valid=0`), so `in_ready=1`. Producer offers
D0 with `in_valid=1`: at the edge, `out_valid` becomes 1 and `out_data`
becomes D0. Now `in_ready = out_ready`. If the consumer is not ready,
the producer waits. When `out_ready=1`, the buffer drains and, in the
same cycle, can accept the next word. Full throughput, one cycle of
latency.

## 11. Synchronous FIFO

A **FIFO** (first in, first out) is a queue in hardware: a memory, a
write pointer, a read pointer, and full/empty logic. It decouples a
producer and consumer that run at different rates (in the same clock
domain; a cross-domain FIFO is a much harder design covered later).

The classic pointer trick: make each pointer one bit wider than needed
to address the memory. The low bits address the memory; the extra top
bit tells full from empty.

- **Empty**: pointers are equal (including the top bit). Nothing written
  since last read.
- **Full**: low bits equal but top bits differ. The write pointer has
  lapped the read pointer exactly once.

```verilog
// sync_fifo.v : DEPTH must be a power of 2.
module sync_fifo #(
    parameter int W     = 8,
    parameter int DEPTH = 16
) (
    input  logic                    clk, rst_n,
    input  logic                    wr_en,
    input  logic [W-1:0]            wr_data,
    output logic                    full,
    input  logic                    rd_en,
    output logic [W-1:0]            rd_data,
    output logic                    empty,
    output logic [$clog2(DEPTH):0]  count       // 0 .. DEPTH
);
    localparam int AW = $clog2(DEPTH);

    logic [W-1:0] mem [DEPTH];                  // the storage
    logic [AW:0]  wr_ptr, rd_ptr;               // one extra bit each

    assign empty = (wr_ptr == rd_ptr);
    assign full  = (wr_ptr[AW] != rd_ptr[AW]) && (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]);
    assign count = wr_ptr - rd_ptr;             // works across the wrap because of the extra bit

    logic do_wr, do_rd;
    assign do_wr = wr_en && !full;              // ignore writes when full
    assign do_rd = rd_en && !empty;             // ignore reads when empty

    // Memory write: no reset (memories are never reset).
    always_ff @(posedge clk)
        if (do_wr) mem[wr_ptr[AW-1:0]] <= wr_data;

    // Pointers: reset.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
        end else begin
            if (do_wr) wr_ptr <= wr_ptr + 1'b1;
            if (do_rd) rd_ptr <= rd_ptr + 1'b1;
        end
    end

    // Read: combinational, "first word fall through". rd_data shows the
    // head of the queue whenever !empty; rd_en pops it.
    assign rd_data = mem[rd_ptr[AW-1:0]];
endmodule
```

```
             wr_ptr                 rd_ptr
               |                      |
               v                      v
   mem: [ ][ ][X][X][X][X][X][X][X][ ][ ][ ][ ][ ][ ][ ]
                ^--- written, not yet read ---^

   count = wr_ptr - rd_ptr = 7
```

Points:

- Writing when full or reading when empty is silently ignored here. Many
  designs instead make that an error flag. Either way the pointer must
  not move.
- Simultaneous read and write when full or empty both work: when full,
  the write is blocked but the read proceeds, so next cycle there is
  space. That is correct behaviour.
- The combinational read means `rd_data` is a mux over `DEPTH` entries.
  For a large FIFO you would register the read (adding one cycle of
  latency) so that the memory can be a real RAM block, which has a
  registered read port.
- `DEPTH` must be a power of 2 for the pointer arithmetic to wrap
  cleanly. Guard it: `if (DEPTH != 2**AW) $error("DEPTH must be a power of 2");`
  inside an `initial` block is accepted by most tools as an elaboration
  check.

## 12. Memory inference: RAM and ROM

### 12.1 RAM

A synthesis tool recognises this exact pattern as a memory and maps it
to a RAM block (in an FPGA) or a compiled SRAM macro (in an ASIC, via a
separate memory compiler; synthesis will otherwise build it from flops,
which is enormous above a few hundred bits).

```verilog
// ram_sp.v : single-port RAM, synchronous read, read-before-write
module ram_sp #(
    parameter int W     = 32,
    parameter int DEPTH = 256
) (
    input  logic                     clk,
    input  logic                     we,
    input  logic [$clog2(DEPTH)-1:0] addr,
    input  logic [W-1:0]             wdata,
    output logic [W-1:0]             rdata
);
    logic [W-1:0] mem [DEPTH];

    always_ff @(posedge clk) begin
        if (we) mem[addr] <= wdata;
        rdata <= mem[addr];          // nonblocking: reads the OLD value at addr
    end
endmodule
```

**Read-before-write semantics.** If `we=1` and you read the same `addr`
in the same cycle, `rdata` gets the value that was in the memory
**before** the write, because both are nonblocking assignments evaluated
against pre-edge state. This is called read-before-write (or "read
old data"). Physical SRAMs commonly behave this way, so this is the safe
default.

If you want **write-first** (read returns the new data), write it
explicitly with a bypass:

```verilog
always_ff @(posedge clk) begin
    if (we) mem[addr] <= wdata;
    rdata <= we ? wdata : mem[addr];     // bypass the write data
end
```

Rules for RAM inference:
- No reset on the array. A reset loop turns it into flip-flops.
- One write port per `always_ff` block; a second write port in the same
  block is fine for dual-port RAM but check the target's capabilities.
- Registered read (`rdata <= mem[addr]`) maps to any RAM. Combinational
  read (`assign rdata = mem[addr]`) maps only to "distributed" or
  flop-based memory and is fine for small arrays (a register file or a
  small FIFO).
- Do not read or write with a partial bit-select (`mem[addr][7:0] <= x`)
  unless the target supports byte enables; check.

### 12.2 ROM

A read-only memory is a constant lookup table. Two ways to write it:

```verilog
// rom_case.v : combinational ROM from a case statement. Synthesizes to gates.
module rom_case (
    input  logic [3:0] addr,
    output logic [7:0] data
);
    always_comb
        case (addr)
            4'h0: data = 8'd0;   4'h1: data = 8'd49;  4'h2: data = 8'd90;  4'h3: data = 8'd117;
            4'h4: data = 8'd127; 4'h5: data = 8'd117; 4'h6: data = 8'd90;  4'h7: data = 8'd49;
            4'h8: data = 8'd0;   4'h9: data = 8'd207; 4'hA: data = 8'd166; 4'hB: data = 8'd139;
            4'hC: data = 8'd129; 4'hD: data = 8'd139; 4'hE: data = 8'd166; default: data = 8'd207;
        endcase        // a 16-entry sine table, 8-bit two's complement
endmodule
```

For large tables, an array initialised from a file with
`initial $readmemh("table.hex", mem);` and a registered read is the FPGA
way (the bitstream holds the contents). For ASIC, the contents are given
to the memory compiler and the RTL has a behavioural model. Both are
beyond this document; the `case` form is what you use for anything up to
a few hundred entries.

## 13. Register file

A CPU's register file is a small multi-port memory: typically two read
ports and one write port, with register 0 hardwired to zero (the RISC-V
convention).

```verilog
// regfile.v : 32 x 32-bit, 2 read ports, 1 write port, x0 reads as 0
module regfile #(
    parameter int W = 32,
    parameter int N = 32
) (
    input  logic                 clk,
    input  logic                 we,
    input  logic [$clog2(N)-1:0] waddr,
    input  logic [W-1:0]         wdata,
    input  logic [$clog2(N)-1:0] raddr1, raddr2,
    output logic [W-1:0]         rdata1, rdata2
);
    logic [W-1:0] regs [N];

    always_ff @(posedge clk)
        if (we && waddr != '0) regs[waddr] <= wdata;     // never write x0

    // Combinational read: the CPU needs the operands in the same cycle.
    assign rdata1 = (raddr1 == '0) ? '0 : regs[raddr1];
    assign rdata2 = (raddr2 == '0) ? '0 : regs[raddr2];
endmodule
```

This is 32 x 32 = 1024 flops plus two 32:1 muxes of 32 bits each. It is
the right structure for a small core. Large cores use custom multi-port
SRAM cells. There is no reset; the CPU is expected never to read a
register before writing it (and `x0` is handled explicitly).

## 14. Parameterised width and depth

Every module above takes `W` and, where it applies, `DEPTH` or `N`. The
habits that make this work:

- Derive every address width with `$clog2`. Never write `[3:0]` for a
  16-entry address; write `[$clog2(DEPTH)-1:0]`.
- Use `'0` and `'1` for reset values and masks, so they are always the
  right width.
- Use `1'b1` for increments.
- Use `{W{1'b0}}` or `'0`, never `0`, for wide constants.
- Test the module at two very different parameter values (say W=1 and
  W=64, DEPTH=2 and DEPTH=1024). Off-by-one errors in width arithmetic
  hide at the default and show up at the extremes.

## 15. Hierarchical design and module organisation

### 15.1 One module per file, file named after the module

`counter.v` contains `module counter`. `sync_fifo.v` contains
`module sync_fifo`. Every tool, script and colleague depends on this. A
file with two modules will eventually be the file nobody can find.

### 15.2 Directory layout

A typical block:

```
   uart/
     rtl/
       uart_top.v        top of this block: instantiates and wires the pieces
       uart_tx.v
       uart_rx.v
       uart_baud_gen.v
       uart_fifo.v       (or reuse a common sync_fifo)
     tb/
       uart_tb.v
       uart_tests.hex    stimulus files
     Makefile
     README.md
```

Leaf modules (`uart_tx`) contain the actual `always` blocks. The top
module (`uart_top`) contains **only instantiations and wires**, no
logic. This makes the top level a readable block diagram, and it means
every piece of logic has exactly one home, testable on its own.

```
   uart_top
   +------------------------------------------------------+
   |  +--------------+    +----------+    +------------+  |
   |  | uart_baud_gen|--->| uart_tx  |--->|            |  |
   |  +--------------+ |  +----------+    |  pins      |  |
   |                   |  +----------+    |            |  |
   |                   +->| uart_rx  |<---|            |  |
   |                      +----------+    +------------+  |
   |  +--------------+         |                          |
   |  |  uart_fifo   |<--------+                          |
   |  +--------------+                                    |
   +------------------------------------------------------+
```

### 15.3 Naming conventions

There is no universal standard, but this one is close to what most
companies use and is what the rest of these docs follow:

| Thing | Convention | Examples |
|---|---|---|
| Module | `lower_snake_case`, prefixed with block name | `uart_tx`, `sync_fifo` |
| File | Same as module, `.v` or `.sv` | `uart_tx.v` |
| Instance | `u_` + something descriptive | `u_tx`, `u_fifo_rx` |
| Signal | `lower_snake_case` | `wr_ptr`, `data_valid` |
| Active-low signal | suffix `_n` | `rst_n`, `cs_n` |
| Registered version of x | suffix `_q` (or `_r`) | `sig_q`, `valid_q` |
| Next-state / D input of a register | suffix `_d` (or `_next`) | `count_d` |
| Pipeline stage k | suffix `_s1`, `_s2` | `prod_s1` |
| Clock | `clk`, or `clk_<domain>` | `clk`, `clk_usb` |
| Parameter / localparam | `UPPER_SNAKE_CASE` | `W`, `DEPTH`, `ADDR_W` |
| Constant (state name, opcode) | `UPPER_SNAKE_CASE` | `OP_ADD`, `ST_IDLE` |
| Generate block | `g_` + name | `g_fa`, `g_par` |
| Port ordering | clocks/resets first, then inputs, then outputs; group by interface | |

Consistency matters more than the specific choice. If you can look at a
signal name in a waveform and know whether it is a flop output, a
combinational signal, active-low, and which pipeline stage it belongs
to, the convention is doing its job.

### 15.4 Top-level integration

The chip top module `chip_top` (or `soc_top`) follows the same rule: only
instances and wires. It instantiates the reset synchroniser, the clock
generation block, each functional block, and the pad ring. Its testbench
is the "system test". Because it has no logic, its correctness is a
matter of wiring, which is verified by a connectivity check (a lint or
formal step) as much as by simulation.

A small complete example of a top that composes patterns from this
document:

```verilog
// blink_top.v : a button-controlled counter with a debounced input and a clean reset
module blink_top (
    input  logic       clk,
    input  logic       rst_n_pin,      // raw reset from a pin
    input  logic       btn_pin,        // raw button
    output logic [3:0] led
);
    logic rst_n, btn, btn_rise, unused_fall;

    rst_sync u_rst (.clk(clk), .rst_n_in(rst_n_pin), .rst_n_out(rst_n));

    debounce #(.STABLE_CYCLES(1000)) u_db (
        .clk(clk), .rst_n(rst_n), .btn_in(btn_pin), .btn_out(btn)
    );

    edge_det u_edge (
        .clk(clk), .rst_n(rst_n), .sig(btn), .rise(btn_rise), .fall(unused_fall)
    );

    counter #(.W(4)) u_cnt (
        .clk(clk), .rst_n(rst_n), .clr(1'b0), .en(btn_rise),
        .limit(4'd15), .count(led), .wrap()
    );
endmodule
```

Each press of the button advances the LED count by one. No logic in the
top; every behaviour lives in a leaf module with its own testbench.

## Pitfalls

**Gating a clock with a gate.** Glitches and untimeable clocks. Use an
enable.

**Using the raw reset pin.** Reset release races. Use a synchroniser.

**Resetting a memory array.** Turns it into thousands of flops. Never
reset memories.

**Forgetting to pipeline the side data.** Stage 2 uses stage 1's inputs
from the wrong cycle. Every operand travels with its stage.

**Combinational path from ready to valid.** Deadlock or combinational
loops when two such blocks face each other.

**FIFO depth not a power of 2.** The pointer wrap trick breaks. Either
force a power of 2 or write explicit wrap logic.

**Expecting write-first from a RAM.** The default pattern is
read-before-write. Add a bypass if you need write-first, and make the
testbench check the same-address case.

**A `case`-based ROM without a `default`.** Latch.

**Logic in the top module.** Nowhere to test it in isolation. Push it
into a leaf.

**`logic x = expr;` as if it were a continuous assign.** A declaration
initialiser runs once at time 0 (simulation only) and does nothing in
ASIC synthesis. `assign x = expr;` is the continuous version. This is a
subtle SystemVerilog trap: `wire x = expr;` **is** continuous.

## Exercises

### Easy

**E1.** Modify `counter` to count down, wrapping from 0 to `limit`.

<details><summary>Answer</summary>

Replace `at_limit` with `at_zero = (count == '0)`, and the update with
`if (at_zero) count <= limit; else count <= count - 1'b1;`. `wrap`
becomes `en && at_zero`.
</details>

**E2.** Draw the waveform of `sig`, `sig_q`, `rise`, `fall` for the edge
detector when `sig` is high for exactly one clock cycle.

<details><summary>Answer</summary>

```
   clk    _|~|_|~|_|~|_|~|_
   sig    ____/~~~\________
   sig_q  ________/~~~\____
   rise   ____/~~~\________
   fall   ________/~~~\____
```

`rise` and `fall` are each one cycle wide, back to back.
</details>

**E3.** In `vr_reg`, what are `in_ready`, `out_valid` and `out_data`
after reset? After one cycle with `in_valid=1, in_data=7, out_ready=0`?
After a further cycle with `in_valid=1, in_data=9, out_ready=0`?

<details><summary>Answer</summary>

After reset: `out_valid=0`, so `in_ready=1`; `out_data` is `x`
(unreset, which is fine because `out_valid=0`). After cycle 1:
`out_valid=1`, `out_data=7`, and now `in_ready = out_ready = 0`. After
cycle 2: nothing changes, because `in_ready=0` blocked the second word;
`out_data` is still 7. The producer must keep offering 9 until
`out_ready` goes high.
</details>

### Medium

**M1.** Add a registered read to `sync_fifo` (one cycle of read latency)
so that `rd_data` is valid the cycle after `rd_en`. What else has to
change so that a consumer knows when `rd_data` is valid?

<details><summary>Answer</summary>

```verilog
always_ff @(posedge clk)
    if (do_rd) rd_data <= mem[rd_ptr[AW-1:0]];
always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) rd_valid <= 1'b0;
    else        rd_valid <= do_rd;
```

Add an output `rd_valid`. The consumer now uses `rd_valid` instead of
`!empty` to know that `rd_data` holds a popped word. `empty` still
gates `do_rd`.
</details>

**M2.** Write a 3-stage pipeline that computes `(a + b) * c` for 8-bit
inputs, with a valid bit, and no stall. State the width of every
register.

<details><summary>Answer</summary>

Stage 1: `sum_s1 <= a + b` (9 bits), `c_s1 <= c` (8 bits), `v_s1 <=
in_valid`. Stage 2: `prod_s2 <= sum_s1 * c_s1` (17 bits), `v_s2 <=
v_s1`. Stage 3: `y <= prod_s2` (17 bits), `out_valid <= v_s2`. (Stage 3
is just a register; it exists so that the output is registered, which
is a common interface requirement. If not required, two stages
suffice.) The key discipline: `c` is delayed one stage to stay with its
sum.
</details>

**M3.** Explain why `assign full = (count == DEPTH);` would be a
perfectly valid alternative in `sync_fifo`, and why the pointer-bit
version is still preferred in fast designs.

<details><summary>Answer</summary>

`count = wr_ptr - rd_ptr` is exact because of the extra bit, so
comparing it with `DEPTH` is correct. But `count` is the output of a
subtractor, and `full` would then be a comparator after a subtractor:
two arithmetic delays on a signal that gates every write. The pointer
comparison is a simple equality on the low bits and an XOR on the top
bit, which is faster. In a FIFO running at the design's maximum clock,
`full` and `empty` are often the critical path, so the cheaper form is
used.
</details>

### Hard

**H1.** Design a `ram_dp` with one write port and one **independent**
read port (different address), both synchronous. Then explain what
happens in your model when the read and write addresses are equal in the
same cycle, and why a real dual-port SRAM might behave differently.

<details><summary>Answer</summary>

```verilog
module ram_dp #(parameter int W = 32, parameter int DEPTH = 256) (
    input  logic                     clk,
    input  logic                     we,
    input  logic [$clog2(DEPTH)-1:0] waddr, raddr,
    input  logic [W-1:0]             wdata,
    output logic [W-1:0]             rdata
);
    logic [W-1:0] mem [DEPTH];
    always_ff @(posedge clk) begin
        if (we) mem[waddr] <= wdata;
        rdata <= mem[raddr];
    end
endmodule
```

When `waddr == raddr` with `we=1`, the model returns the **old** value
(read-before-write), because the read samples `mem[raddr]` before the
nonblocking write lands. A physical dual-port SRAM has separate read and
write circuitry accessing the same bit cell at the same moment; many
vendors specify the read result as **undefined** in this "collision"
case, or require the addresses to differ. The RTL therefore must either
guarantee no same-cycle collision (typical for a FIFO, where full/empty
prevent it) or add explicit bypass logic and a testbench check. This is
one of the places where "it simulated fine" is not enough: read the
memory's datasheet.
</details>

**H2.** A colleague's design has an asynchronous reset that is released
by a flip-flop in the same clock domain, with no synchroniser: "it is
already synchronous, it came from a flop". Is the synchroniser needed?
What about the **assertion** of that reset: does it need to be
synchronous?

<details><summary>Answer</summary>

If the reset really is generated by a flop in the same domain, its
release is already aligned to the clock edge (with clock-to-Q delay),
and a synchroniser is not needed for that path. But two cautions: the
timing tool must be told to check recovery/removal timing on that path
(from the flop, through the reset distribution buffers, to every reset
pin), and if the reset net is large the distribution delay can exceed a
clock period, which reintroduces the release skew problem. Most teams
add the synchroniser anyway because it costs two flops and removes the
argument. Assertion of an asynchronous reset does not need to be
synchronous: all flops go to the reset state regardless of the clock,
and that is the point of async reset. The only asynchronous-assertion
hazard is a glitch on the reset net, which is a physical design
concern (shielding, no logic on the net), not an RTL one.
</details>

## Where this shows up in a real chip

Every one of these patterns exists as a reusable, verified module in a
company's internal library, typically with names like `lib_reg_en`,
`lib_sync_fifo`, `lib_rst_sync`, `lib_edge_det`. A new designer's first
job is often to use them rather than write them, and the coding standard
says so explicitly ("do not write your own FIFO"). The reset synchroniser
and the two-flop synchroniser are the two modules that the clock domain
crossing (CDC) tool looks for by name; a signal crossing domains without
passing through one is a sign-off failure. The valid/ready handshake is
the basis of the AXI bus that connects almost every block in an ARM or
RISC-V SoC, and its rules (no combinational ready-to-valid path, valid
may not drop) are checked by formal assertion tools before any
simulation. Memory inference is the point where RTL meets the physical
library: the memory compiler gives back a black box with a timing model,
and a designer who wrote a memory that the compiler cannot build (an
unusual port combination, or a reset) finds out at synthesis, weeks
after the RTL was "done". Pipelining is what timing closure mostly
consists of: the timing report lists the slowest paths, and the fix is
almost always to insert a stage and delay the side data to match.
