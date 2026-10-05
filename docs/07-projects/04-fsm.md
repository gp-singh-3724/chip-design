# Project 04: Finite state machines

**What you will learn**
- What a finite state machine (FSM) is and why almost all control logic in a chip is one.
- The difference between Moore and Mealy machines, and when each is the right choice.
- The three-always-block coding style that synthesis tools recognise cleanly.
- Binary versus one-hot state encoding and what each costs.
- How to test an FSM by checking its state transitions, not just its outputs.

**Prerequisites**
- Project 03 (clocked always blocks, reset, negedge-driven testbenches).
- FSM theory in `../01-foundations/06-finite-state-machines.md`.
- Always blocks in `../02-verilog/03-always-blocks-and-procedural-code.md`.
- `case` statements and `localparam` from `../02-verilog/02-language-basics.md`.

## 1. Goal

Build three FSMs of increasing size in `../../lessons/04-fsm/`: a sequence
detector that recognises the bit pattern 1011 on a serial input, a traffic
light controller with a timer, and a vending machine that accepts coins and
dispenses when the total is reached. Each will have a state diagram in the
README, a clean three-block implementation, and a testbench that walks the
machine through every transition and confirms it took the right one.

## 2. Background

A counter has state (its count) but only one kind of transition (add one).
An FSM generalises this: a set of named states, and transitions between
them that depend on the inputs. The state is stored in flip-flops, the
next-state logic is combinational, and the outputs are computed from the
state (Moore) or from the state and the inputs together (Mealy).

```
              +---------------------+
   inputs --->|  next-state logic   |---> next_state
              |   (combinational)   |
     +------->|                     |
     |        +---------------------+
     |                   |
     |                   v
     |        +---------------------+
     |        |  state register     |<--- clk, rst_n
     |        |   (flip-flops)      |
     |        +---------------------+
     |                   |
     +-------------------+---> state
                         |
              +---------------------+
   inputs --->|  output logic       |---> outputs
   (Mealy)    |   (combinational)   |
              +---------------------+
```

Moore outputs change only on a clock edge (because they depend only on the
registered state), so they are glitch-free and easy to reason about, but
they respond one cycle later. Mealy outputs can react in the same cycle
as the input but are combinational functions of inputs, which can glitch
and can create long timing paths. The full trade-off and the theory of
state minimisation is in `../01-foundations/06-finite-state-machines.md`.

## 3. Specification

### 3.1 Sequence detector, pattern 1011

Module `seq_detect`. Detects the overlapping pattern `1011` on a serial
input. Overlapping means that in the stream `1011011`, the pattern is found
twice (positions 0 to 3 and 3 to 6, sharing the final 1 of the first).

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| clk  | in  | 1 | clock |
| rst_n | in | 1 | async reset, active low |
| din  | in  | 1 | serial input, one bit per cycle |
| found | out | 1 | Moore output: 1 for the cycle after the last bit of a match was sampled |

State diagram (Moore, states named by how much of the pattern has been seen):

```
              0                 0
           +------+          +------+
           |      v          |      v
        +-----+ 1  +-----+ 0  +-----+ 1  +-----+ 1  +--------+
   ---->| S0  |--->| S1  |--->| S10 |--->| S101|--->| S1011  |
        +-----+    +-----+    +-----+    +-----+    +--------+
           ^          ^  |               |             |   |
           |          |  +-------+       | 0           |   | 0
           |          |     1    |       v             |   v
           |          +----------+    (to S0)          |  (to S10)
           |                                           | 1
           +-------------------------------------------+---> S1... see table
```

Diagrams get crowded; the transition table is the authoritative form:

| State | din=0 | din=1 | found |
|-------|-------|-------|-------|
| S0    | S0    | S1    | 0 |
| S1    | S10   | S1    | 0 |
| S10   | S0    | S101  | 0 |
| S101  | S10   | S1011 | 0 |
| S1011 | S10   | S1    | 1 |

Worked reasoning for the S1011 row: after seeing 1011, if the next bit is 1
we have seen `...10111`. The longest suffix that is a prefix of 1011 is
just `1`, so go to S1. If the next bit is 0 we have `...10110`; the longest
matching suffix is `10`, so go to S10. This overlap analysis is exactly what
the Knuth-Morris-Pratt string algorithm does, and it is why the S1 row on
din=1 stays in S1 rather than resetting.

