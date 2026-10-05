# Finite state machines: designing control logic

**What you will learn**
- What a finite state machine (FSM) is and why almost all control logic in a chip is one.
- The difference between Moore and Mealy machines, with diagrams, and when to use each.
- How to go from a word description to a state diagram, a state table, and Verilog.
- The state encoding choices (binary, one-hot, Gray) and what each costs.
- Two full worked examples: a traffic light controller, and a "1011" sequence detector done both as Moore and as Mealy.
- The standard three-block Verilog FSM template that synthesis tools and reviewers expect.
- The classic FSM bugs (unreachable states, inferred latches, glitching Mealy outputs) and how to avoid them.
- How a CPU's control unit is an FSM.

**Prerequisites**
- `05-sequential-logic.md` (registers, clocks, reset, the register-transfer view).
- `03-boolean-algebra.md` (K-maps, for deriving next-state logic by hand).
- `04-combinational-building-blocks.md` (muxes and decoders, which appear in FSM logic).

---

## 1. Why FSMs

`05-sequential-logic.md` showed a chip as registers connected by combinational logic. Some of those registers hold **data**: a counter's count, an ALU's operands, a pixel value. Others hold **control state**: "I am waiting for a start bit", "I am in the third phase of a memory transaction", "the light is green". Data registers are wide and their next-value logic is arithmetic. Control registers are narrow and their next-value logic is a set of rules: "if I am in state A and input x arrives, go to state B and assert output y".

A **finite state machine** is the formal model of such a control register plus its rules. Almost every block that has a protocol, a sequence, or a mode is an FSM: a UART, a memory controller, a bus arbiter, a cache controller, the instruction sequencer of a CPU, a USB endpoint, an elevator controller. Learning to design FSMs cleanly is the difference between control logic that works and control logic that has a bug found on silicon.

---

## 2. What an FSM is

An FSM has:

- A finite set of **states**. One is the **initial** (reset) state.
- A set of **inputs**.
- A set of **outputs**.
- A **next-state function**: given the current state and the inputs, which state comes next.
- An **output function**: given the current state (and, for Mealy machines, the inputs), what the outputs are.

In hardware:

```
                     +------------------------+
   inputs ---------->|                        |
                     |   next-state logic     |----> next_state
        +----------->|   (combinational)      |         |
        |            +------------------------+         |
        |                                               v
        |                                        +-------------+
        |                                        | state reg   |<--- clk
        |                                        | (flip-flops)|<--- rst
        |                                        +-------------+
        |                                               |
        +---------------------- current state ----------+
        |                                               |
        |            +------------------------+         |
        +----------->|   output logic         |<--------+
   inputs - - - - - >|   (combinational)      |----> outputs
   (Mealy only)      +------------------------+
```

The state register is the memory. The two combinational blocks are the rules. Once per clock edge, the state register loads the next state and the machine takes one step.

---

## 3. Moore vs Mealy

The distinction is entirely about the output function.

### 3.1 Moore machine

Outputs depend on the **current state only**. Each state has fixed outputs written inside the state's circle.

```
              x=1
   +-------+ -----> +-------+
   |  IDLE |        |  BUSY |
   | out=0 | <----- | out=1 |
   +-------+  x=0   +-------+
```

Properties:
- Outputs change only when the state changes, so only right after a clock edge. They are glitch-free and synchronous.
- An output reacts to an input **one cycle late**: the input changes the next state, and the output appears after the state register loads it.
- Usually needs more states than the equivalent Mealy machine, because the output is tied to the state.

### 3.2 Mealy machine

Outputs depend on the **current state and the current inputs**. Outputs are written on the transition arrows as `input / output`.

```
              x=1 / out=1
   +-------+ -----------> +-------+
   |  IDLE |              |  BUSY |
   |       | <----------- |       |
   +-------+  x=0 / out=0 +-------+
```

Properties:
- Outputs can react to an input in the **same cycle**, without waiting for a state change.
- Often needs fewer states.
- Outputs are combinational functions of inputs, so if the input glitches or arrives late in the cycle, the output does too. A Mealy output feeding another block's flip-flop is fine (it is sampled at the edge). A Mealy output feeding a clock, a reset, or an asynchronous interface is dangerous.

### 3.3 Which to use

- Default to **Moore** for anything that leaves the block or drives something sensitive. Clean, registered-like outputs.
- Use **Mealy** when you need the same-cycle response and the output goes to a flip-flop anyway.
- A common hybrid: a Moore machine plus **registered Mealy outputs** (compute the Mealy output, then put it through a flip-flop). This gives the same-cycle logic with a glitch-free output, at the cost of one cycle of delay. See section 9.

---

## 4. State diagrams and state tables

Two equivalent representations. Draw the diagram to think; write the table to implement.

### 4.1 State diagram

Circles are states, arrows are transitions labelled with the input condition (and, for Mealy, the output). Every state must have exactly one outgoing arrow for every possible input combination, or the machine is under-specified. A reset arrow points to the initial state.

### 4.2 State table

One row per (current state, input) pair. Columns: next state and outputs.

```
   current  inputs | next     outputs
   -------  ------ | -------  -------
   IDLE     x=0    | IDLE     0
   IDLE     x=1    | BUSY     0        (Moore: output belongs to IDLE)
   BUSY     x=0    | IDLE     1
   BUSY     x=1    | BUSY     1
```

Once you assign binary codes to the states, the state table becomes a truth table for the next-state and output logic, and you can build it with K-maps or hand it to synthesis.

---

## 5. State encoding

The state register holds a code for each state. The choice of codes affects area, speed, and safety.

### 5.1 Binary (sequential) encoding

States numbered 0, 1, 2, ... in ceil(log2(N)) bits. Fewest flip-flops. Next-state logic can be complex because several bits change per transition. Good for small FSMs (under about 8 states) and for FSMs whose state feeds arithmetic.

```
   IDLE = 00, WAIT = 01, SEND = 10, DONE = 11
```

