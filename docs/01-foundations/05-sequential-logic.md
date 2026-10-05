# Sequential logic: memory, clocks, and time

**What you will learn**
- Why a chip needs memory elements and how the simplest one, the SR latch, works at the gate level.
- How the gated latch and D latch add control, and why latches are dangerous in synchronous designs.
- How an edge-triggered D flip-flop is built from two latches, and what setup time, hold time, and clock-to-Q delay mean.
- The timing equation that sets a chip's maximum clock frequency, with a worked example.
- What metastability is and how synchronizers manage it when signals cross between clocks.
- The everyday sequential blocks: registers, shift registers, counters of several kinds, clock dividers.
- The register-transfer view of a whole chip: registers connected by combinational logic, all stepping on a clock.

**Prerequisites**
- Sections 7 and 8 of `lessons/00-theory/README.md` (combinational vs sequential, the clock).
- `03-boolean-algebra.md` and `04-combinational-building-blocks.md` for the combinational logic between registers.

---

## 1. Why a chip needs memory

Everything in `04-combinational-building-blocks.md` computes an output from the current inputs and nothing else. Change the inputs and the output changes; there is no notion of "before". But almost every useful task needs memory:

- A counter must remember its current count to compute the next one.
- A CPU must remember which instruction it is on.
- A UART receiver must remember the bits it has collected so far.
- A traffic light must remember which phase it is in.

So we need a circuit that holds a bit: a circuit whose output depends on what happened earlier. The trick that makes this possible with ordinary gates is **feedback**: connect an output back to an input.

---

## 2. The SR latch from two NOR gates

### 2.1 The circuit

Take two NOR gates and cross-couple them: each gate's output feeds the other's input.

```
   S (set) ----|NOR|----+---- Q'
               |   |    |
          +----|   |    |
          |             |
          |    +--------+
          |    |
          +----|--------+
               |        |
   R (reset) --|NOR|----+---- Q
               |   |
          +----|   |
          |
          +------------ (fed from Q' above)
```

Drawn more conventionally, with the cross-coupling visible:

```
   R ------|NOR1|------+------ Q
        +--|    |      |
        |              |
        |   +----------+
        |   |
        +---|----------+
            |          |
            |  +-------+
            |  |
   S ------|NOR2|------+------ Q'
        +--|    |
        |
        +------- (Q from above)
```

NOR1 inputs: R and Q'. Output: Q = (R + Q')'.
NOR2 inputs: S and Q. Output: Q' = (S + Q)'.

Recall NOR: output is 1 only when **both** inputs are 0. A single 1 on any input forces the output to 0.

### 2.2 Full analysis, one case at a time

**Case S = 1, R = 0 (set).** NOR2 has S = 1, so Q' = 0 regardless of Q. Now NOR1 has R = 0 and Q' = 0, both zero, so Q = 1. Stable: Q = 1, Q' = 0. The latch is **set**.

**Case S = 0, R = 1 (reset).** NOR1 has R = 1, so Q = 0. NOR2 has S = 0 and Q = 0, so Q' = 1. Stable: Q = 0, Q' = 1. The latch is **reset**.