```
   clk    __/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__/‾‾\__
   din    < 1  >< 0  >< 1  >< 1  >< 0  >< 1  >< 1  >< 0  >
   state  <S0 ><S1 ><S10><S101><S1011><S10><S101><S1011><S10>
   found  ____________________/‾‾‾‾‾\___________/‾‾‾‾‾\_____
```

### 3.2 Traffic light controller

Module `traffic`. Two roads, north-south (NS) and east-west (EW). A
pedestrian button on either road requests a shorter cycle.

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| clk  | in  | 1 | clock |
| rst_n | in | 1 | async reset |
| tick | in  | 1 | one-cycle pulse from a clock divider; all durations are counted in ticks |
| ped_req | in | 1 | pedestrian request, level |
| ns   | out | 2 | 00 red, 01 yellow, 10 green |
| ew   | out | 2 | same encoding |
| walk | out | 1 | 1 during the all-red walk state |

| State | ns | ew | walk | Duration (ticks) | Next |
|-------|----|----|------|------------------|------|
| NS_GREEN | green | red | 0 | 8 (4 if ped_req seen) | NS_YELLOW |
| NS_YELLOW | yellow | red | 0 | 2 | ALL_RED_1 |
| ALL_RED_1 | red | red | 0 | 1 | EW_GREEN |
| EW_GREEN | red | green | 0 | 8 (4 if ped_req seen) | EW_YELLOW |
| EW_YELLOW | red | yellow | 0 | 2 | ALL_RED_2 |
| ALL_RED_2 | red | red | 0 | 1 | WALK if ped_req latched, else NS_GREEN |
| WALK | red | red | 1 | 6 | NS_GREEN |

A pedestrian request is latched when seen and cleared when WALK ends. This
machine has a timer inside it: the state and the tick counter together form
the state. That is normal and is how nearly every real controller works.

### 3.3 Vending machine

Module `vending`. Accepts 5 and 10 rupee coins; an item costs 20. Dispenses
when the total reaches 20 or more and returns 5 if the total is 25.

| Port | Dir | Width | Meaning |
|------|-----|-------|---------|
| clk  | in  | 1 | clock |
| rst_n | in | 1 | async reset |
| coin5 | in | 1 | one-cycle pulse: a 5 rupee coin was inserted |
| coin10 | in | 1 | one-cycle pulse: a 10 rupee coin was inserted |
| cancel | in | 1 | one-cycle pulse: return everything |
| dispense | out | 1 | one-cycle pulse |
| refund | out | 3 | number of 5 rupee coins to return, valid with refund_valid |
| refund_valid | out | 1 | one-cycle pulse |

States are the total so far: T0, T5, T10, T15. From T15, coin10 goes to
dispense with refund 1. Cancel from Tn returns n/5 coins.

This one is a Mealy machine: `dispense` fires in the same cycle as the coin
pulse that completes the purchase, without waiting a cycle. Compare with
the Moore sequence detector, whose `found` comes a cycle after the match.

## 4. Step-by-step build plan

### Step 1: draw before you code

For each machine, draw the state diagram on paper and write the transition
table. If you cannot fill in every cell of the table (every state, every
input combination), the spec is incomplete and the code will be wrong.

### Step 2: the three-always-block style

```verilog
module seq_detect (
    input      clk,
    input      rst_n,
    input      din,
    output reg found
);
    localparam [2:0] S0    = 3'd0,
                     S1    = 3'd1,
                     S10   = 3'd2,
                     S101  = 3'd3,
                     S1011 = 3'd4;

    reg [2:0] state, state_next;

    // Block 1: state register. The ONLY sequential block.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) state <= S0;
        else        state <= state_next;
    end

    // Block 2: next-state logic. Pure combinational.
    always @(*) begin
        state_next = state;               // default: hold
        case (state)
            S0:    state_next = din ? S1    : S0;
            S1:    state_next = din ? S1    : S10;
            S10:   state_next = din ? S101  : S0;
            S101:  state_next = din ? S1011 : S10;
            S1011: state_next = din ? S1    : S10;
            default: state_next = S0;
        endcase
    end

    // Block 3: output logic. Moore: depends on state only.
    always @(*) begin
        found = (state == S1011);
    end
endmodule
```