### 5.2 One-hot encoding

One flip-flop per state; exactly one is 1 at any time. N flip-flops for N states. Next-state logic is very simple: each state bit's next value is an OR of "I am in a predecessor state AND the transition condition". Output logic for Moore machines is just an OR of state bits. Faster and often smaller overall for FSMs with many states, because logic is cheaper than you expect and flip-flops are plentiful, especially on FPGAs. Illegal states (zero or multiple 1s) are possible after an upset.

```
   IDLE = 0001, WAIT = 0010, SEND = 0100, DONE = 1000
```

### 5.3 Gray encoding

Adjacent states in the common transition sequence differ in one bit. Reduces switching power and, more importantly, makes the state safe to sample from another clock domain (see `05-sequential-logic.md` section 9), but only if the transitions really follow the Gray sequence. Used when an FSM's state is exported across a clock domain crossing.

```
   S0 = 00, S1 = 01, S2 = 11, S3 = 10
```

### 5.4 Comparison

| Encoding | Flip-flops (N states) | Next-state logic | Speed  | Illegal states | Typical use              |
|----------|-----------------------|------------------|--------|----------------|--------------------------|
| Binary   | ceil(log2 N)          | denser           | slower | few            | small FSMs, ASIC area    |
| One-hot  | N                     | very simple      | fast   | many           | FPGAs, large or fast FSMs|
| Gray     | ceil(log2 N)          | medium           | medium | few            | state crossing domains   |

Synthesis tools (Yosys, and commercial tools) can **re-encode** an FSM automatically if they recognise it as one, which is a reason to use the standard template of section 8. You can also force an encoding with attributes such as `(* fsm_encoding = "one-hot" *)`.

---

## 6. Worked example 1: traffic light controller

### 6.1 Specification

A single intersection with a main road (north-south) and a side road (east-west). Each direction has red, yellow, green. A sensor `car` on the side road indicates a waiting car.

Rules:
1. Main road green by default.
2. If a car is waiting on the side road and the main road has been green for at least the minimum time, go main yellow, then main red / side green.
3. Side green lasts a fixed time, then side yellow, then back to main green.
4. Yellow lasts a fixed short time.

We will use a timer input `t_done` that a separate counter asserts when the current phase's duration has elapsed, and an output `t_start` that restarts the counter when entering a new phase. This is the usual way to keep timing out of the FSM.

### 6.2 States

Four states, one per phase:

```
   MG : main green,  side red
   MY : main yellow, side red
   SG : main red,    side green
   SY : main red,    side yellow
```

### 6.3 State diagram (Moore)

```
                       car & t_done
       +-----------+  ------------->  +-----------+
       |    MG     |                  |    MY     |
   --->| main=G    |                  | main=Y    |
 reset | side=R    |                  | side=R    |
       +-----------+                  +-----------+
             ^                              |
             | t_done                       | t_done
             |                              v
       +-----------+                  +-----------+
       |    SY     |  <-------------  |    SG     |
       | main=R    |      t_done      | main=R    |
       | side=Y    |                  | side=G    |
       +-----------+                  +-----------+

   (every state also has a self-loop for the "otherwise" condition)
```

### 6.4 State table

```
   state  car t_done | next   main side t_start
   -----  --- ------ | -----  ---- ---- -------
   MG     x   0      | MG     G    R    0
   MG     0   1      | MG     G    R    0
   MG     1   1      | MY     G    R    1
   MY     x   0      | MY     Y    R    0
   MY     x   1      | SG     Y    R    1
   SG     x   0      | SG     R    G    0
   SG     x   1      | SY     R    G    1
   SY     x   0      | SY     R    Y    0
   SY     x   1      | MG     R    Y    1
```

The light outputs depend only on the state (Moore). `t_start` depends on the state and t_done and car: it is a Mealy output, asserted in the cycle we decide to leave a state, so the timer restarts as we enter the next one.

### 6.5 Encoding and next-state logic by hand

Binary encoding: MG = 00, MY = 01, SG = 11, SY = 10 (Gray order around the loop, so that each transition changes one bit). State bits s1 s0.

Next-state K-maps. Inputs: s1, s0, car, t_done (call it t). Where car is irrelevant, treat the two car rows identically.

Next s1 is 1 when next state is SG (11) or SY (10):
- from MY (01) when t = 1: s1' s0 t
- from SG (11) always (goes to SG on t=0, SY on t=1): s1 s0
- from SY (10) when t = 0 (stays): s1 s0' t'

```
   ns1 = s1' s0 t + s1 s0 + s1 s0' t'
```

Next s0 is 1 when next state is MY (01) or SG (11):
- from MG (00) when car = 1 and t = 1: s1' s0' car t
- from MY (01) always (stays on t=0, goes to SG on t=1): s1' s0
- from SG (11) when t = 0 (stays): s1 s0 t'

```
   ns0 = s1' s0' car t + s1' s0 + s1 s0 t'
```

Outputs (Moore):
```
   main_green  = s1' s0'
   main_yellow = s1' s0
   main_red    = s1
   side_green  = s1 s0
   side_yellow = s1 s0'
   side_red    = s1'
```

You would not do this by hand in practice; the tool does it from the case statement. But seeing it once shows that an FSM is nothing but flip-flops plus SOP logic, exactly the material of the previous documents.

### 6.6 Verilog