**Case S = 0, R = 0 (hold).** Neither gate is forced. Suppose the latch was previously set (Q = 1, Q' = 0). NOR1: R = 0, Q' = 0, so Q = 1. Consistent. NOR2: S = 0, Q = 1, so Q' = 0. Consistent. The state holds.
Suppose instead it was reset (Q = 0, Q' = 1). NOR1: R = 0, Q' = 1, so Q = 0. Consistent. NOR2: S = 0, Q = 0, so Q' = 1. Consistent. The state holds.
With S = R = 0 the circuit has **two stable states** and stays in whichever it was in. That is memory. One bit, stored in the feedback loop.

**Case S = 1, R = 1 (forbidden).** NOR1 has R = 1, so Q = 0. NOR2 has S = 1, so Q' = 0. Both outputs are 0, so Q and Q' are no longer complements. Worse: if S and R now return to 0 at the same moment, both NORs see inputs 0, 0 and try to go to 1, then each sees the other's 1 and tries to go to 0, and the circuit can oscillate or settle unpredictably depending on which gate is a picosecond faster. This is why S = R = 1 is forbidden.

### 2.3 Summary table

```
   S R | Q (next)   Q' (next)   meaning
   0 0 | Q          Q'          hold
   0 1 | 0          1           reset
   1 0 | 1          0           set
   1 1 | 0          0           forbidden (outputs not complementary; race on release)
```

### 2.4 Why feedback creates memory

The output does not depend only on the inputs; it depends on the inputs and on the previous output. Mathematically, Q(next) = (R + (S + Q)')'. With S = R = 0 this reduces to Q(next) = ((Q)')' = Q. The equation has two fixed points, 0 and 1, and the circuit sits at one of them. Every memory element in every chip, including the six-transistor SRAM cell, is a cross-coupled pair of inverting gates like this one.

### 2.5 Verilog

Icarus can simulate the gate-level feedback directly.

```verilog
// sr_latch.v : structural SR latch from NOR gates
module sr_latch (
    input  wire s,
    input  wire r,
    output wire q,
    output wire qn
);
    assign #1 q  = ~(r | qn);   // #1 delays make the feedback loop settle in simulation
    assign #1 qn = ~(s | q);
endmodule

module tb_sr_latch;
    reg s, r;
    wire q, qn;
    sr_latch dut (.s(s), .r(r), .q(q), .qn(qn));
    initial begin
        s = 0; r = 1; #5 $display("reset: q=%b qn=%b", q, qn);
        s = 0; r = 0; #5 $display("hold : q=%b qn=%b", q, qn);
        s = 1; r = 0; #5 $display("set  : q=%b qn=%b", q, qn);
        s = 0; r = 0; #5 $display("hold : q=%b qn=%b", q, qn);
        $finish;
    end
endmodule
```

Expected output:

```
reset: q=0 qn=1
hold : q=0 qn=1
set  : q=1 qn=0
hold : q=1 qn=0
```

The `#1` delays are needed only so the simulator can step through the feedback; without them a zero-delay loop is ambiguous. You would never write a latch this way for synthesis.

---

## 3. The gated SR latch

**Problem**: the SR latch responds to S and R at any time. We want to say "only pay attention during this window". Add an enable (also called gate or clock) input and AND it with S and R.

```
   S ----|AND|---- S_int ----+
   en ---|   |               |
                        +---------+
                        | SR latch |---- Q
                        +---------+
   en ---|AND|---- R_int ----+
   R ----|   |
```

When en = 0, S_int = R_int = 0 and the latch holds. When en = 1, the latch follows S and R normally.

```
   en S R | Q (next)
   0  x x | Q          hold
   1  0 0 | Q          hold
   1  0 1 | 0          reset
   1  1 0 | 1          set
   1  1 1 | forbidden
```

Still has the forbidden state.

---

## 4. The D latch

**Problem**: remove the forbidden state and simplify the interface to "here is the bit I want you to store".

Feed a single data input D to S, and its complement D' to R. Now S and R can never both be 1.

```
   D ------+-----------|AND|---- S_int ---+
           |     en ---|   |              |
           |                         +---------+
           +--|>o-- D' -|AND|-- R_int -| SR latch |---- Q
                  en ---|   |          +---------+
```

```
   en D | Q (next)
   0  x | Q         hold
   1  0 | 0         follow D
   1  1 | 1         follow D
```

When en = 1 the latch is **transparent**: Q follows D with a small delay, as if the latch were a wire. When en = 0 the latch is **opaque**: Q holds the value D had at the moment en fell.

```
   en   ____/‾‾‾‾‾‾‾‾‾‾‾‾\_____________/‾‾‾‾‾\______
   D    __/‾‾\____/‾‾‾‾‾‾‾‾‾‾\_____/‾‾‾‾‾‾‾‾‾‾‾\____
   Q    _______/‾‾\____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\___
              ^ follows D while en is high    ^ holds after en falls
```

Verilog for a D latch (this is what a synthesis tool infers when you accidentally leave a signal unassigned in some branch, see section 5):

```verilog
module d_latch (
    input  wire en,
    input  wire d,
    output reg  q
);
    always @(*) begin
        if (en) q = d;      // no else: q holds when en = 0. This is a latch.
    end
endmodule
```

---

## 5. Why latches are problematic

A latch is smaller than a flip-flop (about half the transistors) and some very high-performance designs use them deliberately with careful timing. For everyone else, latches are a source of bugs, for these reasons:

1. **Transparency.** While en is high, changes on D pass straight through to Q. If Q feeds logic that feeds back to D (as in a counter), the value can race around the loop several times during one enable pulse. The result depends on gate delays, not logic.

2. **Timing analysis is harder.** With flip-flops, every path starts and ends at a clock edge. With latches, paths can "borrow" time through a transparent latch, and the tool must reason about when the latch opens and closes. Static timing analysis (STA) supports this but it is much easier to get wrong.

3. **Accidental inference.** In Verilog, an `always @(*)` block that does not assign every output on every path infers a latch. The designer did not want memory; they forgot an `else` or a `default`. The circuit now has a latch with an enable made of random combinational logic, which can glitch (section 12 of `03-boolean-algebra.md`), causing the latch to capture wrong data.

4. **Testability.** Scan-based manufacturing test (which every commercial chip uses) is built around flip-flops. Latches complicate it.

Design rule for this curriculum and for most of industry: **use edge-triggered flip-flops for all state. Treat an inferred latch as a bug.** Lint tools and synthesis logs report "latch inferred"; read them.

---

## 6. The edge-triggered D flip-flop

**Problem**: we want an element that samples D at one instant (the clock edge) and ignores it otherwise. No transparency window at all.

### 6.1 Master-slave construction

Put two D latches in series, with opposite enables.

```
                master latch          slave latch
              +-------------+      +-------------+
   D -------->| D         Q |----->| D         Q |-------> Q
              |             |  Qm  |             |
   clk --o--->| en          |   +->| en          |
         |    +-------------+   |  +-------------+
         |                      |
         +----------------------+
       (master enabled when clk = 0, slave enabled when clk = 1)
```

- **clk = 0**: master is transparent, slave is opaque. Qm follows D. Q holds its old value.
- **clk rises 0 to 1**: master becomes opaque, freezing Qm at the value D had at that instant. Slave becomes transparent, so Q takes the value of Qm. Q now shows the D that was present at the rising edge.
- **clk = 1**: master opaque (ignores D), slave transparent (but its input Qm is frozen). Q stable.
- **clk falls**: slave becomes opaque, holding Q. Master becomes transparent again, ready to track D for the next edge.

At no time is there a transparent path from D to Q. The flip-flop **samples D exactly at the rising edge** and holds it for a full cycle.

```
   clk  __/‾‾‾\___/‾‾‾\___/‾‾‾\___/‾‾‾\__
   D    ____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾\______/‾‾‾‾‾‾
   Qm   ____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾\______/‾‾‾‾‾‾     (follows D while clk = 0, freezes when clk = 1)
   Q    ________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\________     (updates only at rising edges)
              ^ edge 1: D was 1, Q becomes 1
                      ^ edge 2: D still 1
                              ^ edge 3: D was 0, Q becomes 0
```

In a cell library the master-slave flip-flop is built from transmission gates and inverters (section 8 of `02-transistors-and-cmos.md`), about 20 to 24 transistors. A flip-flop with reset and enable is bigger.

### 6.2 Symbol and Verilog

```
         +-------+
   D --->| D   Q |---> Q
         |       |
   clk ->|>      |       (the triangle means edge-triggered)
         +-------+
```

```verilog
module dff (
    input  wire clk,
    input  wire d,
    output reg  q
);
    always @(posedge clk) begin
        q <= d;
    end
endmodule
```

`posedge clk` means "on the rising edge". `<=` is the **non-blocking assignment**, which you must use for flip-flop outputs: all `<=` assignments in all `always @(posedge clk)` blocks take effect together at the end of the time step, modelling the fact that every flip-flop in the chip samples at the same edge. If you used `=` (blocking), the order of statements would matter and you could accidentally model a chain of latches.

---

## 7. Setup time, hold time, clock-to-Q

A real flip-flop needs D to be stable for a window around the clock edge. Outside that window it does not care.

```
              setup    hold
              <-----><----->
   D    XXXXXX|‾‾‾‾‾‾‾‾‾‾‾‾|XXXXXXXXXXXX      (must be stable in this window)
              |            |
   clk  ______|_____/‾‾‾‾‾‾|‾‾‾‾‾‾‾‾‾\____
                    ^
                    rising edge
                    |<------->|
                      clk-to-Q
   Q    XXXXXXXXXXXXXXXXXXXXXX|‾‾‾‾‾‾‾‾‾‾‾‾‾    (new value appears after tcq)
```

- **Setup time (tsu)**: D must be stable for at least tsu **before** the edge. If D changes inside the setup window, the master latch may not have finished tracking it when it freezes.
- **Hold time (th)**: D must remain stable for at least th **after** the edge. If D changes too soon after the edge, the master (which is just closing) may still let the new value through.
- **Clock-to-Q delay (tcq)**: the time from the edge until Q shows the new value. It is the slave latch's propagation delay.

Typical values in a modern process: tsu around 20 to 50 ps, th around 0 to 20 ps (can even be negative in some cells), tcq around 30 to 80 ps. These come from the Liberty file and vary with load and slew.

A flip-flop whose setup or hold requirement is violated may output the old value, the new value, or something in between for a while (section 9). The timing tools' whole job is to guarantee no violation on any of the millions of flip-flops under all conditions.

---

## 8. The timing constraint and maximum clock frequency

### 8.1 The path

Consider two flip-flops with combinational logic between them.

```
              +-----+                          +-----+
   ... ------>| FF1 |---- Q1 ---> [ logic ] --->| FF2 |----> ...
              |  >  |                 tlogic   |  >  |
              +-----+                          +-----+
                 ^                                ^
   clk ----------+--------------------------------+
```

At a rising edge, FF1's output starts to change (after tcq). The new value propagates through the logic (taking tlogic, the longest path through it). It must arrive at FF2's D input at least tsu **before the next rising edge**, otherwise FF2 samples stale or unstable data.

### 8.2 The setup constraint (sets maximum frequency)

```
   tcq + tlogic(max) + tsu  <=  Tclk
```

where Tclk is the clock period. Rearranged:

```
   Tclk(min) = tcq + tlogic(max) + tsu
   fmax      = 1 / Tclk(min)
```

The path with the largest tcq + tlogic + tsu in the whole chip is the **critical path**. It alone sets fmax. Speeding up any other path does nothing.

If the clock arrives at FF2 later than at FF1 by an amount called **skew**, the constraint loosens by that much (FF2 gets extra time). If the clock arrives at FF2 earlier, it tightens. Clock tree synthesis tries to make skew near zero.

### 8.3 The hold constraint (independent of frequency)

There is a second requirement: the **new** value from FF1 must not arrive at FF2 so fast that it corrupts FF2's capture of the **old** value on the same edge.

```
   tcq + tlogic(min)  >=  th
```

The shortest path through the logic, plus the flip-flop's clock-to-Q, must be longer than FF2's hold time. This does not involve Tclk at all: slowing the clock does not fix a hold violation. Hold violations are fixed by adding delay (buffers) on the short path. Tools do this automatically ("hold fixing") after placement, because tlogic(min) depends on actual wire lengths.

Hold violations are more dangerous than setup violations, because a setup violation can be worked around in the lab by lowering the clock frequency, while a hold violation is a dead chip at any frequency.

### 8.4 Worked example

A design has these numbers from the library and timing report:

```
   tcq  = 60 ps
   tsu  = 40 ps
   th   = 10 ps
   critical path logic delay (max) = 1400 ps
   shortest path logic delay (min) = 30 ps
   clock skew: FF2's clock arrives 20 ps later than FF1's
```

**Maximum frequency**:

```
   Tclk(min) = tcq + tlogic(max) + tsu - skew
             = 60 + 1400 + 40 - 20
             = 1480 ps
   fmax      = 1 / 1480 ps = 675.7 MHz
```

(The positive skew helped: without it, Tclk(min) would be 1500 ps and fmax 666.7 MHz.)

**Hold check**:

```
   tcq + tlogic(min) >= th + skew
   60 + 30 = 90 ps  >=  10 + 20 = 30 ps
```

90 >= 30, so hold is satisfied with 60 ps of margin. Note that the same skew that helped setup hurts hold: FF2's late clock means FF2 is still holding when FF1's new data is already on its way.

**If the target is 800 MHz** (Tclk = 1250 ps): 1480 > 1250, the design fails setup by 230 ps. Options: shorten the critical path (better logic, faster cells), or split it into two stages with a flip-flop in the middle (pipelining, which adds a cycle of latency but roughly halves tlogic per stage).

### 8.5 What the timing report says

A static timing analysis (STA) tool computes, for every path, **slack = required time - arrival time**. Positive slack: the path meets timing with that much to spare. Negative slack: violation. The report lists the worst paths first. Making negative slack zero everywhere is called "timing closure", and it is a large fraction of the work in shipping a chip.

---

## 9. Metastability

### 9.1 What it is

If D changes inside the setup/hold window, the master latch freezes while its internal cross-coupled loop is halfway between states. The loop is like a ball balanced on top of a hill: it will eventually fall to 0 or 1, but how long that takes is unbounded in principle. During that time Q sits at an intermediate voltage, or oscillates. This is **metastability**.

```
   Q voltage
   VDD |                    ______________ (resolves to 1)
       |                  /
   mid |________________/                    <- stuck near the middle for a while
       |                \
     0 |                  \______________ (or resolves to 0)
       +------------------------------- time
       ^ clock edge with D changing right at it
```

The probability that the flip-flop is still unresolved after time t falls exponentially: P(t) = exp(-t / tau), where tau is a property of the flip-flop, typically a few tens of picoseconds. So if you wait a whole clock cycle before looking at Q, the chance of still seeing a bad value is astronomically small, but never exactly zero.

### 9.2 When it happens

Metastability cannot happen when the logic between two flip-flops on the **same clock** meets timing, because the timing tool has guaranteed D is stable in the window. It happens when D comes from somewhere with **no timing relationship to the clock**:

- A button or sensor input from outside the chip.
- A signal from another block running on a **different clock** (a clock domain crossing, CDC).
- A signal from the same clock frequency but a different, unrelated clock source.

In those cases D **will** eventually change inside the window; it is only a question of how often. With a 1 GHz clock and an input that changes a million times a second, and a window of 50 ps, you get about 50 window hits per second. Each is a possible metastable event.

### 9.3 The synchronizer

The standard fix is to pass the asynchronous signal through **two flip-flops in series** on the receiving clock, with no logic between them.

```
   async_in -->| FF_a |-->| FF_b |--> sync_out (safe to use in the receiving domain)
                  >          >
   clk_rx --------+----------+
```

FF_a may go metastable. But it has a full clock period to resolve before FF_b samples it. With tau around 30 ps and a period of 1000 ps, the probability of FF_b sampling a still-unresolved value is about exp(-1000/30) = exp(-33), roughly 10^-15 per event. Multiply by 50 events per second and you get a mean time between failures (MTBF) of hundreds of thousands of years. Good enough. For very fast clocks or safety-critical designs, use three flip-flops.

Rules:
1. Only single-bit signals go through a plain two-flop synchronizer. A multi-bit bus would have each bit resolve independently, giving a mix of old and new bits (see `01-number-systems.md` section 17.1, Gray codes, for the fix used in FIFOs).
2. No logic between the two flip-flops, and none between the sending flip-flop and FF_a (glitches from logic would be sampled).
3. The sending signal must be held long enough for the receiving clock to see it (at least one receiving period, ideally more; use a handshake for pulses).
4. Mark the synchronizer so timing tools do not report a "violation" on the async input (a `set_false_path` constraint) and so synthesis does not optimise the two flip-flops away.

```verilog
module sync2 (
    input  wire clk,
    input  wire async_in,
    output wire sync_out
);
    (* ASYNC_REG = "TRUE" *) reg ff_a, ff_b;   // attribute keeps them together on FPGAs
    always @(posedge clk) begin
        ff_a <= async_in;
        ff_b <= ff_a;
    end
    assign sync_out = ff_b;
endmodule
```

---

## 10. Reset: synchronous vs asynchronous

A flip-flop powers up in an unknown state (`x` in simulation). Every design needs a way to force known values: a **reset**.

### 10.1 Asynchronous reset

The reset acts immediately, independent of the clock, through a dedicated input on the flip-flop cell.

```verilog
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) q <= 1'b0;      // takes effect the instant rst_n goes low
    else        q <= d;
end
```

- Works even when the clock is not running (important at power-up, before the clock generator has started).
- The reset **release** (deassertion) must be synchronized to the clock, or different flip-flops may leave reset on different cycles, which is a metastability problem. Standard practice: assert asynchronously, release synchronously, using a small reset synchronizer block (two flip-flops on the reset signal, exactly like section 9.3).
- The flip-flop cell is slightly larger.

### 10.2 Synchronous reset

The reset is just another data input, sampled at the clock edge.

```verilog
always @(posedge clk) begin
    if (rst) q <= 1'b0;         // takes effect at the next rising edge
    else     q <= d;
end
```

- Reset becomes part of the data path logic (a mux or AND in front of D). Fully covered by normal timing analysis. No glitch sensitivity: a glitch on rst between edges is ignored.
- Needs a running clock. Does nothing if the clock is stopped.
- Slightly more logic per flip-flop, but the flip-flop cell is simpler.

### 10.3 Which to use

Both are common. Many companies standardise on **asynchronous assert, synchronous release** with active-low reset named `rst_n`. FPGA vendors often prefer synchronous. Whichever you choose, use it consistently, and never generate a reset from combinational logic (glitches), and never use reset for anything but initialisation (it is not a general-purpose "clear" signal; that should be a synchronous enable-and-clear on the data path).

Naming: `rst_n` (active low, common for async), `rst` (active high, common for sync).

---

## 11. Enable

Often a register should only update on some cycles. Add an enable.

```verilog
always @(posedge clk) begin
    if (en) q <= d;             // else q keeps its value (this is a flip-flop, not a latch,
end                             // because it is inside a posedge block)
```

Note the difference from the latch in section 4: this is `always @(posedge clk)`, so Q only changes at the edge. The "no else" here means "hold the old value", which the synthesiser implements as a 2:1 mux in front of D (or uses a flip-flop cell with a built-in enable):

```
   d ----|1    |
         | mux |---- D of FF ---|FF|---- q
   q ----|0    |                 >
   en ---| sel |
```

Never gate the clock with an AND gate to make an enable (`clk & en`); the gated clock glitches and its edges move. If you need to stop the clock for power, use the library's integrated clock gating cell, which is a latch-plus-AND designed for the purpose.

---

## 12. Registers

A **register** is n flip-flops sharing a clock, reset, and enable, treated as one n-bit value. In Verilog it is just a wider `reg`.

```verilog
module register #(parameter W = 8) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         en,
    input  wire [W-1:0] d,
    output reg  [W-1:0] q
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)   q <= {W{1'b0}};
        else if (en)  q <= d;
    end
endmodule
```

This is the single most common module in any chip. Everything else is variations.

---

## 13. Shift registers

**Problem**: convert between serial (one bit at a time) and parallel (all bits at once) data, or delay a signal by a known number of cycles.

### 13.1 Serial-in, parallel-out (SIPO)

Each flip-flop's output feeds the next one's input. Data enters at one end and marches along one position per clock.

```
   sin -->|FF0|-->|FF1|-->|FF2|-->|FF3|
            >      >      >      >
   clk -----+------+------+------+
             q[0]   q[1]   q[2]   q[3]
```

After four clocks, the four serial bits are available in parallel as q[3:0]. This is how a UART receiver assembles a byte.

```verilog
module sipo4 (
    input  wire       clk,
    input  wire       sin,
    output reg  [3:0] q
);
    always @(posedge clk)
        q <= {q[2:0], sin};     // shift left, new bit enters at q[0]
endmodule
```

The concatenation `{q[2:0], sin}` builds the new value: old bits 2, 1, 0 move up to positions 3, 2, 1, and sin lands in position 0.

### 13.2 Parallel-in, serial-out (PISO)

Load all bits at once, then shift one out per clock. This is a UART transmitter.

```verilog
module piso4 (
    input  wire       clk,
    input  wire       load,
    input  wire [3:0] d,
    output wire       sout
);
    reg [3:0] sr;
    always @(posedge clk) begin
        if (load) sr <= d;
        else      sr <= {1'b0, sr[3:1]};   // shift right, MSB fills with 0
    end
    assign sout = sr[0];
endmodule
```

### 13.3 Delay line

A shift register with the parallel outputs unused is simply an n-cycle delay. Used to align signals in pipelines.

---

## 14. Counters

A counter is a register plus an incrementer (an adder with one input tied to 1) feeding back.

### 14.1 Binary up counter

```
              +--------+       +-----+
        +---->| +1     |------>| reg |------+----> count
        |     +--------+       |  >  |      |
        |                      +-----+      |
        +-----------------------------------+
```

```verilog
module counter #(parameter W = 4) (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         en,
    output reg  [W-1:0] count
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)  count <= {W{1'b0}};
        else if (en) count <= count + 1'b1;
    end
endmodule
```

Sequence for W = 3: 000, 001, 010, 011, 100, 101, 110, 111, 000, ... It wraps modulo 2^W (`01-number-systems.md` section 7.2). To count to a non-power-of-two limit, add a compare:

```verilog
// counts 0 to 9 then wraps (a decade counter)
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)          count <= 4'd0;
    else if (count == 9) count <= 4'd0;
    else                 count <= count + 1'b1;
end
```

### 14.2 Up/down counter

```verilog
always @(posedge clk or negedge rst_n) begin
    if (!rst_n)  count <= 0;
    else if (en) count <= up ? count + 1'b1 : count - 1'b1;
end
```

The subtractor and adder share hardware (section 6 of `04-combinational-building-blocks.md`), so this is barely bigger than an up counter.

### 14.3 Ring counter

A shift register with its last output fed back to its first input, initialised to a single 1. The 1 circulates.

```
   +------------------------------------------+
   |                                          |
   +-->|FF0|-->|FF1|-->|FF2|-->|FF3|----------+
        q0     q1     q2     q3

   sequence: 1000, 0100, 0010, 0001, 1000, ...
```

Four flip-flops give four states (a binary counter would need only two flip-flops, but would need a decoder to get one-hot outputs). The ring counter's outputs are already one-hot, so it is used when you need "phase 0, phase 1, phase 2, phase 3" signals directly, with zero decode logic and no glitches between phases. Reset must load 0001, not 0000 (an all-zero ring counter stays at zero forever).

```verilog
module ring4 (input wire clk, input wire rst_n, output reg [3:0] q);
    always @(posedge clk or negedge rst_n)
        if (!rst_n) q <= 4'b0001;
        else        q <= {q[2:0], q[3]};
endmodule
```

### 14.4 Johnson (twisted ring) counter

Like a ring counter but the **inverted** last output is fed back. n flip-flops give 2n states.

```
   +--------------------------------------o---+       (bubble = inverter)
   |                                          |
   +-->|FF0|-->|FF1|-->|FF2|-->|FF3|----------+

   sequence (4 bits, 8 states):
   0000, 0001, 0011, 0111, 1111, 1110, 1100, 1000, 0000, ...
```

Each step changes exactly one bit (it is a Gray-like sequence), and any state can be decoded with a single 2-input AND gate (for example state 0011 is q1 AND NOT q2). Used for glitch-free multi-phase clock generation and in some display drivers.

```verilog
module johnson4 (input wire clk, input wire rst_n, output reg [3:0] q);
    always @(posedge clk or negedge rst_n)
        if (!rst_n) q <= 4'b0000;
        else        q <= {q[2:0], ~q[3]};
endmodule
```

### 14.5 Comparison

| Counter   | Flip-flops for N states | Decode cost         | Bits changing per step | Use                    |
|-----------|-------------------------|---------------------|------------------------|------------------------|
| Binary    | log2(N)                 | Full decoder        | up to all              | General counting       |
| Gray      | log2(N)                 | Full decoder        | exactly 1              | CDC pointers           |
| Ring      | N                       | None (one-hot)      | 2                      | Phase generation       |
| Johnson   | N/2                     | One 2-input gate    | 1                      | Phase generation, compact |

---

## 15. Clock dividers

**Problem**: derive a slower clock or a periodic enable from the system clock.

### 15.1 The right way: a periodic enable

Do not make a new clock. Make a one-cycle-wide pulse every N cycles and use it as an enable on the logic that should run slower. Everything stays in one clock domain and timing analysis stays simple.

```verilog
// tick goes high for one cycle every N cycles
module tick_gen #(parameter N = 100) (
    input  wire clk,
    input  wire rst_n,
    output reg  tick
);
    reg [$clog2(N)-1:0] cnt;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt  <= 0;
            tick <= 1'b0;
        end else if (cnt == N - 1) begin
            cnt  <= 0;
            tick <= 1'b1;
        end else begin
            cnt  <= cnt + 1'b1;
            tick <= 1'b0;
        end
    end
endmodule
```

`$clog2(N)` is the ceiling of log2(N), the number of bits needed to count to N-1.

### 15.2 A true divided clock (when you must)

Sometimes you really need a clock output, for example to drive an external chip. A divide-by-2 is a toggle flip-flop; divide-by-2N is a counter whose MSB is used. The output must come **directly from a flip-flop**, never from combinational logic (glitches on a clock are fatal).

```verilog
// divide by 2: toggles every edge
always @(posedge clk or negedge rst_n)
    if (!rst_n) clk_div2 <= 1'b0;
    else        clk_div2 <= ~clk_div2;
```

Anything clocked by clk_div2 is now in a **different clock domain**, and signals crossing back and forth need synchronizers. This is why the enable approach is preferred.

---

## 16. The register-transfer view of a chip

Put together everything above and you get the picture that every digital designer carries in their head:

```
   clk ------+-----------------+-----------------+-----------------+
             |                 |                 |                 |
          +-----+           +-----+           +-----+           +-----+
   in --->| REG |--> comb -->| REG |--> comb -->| REG |--> comb -->| REG |---> out
          |  A  |   logic    |  B  |   logic    |  C  |   logic    |  D  |
          +-----+     1      +-----+     2      +-----+     3      +-----+
             ^                                                        |
             |                        (feedback paths)                |
             +--------------------------------------------------------+
```

- **Registers** hold the state. Between edges they are constant.
- **Combinational logic** computes each register's next value from the current values of registers and inputs. It has a full clock period (minus tcq and tsu) to settle.
- **At every rising edge**, every register simultaneously loads its next value. The chip advances one step.

This is called **register-transfer level (RTL)** design because you describe it as "on each clock, transfer this function of these registers into that register". Verilog written in this style, one `always @(posedge clk)` block per register group and `always @(*)` or `assign` for the logic between, is called RTL code, and it is what synthesis tools consume.

Three consequences:

1. **Correctness is about logic, not timing.** As long as every path meets setup and hold, the chip's behaviour is exactly the discrete sequence of register values, and a simulator with zero-delay gates predicts it perfectly. Delays only decide whether the clock can be that fast.
2. **Speed is about the longest path.** fmax = 1 / (worst tcq + tlogic + tsu). To go faster, cut long logic chains by inserting registers (pipelining).
3. **Everything asynchronous is a special case.** Inputs from outside, other clock domains, and resets are the only places where timing analysis cannot protect you, and they get synchronizers.

### A complete small example

A register, a counter, and a synchronized external input, in one module. This is the shape of most RTL you will write.

```verilog
// rtl_example.v : count external button presses, output the count
module button_counter (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       button_async,   // from a pin, no timing relationship to clk
    output reg  [7:0] count
);
    // 1. synchronize the asynchronous input
    reg s1, s2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin s1 <= 1'b0; s2 <= 1'b0; end
        else        begin s1 <= button_async; s2 <= s1; end
    end

    // 2. detect the rising edge of the synchronized signal (one-cycle pulse)
    reg  s2_d;
    wire press = s2 & ~s2_d;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) s2_d <= 1'b0;
        else        s2_d <= s2;

    // 3. count presses
    always @(posedge clk or negedge rst_n)
        if (!rst_n)     count <= 8'd0;
        else if (press) count <= count + 1'b1;
endmodule

module tb_button_counter;
    reg clk = 0, rst_n = 0, button = 0;
    wire [7:0] count;
    button_counter dut (.clk(clk), .rst_n(rst_n), .button_async(button), .count(count));
    always #5 clk = ~clk;                       // 100 MHz-ish clock, period 10
    initial begin
        #12 rst_n = 1;
        #23 button = 1;  #40 button = 0;        // press 1 (asynchronous edges)
        #17 button = 1;  #40 button = 0;        // press 2
        #30 $display("count = %0d (expect 2)", count);
        $finish;
    end
endmodule
```

---

## 17. Pitfalls

1. **Inferring a latch by accident.** An `always @(*)` with a missing `else` or `default` creates a latch. Assign every output on every path, or give default values at the top of the block.

2. **Using `=` in a clocked block.** Blocking assignments in `always @(posedge clk)` make behaviour depend on statement order and can simulate differently from the synthesised hardware. Use `<=` for all registers.

3. **Using `<=` in combinational blocks.** The mirror mistake. Combinational `always @(*)` blocks should use `=`.

4. **Mixing blocking and non-blocking on the same variable.** Undefined territory. Never.

5. **Combinational feedback loops.** A signal that depends on itself without a flip-flop in the loop is an accidental latch or oscillator. Tools warn ("combinational loop"). Break it with a register.

6. **Unsynchronized inputs.** Any signal from outside the clock domain goes through a two-flop synchronizer before touching logic. No exceptions.

7. **Synchronizing a multi-bit bus with parallel two-flop synchronizers.** The bits resolve independently. Use Gray code (for counters), a handshake, or an asynchronous FIFO.

8. **Gating the clock with logic.** `assign gclk = clk & en;` produces glitches and moves edges. Use enables on the data path, or the library's clock-gating cell.

9. **Deriving a clock from combinational logic.** Same problem. A generated clock must come straight from a flip-flop output.

10. **Releasing an asynchronous reset without synchronizing it.** Some flip-flops leave reset a cycle earlier than others. Use a reset synchronizer.

11. **Believing a slower clock fixes hold violations.** It does not. Hold is independent of frequency.

12. **Ring counter reset to all zeros.** It never starts. Reset must load exactly one 1.

13. **Reading a counter's value in the same cycle you expect the increment.** The new value appears after the edge, one cycle later. Off-by-one-cycle bugs are the most common bugs in RTL.

---

## 18. Exercises

Answers in section 19.

### Easy

**E1.** For the NOR SR latch, start from Q = 1, Q' = 0 with S = R = 0. Apply R = 1 for a moment, then R = 0. Trace the two gate outputs step by step through the change.

**E2.** A D latch has en = 1 and D changes 0, 1, 0, 1 during the enable window, ending at 1 when en falls. What is Q after en falls? What would an edge-triggered flip-flop with a rising edge at the start of that window hold?

**E3.** Given tcq = 80 ps, tsu = 50 ps, tlogic(max) = 870 ps, no skew, what is fmax?

**E4.** Write the 8-state sequence of a 4-bit Johnson counter starting from 0000, and give the single 2-input AND expression that decodes state 1100.

**E5.** Explain in one or two sentences why a two-flop synchronizer does not eliminate metastability but makes it harmless in practice.

### Medium

**M1.** A path has tcq = 50 ps, tsu = 30 ps, th = 15 ps, tlogic(max) = 600 ps, tlogic(min) = 5 ps. The clock to the capturing flip-flop arrives 40 ps **earlier** than to the launching flip-flop (negative skew). Compute fmax and check hold. Then repeat for the capturing clock arriving 40 ps **later**.

**M2.** Write a Verilog module for a 4-bit up/down counter with synchronous reset, enable, and a `wrap` output that pulses for one cycle when the counter goes from 15 to 0 (counting up) or from 0 to 15 (counting down).

**M3.** A designer writes:
```verilog
always @(*) begin
    if (sel == 2'b00) y = a;
    else if (sel == 2'b01) y = b;
    else if (sel == 2'b10) y = c;
end
```
What hardware does this produce, why is it a problem, and what is the fix?

**M4.** The button_counter example detects a rising edge with `s2 & ~s2_d`. If the button bounces (toggles several times over 5 ms when pressed once) and clk is 100 MHz, how many presses will be counted? Describe a debounce circuit using a counter that fixes this.

**M5.** Explain why the setup constraint has "minus skew" and the hold constraint has "plus skew" when the capturing clock arrives late. Draw a waveform with two clock edges offset by the skew to justify each.

### Hard

**H1.** Design a flip-flop with a **synchronous** set, **synchronous** reset, and enable, with priority reset > set > enable. Write the Verilog and draw the mux structure in front of D that synthesis will create.

**H2.** A 3-stage pipeline has logic delays 900 ps, 400 ps, 500 ps between four registers, with tcq = 60 ps and tsu = 40 ps everywhere. (a) What is fmax? (b) The 900 ps stage is split into two stages of 450 ps each by adding a register. What is the new fmax, how many registers are there now, and what happened to the latency in cycles and in nanoseconds? (c) Why might the new fmax not be exactly what you calculated?

**H3.** A metastable flip-flop has tau = 25 ps and its clock period is 500 ps. The asynchronous input changes 10^6 times per second and the vulnerable window is 40 ps. Compute the rate of metastable events at FF_a, the probability that one is still unresolved after one period (when FF_b samples), and the MTBF of the two-flop synchronizer. Then compute the MTBF with a third flip-flop.

**H4.** Explain why an asynchronous FIFO uses Gray-coded read and write pointers synchronized across the two domains, and why a binary-coded pointer would fail. Refer to `01-number-systems.md` section 17.1 and give a concrete failing transition.

**H5.** A colleague proposes saving area by building a 16-bit register out of D latches with the clock as the enable, arguing "the clock is only high for half the cycle, so it is basically edge-triggered". Explain precisely what goes wrong if the register's output feeds an incrementer that feeds the register's input (a counter), including what value the register might hold after one clock pulse.

---

## 19. Answers

<details>
<summary>Click to expand answers</summary>

### Easy

**E1.** Start: Q = 1, Q' = 0, S = R = 0. Apply R = 1. NOR1 (inputs R = 1, Q' = 0): output Q goes to 0 (one gate delay). Now NOR2 (inputs S = 0, Q = 0): both zero, output Q' goes to 1 (one more gate delay). State: Q = 0, Q' = 1. Now R returns to 0. NOR1 (inputs R = 0, Q' = 1): Q stays 0 because Q' = 1 holds it. NOR2 (S = 0, Q = 0): Q' stays 1. The latch has been reset and holds Q = 0.

**E2.** The D latch is transparent while en = 1, so Q follows every change: 0, 1, 0, 1. When en falls, Q holds the last value, 1. An edge-triggered flip-flop samples only at the edge at the start of the window, when D was 0 (its first value), so it holds 0 for the whole cycle and ignores the later changes.

**E3.** Tclk(min) = 80 + 870 + 50 = 1000 ps. fmax = 1 GHz.

**E4.** 0000, 0001, 0011, 0111, 1111, 1110, 1100, 1000, then back to 0000. State 1100 (q3 q2 q1 q0 = 1, 1, 0, 0) is uniquely identified by q2 = 1 AND q1 = 0 (check: no other state in the sequence has q2 = 1 with q1 = 0). Decode = q2 & ~q1.

**E5.** The first flip-flop can still go metastable whenever the input changes in its window; nothing prevents that. But the second flip-flop samples the first one's output a full clock period later, and the probability that the first is still unresolved after that long is exponentially small (of the order of 10^-15 per event), so the expected time between failures becomes far longer than the product's lifetime.

### Medium

**M1.** Capturing clock early by 40 ps (skew = -40). Setup: Tclk >= tcq + tlogic(max) + tsu - skew = 50 + 600 + 30 + 40 = 720 ps, fmax = 1.389 GHz. Hold: tcq + tlogic(min) >= th + skew: 50 + 5 = 55 >= 15 - 40 = -25. Satisfied with 80 ps margin (early capture clock makes hold easy).
Capturing clock late by 40 ps (skew = +40). Setup: 50 + 600 + 30 - 40 = 640 ps, fmax = 1.5625 GHz. Hold: 55 >= 15 + 40 = 55. Exactly at the limit, zero margin. Any extra skew or a faster-than-expected short path would violate hold. Tools would insert a delay buffer on the short path.

**M2.**
```verilog
module updown4 (
    input  wire       clk,
    input  wire       rst,       // synchronous, active high
    input  wire       en,
    input  wire       up,
    output reg  [3:0] count,
    output reg        wrap
);
    always @(posedge clk) begin
        if (rst) begin
            count <= 4'd0;
            wrap  <= 1'b0;
        end else begin
            wrap <= 1'b0;
            if (en) begin
                count <= up ? count + 1'b1 : count - 1'b1;
                if (up  && count == 4'd15) wrap <= 1'b1;
                if (!up && count == 4'd0)  wrap <= 1'b1;
            end
        end
    end
endmodule
```
`wrap` is registered, so it pulses in the cycle after the transition, aligned with the new count value.

**M3.** When sel == 2'b11, y is not assigned, so it must hold its previous value: synthesis infers a latch on y with an enable equal to (sel != 2'b11). Problems: the latch enable is combinational and can glitch; the design is now level-sensitive; timing analysis becomes harder; lint flags it. Fix: add `else y = d;` (or whatever the fourth input should be), or `else y = 1'bx;` if truly don't-care, or assign a default `y = a;` at the top of the block before the if chain.

**M4.** Each bounce edge that survives the synchronizer produces a `press` pulse. A 5 ms bounce at 100 MHz is 500,000 cycles, plenty of time to count every bounce; a typical mechanical switch might produce 5 to 50 spurious presses. Debounce: after the synchronized signal changes, start a counter; only accept the new level if the signal has stayed constant for, say, 10 ms (1,000,000 cycles at 100 MHz, a 20-bit counter). Implementation: keep a `stable` register; each cycle, if s2 != stable then increment cnt, else clear cnt; when cnt reaches the threshold, set stable <= s2 and clear cnt. Detect edges on `stable` instead of on s2.

**M5.** Setup: the data launched at edge 1 (at time 0 on the launch clock) must arrive at the capture flip-flop before edge 2 on the capture clock. If the capture clock is late by skew, edge 2 at the capture flip-flop is at Tclk + skew, so the deadline is Tclk + skew - tsu: skew adds to the available time, which is the same as subtracting it from the required period. Hold: the data launched at edge 1 (time 0 at launch) must not arrive before the capture flip-flop has finished capturing the previous data at **its** edge 1, which is at time skew (late), plus th. So tcq + tlogic(min) must exceed skew + th: skew adds to the requirement.
```
   launch clk   __/‾‾‾‾\______/‾‾‾‾\____
   capture clk  ____/‾‾‾‾\______/‾‾‾‾\__      (late by skew)
                  |<->| skew
   setup: data from launch edge 1 must reach capture before capture edge 2 (later than launch edge 2: more time)
   hold:  data from launch edge 1 must not reach capture before capture edge 1 + th (later than launch edge 1: harder)
```

### Hard

**H1.**
```verilog
module dff_srs_en (
    input  wire clk,
    input  wire rst,     // sync reset, highest priority
    input  wire set,     // sync set
    input  wire en,
    input  wire d,
    output reg  q
);
    always @(posedge clk) begin
        if (rst)      q <= 1'b0;
        else if (set) q <= 1'b1;
        else if (en)  q <= d;
    end
endmodule
```
Mux structure in front of D. The lowest-priority condition (en) is the innermost mux and the highest-priority condition (rst) is the outermost, so that rst overrides everything:
```
   d ----|1   |
         |mux |-- m1 --|1   |
   q ----|0   |        |mux |-- m2 --|0   |
   en ---|sel |  1 ----|0   |        |mux |---- D --|FF|-- q
                set ---|sel |  0 ----|1   |          >
                                rst -|sel |
```
m1 = en ? d : q; m2 = set ? 1 : m1; D = rst ? 0 : m2. Synthesis will reduce this to a few gates: D = ~rst & (set | (en ? d : q)).

**H2.** (a) Worst stage: 60 + 900 + 40 = 1000 ps. fmax = 1 GHz. (b) Stages are now 450, 450, 400, 500. Worst: 60 + 500 + 40 = 600 ps. fmax = 1.667 GHz. Registers: 5 instead of 4. Latency: 4 cycles instead of 3; in time, 4 x 600 = 2400 ps instead of 3 x 1000 = 3000 ps. Throughput improved by 1.67x and even latency improved, because the pipeline was badly balanced before. (c) The split may not land at exactly 450/450 (logic does not always divide evenly; the register might have to go where the signal is a wide bus, adding flip-flops), the new register adds load and wire, and now the 500 ps stage is the critical one, so the gain is capped by it. Further balancing (moving logic between stages, called retiming) could approach 60 + 450 + 40 = 550 ps.

**H3.** Events per second at FF_a: input changes per second x fraction of time in the window = 10^6 x (40 ps / 500 ps) = 10^6 x 0.08 = 8 x 10^4 per second. Probability an event is unresolved after one period: exp(-500/25) = exp(-20) = 2.06 x 10^-9. Failure rate = 8 x 10^4 x 2.06 x 10^-9 = 1.65 x 10^-4 per second. MTBF = 1 / 1.65 x 10^-4 = 6060 seconds, about 1.7 hours. That is unacceptable. (This is a fast clock relative to tau; real designs would use a slower tau ratio or more stages.) With a third flip-flop, there are two full periods to resolve: exp(-1000/25) = exp(-40) = 4.25 x 10^-18. Failure rate = 8 x 10^4 x 4.25 x 10^-18 = 3.4 x 10^-13 per second. MTBF = 2.9 x 10^12 seconds, about 93,000 years. Three stages it is.

**H4.** The FIFO's full and empty flags are computed by comparing the write pointer (in the write clock domain) with the read pointer (in the read domain). Each pointer must be sent across to the other domain through synchronizers. A multi-bit binary pointer changing from 0111 to 1000 flips all four bits; the four synchronizer flip-flops sample at some arbitrary moment during those transitions and may capture any mixture, such as 1111 or 0000. The receiving side then computes a wildly wrong occupancy and may report empty when there is data (data loss) or not-full when it is full (overwrite). With Gray code, 7 to 8 is 0100 to 1100: one bit changes, so the synchronized value is either the old or the new pointer, both valid and at most one count stale. A stale pointer only makes the FIFO look slightly fuller or emptier than it is, which is conservative and safe in both directions.

**H5.** With the clock as the latch enable, the register is transparent for the entire high half of the clock. The incrementer's output feeds the register's input, which (being transparent) immediately shows the incremented value at its output, which the incrementer increments again, and so on. If the incrementer's delay is, say, 200 ps and the clock is high for 1000 ps, the value can increment about 5 times during one pulse. The register might hold count + 5, or count + 4, or something in between if the enable falls mid-transition (capturing a partially updated word with some bits new and some old, such as going from 0111 to 1000 and capturing 1111). The exact result depends on temperature, voltage, and manufacturing variation, so it differs chip to chip and run to run. This is exactly the race condition that edge triggering exists to prevent: a master-slave flip-flop never has a transparent path from D to Q, so the loop advances exactly once per edge.

</details>

---

## 20. Where this shows up in a real chip

A modern SoC (system on chip) contains tens of millions of flip-flops, and nearly all of them are the register from section 12 with reset and enable, arranged in exactly the register-transfer structure of section 16. The timing equation of section 8 is the basis of static timing analysis, which every chip runs on every path at multiple process, voltage, and temperature corners before tapeout, and "timing closure" (driving every negative slack to zero) is the main activity of the last months of a project. Pipelining, the response to a critical path that is too long, is why a CPU has 10 to 20 pipeline stages and why a GPU has hundreds of cycles of latency but enormous throughput.

Every chip has more than one clock: a CPU clock, a memory interface clock, several peripheral clocks, a real-time clock, and each external interface brings its own. Every boundary between them is a clock domain crossing, and every one uses the two-flop synchronizer from section 9, the Gray-coded asynchronous FIFO from exercise H4, or a handshake built from them. CDC bugs are among the most expensive in the industry because they are intermittent, temperature-dependent, and invisible in ordinary simulation; whole tool categories (CDC lint) exist to find missing synchronizers. Reset trees, with asynchronous assertion and synchronized release, are designed with the same care. Counters from section 14 are everywhere: timers, baud-rate generators, address generators, performance counters, and the program counter itself. The design methodology you learned here, all state in edge-triggered flip-flops, all logic between them combinational, all asynchronous inputs synchronized, is not a beginner's simplification; it is how production chips are built.