Why three blocks? Because it separates the three things that can go wrong.
Block 1 never changes. Block 2 is a direct transcription of the transition
table, so you can review it against the table row by row. Block 3 is where
Moore and Mealy differ. Synthesis tools detect this pattern and report the
FSM by name with its state encoding, which helps in timing reports. Some
teams merge blocks 2 and 3 into one combinational block; never merge block
1 with the others.

The `state_next = state;` default line is essential. Without it, any case
where you forget to assign `state_next` becomes a latch.

### Step 3: encoding

`localparam` with `3'd0`, `3'd1`, ... is **binary** encoding: five states in
three flip-flops. One-hot encoding uses one flip-flop per state:

```verilog
    localparam [4:0] S0    = 5'b00001,
                     S1    = 5'b00010,
                     S10   = 5'b00100,
                     S101  = 5'b01000,
                     S1011 = 5'b10000;
    reg [4:0] state, state_next;
```

with the output becoming `found = state[4];`, a plain wire with no decoder.

| | Binary | One-hot |
|---|---|---|
| Flip-flops for N states | ceil(log2 N) | N |
| Next-state logic | denser, more gate levels | sparse, one or two levels |
| Output decode | comparator per output | a single bit |
| Best on | ASIC when area matters, small FSMs | FPGA (flip-flops are cheap), speed-critical FSMs |
| Illegal states | few unused codes | 2^N - N unused codes, needs recovery logic |

On an FPGA the synthesiser will often re-encode your FSM to one-hot
automatically. On an ASIC it usually keeps what you wrote. Try both in
Yosys and compare `stat` output.

### Step 4: the traffic controller with an embedded timer

```verilog
module traffic (
    input            clk,
    input            rst_n,
    input            tick,
    input            ped_req,
    output reg [1:0] ns,
    output reg [1:0] ew,
    output reg       walk
);
    localparam [1:0] RED = 2'b00, YELLOW = 2'b01, GREEN = 2'b10;
    localparam [2:0] NS_GREEN = 3'd0, NS_YELLOW = 3'd1, ALL_RED_1 = 3'd2,
                     EW_GREEN = 3'd3, EW_YELLOW = 3'd4, ALL_RED_2 = 3'd5,
                     WALK = 3'd6;

    reg [2:0] state, state_next;
    reg [3:0] timer;          // counts ticks spent in the current state
    reg       ped_latch;
    reg [3:0] duration;       // how long the current state lasts

    wire timer_done = tick && (timer == duration - 1);

    // Duration lookup. Combinational.
    always @(*) begin
        case (state)
            NS_GREEN, EW_GREEN: duration = ped_latch ? 4'd4 : 4'd8;
            NS_YELLOW, EW_YELLOW: duration = 4'd2;
            WALK: duration = 4'd6;
            default: duration = 4'd1;
        endcase
    end

    // State register plus timer plus pedestrian latch.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= NS_GREEN;
            timer     <= 4'd0;
            ped_latch <= 1'b0;
        end else begin
            if (ped_req) ped_latch <= 1'b1;
            if (timer_done) begin
                state <= state_next;
                timer <= 4'd0;
                if (state == WALK) ped_latch <= 1'b0;
            end else if (tick) begin
                timer <= timer + 1'b1;
            end
        end
    end

    // Next state: only consulted when timer_done.
    always @(*) begin
        state_next = state;
        case (state)
            NS_GREEN:  state_next = NS_YELLOW;
            NS_YELLOW: state_next = ALL_RED_1;
            ALL_RED_1: state_next = EW_GREEN;
            EW_GREEN:  state_next = EW_YELLOW;
            EW_YELLOW: state_next = ALL_RED_2;
            ALL_RED_2: state_next = ped_latch ? WALK : NS_GREEN;
            WALK:      state_next = NS_GREEN;
            default:   state_next = NS_GREEN;
        endcase
    end

    // Moore outputs.
    always @(*) begin
        ns = RED; ew = RED; walk = 1'b0;
        case (state)
            NS_GREEN:  ns = GREEN;
            NS_YELLOW: ns = YELLOW;
            EW_GREEN:  ew = GREEN;
            EW_YELLOW: ew = YELLOW;
            WALK:      walk = 1'b1;
            default: ;
        endcase
    end
endmodule
```