```verilog
// traffic.v : Moore FSM with a Mealy timer-start output
module traffic (
    input  wire clk,
    input  wire rst_n,
    input  wire car,          // car waiting on side road
    input  wire t_done,       // phase timer expired
    output reg  [1:0] main_light,   // 0=red 1=yellow 2=green
    output reg  [1:0] side_light,
    output reg  t_start       // restart the phase timer
);
    localparam [1:0] MG = 2'b00, MY = 2'b01, SG = 2'b11, SY = 2'b10;
    localparam [1:0] RED = 2'd0, YEL = 2'd1, GRN = 2'd2;

    reg [1:0] state, next;

    // block 1: state register
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) state <= MG;
        else        state <= next;
    end

    // block 2: next-state logic
    always @(*) begin
        next = state;                       // default: stay
        case (state)
            MG: if (car && t_done) next = MY;
            MY: if (t_done)        next = SG;
            SG: if (t_done)        next = SY;
            SY: if (t_done)        next = MG;
            default:               next = MG;
        endcase
    end

    // block 3: outputs
    always @(*) begin
        t_start = (next != state);          // Mealy: pulse when leaving a state
        case (state)
            MG: begin main_light = GRN; side_light = RED; end
            MY: begin main_light = YEL; side_light = RED; end
            SG: begin main_light = RED; side_light = GRN; end
            SY: begin main_light = RED; side_light = YEL; end
            default: begin main_light = RED; side_light = RED; end
        endcase
    end
endmodule
```

Note the `default` in every case and the `next = state` default assignment before the case. These are what prevent latches (section 9.2).

---

## 7. Worked example 2: sequence detector for 1011

### 7.1 Specification

A serial input `x`, one bit per clock. Output `z` = 1 when the last four bits received were 1, 0, 1, 1. Overlapping is allowed: for input 1011011, z pulses twice (after the first 1011 and after the 1011 that starts at the third bit).

### 7.2 Moore version

States record how much of the pattern has been seen so far.

```
   S0: nothing useful seen
   S1: seen "1"
   S2: seen "10"
   S3: seen "101"
   S4: seen "1011"  -> z = 1
```

Transitions: from each state, on each input, move to the state representing the longest suffix of the new history that is a prefix of 1011.

```
   state  x | next   reason
   -----  - | -----  ------
   S0     0 | S0     "0" is not a prefix
   S0     1 | S1     "1"
   S1     0 | S2     "10"
   S1     1 | S1     "11": longest useful suffix is "1"
   S2     0 | S0     "100": nothing
   S2     1 | S3     "101"
   S3     0 | S2     "1010": suffix "10"
   S3     1 | S4     "1011": match
   S4     0 | S2     "10110": suffix "10"
   S4     1 | S1     "10111": suffix "1"
```

State diagram:

```
            0                1
          +---+           +---+
          |   v           |   v
        +------+   1    +------+   0    +------+   1    +------+   1    +------+
   ---->|  S0  | -----> |  S1  | -----> |  S2  | -----> |  S3  | -----> |  S4  |
        | z=0  |        | z=0  |        | z=0  |        | z=0  |        | z=1  |
        +------+        +------+        +------+        +------+        +------+
            ^              ^  ^             ^  ^            |               | |
            |              |  |             |  |     0      |               | |
            |    0         |  +-------------|--|------------+               | |
            +--------------|----------------+  |          (S3 -0-> S2)      | |
              (S2 -0-> S0) |                   +----------------------------+ |
                           |                       0   (S4 -0-> S2)           |
                           +--------------------------------------------------+
                                             1   (S4 -1-> S1)
```

Trace on input 1 0 1 1 0 1 1:

```
   cycle  x  state(before)  state(after)  z(after)
   1      1  S0             S1            0
   2      0  S1             S2            0
   3      1  S2             S3            0
   4      1  S3             S4            1     <- first match
   5      0  S4             S2            0
   6      1  S2             S3            0
   7      1  S3             S4            1     <- second (overlapping) match
```

Five states, 3 bits binary or 5 bits one-hot. Output is a clean registered-looking signal that is high for one full cycle after the fourth bit is captured.

### 7.3 Mealy version

Since the output can depend on the input, we do not need a state for "just saw the match". Four states suffice.

```
   S0: nothing, S1: "1", S2: "10", S3: "101"
```

```
   state  x | next   z
   -----  - | -----  -
   S0     0 | S0     0
   S0     1 | S1     0
   S1     0 | S2     0
   S1     1 | S1     0
   S2     0 | S0     0
   S2     1 | S3     0
   S3     0 | S2     0
   S3     1 | S1     1     <- match: output now, next state "1" (suffix of 1011)
```

```
        +------+  1/0   +------+  0/0   +------+  1/0   +------+
   ---->|  S0  | -----> |  S1  | -----> |  S2  | -----> |  S3  |
        +------+        +------+        +------+        +------+
          | ^             | ^  ^            |               |
      0/0 | |         1/0 | |  |        0/0 |          1/1  |   (to S1)
          +-+             +-+  +------------|---------------+
                                            |        0/0 (to S2, from S3)
                                            +------------ back to S0
```

Same trace:

```
   cycle  x  state(before)  z(during cycle)  state(after)
   1      1  S0             0                S1
   2      0  S1             0                S2
   3      1  S2             0                S3
   4      1  S3             1                S1     <- match, same cycle as 4th bit
   5      0  S1             0                S2
   6      1  S2             0                S3
   7      1  S3             1                S1     <- second match
```

The Mealy machine flags the match in cycle 4, while the Moore machine flags it in cycle 5 (its z is a function of the state loaded at the end of cycle 4). One state fewer, one cycle sooner, but z is combinational: it is 1 only while x = 1 during cycle 4, and if x glitches, z glitches.

### 7.4 Verilog for both

