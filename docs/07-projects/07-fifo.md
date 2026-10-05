# Project 07: FIFO and handshaking

**What you will learn**
- Why every real chip is full of FIFOs, and what problem they solve
- How to build a synchronous FIFO with parameterised width and depth
- The pointer trick with one extra bit that tells full apart from empty
- The valid/ready handshake used by AXI-Stream and almost every modern on-chip interface
- What a skid buffer is and why you need one to break long timing paths
- A first look at the asynchronous FIFO problem: crossing clock domains safely

**Prerequisites**
- Registers, counters, and memories in Verilog: [../02-verilog/04-design-patterns.md](../02-verilog/04-design-patterns.md)
- Project 06 (the UART is the first thing you will attach this FIFO to)
- Testbenches with tasks and `$random`: [../02-verilog/05-testbenches-and-simulation.md](../02-verilog/05-testbenches-and-simulation.md)
- Working directory for this lesson: `../../lessons/07-fifo/`

## 1. Goal

Build `sync_fifo`, a First In First Out buffer with parameters `WIDTH` and `DEPTH`,
`full`, `empty`, `almost_full`, and a `count` output. Wrap it in a valid/ready interface.
Build `skid_buffer`, a two-entry register slice with the same interface. Verify both with
a randomised testbench that keeps its own model of what should come out. As a stretch
goal, read about the asynchronous FIFO and implement its pointer synchronisers.

## 2. Background

Two blocks in a chip rarely produce and consume data at exactly the same rate. A CPU
writes bytes to the UART in a burst of ten in ten cycles; the UART sends one every 4340
cycles. A camera sensor delivers a pixel every cycle; the compression block needs a
variable number of cycles per pixel. Without a buffer, the fast side has to stop and wait
for the slow side, and the whole chip runs at the speed of its slowest block.

A FIFO is an elastic buffer: a queue. The producer pushes when it has data and the FIFO
is not full. The consumer pops when it wants data and the FIFO is not empty. Between
them, the FIFO absorbs bursts. The pattern shows up so often that "FIFO" is a verb in
chip design conversations ("just FIFO it").

The second idea in this project is the **handshake**. A FIFO's `wr_en`/`full` and
`rd_en`/`empty` pairs are one way to say "I have data" and "I can take data". The
industry has standardised on a cleaner form: `valid` from the sender, `ready` from the
receiver, and a transfer happens on any clock edge where both are high. AXI-Stream, AXI
itself, and most open source cores use this. Once you can think in valid/ready, you can
connect anything to anything.

Read these before starting:
- Memories and the "register file" pattern: [../02-verilog/04-design-patterns.md](../02-verilog/04-design-patterns.md)
- Buses and how blocks connect on an SoC (System on Chip): [../03-computer-architecture/06-soc-and-beyond.md](../03-computer-architecture/06-soc-and-beyond.md)
- Clock domain crossing pitfalls: [../02-verilog/06-lint-and-pitfalls.md](../02-verilog/06-lint-and-pitfalls.md)

## 3. Specification

### 3.1 Module `sync_fifo`

Parameters: `WIDTH` (default 8), `DEPTH` (default 16, must be a power of two),
`AFULL_THRESH` (default `DEPTH - 2`).

| Port          | Dir | Width            | Meaning                                                        |
|---------------|-----|------------------|----------------------------------------------------------------|
| `clk`         | in  | 1                | Clock                                                          |
| `rst_n`       | in  | 1                | Active-low synchronous reset                                   |
| `wr_en`       | in  | 1                | Push `wr_data` this cycle (ignored when `full`)                |
| `wr_data`     | in  | `WIDTH`          | Data to push                                                   |
| `full`        | out | 1                | No space. Pushing is ignored.                                  |
| `almost_full` | out | 1                | `count >= AFULL_THRESH`. Lets the producer stop early.         |
| `rd_en`       | in  | 1                | Pop this cycle (ignored when `empty`)                          |
| `rd_data`     | out | `WIDTH`          | The oldest entry, valid whenever `empty` is 0 (first-word fall-through) |
| `empty`       | out | 1                | Nothing to read. `rd_data` is meaningless.                     |
| `count`       | out | `$clog2(DEPTH)+1`| Number of entries stored, 0 to `DEPTH`                         |