Note the timer lives in the same sequential block as the state. It is still
one machine; the timer is just extra state that would be unreadable as
named states (NS_GREEN_1, NS_GREEN_2, ...). The `ped_latch` clear-on-WALK
and set-on-request could collide in the same cycle; the code as written
gives set priority because it comes first and the later assignment for the
same cycle wins in non-blocking semantics. Decide what you want, and test
it (see test TR_PED_DURING_WALK).

### Step 5: the vending machine (Mealy)

```verilog
module vending (
    input            clk,
    input            rst_n,
    input            coin5,
    input            coin10,
    input            cancel,
    output reg       dispense,
    output reg [2:0] refund,
    output reg       refund_valid
);
    localparam [1:0] T0 = 2'd0, T5 = 2'd1, T10 = 2'd2, T15 = 2'd3;
    reg [1:0] state, state_next;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) state <= T0;
        else        state <= state_next;
    end

    // Next state and Mealy outputs together, since both depend on inputs.
    always @(*) begin
        state_next   = state;
        dispense     = 1'b0;
        refund       = 3'd0;
        refund_valid = 1'b0;

        if (cancel) begin
            state_next   = T0;
            refund       = {1'b0, state};   // T5=1 coin, T10=2, T15=3
            refund_valid = (state != T0);
        end else if (coin10) begin
            case (state)
                T0:  state_next = T10;
                T5:  state_next = T15;
                T10: begin state_next = T0; dispense = 1'b1; end
                T15: begin state_next = T0; dispense = 1'b1;
                           refund = 3'd1; refund_valid = 1'b1; end
                default: state_next = T0;
            endcase
        end else if (coin5) begin
            case (state)
                T0:  state_next = T5;
                T5:  state_next = T10;
                T10: state_next = T15;
                T15: begin state_next = T0; dispense = 1'b1; end
                default: state_next = T0;
            endcase
        end
    end
endmodule
```

The `refund = {1'b0, state}` line works only because the state encoding was
chosen so that the code equals the number of coins. That is a deliberate
trick; comment it, because a future change of encoding would break it
silently.

## 5. Testbench plan

The important new idea: **check the state, not only the outputs**. The
testbench can read `dut.state` through hierarchical reference. This is
acceptable in a unit testbench (it would not be in a system-level test,
where internals are hidden).

```verilog
`timescale 1ns/1ps
module seq_detect_tb;
    reg clk = 0, rst_n = 0, din = 0;
    wire found;
    integer errors = 0;

    seq_detect dut (.clk(clk), .rst_n(rst_n), .din(din), .found(found));
    always #5 clk = ~clk;

    // Drive one bit, then check the state the machine moved to.
    task step(input bit_in, input [2:0] exp_state, input exp_found);
        begin
            @(negedge clk) din = bit_in;
            @(posedge clk); #1;
            if (dut.state !== exp_state || found !== exp_found) begin
                errors = errors + 1;
                $display("FAIL t=%0t din=%b state=%0d exp=%0d found=%b exp=%b",
                         $time, bit_in, dut.state, exp_state, found, exp_found);
            end
        end
    endtask

    initial begin
        $dumpfile("seq.vcd"); $dumpvars(0, seq_detect_tb);
        repeat (2) @(negedge clk); rst_n = 1;

        // SD_BASIC: 1 0 1 1
        step(1, dut.S1,    0);
        step(0, dut.S10,   0);
        step(1, dut.S101,  0);
        step(1, dut.S1011, 1);
        // SD_OVERLAP: continue 0 1 1 -> second match
        step(0, dut.S10,   0);
        step(1, dut.S101,  0);
        step(1, dut.S1011, 1);
        // SD_REPEAT_ONES: 1 1 1 stays in S1
        step(1, dut.S1, 0);
        step(1, dut.S1, 0);
        // SD_FALSE_START: 1 0 0 goes back to S0
        step(0, dut.S10, 0);
        step(0, dut.S0,  0);

        if (errors == 0) $display("PASS"); else $display("FAIL: %0d", errors);
        $finish;
    end