```verilog
// seqdet.v : 1011 detector, Moore and Mealy, with a testbench that compares them
module seq1011_moore (
    input  wire clk, rst_n, x,
    output wire z
);
    localparam [2:0] S0 = 3'd0, S1 = 3'd1, S2 = 3'd2, S3 = 3'd3, S4 = 3'd4;
    reg [2:0] state, next;

    always @(posedge clk or negedge rst_n)
        if (!rst_n) state <= S0;
        else        state <= next;

    always @(*) begin
        case (state)
            S0: next = x ? S1 : S0;
            S1: next = x ? S1 : S2;
            S2: next = x ? S3 : S0;
            S3: next = x ? S4 : S2;
            S4: next = x ? S1 : S2;
            default: next = S0;
        endcase
    end

    assign z = (state == S4);
endmodule

module seq1011_mealy (
    input  wire clk, rst_n, x,
    output wire z
);
    localparam [1:0] S0 = 2'd0, S1 = 2'd1, S2 = 2'd2, S3 = 2'd3;
    reg [1:0] state, next;

    always @(posedge clk or negedge rst_n)
        if (!rst_n) state <= S0;
        else        state <= next;

    always @(*) begin
        case (state)
            S0: next = x ? S1 : S0;
            S1: next = x ? S1 : S2;
            S2: next = x ? S3 : S0;
            S3: next = x ? S1 : S2;
            default: next = S0;
        endcase
    end

    assign z = (state == S3) & x;
endmodule

module tb_seq1011;
    reg clk = 0, rst_n = 0, x = 0;
    wire z_moore, z_mealy;
    seq1011_moore um (.clk(clk), .rst_n(rst_n), .x(x), .z(z_moore));
    seq1011_mealy ue (.clk(clk), .rst_n(rst_n), .x(x), .z(z_mealy));
    always #5 clk = ~clk;

    reg [6:0] pattern = 7'b1011011;   // sent MSB first
    integer i;
    initial begin
        #12 rst_n = 1;
        for (i = 6; i >= 0; i = i - 1) begin
            x = pattern[i];
            #1 $display("cycle %0d: x=%b  mealy z=%b  moore z=%b (moore reflects previous cycle)",
                        7 - i, x, z_mealy, z_moore);
            #9;
        end
        x = 0; #1 $display("after   : mealy z=%b  moore z=%b", z_mealy, z_moore);
        $finish;
    end
endmodule
```

Run with `iverilog -g2012 -o sd seqdet.v && vvp sd`. You should see Mealy z = 1 on cycles 4 and 7, and Moore z = 1 on cycles 5 and the cycle after 7 (the "after" line).

---

## 8. The standard three-block Verilog FSM template

Every FSM in this curriculum, and most in industry, is written in this shape. Reviewers expect it, lint tools understand it, and synthesis tools recognise it and can re-encode it.

```verilog
module fsm_template (
    input  wire clk,
    input  wire rst_n,
    input  wire in_a, in_b,
    output reg  out_moore,
    output reg  out_mealy
);
    // 1. State encoding. localparam keeps the names local to this module.
    localparam [1:0] IDLE = 2'd0,
                     RUN  = 2'd1,
                     DONE = 2'd2;

    reg [1:0] state, next;

    // 2. State register: the ONLY sequential block. Reset goes here.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) state <= IDLE;
        else        state <= next;
    end

    // 3. Next-state logic: purely combinational, complete, default assignment first.
    always @(*) begin
        next = state;                           // default: hold
        case (state)
            IDLE: if (in_a)          next = RUN;
            RUN:  if (in_b)          next = DONE;
                  else if (!in_a)    next = IDLE;
            DONE:                    next = IDLE;
            default:                 next = IDLE;   // recover from illegal states
        endcase
    end

    // 4. Output logic: purely combinational, complete, defaults first.
    always @(*) begin
        out_moore = 1'b0;                       // defaults
        out_mealy = 1'b0;
        case (state)
            RUN:  begin
                      out_moore = 1'b1;         // depends on state only
                      out_mealy = in_b;         // depends on state and input
                  end
            DONE: out_moore = 1'b1;
            default: ;
        endcase
    end
endmodule
```

Why this shape:

- **One sequential block** for the state register only. Reset handling lives in one place. Nothing else is clocked, so you cannot accidentally create extra registers.
- **`next = state;` as the first line** of the next-state block. Every path now assigns `next`, so no latch, and "stay in this state" is the natural default.
- **Outputs defaulted to 0** at the top of the output block, same reason.
- **`default:` branch** in every case, sending the machine to a safe state. This handles illegal encodings (section 9.1) and makes the case statement complete.
- **`localparam` for state names**, so the code reads as words, not numbers, and changing the encoding is one line.

A two-block variant merges the output logic into the next-state block; a one-block variant puts everything in the clocked block (which makes all outputs registered and delays them by a cycle). Both are used. The three-block form is the clearest for learning and review.

For Moore machines with simple outputs, `assign out = (state == RUN);` in place of block 4 is fine.

---

## 9. Pitfalls

### 9.1 Unreachable and illegal states

With N states in k bits, there are 2^k - N unused codes. Three-state FSM in 2 bits has one unused code (11). One-hot with 5 states has 27 unused codes. The FSM can land in one of these through a power-up glitch, a radiation-induced bit flip (a real concern in aerospace and automotive), or a timing violation.

- Without a `default:` branch, synthesis may treat the unused codes as don't-cares and the machine could stay stuck in an illegal state forever.
- With `default: next = IDLE;` the machine recovers on the next clock.
- For high-reliability designs, add explicit detection: `illegal = (state > DONE);` for binary or `illegal = (popcount(state) != 1);` for one-hot, and route it to an error flag or a reset.

Separately, a state that no transition leads to (an **unreachable** state) is a design error: either a missing transition or a state that should be deleted. Tools report "unreachable state" warnings. Read them.

### 9.2 Latches from incomplete case

The most common FSM bug. If any path through the combinational block leaves `next` or an output unassigned, the tool infers a latch to hold the old value (`05-sequential-logic.md` section 5).

```verilog
// BAD: when state == DONE, next is not assigned -> latch on next
always @(*) begin
    case (state)
        IDLE: next = in_a ? RUN : IDLE;
        RUN:  next = in_b ? DONE : RUN;
    endcase
end
```

The synthesis log will say something like "Latch inferred for signal next". The fix is the template's default assignment and `default:` branch. Make it a habit to grep synthesis logs for "latch".

### 9.3 Glitches on Mealy outputs

A Mealy output is combinational in the inputs. Two problems:

