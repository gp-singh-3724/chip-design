# Project 03: Flip-flops, registers, and counters

**What you will learn**
- How to write a clocked `always` block and why it uses `<=`.
- The difference between synchronous and asynchronous reset, and when to use each.
- How to build a register with enable, an up/down counter with load, a clock divider, and a switch debouncer.
- What setup and hold time mean, drawn on a timing diagram.
- How to generate a clock in a testbench and check outputs on clock edges.

**Prerequisites**
- Project 02 (buses, `always @(*)`, self-checking testbenches).
- Sequential logic theory in `../01-foundations/05-sequential-logic.md`.
- Section 8 of `../../lessons/00-theory/README.md` (the clock).
- Register and counter patterns in `../02-verilog/04-design-patterns.md`.
- Always blocks in `../02-verilog/03-always-blocks-and-procedural-code.md`.

## 1. Goal

Everything so far has been combinational: change the inputs, the outputs
follow. This project adds memory. In `../../lessons/03-counters/` you will
build the flip-flop, the register, and the counter, then two small practical
circuits (a clock divider and a debouncer) that appear in nearly every
Field Programmable Gate Array (FPGA) project ever made. You will also learn
to write a testbench with a free-running clock, which is the form every
later testbench in this curriculum takes.

## 2. Background

A D flip-flop (DFF) is a one-bit memory. It samples its `d` input on the
rising edge of the clock and holds that value on `q` until the next edge.
Between edges, `d` can do anything and `q` does not care. This is what
makes a chip predictable: all state changes at the same instants, and the
combinational logic between flip-flops has one full clock period to settle.

The two timing rules that make a flip-flop work are **setup time** (d must
be stable for a small window before the edge) and **hold time** (d must
stay stable for a small window after the edge). Violate either and the
flip-flop may go metastable, sitting at a voltage that is neither 0 nor 1
for an unpredictable time. `../01-foundations/05-sequential-logic.md`
explains the transistor-level reason; here you only need the picture:

```
   clk    ______________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾\______________
                        ^
              |<- tsu ->|<- th ->|
   d      ====X=========================X=============
              stable through this window
```

Reset puts the design into a known state at power-up. A **synchronous**
reset is just another input to the logic in front of the flip-flop, acting
only on a clock edge. An **asynchronous** reset forces `q` immediately,
regardless of the clock, through a dedicated pin on the flip-flop cell.
Most Application Specific Integrated Circuit (ASIC) design flows use an
asynchronous, active-low reset (`rst_n`) that is asserted asynchronously
and released synchronously; FPGA flows often prefer synchronous. Learn both.

## 3. Specification

### 3.1 D flip-flop, synchronous reset

Module `dff_sync`.

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| clk  | in  | 1 | clock, rising edge active |
| rst  | in  | 1 | synchronous reset, active high |
| d    | in  | 1 | data |
| q    | out | 1 | stored value |

Behaviour: on every rising edge of `clk`, if `rst` is 1 then `q` becomes 0,
otherwise `q` becomes `d`.

### 3.2 D flip-flop, asynchronous reset

Module `dff_async`, same ports but `rst_n` (active low). When `rst_n` is 0,
`q` is 0 immediately. When `rst_n` is 1, `q` follows `d` on rising edges.

```
   clk    __/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__
   rst_n  ‾‾‾‾‾‾‾‾‾‾‾‾\_______/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
   d      ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
   q      ______/‾‾‾‾‾‾\_____________/‾‾‾‾‾‾‾‾‾‾‾
                ^       ^             ^
        edge copies d   reset drops q at once   first edge after release
```

### 3.3 Register with enable

Module `reg_en` with parameter `WIDTH` (default 8).

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| clk  | in  | 1 | clock |
| rst_n | in | 1 | async reset, active low |
| en   | in  | 1 | when 1, load d on the edge; when 0, hold |
| d    | in  | WIDTH | data |
| q    | out | WIDTH | stored value |

### 3.4 Up/down counter with load

Module `counter` with parameter `WIDTH` (default 8).

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| clk  | in  | 1 | clock |
| rst_n | in | 1 | async reset, active low, count goes to 0 |
| load | in  | 1 | highest priority: count <= d |
| en   | in  | 1 | count when 1 |
| up   | in  | 1 | 1 counts up, 0 counts down |
| d    | in  | WIDTH | load value |
| count | out | WIDTH | current value |
| wrap | out | 1 | 1 for one cycle when the counter rolls over (max to 0 going up, 0 to max going down) |