endmodule
```

`dut.S1` reads the localparam through the hierarchy, so the testbench does
not duplicate the encoding.

| Test | Module | What it checks |
|------|--------|----------------|
| SD_RESET | seq_detect | state is S0 and found is 0 after reset |
| SD_BASIC | seq_detect | 1011 walks S1, S10, S101, S1011 with found=1 at the end |
| SD_OVERLAP | seq_detect | 1011011 finds two matches |
| SD_REPEAT_ONES | seq_detect | 111 stays in S1 |
| SD_FALSE_START | seq_detect | 100 returns to S0 |
| SD_RANDOM | seq_detect | 2000 random bits against a behavioural shift-register model (`{sr[2:0], din} == 4'b1011`) |
| SD_FOUND_WIDTH | seq_detect | found is high for exactly one cycle per match |
| TR_RESET | traffic | NS_GREEN, ns=GREEN, ew=RED after reset |
| TR_SEQUENCE | traffic | with tick every cycle and no ped_req, the state sequence is NS_GREEN(8), NS_YELLOW(2), ALL_RED_1(1), EW_GREEN(8), EW_YELLOW(2), ALL_RED_2(1), NS_GREEN; count cycles per state |
| TR_NEVER_BOTH_GREEN | traffic | an `always` checker that flags if ns and ew are both non-red at any time in a 500-cycle run |
| TR_PED_SHORTENS | traffic | ped_req during NS_GREEN makes the green last 4 ticks and WALK occurs after ALL_RED_2 |
| TR_PED_CLEARS | traffic | after WALK, the next cycle has full 8-tick greens |
| TR_PED_DURING_WALK | traffic | a request made during WALK: document and test whichever behaviour you chose |
| TR_TICK_GATING | traffic | with tick low for 50 cycles, state does not change |
| VM_EXACT_5S | vending | four coin5 pulses: dispense on the fourth, no refund |
| VM_EXACT_10S | vending | two coin10 pulses: dispense on the second |
| VM_OVERPAY | vending | coin5 x3 then coin10: dispense and refund=1 |
| VM_CANCEL | vending | coin10, coin5, cancel: refund=3, no dispense, state T0 |
| VM_CANCEL_EMPTY | vending | cancel at T0: refund_valid stays 0 |
| VM_MEALY_TIMING | vending | dispense is high in the same cycle as the completing coin pulse, low the next |
| VM_IDLE | vending | 100 cycles with no inputs: no outputs |

For TR_NEVER_BOTH_GREEN, write a checker like:

```verilog
    always @(posedge clk) if (rst_n && ns != 2'b00 && ew != 2'b00) begin
        errors = errors + 1;
        $display("FAIL both roads non-red at %0t", $time);
    end
```

This is your first **assertion**: a property that must hold at all times,
checked continuously rather than at chosen moments. Verification engineers
live on these. `../04-verification/03-systemverilog-verification.md` shows
the SystemVerilog Assertion (SVA) form.

## 6. Acceptance criteria

- [ ] Each FSM is written in the three-block style (or two-block with a clearly separate state register).
- [ ] Every `case` has a `default` and every combinational block assigns defaults first.
- [ ] Transition tables in the README match the code row for row.
- [ ] All tests in section 5 pass; state values are checked via hierarchical reference.
- [ ] SD_RANDOM runs 2000 bits against a reference model with zero mismatches.
- [ ] TR_NEVER_BOTH_GREEN checker is present and never fires.
- [ ] `verilator --lint-only -Wall` is clean (no CASEINCOMPLETE, no LATCH).
- [ ] Yosys reports the FSMs: `yosys -p "read_verilog -sv seq_detect.v; proc; fsm; stat"` prints the detected state machine with its states.
- [ ] Binary and one-hot versions of `seq_detect` both pass the same testbench.
- [ ] README written per section 9.

## 7. Stretch goals

1. **Parameterised pattern detector**: `#(parameter [3:0] PATTERN = 4'b1011)`
   using a shift register and a comparator instead of explicit states.
   Discuss in the README when a shift register beats an FSM.
2. **Illegal-state recovery** for the one-hot version: if `state` has zero
   or more than one bit set, go to S0. Add a `fault` output. Radiation and
   glitches do flip bits in real chips; safety-critical designs require
   this.
3. **Emergency vehicle input** for the traffic controller that forces
   all-red within one tick and holds until released.
4. **Vending with item selection**: two items at 15 and 20, chosen by a
   `select` input before coins are inserted.
5. **Mealy to Moore conversion**: rewrite `vending` as a Moore machine
   (dispense a cycle late) and count the extra states needed.