1. If the input arrives late in the cycle (long path), the output arrives late too, and the block receiving it may miss setup. Timing analysis catches this, but it can make closure hard.
2. If the input glitches (for example it is itself a combinational signal), the output glitches. Harmless if the receiver is a flip-flop on the same clock. Fatal if the receiver is a clock, reset, enable of a latch, or an off-chip pin.

Fix: register the output.

```verilog
reg out_mealy_r;
always @(posedge clk or negedge rst_n)
    if (!rst_n) out_mealy_r <= 1'b0;
    else        out_mealy_r <= out_mealy;   // one cycle later, glitch-free
```

This is the "registered Mealy" hybrid: same-cycle logic, next-cycle clean output. If the one-cycle delay is not acceptable, the output must be Moore.

### 9.4 Comparing state to a magic number

```verilog
if (state == 2'b10) ...   // BAD: what is state 2?
if (state == DONE)  ...   // GOOD
```

Use the localparam names everywhere. When someone re-encodes the FSM the magic numbers silently break.

### 9.5 Multiple drivers

Assigning `state` in two different always blocks (for example, a reset in one and the transition in another) is illegal for synthesis and undefined in simulation. One state register, one always block.

### 9.6 Forgetting the "otherwise" transitions

Every state must handle every input combination. Missing arrows on the diagram become missing branches in the case, which become latches (9.2) or wrong behaviour. Check: for each state, do the transition conditions cover all cases and not overlap? The `if / else if / else` chain in Verilog resolves overlap by priority; make sure that priority is the one you intend.

### 9.7 Using the state for two jobs

Do not encode data (a count, a byte value) inside the FSM state. Use a separate data register and let the FSM control it. "WAIT_1, WAIT_2, ..., WAIT_100" is a counter, not an FSM; write it as a `WAIT` state plus a counter.

### 9.8 Timing of reset release

The FSM starts running the cycle after reset deasserts. If the inputs are not yet valid then (say, an external device is still initialising), add an explicit INIT or WAIT_READY state rather than assuming.

---

## 10. FSM design procedure

A checklist that works for every FSM:

1. **Write the specification in words.** List the inputs, the outputs, and the sequence of behaviour.
2. **List the states.** One per distinct "situation the machine must remember". Name them.
3. **Choose Moore or Mealy** (or hybrid) per output, based on whether same-cycle response is needed and whether the output must be glitch-free.
4. **Draw the state diagram.** Every state, every input case, one arrow each. Check completeness.
5. **Write the state table.** This catches missing arrows.
6. **Pick the encoding** (or leave it to the tool).
7. **Write the three-block Verilog** from the table.
8. **Write a testbench** that walks through every transition at least once, including the "otherwise" self-loops and the reset.
9. **Read the synthesis log** for latches, unreachable states, and the inferred encoding.

---

## 11. The CPU control unit is an FSM

A processor is a datapath (registers, ALU, memory interface, from `04-combinational-building-blocks.md` and `05-sequential-logic.md`) plus a control unit that tells the datapath what to do each cycle. The control unit is an FSM whose inputs are the instruction opcode and status flags, and whose outputs are the control signals: which register to read, which ALU operation, whether to write memory, whether to load the program counter.

### 11.1 A multi-cycle control FSM

For a simple CPU where each instruction takes several cycles:

```
   +--------+      +--------+      +---------+
   | FETCH  | ---> | DECODE | ---> | EXECUTE | ---+
   | pc->   |      | read   |      | ALU op  |    |
   | mem    |      | regs   |      +---------+    |
   +--------+      +--------+           |         |
        ^                               |         |
        |            +--------+   (load/store)    |
        |            | MEMORY | <----+            |
        |            | access |      |            |
        |            +--------+      |            |
        |                 |          |            |
        |                 v          |            |
        |            +---------+     |            |
        +----------- | WRITEBK | <---+------------+   (ALU ops skip MEMORY)
                     | write   |
                     | reg     |
                     +---------+
```

States: FETCH, DECODE, EXECUTE, MEMORY, WRITEBACK. Inputs: opcode bits (from the instruction register), ALU zero flag (for branches). Outputs (Moore, one set per state): `pc_write`, `ir_write`, `mem_read`, `mem_write`, `alu_op[2:0]`, `alu_src_b[1:0]`, `reg_write`, `reg_dst`, and so on. The next-state logic looks at the opcode in DECODE to choose the path: an ALU instruction goes EXECUTE then WRITEBACK; a load goes EXECUTE (address calculation) then MEMORY then WRITEBACK; a branch goes EXECUTE and back to FETCH.

This is exactly the template of section 8 with a wider case statement. The original MIPS multi-cycle controller had about 10 states; a real microcoded x86 has thousands, implemented as a ROM whose address is the state and whose contents are the next state and outputs (a "microprogrammed" FSM, where the state table is literally stored as data).

### 11.2 Pipelined control

In a pipelined CPU each stage runs every cycle, and the "FSM" degenerates: the control signals for an instruction are decoded once and travel down the pipeline alongside it in pipeline registers. But the hazard unit (which stalls the pipeline on a data dependency or flushes it on a mispredicted branch), the cache controllers, the memory arbiter, and the bus interface are all classical FSMs of exactly the kind in this document. There is no processor without them.

### 11.3 Other FSMs in a chip you will meet

- **UART**: IDLE, START, DATA (with a bit counter), PARITY, STOP.
- **SPI/I2C master**: idle, address phase, data phases, ack handling.
- **Cache controller**: idle, tag compare, hit, miss-allocate, write-back, refill.
- **Bus arbiter**: which requester owns the bus, with priority or round-robin.
- **Power manager**: active, idle, sleep, deep sleep, wake sequences.
- **Memory controller**: precharge, activate, read, write, refresh (DRAM timing).

---

## 12. Exercises

Answers in section 13.

### Easy

**E1.** Draw the state diagram for a Moore machine with two states that toggles its output every time input `t` is 1 at a clock edge (a "toggle flip-flop with enable"). Give the state table.

**E2.** For the 1011 Moore detector, what state is the machine in after receiving the input sequence 1, 1, 0, 1, 0? Trace it.