Priority: reset, then load, then enable. Counting wraps modulo 2^WIDTH.

```
   clk    __/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__
   en     ______/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
   up     ‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\_______________________
   count  < 0    >< 0  >< 1  >< 2  >< 3  >< 2  >< 1  >< 0  >
```

### 3.5 Clock divider

Module `clk_div` with parameter `DIV` (default 4): output `tick` is high for
exactly one clock cycle every `DIV` cycles. This is a **clock enable**, not a
new clock. Do not drive flip-flop clock pins from logic; drive their enable
instead. `../02-verilog/06-lint-and-pitfalls.md` explains why (clock skew,
glitches, and timing analysis all break otherwise).

```
   clk    __/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__
   cnt    < 0  >< 1  >< 2  >< 3  >< 0  >< 1  >< 2  >< 3  >< 0
   tick   _____________________/‾‾‾‾‾\_________________/‾‾‾‾‾
```

### 3.6 Debouncer

Module `debounce` with parameter `STABLE_CYCLES` (default 1000). A
mechanical button bounces: it produces a burst of 0/1 transitions for a few
milliseconds after being pressed. The debouncer outputs `btn_clean`, which
changes only after `btn_raw` has held the same value for `STABLE_CYCLES`
consecutive clock cycles. Also output `pressed`, a single-cycle pulse on the
rising edge of `btn_clean`.

```
   btn_raw   ___/‾\_/‾‾\__/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
   btn_clean ___________________________________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
                                                ^ STABLE_CYCLES after last bounce
   pressed   ___________________________________/‾\_______________
```

## 4. Step-by-step build plan

### Step 1: the two flip-flops

```verilog
module dff_sync (
    input      clk,
    input      rst,
    input      d,
    output reg q
);
    always @(posedge clk) begin
        if (rst) q <= 1'b0;
        else     q <= d;
    end
endmodule

module dff_async (
    input      clk,
    input      rst_n,
    input      d,
    output reg q
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) q <= 1'b0;
        else        q <= d;
    end
endmodule
```

The only textual difference is `or negedge rst_n` in the sensitivity list,
but the synthesised hardware differs: the async version maps to a flip-flop
cell with a reset pin; the sync version maps to a plain flip-flop with an
AND gate in front of `d`. Run both through Yosys with `synth; stat` and
look at the cell names (`$_DFF_PN0_` versus `$_SDFF_PN0_` or `$_DFF_P_`
plus logic).

Why `<=` (non-blocking)? Because all flip-flops in the design update at the
same instant. Non-blocking assignments evaluate every right-hand side first,
then update every left-hand side together. With blocking `=`, the order of
statements would change the result, which is not how hardware behaves. See
`../02-verilog/03-always-blocks-and-procedural-code.md` for the full story.

### Step 2: register with enable

```verilog
module reg_en #(parameter WIDTH = 8) (
    input                  clk,
    input                  rst_n,
    input                  en,
    input      [WIDTH-1:0] d,
    output reg [WIDTH-1:0] q
);
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)  q <= {WIDTH{1'b0}};
        else if (en) q <= d;
    end
endmodule
```

There is no `else` branch. In a clocked block that is correct and means
"hold". This is the one place where a missing `else` does not create a
latch, because a flip-flop already is storage.

### Step 3: the counter

```verilog
module counter #(parameter WIDTH = 8) (
    input                  clk,
    input                  rst_n,
    input                  load,
    input                  en,
    input                  up,
    input      [WIDTH-1:0] d,
    output reg [WIDTH-1:0] count,
    output                 wrap
);
    wire at_max = (count == {WIDTH{1'b1}});
    wire at_min = (count == {WIDTH{1'b0}});

    assign wrap = en & ~load & ((up & at_max) | (~up & at_min));

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)      count <= {WIDTH{1'b0}};
        else if (load)   count <= d;
        else if (en) begin
            if (up) count <= count + 1'b1;
            else    count <= count - 1'b1;
        end
    end
endmodule
```

The `if / else if` chain encodes priority. `wrap` is combinational and is
high during the cycle in which the roll-over will happen on the next edge.
That choice is a specification decision; write it down in the README.