6. **Formal check** with SymbiYosys: prove that `found` is 1 only when the
   last four inputs were 1011. `../04-verification/04-uvm-and-formal.md`
   has the setup.

## 8. Common mistakes

- **Merging the state register into the combinational block** (a single
  `always @(posedge clk)` that computes and stores). It works for tiny
  machines but Mealy outputs become registered by accident, and synthesis
  cannot extract the FSM.
- **Missing the default assignment** `state_next = state;` leading to
  latches on rarely-taken branches.
- **Using `if` chains without `else`** in the combinational block.
- **Encoding the pattern detector without overlap** (S1011 going to S0 on
  both inputs). It passes SD_BASIC and fails SD_OVERLAP. This is why the
  random test against a reference model matters.
- **Checking outputs at posedge without a `#1`.** The testbench reads the
  value before the flip-flops have updated. Either sample on negedge or add
  a small delay after the edge.
- **Using `==` on state in the testbench with X.** After reset release,
  before the first edge, a badly reset FSM is X. Use `!==`.
- **Timer that never resets on state change**, so the second state gets a
  short or long duration.
- **Comparing `timer == duration` instead of `duration - 1`** when the
  counter starts at 0, giving one tick too many.
- **Forgetting that `tick` may not be high every cycle.** A timer that
  increments every clock instead of every tick runs at the wrong rate.

## 9. What to write in the README for the portfolio

1. The three state diagrams, in ASCII or as images you drew, plus the
   transition tables.
2. A Moore versus Mealy paragraph in your own words, with the one-cycle
   latency difference shown on a waveform from `seq_detect` and `vending`.
3. A table of Yosys cell counts for binary and one-hot `seq_detect`.
4. The test table with results, and the assertion-style checker explained.
5. A "specification decisions" list: overlapping detection, pedestrian
   request during WALK, refund encoding trick.
6. A short section on how you would extend the traffic controller to a
   four-way junction with turn arrows, to show you can scale the method.

## 10. Exercises

**Easy**
1. Change the pattern to 1101 and redo the transition table. Which rows
   change?
2. Add a `busy` Moore output to `vending` that is 1 in any state other
   than T0.
3. Draw the state diagram of `counter` from Project 03 for WIDTH=2. (It is
   an FSM too.)

**Medium**
4. Write a Mealy version of `seq_detect` where `found` is high in the same
   cycle the fourth bit arrives. Show on a waveform that it fires one cycle
   earlier than the Moore version.
5. Build an FSM that detects the byte 0x7E on a serial line but ignores it
   if the previous byte was 0x7D (escape). This is HDLC framing, used in
   real serial protocols.
6. Implement a two-bit saturating branch predictor (states: strongly not
   taken, weakly not taken, weakly taken, strongly taken; input: actual
   outcome; output: prediction). You will meet it again in Project 09.

**Hard**
7. Write a generic FSM testbench task that takes an array of (input,
   expected state) pairs from a `$readmemh` file and runs them. Use it for
   all three machines.
8. Implement the traffic controller as two communicating FSMs: a master
   sequencer and a separate timer FSM with a `start(duration)` / `done`
   handshake. Compare the code size and readability.
9. Take the one-hot `seq_detect`, synthesise it with Yosys to the SKY130
   library (`synth; dfflibmap -liberty ...; abc -liberty ...`), and read
   the resulting netlist. Identify which cell holds each state bit.

## 11. Where this shows up in a real chip

Every bus interface, every memory controller, every cache coherence unit,
every power management block, and every peripheral in an SoC is controlled
by FSMs written in exactly this style. A DDR memory controller has an FSM
with dozens of states and embedded timers just like the traffic
controller's, sequencing precharge, activate, read, write, and refresh
commands with tick-counted minimum delays. The Universal Asynchronous
Receiver Transmitter (UART) you build in Project 06 is two FSMs with timers.
The control unit of a multi-cycle CPU is an FSM; the pipeline control of
Project 09 is a set of small coupled ones. Industry lint tools check every
FSM for unreachable states, missing defaults, and the merged-block style you
avoided, and synthesis tools report each FSM's encoding in the log, which a
physical design engineer will read when an FSM's next-state logic turns up
on a critical path. The assertion you wrote for "never both green" is the
seed of the thousands of properties a verification team writes for a
production controller.