**E3.** Convert the following Mealy state table to Verilog next-state and output logic using the template. States A, B; input x; output z.
```
   A x=0 -> A, z=0     A x=1 -> B, z=0
   B x=0 -> A, z=1     B x=1 -> B, z=0
```

**E4.** A 6-state FSM: how many flip-flops for binary, one-hot, and Gray encoding? How many unused codes in each?

**E5.** Name two situations where a Moore output is preferable to a Mealy output and one where Mealy is preferable.

### Medium

**M1.** Design a Moore FSM that detects the sequence 110 (non-overlapping: after a detection, start again from scratch). Give the state diagram, state table, and Verilog.

**M2.** Take the traffic light FSM and add a pedestrian button `ped` that, when pressed during MG, causes an extra all-red phase (AR) of fixed duration between SY and MG. Modify the state diagram and the Verilog. Make sure every state handles every input.

**M3.** Derive by hand (K-maps) the one-hot next-state equations for the 1011 Mealy detector (states S0..S3 as bits s0..s3). Show that each next-state bit is a simple OR of "predecessor AND condition" terms.

**M4.** Find the bug:
```verilog
always @(*) begin
    case (state)
        IDLE: if (start) next = RUN; else next = IDLE;
        RUN:  if (done)  next = IDLE;
        default: next = IDLE;
    endcase
end
```
Explain what hardware results and fix it two different ways.

**M5.** For the 1011 detector, the Mealy version's output is combinational. Write a registered-Mealy variant and state, with a timing diagram, exactly which cycle z rises for input 1011 compared to the Moore and pure Mealy versions.

### Hard

**H1.** Design a Moore FSM for a vending machine that accepts 5 and 10 rupee coins (inputs `c5`, `c10`, at most one per cycle) and dispenses an item (output `vend`) when 15 or more has been inserted, returning 5 (output `change`) if 20 was inserted. After vending, return to the start. Give the state diagram, state table, and Verilog. How many states?

**H2.** A one-hot FSM with 8 states has a single-bit upset that sets a second state bit. Describe what the three-block template with `default: next = IDLE;` does in this situation, and explain why it may **not** recover. Propose a next-state structure that guarantees recovery in one cycle, and estimate its cost.

**H3.** Prove that every Mealy machine can be converted to an equivalent Moore machine (same input/output behaviour, delayed by one cycle), and give an upper bound on the number of Moore states in terms of the Mealy machine's states and output alphabet. Apply the construction to the 1011 Mealy detector and show you get the 5-state Moore machine.

**H4.** A UART receiver samples a serial line at 16 times the bit rate. Design the FSM at the state level: states, the role of a 4-bit sample counter and a 3-bit bit counter (which are data registers, not FSM states), the conditions for each transition, and where the "start bit false alarm" check goes. Write the Verilog for the FSM portion only, with the counters as inputs/outputs.

**H5.** Explain how a microprogrammed control unit stores the FSM state table in a ROM. For a control FSM with 24 states, 6 opcode-dependent branch conditions, and 40 output control signals, estimate the ROM size, and explain how a "next-address" field plus a small mux replaces the next-state logic. What are the advantages and disadvantages compared with a hard-wired (synthesised) FSM?

---

## 13. Answers

<details>
<summary>Click to expand answers</summary>

### Easy

**E1.**
```
           t=1
   +-----+ ----> +-----+
   | Z0  |       | Z1  |
   | q=0 | <---- | q=1 |
   +-----+  t=1  +-----+
   (t=0: self loop in each state)

   state t | next  q
   Z0    0 | Z0    0
   Z0    1 | Z1    0
   Z1    0 | Z1    1
   Z1    1 | Z0    1
```

**E2.** Start S0. x=1: S1. x=1: S1 (11, suffix "1"). x=0: S2 ("10"). x=1: S3 ("101"). x=0: S2 ("1010", suffix "10"). Final state **S2**.

**E3.**
```verilog
localparam A = 1'b0, B = 1'b1;
reg state, next;
always @(posedge clk or negedge rst_n)
    if (!rst_n) state <= A; else state <= next;
always @(*) begin
    next = state;
    case (state)
        A: next = x ? B : A;
        B: next = x ? B : A;
        default: next = A;
    endcase
end
always @(*) begin
    z = 1'b0;
    if (state == B && !x) z = 1'b1;
end
```
(Note next = x ? B : A in both states, so next = x regardless of state; this machine is just a flip-flop on x, and z = state & ~x detects a falling edge of x.)

**E4.** Binary: ceil(log2 6) = 3 flip-flops, 8 - 6 = 2 unused codes. One-hot: 6 flip-flops, 64 - 6 = 58 unused codes. Gray: 3 flip-flops (it is a binary encoding with a particular assignment), 2 unused codes.

**E5.** Moore preferred: (1) an output that goes off-chip or to another clock domain, where glitches would be sampled by something asynchronous; (2) an output used as a clock enable, reset, or latch enable. Mealy preferred: when the response must be in the same cycle as the input (for example a ready/valid handshake where `ready` must respond to `valid` combinationally) and the consumer is a flip-flop.

### Medium

**M1.** Non-overlapping 110 detector. States: S0 (nothing), S1 ("1"), S2 ("11"), S3 ("110", z=1). From S3 return to S0 regardless of input (non-overlapping).
```
   state x | next  z
   S0    0 | S0    0
   S0    1 | S1    0
   S1    0 | S0    0
   S1    1 | S2    0
   S2    0 | S3    0
   S2    1 | S2    0     ("111": still have "11")
   S3    0 | S0    1
   S3    1 | S0    1     (non-overlapping: discard this bit)
```
```verilog
module seq110_nonoverlap (input wire clk, rst_n, x, output wire z);
    localparam [1:0] S0 = 0, S1 = 1, S2 = 2, S3 = 3;
    reg [1:0] state, next;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) state <= S0; else state <= next;
    always @(*) begin
        next = state;
        case (state)
            S0: next = x ? S1 : S0;
            S1: next = x ? S2 : S0;
            S2: next = x ? S2 : S3;
            S3: next = S0;
            default: next = S0;
        endcase
    end
    assign z = (state == S3);
endmodule
```
(For an overlapping detector, S3 on x=1 would go to S1.)