### Step 4: clock divider

```verilog
module clk_div #(parameter DIV = 4) (
    input      clk,
    input      rst_n,
    output reg tick
);
    localparam CW = (DIV <= 2) ? 1 : $clog2(DIV);
    reg [CW-1:0] cnt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt  <= {CW{1'b0}};
            tick <= 1'b0;
        end else if (cnt == DIV - 1) begin
            cnt  <= {CW{1'b0}};
            tick <= 1'b1;
        end else begin
            cnt  <= cnt + 1'b1;
            tick <= 1'b0;
        end
    end
endmodule
```

`$clog2(DIV)` gives the number of bits needed to count to DIV-1. It is a
system function that iverilog and every synthesiser accept. Note that `tick`
is registered: it comes straight from a flip-flop, so it is glitch-free.

### Step 5: debouncer

```verilog
module debounce #(parameter STABLE_CYCLES = 1000) (
    input      clk,
    input      rst_n,
    input      btn_raw,
    output reg btn_clean,
    output     pressed
);
    localparam CW = $clog2(STABLE_CYCLES + 1);
    reg [1:0]    sync;      // two-flop synchroniser
    reg [CW-1:0] cnt;
    reg          clean_d;

    wire btn_s = sync[1];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) sync <= 2'b00;
        else        sync <= {sync[0], btn_raw};
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt       <= {CW{1'b0}};
            btn_clean <= 1'b0;
        end else if (btn_s == btn_clean) begin
            cnt <= {CW{1'b0}};
        end else if (cnt == STABLE_CYCLES - 1) begin
            cnt       <= {CW{1'b0}};
            btn_clean <= btn_s;
        end else begin
            cnt <= cnt + 1'b1;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) clean_d <= 1'b0;
        else        clean_d <= btn_clean;
    end

    assign pressed = btn_clean & ~clean_d;
endmodule
```

Two ideas hide in here that you will reuse forever. The **two-flop
synchroniser** (`sync`) takes an input that changes at random times relative
to the clock and gives the second flop a whole cycle to recover if the first
one goes metastable. The **edge detector** (`clean_d` and the AND) turns a
level into a one-cycle pulse.

### Step 6: the testbench with a clock generator