Behaviour:
- Reset leaves the FIFO empty.
- A push and a pop in the same cycle are both honoured, and `count` does not change.
- A push when full is dropped, a pop when empty returns nothing. Neither corrupts state.
  (Some designs treat these as errors and add `overflow`/`underflow` flags. Do that as an
  exercise.)
- A push when full is dropped **even if a pop happens in the same cycle**. Allowing it
  would need the write side to look at `rd_en`, which adds logic and a combinational path
  between the two sides. Keep the rule simple: the producer must look at `full`.
- First-word fall-through (FWFT): `rd_data` always shows the oldest entry. The reader looks
  at `rd_data` and asserts `rd_en` to consume it. The alternative, a registered read where
  data appears the cycle after `rd_en`, is common in vendor IP and is discussed in the
  pitfalls.

Timing, `DEPTH = 4`:

```
  clk       _|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_
  wr_en     ___/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\___________________
  wr_data   ---< A >< B >< C >< D >-----------------
  rd_en     _______________________/‾‾‾‾‾‾‾‾‾‾‾\___
  rd_data   xxxxxxx< A         >< B >< C >< D >xxxx
  empty     ‾‾‾‾‾‾‾\_______________________________/‾‾
  full      ___________________/‾‾‾\_______________
  count       0   0   1   2   3   4   3   2   1   0
```

Notice `rd_data` shows A as soon as A is stored (one cycle after the push edge), because
it is FWFT. Notice `full` rises the cycle after the fourth push and falls the cycle after
the first pop.

### 3.2 The pointer trick

Store the entries in an array of `DEPTH` words. Keep a write pointer and a read pointer.
Push writes at `wr_ptr` and increments it; pop reads at `rd_ptr` and increments it. Both
wrap around at `DEPTH`. Empty is when the pointers are equal. But full is **also** when
the pointers are equal, after the write pointer has lapped the read pointer. How do you
tell them apart?

The answer: make the pointers one bit wider than needed. With `DEPTH = 4` the address is
2 bits, so use 3-bit pointers. The low 2 bits index the array; the top bit counts laps.

```
  wr_ptr = 0 0 0     rd_ptr = 0 0 0      -> equal, same lap        = EMPTY
  wr_ptr = 1 0 0     rd_ptr = 0 0 0      -> low bits equal,
                                            top bit differs         = FULL
  wr_ptr = 1 0 1     rd_ptr = 0 1 1      -> count = 5 - 3 = 2
```

`count` is simply `wr_ptr - rd_ptr` in the wider width; the wrap-around of binary
subtraction handles the lap. This is why `DEPTH` must be a power of two: the low bits
wrap naturally.

Here is the complete module.

```verilog
// sync_fifo.v : synchronous FIFO, first-word fall-through, power-of-two depth.
module sync_fifo #(
    parameter WIDTH        = 8,
    parameter DEPTH        = 16,
    parameter AFULL_THRESH = DEPTH - 2
) (
    input  wire                    clk,
    input  wire                    rst_n,
    input  wire                    wr_en,
    input  wire [WIDTH-1:0]        wr_data,
    output wire                    full,
    output wire                    almost_full,
    input  wire                    rd_en,
    output wire [WIDTH-1:0]        rd_data,
    output wire                    empty,
    output wire [$clog2(DEPTH):0]  count
);
    localparam AW = $clog2(DEPTH);

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [AW:0]      wr_ptr;          // one extra bit for the lap
    reg [AW:0]      rd_ptr;

    assign empty       = (wr_ptr == rd_ptr);
    assign full        = (wr_ptr[AW] != rd_ptr[AW]) && (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]);
    assign count       = wr_ptr - rd_ptr;
    assign almost_full = (count >= AFULL_THRESH);
    assign rd_data     = mem[rd_ptr[AW-1:0]];   // FWFT: combinational read

    wire do_write = wr_en && !full;
    wire do_read  = rd_en && !empty;

    always @(posedge clk) begin
        if (!rst_n) begin
            wr_ptr <= {(AW+1){1'b0}};
            rd_ptr <= {(AW+1){1'b0}};
        end else begin
            if (do_write) begin
                mem[wr_ptr[AW-1:0]] <= wr_data;
                wr_ptr <= wr_ptr + 1'b1;
            end
            if (do_read)
                rd_ptr <= rd_ptr + 1'b1;
        end
    end
endmodule
```