**M2.** Add state AR (main red, side red). Add a flag register `ped_req` set when `ped` is pressed and cleared when AR is entered (this is data, not a state). Transitions: SY on t_done goes to AR if ped_req else to MG. AR on t_done goes to MG. Also MG should respond to ped_req the same as car (start the cycle). Modified next-state block:
```verilog
always @(*) begin
    next = state;
    case (state)
        MG: if ((car || ped_req) && t_done) next = MY;
        MY: if (t_done)                     next = SG;
        SG: if (t_done)                     next = SY;
        SY: if (t_done)                     next = ped_req ? AR : MG;
        AR: if (t_done)                     next = MG;
        default:                            next = MG;
    endcase
end
// ped_req register
always @(posedge clk or negedge rst_n)
    if (!rst_n)               ped_req <= 1'b0;
    else if (ped)             ped_req <= 1'b1;
    else if (state == AR)     ped_req <= 1'b0;
```
Encoding now needs 3 bits (5 states). Output block gains `AR: begin main_light = RED; side_light = RED; end`.

**M3.** One-hot bits s0..s3 for S0..S3. A state bit is 1 next cycle if some predecessor is active and the transition condition holds:
- ns0 (into S0): from S0 on x=0, from S2 on x=0. ns0 = s0 x' + s2 x'.
- ns1 (into S1): from S0 on x=1, from S1 on x=1, from S3 on x=1. ns1 = s0 x + s1 x + s3 x = (s0 + s1 + s3) x.
- ns2 (into S2): from S1 on x=0, from S3 on x=0. ns2 = s1 x' + s3 x'.
- ns3 (into S3): from S2 on x=1. ns3 = s2 x.
- z = s3 x.
No K-map needed: one-hot next-state logic is read straight off the state table as an OR of (predecessor AND condition), which is why one-hot is fast: each next-state bit is a 2-level function of few inputs.

**M4.** In state RUN with done = 0, `next` is not assigned, so it holds: a latch is inferred on `next` with enable ~(state == RUN & ~done). The hardware is a latch feeding the state register, a level-sensitive element with a glitch-prone combinational enable. Fix 1: add `else next = RUN;` in the RUN branch. Fix 2: put `next = state;` as the first line of the block so every path assigns next.

**M5.**
```verilog
reg z_r;
always @(posedge clk or negedge rst_n)
    if (!rst_n) z_r <= 1'b0;
    else        z_r <= (state == S3) & x;
```
Timing for input 1, 0, 1, 1 on cycles 1 to 4 (each bit presented before edge n, sampled at edge n):
```
   edge:          1     2     3     4     5
   x:             1     0     1     1     -
   Mealy z:       0     0     0     1 (during cycle 4, combinational)
   Moore z:       0     0     0     0     1 (state S4 after edge 4, so z=1 during cycle 5)
   Registered
   Mealy z_r:     0     0     0     0     1 (captured at edge 4, visible during cycle 5)
```
Pure Mealy: rises during cycle 4 (as soon as x = 1 arrives with state S3). Moore and registered Mealy: both rise after edge 4, visible during cycle 5, glitch-free. The registered Mealy has one fewer state than Moore but the same output timing.

### Hard

**H1.** States track money inserted: M0 (0), M5 (5), M10 (10), V15 (vend, 15 inserted), V20 (vend + change, 20 inserted). Five states.
```
   state c5 c10 | next   vend change
   M0    0  0   | M0     0    0
   M0    1  0   | M5     0    0
   M0    0  1   | M10    0    0
   M5    0  0   | M5     0    0
   M5    1  0   | M10    0    0
   M5    0  1   | V15    0    0
   M10   0  0   | M10    0    0
   M10   1  0   | V15    0    0
   M10   0  1   | V20    0    0
   V15   x  x   | M0     1    0
   V20   x  x   | M0     1    1
```
(c5 = c10 = 1 is excluded by the spec; treat as don't-care or as c5 by priority.)
```verilog
module vending (input wire clk, rst_n, c5, c10, output reg vend, change);
    localparam [2:0] M0 = 0, M5 = 1, M10 = 2, V15 = 3, V20 = 4;
    reg [2:0] state, next;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) state <= M0; else state <= next;
    always @(*) begin
        next = state;
        case (state)
            M0:  if (c5) next = M5;  else if (c10) next = M10;
            M5:  if (c5) next = M10; else if (c10) next = V15;
            M10: if (c5) next = V15; else if (c10) next = V20;
            V15: next = M0;
            V20: next = M0;
            default: next = M0;
        endcase
    end
    always @(*) begin
        vend = (state == V15) || (state == V20);
        change = (state == V20);
    end
endmodule
```

**H2.** With two bits set, say s2 and s5, the `case (state)` compares the 8-bit vector against the one-hot constants. `8'b00100100` matches none of them, so the `default` branch fires and `next = IDLE`: recovery in one cycle. But this relies on the synthesis tool implementing the case as full-vector comparisons. Tools commonly optimise one-hot case statements to "if s2 then ..." (checking only the one bit, since they assume one-hot), and with that optimisation both the s2 branch and the s5 branch might be considered active, the priority in the generated logic picks one, and the machine continues from a wrong state with possibly two bits still set (the next-state OR equations from M3 can propagate both). Guaranteed recovery: compute `legal = (state == 8'b00000001) || (state == 8'b00000010) || ...` (8 comparators, or a popcount == 1 check) and register `next = legal ? next_normal : IDLE`. Cost: roughly 8 x 8-input AND-type comparators plus an OR and a mux on the state bits, perhaps 40 to 60 gate equivalents, negligible for the safety it buys. Also use `(* fsm_encoding = "none" *)` or equivalent attributes and `unique`/`priority` case carefully, so the tool does not strip the check.

**H3.** Construction: for each Mealy state s and each output value o that some transition into s produces, create a Moore state (s, o) with output o. A Mealy transition from s to s' on input x with output z becomes a Moore transition from every (s, *) to (s', z) on input x. The Moore machine's state after each input encodes both where the Mealy machine is and what it just output, so its output in the next cycle equals the Mealy output of the previous cycle: same behaviour delayed one cycle. Upper bound: |S| x |O| states, where |O| is the number of distinct output values. For the 1011 Mealy detector, S = {S0, S1, S2, S3}, O = {0, 1}. Which (s, o) pairs are reachable? Transitions into S0: always z=0: (S0,0). Into S2: z=0: (S2,0). Into S3: z=0: (S3,0). Into S1: from S0 and S1 with z=0, and from S3 with z=1: (S1,0) and (S1,1). Five reachable states. (S1,1) is the state entered after a match with output 1, which is exactly the Moore S4 ("seen 1011", which as a suffix is "1"). (S1,0) is Moore S1. So the construction yields the 5-state Moore machine of section 7.2.