```verilog
`timescale 1ns/1ps
module counter_tb;
    reg        clk = 0;
    reg        rst_n = 0;
    reg        load = 0, en = 0, up = 1;
    reg  [7:0] d = 0;
    wire [7:0] count;
    wire       wrap;
    integer    errors = 0;

    counter #(.WIDTH(8)) dut (
        .clk(clk), .rst_n(rst_n), .load(load), .en(en), .up(up),
        .d(d), .count(count), .wrap(wrap)
    );

    always #5 clk = ~clk;        // 10 ns period, 100 MHz

    task expect_count(input [7:0] e);
        begin
            if (count !== e) begin
                errors = errors + 1;
                $display("FAIL t=%0t count=%0d expected %0d", $time, count, e);
            end
        end
    endtask

    initial begin
        $dumpfile("counter.vcd");
        $dumpvars(0, counter_tb);

        // T1: reset holds count at 0
        repeat (3) @(posedge clk);
        expect_count(0);
        rst_n = 1;

        // T2: count up
        @(negedge clk) en = 1;
        repeat (5) @(posedge clk);
        @(negedge clk) expect_count(5);

        // T3: load has priority over en
        d = 8'd250; load = 1;
        @(posedge clk);
        @(negedge clk) begin load = 0; expect_count(250); end

        // T4: wrap going up
        repeat (5) @(posedge clk);
        @(negedge clk) expect_count(255);
        if (wrap !== 1'b1) begin errors = errors + 1; $display("FAIL wrap not set at 255"); end
        @(posedge clk);
        @(negedge clk) expect_count(0);

        // T5: count down and wrap at 0
        up = 0;
        @(posedge clk);
        @(negedge clk) expect_count(255);

        if (errors == 0) $display("PASS");
        else             $display("FAIL: %0d errors", errors);
        $finish;
    end
endmodule
```

The convention: **drive inputs on the negative edge, check outputs on the
negative edge**. That keeps the testbench's changes well away from the
sampling edge, so there is never a race between the testbench and the
design about which happens first at `posedge clk`. It also mimics real
setup and hold margins.

## 5. Testbench plan

| Test | Module | What it checks |
|------|--------|----------------|
| DFF_SYNC_RESET | dff_sync | with rst=1, q stays 0 even when d=1; q only goes 0 on an edge |
| DFF_SYNC_FOLLOW | dff_sync | q equals the value of d that was present at the previous edge |
| DFF_ASYNC_IMMEDIATE | dff_async | rst_n drops between edges and q goes 0 in the same time step |
| DFF_ASYNC_RELEASE | dff_async | after rst_n rises, q stays 0 until the next edge, then follows d |
| DFF_MID_CYCLE | both | d pulses high between edges and q never sees it (exercise 5 of Lesson 00) |
| REG_HOLD | reg_en | with en=0, q holds across 10 edges while d changes every cycle |
| REG_LOAD | reg_en | with en=1, q follows d one cycle later |
| CNT_RESET | counter | count=0 during and after reset |
| CNT_UP | counter | 5 enabled cycles give count=5 |
| CNT_LOAD_PRIORITY | counter | load=1 and en=1 together loads d |
| CNT_WRAP_UP | counter | 255 -> 0, wrap high for exactly one cycle |
| CNT_WRAP_DOWN | counter | 0 -> 255 going down, wrap high |
| CNT_HOLD | counter | en=0 holds for 10 cycles |
| CNT_W4 | counter WIDTH=4 | wraps at 15 |
| DIV_PERIOD | clk_div DIV=4 | tick high once every 4 cycles, measured over 40 cycles |
| DIV_WIDTH | clk_div | tick is high for exactly one cycle |
| DIV_1 | clk_div DIV=1 | tick high every cycle (edge case) |
| DEB_BOUNCE | debounce STABLE=8 | a raw input that toggles every 2 cycles for 20 cycles produces no change on btn_clean |
| DEB_SETTLE | debounce STABLE=8 | raw held high for 8 cycles then produces btn_clean=1 |
| DEB_PULSE | debounce | pressed is high for exactly one cycle |
| DEB_RELEASE | debounce | raw low for 8 cycles gives btn_clean=0 and no pressed pulse |

For the debouncer, use a small `STABLE_CYCLES` in the testbench via
`#(.STABLE_CYCLES(8))` so the simulation is short. The default of 1000 is
for a 100 MHz clock, giving 10 microseconds, which is on the short side for
real buttons; on hardware you would use around 500,000 for 5 ms.

## 6. Acceptance criteria

- [ ] All six modules compile with `iverilog -g2012 -Wall` with no warnings.
- [ ] All testbenches print PASS.
- [ ] Every testbench drives inputs on `negedge clk` and checks on `negedge clk`.
- [ ] `verilator --lint-only -Wall` is clean for every module.
- [ ] In the waveform for `dff_async`, `q` falls at the exact time `rst_n` falls, not at the next clock edge. Take a screenshot for the README.
- [ ] In the waveform for `dff_sync`, `q` falls at the next clock edge after `rst` rises.
- [ ] Yosys `synth; stat` on `counter` shows WIDTH flip-flops (8 by default) and no latches.
- [ ] `clk_div` does not use `tick` as a clock anywhere (grep for `posedge tick` finds nothing).
- [ ] README written per section 9.

## 7. Stretch goals

1. **Gray code counter.** A counter whose output changes only one bit per
   step. Needed for asynchronous FIFOs (Project 07). Convert binary to Gray
   with `gray = bin ^ (bin >> 1)`.
2. **Timer with programmable period**, a register holding the period and a
   compare that fires `tick`. This is the core of every hardware timer
   peripheral.
3. **Pulse-width modulation (PWM)**: a counter and a comparator, duty cycle
   from a register. Drive an LED's brightness if you have an FPGA board.
4. **Shift register** with serial in, parallel out; you will need it for the
   UART in Project 06.
5. **Measure the flip-flop timing** by reading a SKY130 liberty file
   (`sky130_fd_sc_hd__dfxtp_1`): find the setup and hold times and the
   clock-to-q delay. `../05-physical-design/03-static-timing-analysis.md`
   explains how to read the tables.

## 8. Common mistakes

- **Blocking assignments in clocked blocks.** `q = d;` inside
  `always @(posedge clk)` simulates correctly for a single flip-flop but
  breaks the moment two flip-flops depend on each other. Always `<=`.
- **Driving inputs on the posedge in the testbench.** The design and the
  testbench race. Sometimes the design sees the old value, sometimes the
  new. Drive on negedge.
- **Reset in the sensitivity list but active-high polarity mismatch.**
  `always @(posedge clk or negedge rst_n) if (rst_n)` is wrong. The
  condition must match the edge.
- **Using the divided signal as a clock.** `always @(posedge tick)` creates
  a second clock domain, breaks timing analysis, and produces glitches on
  FPGAs. Use `if (tick)` inside the main clock's block instead.
- **Forgetting to reset the counter in the divider.** An unreset `cnt`
  starts as X and stays X forever in simulation.
- **Off-by-one in the divider.** Counting `0` to `DIV-1` gives DIV cycles.
  Counting `0` to `DIV` gives DIV+1.
- **Mixing async and sync reset styles** in the same design. Pick one per
  project and state it in the README.
- **Not synchronising an external input.** A button, a UART receive pin, or
  any signal from another clock domain must go through two flip-flops
  before being used.
- **Initialising with `reg q = 0;`** and no reset. That works on FPGA
  (initial values are loaded from the bitstream) but not on an ASIC. Use a
  reset.

## 9. What to write in the README for the portfolio

1. A one-paragraph summary of the six modules.
2. A table of the reset style per module and a sentence on why async
   active-low was chosen (or sync, if you chose that).
3. Two annotated waveform screenshots: async reset dropping `q` mid-cycle,
   and the counter wrapping with `wrap` high for one cycle.
4. The timing diagram for setup and hold, redrawn by you, with the numbers
   from the SKY130 liberty file if you did stretch goal 5.
5. The test table from section 5 with results.
6. A "testbench conventions" paragraph: negedge driving, `!==` checks,
   PASS/FAIL summary. You will point future readers here from every later
   project.
7. What you would change: for example, whether `wrap` should be registered.

## 10. Exercises

**Easy**
1. Write a T flip-flop (toggles when `t` is 1) using `dff_async` as a
   building block and a single XOR gate.
2. Make the counter saturate instead of wrap when a new input `sat` is 1.
3. Change the testbench clock to 8 ns period. Which lines change? (Only
   one.)

**Medium**
4. Build a 4-digit BCD (binary-coded decimal) counter from four 0 to 9
   counters, each enabling the next when it wraps. Print the digits every
   cycle with `$display("%0d%0d%0d%0d", ...)`.
5. Write a `clk_div` variant that outputs a 50 percent duty-cycle square
   wave with period `2*DIV` cycles, still registered, still not used as a
   clock. Verify the duty cycle in the testbench by counting high cycles.
6. Add a `btn_released` pulse to the debouncer.

**Hard**
7. Model metastability in a testbench: drive `btn_raw` so that it changes
   exactly at `posedge clk` (use blocking assignment at the same time step)
   and observe whether iverilog gives the old or new value. Explain why the
   two-flop synchroniser makes the answer not matter.
8. Build a linear feedback shift register (LFSR) of 8 bits with taps at
   bits 8, 6, 5, 4 (polynomial x^8 + x^6 + x^5 + x^4 + 1). Show it cycles
   through 255 states before repeating. LFSRs are used for pseudo-random
   test patterns in Design For Test (DFT) logic.
9. Write a watchdog timer: if `kick` is not asserted for N cycles, assert
   `reset_out` for 16 cycles. Test both the normal path and the timeout.

## 11. Where this shows up in a real chip

A modern System on Chip (SoC) contains hundreds of millions of flip-flops,
and the counter you wrote is the template for all of them: the program
counter, every timer, every address generator in a Direct Memory Access
(DMA) engine, the sequence numbers in a network interface. The synchroniser
in the debouncer is not a toy: every signal crossing between clock domains
in a chip passes through exactly that two-flop structure, and Clock Domain
Crossing (CDC) verification tools exist specifically to check that nobody
forgot one. Reset strategy is a design-wide decision made by the chip
architect and enforced by lint; the choice between synchronous and
asynchronous reset affects cell library selection, timing closure, and the
power-on sequence. Setup and hold, which you drew by hand here, are what
Static Timing Analysis (STA) checks across every one of those millions of
flip-flops before a chip is allowed to go to the fab.