Sixteen lines of logic. The memory array is not reset (resetting a memory costs a lot of
area and is never done for real RAMs); the pointers being reset is enough, because an
entry is only ever read after it was written.

### 3.3 The valid/ready handshake

Rules, memorised by every interface designer:

1. A transfer happens on a clock edge where `valid && ready`.
2. Once the sender raises `valid`, it must keep `valid` high and `data` stable until the
   transfer happens. No taking it back.
3. `valid` must **not** depend on `ready` in the same cycle. The sender says "I have data"
   regardless of whether anyone can take it.
4. `ready` **may** depend on `valid` in the same cycle (a receiver may say "I am ready
   only when you have something"). This is allowed but creates a combinational path from
   `valid` to `ready`, which is what the skid buffer fixes.
5. `ready` high with `valid` low means nothing happened. That is fine.

```
  clk     _|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_
  valid   ___/‾‾‾‾‾‾‾‾‾‾‾\___/‾‾‾\__
  ready   ‾‾‾‾‾‾‾\_______/‾‾‾‾‾‾‾‾‾‾
  data    ---< A         >---< B >--
               ^ no      ^ A     ^ B
                 transfer  moves   moves
                 (ready=0)
```

A FIFO wrapped in valid/ready: on the write side, `in_valid` is `wr_en` and `in_ready` is
`!full`. On the read side, `out_valid` is `!empty` and `out_ready` is `rd_en`. With FWFT
this mapping is exact; the FIFO is itself a valid/ready element. Write it as a separate
wrapper module `fifo_vr` so the two vocabularies stay clean.

### 3.4 Module `skid_buffer`

The problem: a chain of ten valid/ready blocks where each `ready` is computed from the
next block's `ready` (rule 4) has a combinational path through all ten. That path sets the
clock frequency. The fix is to register `ready`. But a registered `ready` means the sender
does not learn about back-pressure until one cycle late, by which time it may already
have sent another word. So the receiver needs a place to "skid" to a stop: one extra
register. A skid buffer is a two-entry FIFO with registered `ready` and full throughput.

| Port        | Dir | Width   | Meaning                                       |
|-------------|-----|---------|-----------------------------------------------|
| `in_valid`  | in  | 1       | Upstream has data                             |
| `in_ready`  | out | 1       | Registered. No combinational path from any input. |
| `in_data`   | in  | `WIDTH` |                                               |
| `out_valid` | out | 1       | Registered                                    |
| `out_ready` | in  | 1       | Downstream can take data                      |
| `out_data`  | out | `WIDTH` | Registered                                    |

```verilog
// skid_buffer.v : registered ready and valid, one word per cycle throughput.
module skid_buffer #(
    parameter WIDTH = 8
) (
    input  wire             clk,
    input  wire             rst_n,
    input  wire             in_valid,
    output wire             in_ready,
    input  wire [WIDTH-1:0] in_data,
    output wire             out_valid,
    input  wire             out_ready,
    output wire [WIDTH-1:0] out_data
);
    reg             o_valid;   // output register
    reg [WIDTH-1:0] o_data;
    reg             s_valid;   // skid register, holds the word that arrived while stalled
    reg [WIDTH-1:0] s_data;

    assign in_ready  = !s_valid;     // only a register, no path from out_ready
    assign out_valid = o_valid;
    assign out_data  = o_data;

    wire in_fire = in_valid && in_ready;

    always @(posedge clk) begin
        if (!rst_n) begin
            o_valid <= 1'b0;
            s_valid <= 1'b0;
        end else begin
            if (!o_valid || out_ready) begin
                // Output register is free (empty, or being drained this cycle).
                if (s_valid) begin
                    o_valid <= 1'b1;         // drain the skid register first
                    o_data  <= s_data;
                    s_valid <= 1'b0;
                end else begin
                    o_valid <= in_fire;      // pass input straight through
                    o_data  <= in_data;
                end
            end else if (in_fire) begin
                // Output stalled but we had already said ready: park the word.
                s_valid <= 1'b1;
                s_data  <= in_data;
            end
        end
    end
endmodule
```

Walk through the stall case by hand. Cycle 1: `o_valid = 1`, `out_ready` drops to 0,
`in_ready = 1` (skid empty), sender presents B with `in_valid = 1`. `in_fire` is true, B
goes into the skid register. Cycle 2: `in_ready = 0`, sender holds C. Nothing moves.
Cycle 3: `out_ready` returns. Output register loads B from skid, skid clears, `in_ready`
goes back to 1 next cycle. Cycle 4: C flows. No word was lost and `in_ready` never had a
combinational path from `out_ready`.

## 4. Step by step build plan

**Step 1.** Write `sync_fifo` with `DEPTH = 4` and no `almost_full`. Push four values in
the testbench and print `count`, `full`, `empty` every cycle. Compare with the timing
diagram in 3.1 line by line.

**Step 2.** Add `almost_full` and `count`. Parameterise `DEPTH` and check that `DEPTH = 2`
and `DEPTH = 64` both work (the `$clog2` widths change).

**Step 3.** Write the scoreboard testbench (section 5). Run it with several seeds.

**Step 4.** Write the `fifo_vr` valid/ready wrapper. Connect it as a transmit buffer in
front of your Project 06 `uart_tx`: `out_valid` to a small state machine that pulses
`tx_start` when `!tx_busy`, and `out_ready` as that pulse. Now the testbench can push ten
bytes in ten cycles and they all come out of the UART.

**Step 5.** Write `skid_buffer`. Test it with the same scoreboard testbench (the interface
is the same as `fifo_vr`). Then chain three skid buffers and check with Yosys that the
longest path does not grow with the chain length.

**Step 6.** Stretch: the asynchronous FIFO (section 7).

## 5. Testbench plan

The scoreboard approach: the testbench keeps its own simple model of the FIFO, an array
with its own push and pop indices. Every time the design pops a value, the testbench pops
from the model and compares. The model is trivially correct, so any mismatch is a design
bug (or a testbench bug, which you will find just as often).

```verilog
// sync_fifo_tb.v : run: iverilog -g2012 -o sim sync_fifo.v sync_fifo_tb.v && vvp sim
`timescale 1ns/1ps
module sync_fifo_tb;
    localparam WIDTH = 8;
    localparam DEPTH = 8;

    reg              clk = 0;
    reg              rst_n = 0;
    reg              wr_en = 0;
    reg  [WIDTH-1:0] wr_data = 0;
    reg              rd_en = 0;
    wire             full, almost_full, empty;
    wire [WIDTH-1:0] rd_data;
    wire [$clog2(DEPTH):0] count;

    always #5 clk = ~clk;

    sync_fifo #(.WIDTH(WIDTH), .DEPTH(DEPTH)) dut (
        .clk(clk), .rst_n(rst_n),
        .wr_en(wr_en), .wr_data(wr_data), .full(full), .almost_full(almost_full),
        .rd_en(rd_en), .rd_data(rd_data), .empty(empty), .count(count));

    // Scoreboard model: a big array with its own indices.
    reg [WIDTH-1:0] model [0:4095];
    integer m_wr = 0, m_rd = 0;
    integer errors = 0;
    integer i;

    // Check every cycle: whatever the DUT accepted, the model accepts; whatever the
    // DUT delivered must match the model's oldest entry.
    always @(posedge clk) if (rst_n) begin
        // Count must always agree with the model. Check it BEFORE updating the model:
        // at this instant the DUT's count still reflects only the previous cycles.
        if (count !== (m_wr - m_rd)) begin
            $display("FAIL t=%0t: count %0d model %0d", $time, count, m_wr - m_rd);
            errors = errors + 1;
        end
        if (wr_en && !full) begin
            model[m_wr] = wr_data;
            m_wr = m_wr + 1;
        end
        if (rd_en && !empty) begin
            if (rd_data !== model[m_rd]) begin
                $display("FAIL t=%0t: popped %02x expected %02x", $time, rd_data, model[m_rd]);
                errors = errors + 1;
            end
            m_rd = m_rd + 1;
        end
    end

    task push(input [WIDTH-1:0] d);
        begin @(posedge clk); #1; wr_en = 1; wr_data = d; @(posedge clk); #1; wr_en = 0; end
    endtask
    task pop;
        begin @(posedge clk); #1; rd_en = 1; @(posedge clk); #1; rd_en = 0; end
    endtask

    initial begin
        $dumpfile("fifo.vcd");
        $dumpvars(0, sync_fifo_tb);
        #22 rst_n = 1;

        // T1 reset state
        if (!empty || full || count != 0) begin $display("FAIL: reset state"); errors = errors + 1; end

        // T2 fill to full, then one extra push that must be dropped
        for (i = 0; i < DEPTH; i = i + 1) push(i + 8'h10);
        if (!full || count != DEPTH) begin $display("FAIL: not full after %0d pushes", DEPTH); errors = errors + 1; end
        push(8'hEE);                       // dropped
        if (count != DEPTH) begin $display("FAIL: overflow changed count"); errors = errors + 1; end

        // T3 drain to empty, then one extra pop
        for (i = 0; i < DEPTH; i = i + 1) pop;
        if (!empty || count != 0) begin $display("FAIL: not empty after drain"); errors = errors + 1; end
        pop;                               // ignored
        if (!empty) begin $display("FAIL: underflow changed state"); errors = errors + 1; end

        // T4 almost_full threshold
        for (i = 0; i < DEPTH - 2; i = i + 1) push(i);
        if (!almost_full) begin $display("FAIL: almost_full not set at %0d", count); errors = errors + 1; end
        for (i = 0; i < DEPTH - 2; i = i + 1) pop;

        // T5 simultaneous push and pop with one entry stored: count stays 1
        push(8'hA0);
        @(posedge clk); #1; wr_en = 1; wr_data = 8'hA1; rd_en = 1;
        @(posedge clk); #1; wr_en = 0; rd_en = 0;
        if (count != 1) begin $display("FAIL: simultaneous op count %0d", count); errors = errors + 1; end
        pop;

        // T6 simultaneous push and pop when full: the push is dropped (spec), the pop
        // happens, so count becomes DEPTH-1 and full drops.
        for (i = 0; i < DEPTH; i = i + 1) push(i);
        @(posedge clk); #1; wr_en = 1; wr_data = 8'hB7; rd_en = 1;
        @(posedge clk); #1; wr_en = 0; rd_en = 0;
        if (full || count != DEPTH - 1) begin $display("FAIL: push+pop when full, count %0d", count); errors = errors + 1; end
        for (i = 0; i < DEPTH; i = i + 1) pop;

        // T7 randomised: 2000 cycles of random push/pop with random data
        for (i = 0; i < 2000; i = i + 1) begin
            @(posedge clk); #1;
            wr_en   = $urandom & 1;
            wr_data = $urandom;
            rd_en   = $urandom & 1;
        end
        @(posedge clk); #1; wr_en = 0; rd_en = 0;
        while (!empty) pop;

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d FAILURES", errors);
        $finish;
    end
endmodule
```

| Test | What it checks                                                            |
|------|---------------------------------------------------------------------------|
| T1   | Empty after reset, `count` is 0                                           |
| T2   | Fill to full, overflow is dropped without corrupting anything             |
| T3   | Drain to empty in order (scoreboard checks each value), underflow ignored |
| T4   | `almost_full` fires at the threshold                                      |
| T5   | Push and pop in the same cycle, `count` unchanged                         |
| T6   | Push and pop in the same cycle when full: push dropped, pop honoured      |
| T7   | Random traffic; the scoreboard compares every popped word and `count`     |

The scoreboard `always` block is the important idea. It runs every cycle regardless of
what the directed tests are doing, so every one of the 2000 random cycles is checked.
This is a small preview of how Project 10 (cocotb) and industrial UVM testbenches work.

Change the seed with `vvp sim +seed=...` after adding `$value$plusargs` (see the tool
reference in [../06-tools/02-tool-reference.md](../06-tools/02-tool-reference.md)) and run
it a few times.

## 6. Acceptance criteria

- [ ] `sync_fifo` compiles with `iverilog -g2012 -Wall` and `verilator --lint-only -Wall`
      with no warnings for `DEPTH` = 2, 8, 64 (size any constants explicitly to silence
      WIDTH warnings rather than disabling them).
- [ ] Testbench prints `ALL TESTS PASSED` for at least three different random seeds.
- [ ] The waveform for T2 matches the timing diagram in 3.1: `full` rises the cycle after
      the last push.
- [ ] `count` is always `wr_ptr - rd_ptr` and never exceeds `DEPTH`.
- [ ] `rd_data` shows the oldest word without a `rd_en` (FWFT).
- [ ] `fifo_vr` wrapper obeys handshake rule 2: in a test where `out_ready` is held low
      for 10 cycles, `out_data` and `out_valid` do not change.
- [ ] `skid_buffer` passes the same scoreboard test with `out_ready` driven randomly.
- [ ] `yosys -p "read_verilog skid_buffer.v; synth; stat"` shows no combinational path
      from `out_ready` to `in_ready` (check the `ltp` command output or reason from the
      code: `in_ready` is assigned only from a register).
- [ ] The UART transmit buffer from build step 4 sends 10 bytes pushed in 10 cycles.

## 7. Stretch goals

### 7.1 The asynchronous FIFO

The synchronous FIFO has one clock. What if the producer runs at 100 MHz and the consumer
at 48 MHz (a USB block, say)? Then the write pointer lives in the 100 MHz domain and the
read pointer in the 48 MHz domain, and each side needs the other's pointer to compute
`full` or `empty`. Passing a multi-bit binary counter across clock domains is unsafe: if
the counter goes from `0111` to `1000`, all four bits change, and the receiving flip-flops
may capture some old and some new bits, seeing `1111` or `0000` for a cycle. A wrong
`empty` for one cycle means reading garbage.

The classic fix (Cummings, "Simulation and Synthesis Techniques for Asynchronous FIFO
Design", the most cited paper in this area, read it) has three parts:

1. **Gray code pointers.** In Gray code, consecutive values differ in exactly one bit
   (`000, 001, 011, 010, 110, 111, 101, 100`). So a sample taken mid-change is either the
   old value or the new value, never something else. Conversion: `gray = bin ^ (bin >> 1)`.
2. **Two flip-flop synchronisers** for each pointer crossing into the other domain. The
   first flop may go metastable; the second gives it a full cycle to settle.
3. **Compare in the destination domain.** `full` is computed in the write domain from
   the write pointer and the synchronised read pointer. `empty` in the read domain from the
   read pointer and the synchronised write pointer. Because the synchronised pointer is
   always slightly stale, `full` may be reported a little early and `empty` a little late.
   That direction is safe: the FIFO is conservative, never wrong.

```
   write clock domain            |          read clock domain
                                 |
   wr_ptr_bin -> wr_ptr_gray ----|--> [FF] -> [FF] -> wr_ptr_gray_sync --> empty
                                 |                                          logic
   full  <-- rd_ptr_gray_sync <- [FF] <- [FF] <--|---- rd_ptr_gray <- rd_ptr_bin
   logic                         |
```

Implement the Gray converter and the synchroniser as small modules first:

```verilog
// bin2gray.v and sync2ff.v : the two building blocks of an asynchronous FIFO.
module bin2gray #(parameter W = 4) (input wire [W-1:0] bin, output wire [W-1:0] gray);
    assign gray = bin ^ (bin >> 1);
endmodule

module sync2ff #(parameter W = 4) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire [W-1:0] d,
    output reg  [W-1:0] q
);
    reg [W-1:0] meta;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) begin meta <= {W{1'b0}}; q <= {W{1'b0}}; end
        else        begin meta <= d;         q <= meta;      end
endmodule
```

Then build `async_fifo` and test it with two clocks of unrelated periods (say 10 ns and
23 ns). The scoreboard testbench still works: it just samples pushes on one clock and
pops on the other.

### 7.2 Other stretch goals

- `overflow` and `underflow` sticky error flags, cleared by reset.
- A registered-read FIFO (data appears one cycle after `rd_en`) and a wrapper that turns it
  back into FWFT with a one-word prefetch. This is what Xilinx and Intel FIFO generators
  give you and it is useful to have both.
- A `DEPTH` that is not a power of two (needs explicit wrap comparison instead of the
  extra-bit trick).
- Formal verification with SymbiYosys: assert that `count <= DEPTH` and that every value
  pushed is eventually popped in order.

## 8. Common mistakes

- **Full and empty both true after a lap.** Pointers without the extra bit. The symptom
  is a FIFO that works for the first `DEPTH` words and then reports empty forever.
- **Reading the memory into a register with `rd_en` and expecting FWFT.** Read the FIFO's
  behaviour spec before wiring it up; half of all FIFO integration bugs are "I thought the
  data was there this cycle".
- **Resetting the memory array.** Synthesises to hundreds of flip-flops instead of a RAM.
  Reset only the pointers.
- **Comparing `count` to `DEPTH` for `full` with `count` too narrow.** With `AW`-bit
  `count`, `DEPTH` does not fit. That is why `count` is `AW + 1` bits.
- **`ready` combinationally depending on `valid` and then on the next block's `ready`,
  ten blocks deep.** The chain synthesises, meets timing at 50 MHz, and fails at 200 MHz.
  Insert a skid buffer every few stages.
- **Dropping `valid` before the transfer happens.** Breaks handshake rule 2; the receiver
  may have already latched the word, so it gets duplicated or lost. Test for this by
  holding `out_ready` low and checking the source holds.
- **Binary pointers across clock domains.** Works in RTL simulation (no metastability
  model), fails in silicon after hours of running. Gray code and synchronisers, always.
- **A testbench that only checks the last value.** A FIFO that returns the newest word
  instead of the oldest (a LIFO, a stack) passes such a test. Compare every popped word.

## 9. What to write in the README for the portfolio

- One paragraph on what a FIFO is for and the interfaces provided (raw, valid/ready).
- The parameter table and the two port tables.
- The pointer diagram from section 3.2. Explaining the extra bit clearly in your own
  words is a well-known interview question; your README should answer it before it is
  asked.
- The valid/ready rules, numbered, in your own words.
- The timing diagram for fill and drain, and one for a stall through the skid buffer.
- Test list with what each test covers and the random seeds used.
- Synthesis results: `yosys stat` cell count for `DEPTH` = 16 and 64, showing the memory
  maps to a RAM primitive on your FPGA (if you have one) rather than flip-flops.
- If you did the asynchronous FIFO: the block diagram and a note on why the flags are
  conservative.

## 10. Exercises

**Easy**
1. Change `DEPTH` to 2. Does everything still work? What is `AW`? Which lines would break
   if `DEPTH` were 1?
2. Add `overflow` and `underflow` sticky flags and tests for them.

**Medium**
3. Make `almost_empty` with a `AEMPTY_THRESH` parameter. Where would a consumer use it?
4. Write the `fifo_vr` wrapper and a testbench that drives `out_ready` from `$random`,
   with the scoreboard checking order.
5. Build the registered-read variant and measure, with Yosys, the difference in the
   longest combinational path (the FWFT read mux is on the output path).

**Hard**
6. Implement `async_fifo` from section 7.1 with `DEPTH = 16`, two clocks, and the
   scoreboard testbench. Add a `$display` that fires if `full` and `empty` are ever both
   high.
7. Prove with SymbiYosys that `sync_fifo` never loses or reorders data for `DEPTH = 4`.
   (Hint: track one arbitrary pushed word with a free variable and assert it pops after
   exactly the words pushed before it.)

## 11. Where this shows up in a real chip

A large SoC contains thousands of FIFOs. Every bus bridge, every DMA (Direct Memory
Access) engine, every serial interface, every network packet buffer, and the queues
between pipeline stages in a GPU are FIFOs. The synchronous FIFO you wrote here is
generated by tools in vendor flows (Xilinx FIFO Generator, Intel DCFIFO) with hundreds of
options, but the parameters are the same ones: width, depth, FWFT or registered,
almost-full threshold. Asynchronous FIFOs are how the CPU clock domain talks to the
memory controller domain, the USB domain, and the display domain; a mistake there is one
of the most feared bugs in the industry because it appears rarely, randomly, and only on
silicon. The valid/ready handshake is the AXI-Stream standard from Arm and is the
interface of essentially every open source RISC-V peripheral. When you read the source of
a real core such as Ibex or VexRiscv (see [../resources.md](../resources.md)), you will
recognise skid buffers on every interface that needed timing closure.