**H4.** States: IDLE (line high, waiting), START (saw line low, verifying), DATA (collecting 8 bits), STOP (checking stop bit), and optionally ERROR. Data registers: `scnt[3:0]` counts the 16 samples per bit; `bcnt[2:0]` counts bits received; `shift[7:0]` holds the data. Transitions:
- IDLE: if rx == 0, go to START and clear scnt.
- START: count samples; at scnt == 7 (mid-bit), check rx: if still 0 it is a genuine start bit, clear scnt and go to DATA; if rx == 1 it was a glitch (false alarm), return to IDLE.
- DATA: at scnt == 15, sample rx into shift, increment bcnt; if bcnt == 7 go to STOP else stay.
- STOP: at scnt == 15, if rx == 1 assert `valid` and go to IDLE; if rx == 0 it is a framing error, assert `err` and go to IDLE.
The mid-bit check in START is the false-alarm filter and it also aligns all later samples to the centre of each bit.
```verilog
module uart_rx_fsm (
    input  wire clk, rst_n, rx,
    input  wire scnt_mid,    // scnt == 7
    input  wire scnt_end,    // scnt == 15
    input  wire bcnt_last,   // bcnt == 7
    output reg  scnt_clr, shift_en, bcnt_inc, bcnt_clr, valid, err
);
    localparam [1:0] IDLE = 0, START = 1, DATA = 2, STOP = 3;
    reg [1:0] state, next;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) state <= IDLE; else state <= next;
    always @(*) begin
        next = state;
        case (state)
            IDLE:  if (!rx) next = START;
            START: if (scnt_mid) next = rx ? IDLE : DATA;
            DATA:  if (scnt_end && bcnt_last) next = STOP;
            STOP:  if (scnt_end) next = IDLE;
            default: next = IDLE;
        endcase
    end
    always @(*) begin
        {scnt_clr, shift_en, bcnt_inc, bcnt_clr, valid, err} = 6'b0;
        case (state)
            IDLE:  begin scnt_clr = !rx; bcnt_clr = 1'b1; end
            START: scnt_clr = scnt_mid & ~rx;
            DATA:  begin shift_en = scnt_end; bcnt_inc = scnt_end; end
            STOP:  begin valid = scnt_end & rx; err = scnt_end & ~rx; end
            default: ;
        endcase
    end
endmodule
```

**H5.** Each ROM word holds: the 40 output control signals, plus a next-address field, plus a small field selecting which condition (if any) modifies the next address. With 24 states, 5 address bits suffice (32 words). For 6 branch conditions plus "unconditional", a 3-bit condition-select field. Word width about 40 + 5 + 3 = 48 bits; 32 words x 48 bits = 1536 bits, a tiny ROM. Next-state logic becomes: a mux selects the chosen condition bit; that bit, combined with the next-address field (for example by replacing the low address bit, or by choosing between two stored addresses), forms the ROM address for the next cycle; the address register is the state register. Advantages: the "state table" is data, so it can be changed late in the design or even patched (microcode updates in real CPUs fix bugs after shipping); complex sequences with many states are easy to write and read; adding an output is adding a ROM column. Disadvantages: the ROM read is on the critical path each cycle, so it is slower than a synthesised FSM's few gate levels; it is larger for small FSMs; one micro-step per cycle limits the ability to do many things in parallel that a hand-designed hard-wired controller could. Modern high-performance CPUs use hard-wired decode for common instructions and fall back to microcode for rare or complex ones.

</details>

---

## 14. Where this shows up in a real chip

Count the FSMs in a phone SoC and you will lose track in the hundreds: every peripheral interface (USB, I2C, SPI, UART, SDIO, PCIe link training), every memory controller (with a DRAM state machine handling activate, read, write, precharge, and refresh timing), every cache (coherence protocols such as MESI are literally FSMs with four or five states per cache line), every power management sequencer, every bus arbiter, and every DMA engine. The instruction sequencer of the CPU is a control FSM, whether hard-wired as in section 11 or stored as microcode. Verification teams write FSM coverage checks that require every state and every transition to be exercised by the tests, and a design with an unreachable state or an untaken arrow fails review.

The three-block template of section 8 is, with minor stylistic variations, the coding standard at essentially every company; a reviewer who sees a state register assigned in two places or a case without a default will send the code back. Synthesis tools run FSM extraction on this template to re-encode for speed (one-hot on FPGAs by default) or area (binary on ASICs), and report the result in the log. The pitfalls of section 9 are the reason for the industry's lint rules: "latch inferred", "incomplete case", "unreachable state", and "combinational output feeds asynchronous input" are all standard lint messages, and each one is a bug this document showed you how to avoid. When you design your first real block, it will almost certainly be a datapath from `04-combinational-building-blocks.md` wrapped in registers from `05-sequential-logic.md` and driven by an FSM from here.
