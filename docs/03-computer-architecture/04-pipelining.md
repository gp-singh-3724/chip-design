# Pipelining and hazards

**What you will learn:** why cutting the single-cycle datapath into five
stages makes it several times faster, exactly what goes into the pipeline
registers, the three kinds of hazards (structural, data, control) and the
hardware that fixes each (forwarding, stalling, flushing, prediction), a
complete hazard unit in Verilog, how to compute CPI and speedup with real
numbers, and a first look at superscalar and out-of-order execution.

**Prerequisites:** 03-single-cycle-datapath.md (you must know the
single-cycle datapath and its control signals by name, because the
pipelined one is built from it), flip-flops and timing from
01-foundations/05-sequential-logic.md.

---

## 1. The problem

At the end of 03-single-cycle-datapath.md we found that the clock period of
a single-cycle processor is set by the slowest instruction (`lw`, 780 ps in
our example), and that most of the hardware sits idle most of the time.
When the ALU is working, the instruction memory is doing nothing. When the
data memory is working, the register file read ports are doing nothing.

Think of it as a workshop with five machines in a row and one worker who
carries each job through all five machines before starting the next. Four
machines are always idle.

---

## 2. The laundry analogy

You have four loads of laundry. Each needs: wash (30 min), dry (30 min),
fold (30 min), put away (30 min). Doing each load completely before
starting the next:

```
time (min):  0    30   60   90   120  150  180  210  240  270  300  330  360  390  420  450  480
load A:     [wash][dry][fold][put ]
load B:                            [wash][dry][fold][put ]
load C:                                                    [wash][dry][fold][put ]
load D:                                                                            [wash][dry][fold][put ]
```

Total: 4 loads x 4 steps x 30 min = 480 minutes. But the washer is free
after 30 minutes. Start load B in the washer while load A is in the dryer:

```
time (min):  0    30   60   90   120  150  180  210
load A:     [wash][dry][fold][put ]
load B:          [wash][dry][fold][put ]
load C:               [wash][dry][fold][put ]
load D:                    [wash][dry][fold][put ]
```

Total: 210 minutes. Each load still takes 120 minutes from start to finish
(the **latency** is unchanged), but a load *finishes* every 30 minutes
once things get going (the **throughput** went from one per 120 min to one
per 30 min). With N loads the time is (4 + N - 1) x 30 rather than 4N x 30,
which for large N is a 4x speedup.

Two things to notice, because both come back with a vengeance in
processors:

1. The speedup is limited by the *slowest* stage. If the dryer took 60
   minutes, everything would have to wait for it and a load would finish
   only every 60 minutes.
2. It only works if the loads are *independent*. If load B needed a shirt
   that was still in load A's dryer, load B would have to wait. That
   waiting is a "hazard".

---

## 3. The five stages

Cut the single-cycle datapath at four points, chosen so each piece has
roughly equal delay:

| Stage | Name        | What happens                                          | Hardware                             |
|-------|-------------|-------------------------------------------------------|--------------------------------------|
| IF    | Fetch       | Read instruction at PC; compute PC + 4                | PC, instruction memory, +4 adder     |
| ID    | Decode      | Read registers rs1, rs2; extend immediate; decode control | register file (read), imm gen, control unit |
| EX    | Execute     | ALU operation; compute branch target; decide branch   | ALU, PC + imm adder, ALUSrc mux      |
| MEM   | Memory      | Load or store data memory                             | data memory                          |
| WB    | Writeback   | Write result into register file                       | result mux, register file (write)    |

Between each pair of stages sits a **pipeline register**: a bank of
flip-flops that captures everything the next stage needs, on every clock
edge. Four of them: IF/ID, ID/EX, EX/MEM, MEM/WB.

```
   +----+   +-------+   +----+   +-------+   +----+   +-------+   +-----+   +-------+   +----+
   | IF |-->| IF/ID |-->| ID |-->| ID/EX |-->| EX |-->| EX/MEM|-->| MEM |-->| MEM/WB|-->| WB |
   +----+   +-------+   +----+   +-------+   +----+   +-------+   +-----+   +-------+   +----+
     ^         ^                    ^                    ^                     ^
     |         |                    |                    |                     |
    clk       clk                  clk                  clk                   clk
```

Now the clock period only needs to cover the slowest *stage*, not the whole
instruction. Using the delays from the single-cycle document (memory 200
ps, register file read 100 ps, ALU 120 ps, muxes 30 ps, flop overhead
about 100 ps for clock-to-Q plus setup):

| Stage | Logic delay (ps)                         | + flop overhead |
|-------|------------------------------------------|-----------------|
| IF    | 200 (imem)                               | 300             |
| ID    | 100 (regfile) + 40 (decode, in parallel) | 200             |
| EX    | 30 (mux) + 120 (ALU) + 20 (branch logic) | 270             |
| MEM   | 200 (dmem)                               | 300             |
| WB    | 30 (mux) + 60 (regfile write setup)      | 190 (approx)    |

The clock is set by the slowest, 300 ps, versus 780 ps for single-cycle.
Frequency goes from 1.28 GHz to 3.33 GHz, a 2.6x improvement. Not 5x,
because the stages are unequal (IF and MEM are memory-bound) and because
every pipeline register adds its own clock-to-Q and setup time. This is why
a 5-stage design does not run 5 times faster, and why deeper pipelines have
diminishing returns.

**Latency** of one instruction: 5 cycles x 300 ps = 1500 ps, *worse* than
780 ps. **Throughput**: one instruction per 300 ps, better. Just like the
laundry.

---

## 4. Pipeline diagram notation

Architects draw pipelines as a table with instructions down the side and
cycles across the top. Each cell holds the stage that instruction is in.

```
cycle:          1    2    3    4    5    6    7    8    9
add  x1,x2,x3   IF   ID   EX   MEM  WB
sub  x4,x5,x6        IF   ID   EX   MEM  WB
lw   x7,0(x8)             IF   ID   EX   MEM  WB
or   x9,x10,x11                IF   ID   EX   MEM  WB
sw   x12,4(x13)                     IF   ID   EX   MEM  WB
```

Read a column to see what the processor is doing in one cycle: in cycle 5,
`add` is writing back, `sub` is in memory, `lw` is executing, `or` is
decoding, `sw` is being fetched. Five instructions in flight at once. Read
a row to see one instruction's life: five cycles, one per stage.

Five instructions take 9 cycles instead of 25. In general N instructions
take N + 4 cycles on a 5-stage pipeline with no hazards. The "+4" is the
**fill** time. For a billion-instruction program it is negligible, and the
processor completes one instruction per cycle: **CPI (cycles per
instruction) = 1**.

That is the ideal. The rest of this document is about everything that
pushes CPI above 1.

---

## 5. What goes in the pipeline registers

The single-cycle datapath had one copy of each signal. The pipelined
datapath has one copy *per stage that needs it*, and the pipeline register
carries the signal forward. Convention: suffix every signal with its stage
letter (F, D, E, M, W).

| Register | Contents                                                                     | Width (bits) |
|----------|------------------------------------------------------------------------------|--------------|
| IF/ID    | InstrD, PCD, PCPlus4D                                                         | 96           |
| ID/EX    | RD1E, RD2E, PCE, Rs1E, Rs2E, RdE, ImmExtE, PCPlus4E, plus control: RegWriteE, ResultSrcE[1:0], MemWriteE, JumpE, BranchE, ALUControlE[2:0], ALUSrcE | 175 + 10 |
| EX/MEM   | ALUResultM, WriteDataM, RdM, PCPlus4M, plus control: RegWriteM, ResultSrcM[1:0], MemWriteM | 101 + 4 |
| MEM/WB   | ALUResultW, ReadDataW, RdW, PCPlus4W, plus control: RegWriteW, ResultSrcW[1:0] | 101 + 3 |

Two things to notice:

**Control signals ride along with the data.** The control unit decodes in
ID and produces all the signals at once, but `MemWrite` is not needed
until MEM, two cycles later, and `RegWrite` not until WB, three cycles
later. So they are stored in the pipeline registers and shifted along with
the instruction they belong to. Each stage uses only the control bits that
arrived with its instruction.

**The destination register number rides along too.** `RdE`, `RdM`, `RdW`
are copies of instruction bits [11:7] at each stage. WB needs `RdW` to know
where to write. The hazard unit (section 8) needs `RdM` and `RdW` to detect
conflicts. Similarly `Rs1E` and `Rs2E` are needed in EX for forwarding.

---

## 6. The pipelined datapath

```
      IF                 |  ID                          |  EX                      |  MEM              |  WB
                         |                              |                          |                   |
 +------+    +-------+   |I   +--------------+         |I  +-----+              |E  +--------+      |M  +-------+
 | PC   |--->| IMem  |---|F-->| RegFile      |---RD1D--|D->|Fwd A|--SrcAE--+   |X  | DMem   |      |E  |Result |
 | Next |    |       |   |/   |  A1 A2 A3    |---RD2D--|/->|Fwd B|--+      |   |/  |        |      |M  | mux   |--ResultW--> RegFile WD3
 | mux  |    +-------+   |I   |  WD3 <-------|-------- |E  +-----+  |      v   |M  | A  RD  |--ReadDataM-|/  |       |
 +--+---+       |        |D   +--------------+  ResultW|X           |   +-----+ |E  | WD     |      |W  +-------+
    ^           |        |      InstrD[19:15]->A1      |            |   | ALU |-|M->|        |      |B      ^
    |           |        |      InstrD[24:20]->A2      |     ALUSrcE|   |     | |   +--------+      |       |
    |     +4    |        |      RdW ---------->A3      |       mux<-+   +-----+ |      ^            |       |
    |      |    |        |                              |         ^      | ZeroE  |      |            |       |
    |      v    |        |      +---------+             |         |      v        |  WriteDataM        |       |
    |   PCPlus4F|        |      | ImmGen  |---ImmExtD---|-------->+----->|        |                    |       |
    |           |        |      +---------+             |  ImmExtE  PCTargetE     |                    |       |
    |           |        |                              |     +-----+   |         |                    |       |
    +--PCTargetE---------|------------------------------|-----| +   |<--+ PCE     |                    |       |
    |                    |                              |     +-----+             |                    |       |
    +--PCPlus4F          |      +---------+             |  PCSrcE = (BranchE & ZeroE) | JumpE           |       |
                         |      | Control |--(all)------|--> ID/EX --> EX/MEM --> MEM/WB (control shifts along)   |
                         |      +---------+             |                          |                   |       |
                                                                                                        ALUResultW, ReadDataW, PCPlus4W
```

Compared with the single-cycle diagram, the important structural changes:

- The PC mux input `PCTargetE` comes from the **EX** stage. A branch is
  resolved two stages after it is fetched, which is the root of the control
  hazard (section 9).
- The register file's write port is driven from **WB** (`RdW`, `ResultW`,
  `RegWriteW`), three stages after the read ports were used. That time gap
  is the root of the data hazard (section 8).
- Two new multiplexers, "Fwd A" and "Fwd B", sit in front of the ALU. These
  are the forwarding muxes, controlled by the hazard unit.

---

## 7. Structural hazards

A **structural hazard** is two instructions needing the same piece of
hardware in the same cycle.

In our pipeline, the classic case is memory: IF reads instruction memory
every cycle, and MEM reads or writes data memory in some cycles. With a
single shared memory (von Neumann), cycle 4 of the diagram in section 4 has
`add` in MEM and `or` in IF both wanting the memory. One would have to
wait.

The fix is to use separate instruction and data memories (Harvard), or
separate instruction and data caches in front of a unified memory. We did
that already in 03-single-cycle-datapath.md, so this hazard does not occur.

The second candidate is the register file: ID reads it and WB writes it in
the same cycle. The fix is to give it two read ports and one independent
write port, which we also already have. There is one subtlety: what if WB
writes register x5 in the same cycle that ID reads x5? We want ID to see
the *new* value (otherwise a three-instruction gap would still need
forwarding). The standard trick is to make the register file **write on
the falling edge** or to add a bypass at the read port. Harris & Harris
draw the write on the first half of the cycle and the read on the second.
In Verilog you can implement the bypass explicitly:

```verilog
// Read port with write-through: if WB is writing the register we are
// reading this cycle, return the value being written.
assign rd1 = (a1 == 5'd0) ? 32'd0 :
             (we3 && a3 == a1) ? wd3 : rf[a1];
```

This resolves the case where the producer is three instructions ahead of
the consumer. The one- and two-instruction gaps still need forwarding.

---

## 8. Data hazards

### 8.1 The RAW hazard

A **data hazard** occurs when an instruction needs a value that an earlier
instruction has not yet written. The important kind is **read after write
(RAW)**: a later instruction *reads* a register that an earlier instruction
*writes*, and in the pipeline the read happens before the write.

```
cycle:            1    2    3    4    5    6    7
add  x5,x1,x2     IF   ID   EX   MEM  WB
                                      ^ x5 written here (end of cycle 5)
sub  x6,x5,x3          IF   ID   EX   MEM  WB
                            ^ x5 read here (cycle 3)   <-- WRONG VALUE
or   x7,x5,x4               IF   ID   EX   MEM  WB
                                 ^ x5 read here (cycle 4) <-- WRONG VALUE
and  x8,x5,x9                    IF   ID   EX   MEM  WB
                                      ^ x5 read here (cycle 5) <-- OK with write-through regfile
```

`sub` reads x5 in cycle 3, but `add` does not write it until the end of
cycle 5. `sub` would get the *old* x5. Same for `or`. `and` is fine
because of the write-through register file from section 7.

There are two fixes: stall (wait) or forward (steal the value early).

### 8.2 Forwarding (bypassing)

Look again at the diagram. `add` finishes computing x5 in its EX stage
(cycle 3). The value sits in the EX/MEM register during cycle 4 as
`ALUResultM`, and in MEM/WB during cycle 5 as `ALUResultW` (or `ResultW`).
Meanwhile `sub` *needs* x5 at the input of the ALU in its EX stage (cycle
4). The value exists in the machine at exactly the right time; it is just
in the wrong place (the EX/MEM register instead of the register file).

**Forwarding** adds wires from the EX/MEM and MEM/WB registers back to the
ALU inputs, plus a mux to choose among them:

```
                    SrcAE
   RD1E ---------->|00      |
   ResultW -------->|01  MUX |------> ALU input A
   ALUResultM ----->|10      |
                    +--------+
                        ^
                        | ForwardAE[1:0]  (from hazard unit)
```

Same for input B (`ForwardBE`). The hazard unit compares register numbers
and sets the mux selects.

**The conditions, precisely.** For ALU input A (source register Rs1E):

```
if      (Rs1E != 0) and (Rs1E == RdM) and RegWriteM  then ForwardAE = 10  (from MEM stage)
else if (Rs1E != 0) and (Rs1E == RdW) and RegWriteW  then ForwardAE = 01  (from WB stage)
else                                                       ForwardAE = 00  (from register file)
```

And for input B, identical with Rs2E and ForwardBE.

Why each term:
- `Rs1E == RdM`: the instruction one ahead (now in MEM) writes the register
  we read. Its result is `ALUResultM`.
- `RegWriteM`: only if that instruction actually writes a register.
  Otherwise `RdM` is garbage (for `sw` and `beq` the rd field is part of
  the immediate).
- `Rs1E != 0`: never forward into x0. A previous `addi x0, ...` (a nop!)
  would otherwise "forward" a non-zero value in place of the constant 0.
- The MEM condition is checked *first* because it is the more recent
  instruction. If both MEM and WB are writing the same register, the newer
  value (MEM) is the right one.

**Worked example.** Trace the four instructions above with forwarding:

| Cycle | IF   | ID   | EX                         | MEM  | WB   | Forwarding |
|-------|------|------|----------------------------|------|------|------------|
| 3     | or   | sub  | add: computes x5 = x1 + x2 |      |      | none       |
| 4     | and  | or   | sub: needs x5. RdM = x5 (add in MEM), RegWriteM = 1, Rs1E = x5. ForwardAE = 10 -> uses ALUResultM | add  |      | MEM -> EX |
| 5     |      | and  | or: needs x5. RdM = x6 (sub), no match. RdW = x5 (add in WB), RegWriteW = 1. ForwardAE = 01 -> uses ResultW | sub  | add  | WB -> EX |
| 6     |      |      | and: needs x5. RdM = x7, RdW = x6, no match. Reads register file, which was written at end of cycle 5. ForwardAE = 00 | or   | sub  | none (regfile) |

Every instruction gets the right value and no cycles are lost. CPI stays
at 1. Forwarding costs two 3:1 muxes (32 bits each), a few comparators, and
some wires; it is one of the best trades in computer architecture.

### 8.3 The load-use hazard: when forwarding is not enough

Forwarding works because an ALU result exists at the end of EX. A *load*
result does not exist until the end of MEM. Consider:

```
cycle:            1    2    3    4    5    6
lw   x5,0(x1)     IF   ID   EX   MEM  WB
                                 ^ ReadDataM available at END of cycle 4
add  x6,x5,x2          IF   ID   EX   MEM  WB
                                 ^ needs x5 at START of cycle 4
```

`add` needs x5 at the start of cycle 4; the memory does not deliver it
until the end of cycle 4. No wire can fix that. The pipeline must **stall**
`add` for one cycle:

```
cycle:            1    2    3    4    5    6    7
lw   x5,0(x1)     IF   ID   EX   MEM  WB
add  x6,x5,x2          IF   ID   ID*  EX   MEM  WB      (* = stalled, repeats ID)
or   x7,x8,x9               IF   IF*  ID   EX   MEM  WB
```

During the stall cycle (cycle 4), a **bubble** (a nop) is inserted into EX.
In cycle 5, `add` is in EX, `lw` is in WB, and `ResultW` (= ReadDataW) can
be forwarded to the ALU with `ForwardAE = 01`. One cycle lost.

**Detecting it.** In ID, the instruction being decoded reads Rs1D and Rs2D.
The instruction in EX is a load if `ResultSrcE[0] == 1` (ResultSrc = 01
means "from memory"). If that load's RdE matches either source, stall:

```
lwStall = ResultSrcE[0] and ((Rs1D == RdE) or (Rs2D == RdE))
```

**Doing it.** A stall means three things at once:
- `StallF = lwStall`: freeze the PC (do not fetch the next instruction).
- `StallD = lwStall`: freeze the IF/ID register (keep the same instruction
  in ID so it is decoded again next cycle).
- `FlushE = lwStall`: clear the ID/EX register (turn what would have gone
  to EX into a nop, so the half-decoded `add` does not execute with the
  wrong value). Clearing means setting all control signals to 0: RegWriteE
  = 0, MemWriteE = 0, BranchE = 0, JumpE = 0.

The compiler helps too: it tries to put an independent instruction between
a load and its use so the stall never happens. But the hardware must handle
the case anyway.

---

## 9. Control hazards

### 9.1 The problem

A branch is resolved in EX (that is where the ALU compares and `PCSrcE` is
computed). By then two more instructions have been fetched:

```
cycle:               1    2    3    4    5    6    7
beq  x1,x2,target    IF   ID   EX   MEM  WB
                               ^ PCSrcE known at end of cycle 3
next1 (PC+4)              IF   ID   EX ...   <-- fetched in cycle 2, wrong if taken
next2 (PC+8)                   IF   ID ...   <-- fetched in cycle 3, wrong if taken
target                              IF   ID   EX   MEM  WB   <-- correct fetch, cycle 4
```

If the branch is taken, `next1` and `next2` should never have been
fetched. They must be **flushed**: turned into nops before they do any
damage. Since they are in ID and IF/ID when the branch resolves, flushing
means clearing the IF/ID and ID/EX registers:

```
FlushD = PCSrcE
FlushE = lwStall or PCSrcE
```

Cost: 2 cycles per taken branch (the two flushed slots). Branches are
roughly 15 to 20 percent of instructions and about 60 percent of them are
taken, so this alone adds 0.2 x 0.6 x 2 = 0.24 to CPI. Significant.

### 9.2 Reducing the penalty: early branch resolution

Move the comparison into ID. Equality is a 32-bit XOR-and-reduce, which is
much faster than the ALU, so the branch decision can be made one stage
earlier. Then only one instruction is wrongly fetched, and the penalty
drops to 1 cycle. The cost: the comparator in ID needs forwarding of its
own (the value it compares might be in EX or MEM), which lengthens the ID
critical path. Many real cores do this; MIPS did it from the start.

### 9.3 Branch prediction

Better still: guess. If we guess correctly, zero penalty. If wrong, we flush
as before. Three levels of sophistication:

**Static prediction.** Always predict not-taken (just keep fetching PC + 4;
this is what the plain pipeline does). Or: predict backward branches taken
(they are usually loops) and forward branches not-taken. Backward-taken
gets around 65 percent right on typical code with zero hardware.

**1-bit dynamic predictor.** A small table indexed by some PC bits. Each
entry remembers whether that branch was taken last time. Predict the same
again. Update after resolution.

```
                 taken                         taken
            +----------+              +-------------------+
            |          v              v                   |
       [ predict NOT taken ]     [ predict TAKEN ]        |
            ^          |              |                   |
            |          +--------------+                   |
            | not taken    (mispredict flips state)       |
            +---------------------------------------------+
                            not taken
```

Problem: a loop branch is taken N-1 times then not-taken once. A 1-bit
predictor mispredicts twice per loop: once at the exit (predicted taken,
was not) and once at the next entry (now predicting not-taken, but it is
taken). For a 10-iteration loop that is 80 percent accuracy.

**2-bit saturating counter.** Each entry is a 2-bit counter: 00 strongly
not-taken, 01 weakly not-taken, 10 weakly taken, 11 strongly taken. Taken
increments (saturating at 11), not-taken decrements (saturating at 00).
Predict taken if the top bit is 1.

```
        taken        taken         taken
   +--------+   +----------+   +----------+
   |        v   |          v   |          v
  [00] <----- [01] <------ [10] <------ [11]
   SNT   not   WNT   not    WT    not    ST   ---+
    ^   taken       taken        taken           | taken (stay)
    +--------------------------------------------+
```

Now the loop exit moves the counter from 11 to 10 (still predicting
taken), and the next entry is predicted correctly. One mispredict per loop:
90 percent for a 10-iteration loop. Real predictors (gshare, TAGE,
perceptron) add branch history and hashing and reach 97 to 99 percent.
A 2-bit predictor in Verilog:

```verilog
// bp_2bit.sv : 2-bit saturating-counter branch predictor, 64 entries.
// Predict in IF using pc; update from EX when the branch resolves.
module bp_2bit (
    input  logic        clk, reset,
    input  logic [31:0] pc_f,          // PC of instruction being fetched
    output logic        predict_taken,
    input  logic        update,        // 1 when a branch resolves in EX
    input  logic [31:0] pc_e,          // PC of that branch
    input  logic        taken_e        // its actual outcome
);
    logic [1:0] table_ [0:63];
    logic [5:0] idx_f, idx_e;

    assign idx_f = pc_f[7:2];          // ignore the 2 low bits (always 0)
    assign idx_e = pc_e[7:2];
    assign predict_taken = table_[idx_f][1];

    integer i;
    always_ff @(posedge clk)
        if (reset) begin
            for (i = 0; i < 64; i = i + 1) table_[i] <= 2'b01; // weakly not-taken
        end else if (update) begin
            if (taken_e && table_[idx_e] != 2'b11) table_[idx_e] <= table_[idx_e] + 2'b01;
            if (!taken_e && table_[idx_e] != 2'b00) table_[idx_e] <= table_[idx_e] - 2'b01;
        end
endmodule
```

To *use* a prediction you also need the branch target in IF, before the
instruction is even decoded. That is the job of a **branch target buffer
(BTB)**: a small cache indexed by PC that stores "the last time an
instruction at this PC was a taken branch, it went to address X". Together
the predictor and BTB let IF fetch from the predicted target in the very
next cycle.

---

## 10. The hazard unit

All of the above lives in one module. Inputs are register numbers and
control bits from several stages; outputs are stall, flush, and forward
selects. It is small and entirely combinational.

```verilog
// hazard_unit.sv : forwarding, load-use stall, branch flush for a 5-stage RV32I pipeline
module hazard_unit (
    // from ID stage
    input  logic [4:0] rs1_d, rs2_d,
    // from EX stage
    input  logic [4:0] rs1_e, rs2_e, rd_e,
    input  logic       pc_src_e,        // 1 = branch taken or jump: flush
    input  logic       result_src_e0,   // ResultSrcE[0]: 1 = instruction in EX is a load
    // from MEM stage
    input  logic [4:0] rd_m,
    input  logic       reg_write_m,
    // from WB stage
    input  logic [4:0] rd_w,
    input  logic       reg_write_w,
    // outputs
    output logic [1:0] forward_a_e, forward_b_e,
    output logic       stall_f, stall_d,
    output logic       flush_d, flush_e
);
    logic lw_stall;

    // ---- forwarding to ALU input A ----
    always_comb begin
        if      ((rs1_e == rd_m) && reg_write_m && (rs1_e != 5'd0)) forward_a_e = 2'b10;
        else if ((rs1_e == rd_w) && reg_write_w && (rs1_e != 5'd0)) forward_a_e = 2'b01;
        else                                                         forward_a_e = 2'b00;
    end

    // ---- forwarding to ALU input B ----
    always_comb begin
        if      ((rs2_e == rd_m) && reg_write_m && (rs2_e != 5'd0)) forward_b_e = 2'b10;
        else if ((rs2_e == rd_w) && reg_write_w && (rs2_e != 5'd0)) forward_b_e = 2'b01;
        else                                                         forward_b_e = 2'b00;
    end

    // ---- load-use stall ----
    assign lw_stall = result_src_e0 && ((rs1_d == rd_e) || (rs2_d == rd_e));
    assign stall_f  = lw_stall;
    assign stall_d  = lw_stall;

    // ---- flushes ----
    assign flush_d = pc_src_e;              // wrong-path instruction in ID
    assign flush_e = lw_stall || pc_src_e;  // bubble for stall, or wrong-path instruction in EX
endmodule
```

How the outputs connect to the datapath:

```verilog
// PC register with stall
always_ff @(posedge clk or posedge reset)
    if (reset)         pc_f <= 32'd0;
    else if (!stall_f) pc_f <= pc_next_f;

// IF/ID register with stall and flush
always_ff @(posedge clk or posedge reset)
    if (reset || flush_d) begin
        instr_d <= 32'd0;  pc_d <= 32'd0;  pc_plus4_d <= 32'd0;
    end else if (!stall_d) begin
        instr_d <= instr_f;  pc_d <= pc_f;  pc_plus4_d <= pc_plus4_f;
    end

// ID/EX register with flush (control bits cleared -> nop)
always_ff @(posedge clk or posedge reset)
    if (reset || flush_e) begin
        reg_write_e <= 1'b0;  mem_write_e <= 1'b0;  branch_e <= 1'b0;  jump_e <= 1'b0;
        result_src_e <= 2'b00; alu_control_e <= 3'b000; alu_src_e <= 1'b0;
        rd1_e <= 32'd0; rd2_e <= 32'd0; rs1_e <= 5'd0; rs2_e <= 5'd0; rd_e <= 5'd0;
        imm_ext_e <= 32'd0; pc_e <= 32'd0; pc_plus4_e <= 32'd0;
    end else begin
        reg_write_e <= reg_write_d; mem_write_e <= mem_write_d; branch_e <= branch_d;
        jump_e <= jump_d; result_src_e <= result_src_d; alu_control_e <= alu_control_d;
        alu_src_e <= alu_src_d; rd1_e <= rd1_d; rd2_e <= rd2_d;
        rs1_e <= instr_d[19:15]; rs2_e <= instr_d[24:20]; rd_e <= instr_d[11:7];
        imm_ext_e <= imm_ext_d; pc_e <= pc_d; pc_plus4_e <= pc_plus4_d;
    end

// Forwarding muxes in EX
always_comb
    case (forward_a_e)
        2'b00:   src_a_e = rd1_e;
        2'b01:   src_a_e = result_w;
        2'b10:   src_a_e = alu_result_m;
        default: src_a_e = 32'bx;
    endcase

always_comb
    case (forward_b_e)
        2'b00:   write_data_e = rd2_e;
        2'b01:   write_data_e = result_w;
        2'b10:   write_data_e = alu_result_m;
        default: write_data_e = 32'bx;
    endcase

assign src_b_e = alu_src_e ? imm_ext_e : write_data_e;
```

Note `instr_d <= 32'd0` on flush: instruction 0x00000000 is not a valid
RISC-V instruction, but with our decoder it produces all-zero controls,
which is a harmless nop. A cleaner choice is 0x00000013 (`addi x0, x0, 0`,
the real nop) so a disassembler in your waveform viewer shows "nop".

Also note the forwarding mux for B feeds both the ALU (via ALUSrc) and the
store data (`write_data_e` becomes `write_data_m`). A `sw` whose data
register was just written by the previous instruction gets forwarded
correctly.

---

## 11. Performance: CPI arithmetic

The whole point of pipelining is throughput, so we must be able to
calculate it.

```
Time = Instructions x CPI x T_clock
```

**Example 1: ideal.** 1000 instructions, CPI = 1, T = 300 ps: 300 ns.
Single-cycle: 1000 x 1 x 780 ps = 780 ns. Speedup 2.6x.

**Example 2: with hazards.** Program mix: 25 percent loads, 10 percent
stores, 15 percent branches, 50 percent ALU. Suppose 40 percent of loads
are immediately followed by a use (1-cycle stall each), branches have a
2-cycle penalty when taken, and 60 percent of branches are taken.

```
CPI = 1 + (load stalls) + (branch penalties)
    = 1 + 0.25 x 0.40 x 1 + 0.15 x 0.60 x 2
    = 1 + 0.10 + 0.18
    = 1.28
```

1000 instructions x 1.28 x 300 ps = 384 ns. Still 2.0x faster than
single-cycle, but the hazards ate a quarter of the gain.

**Example 3: add a branch predictor.** With a 2-bit predictor at 90 percent
accuracy, only 10 percent of branches pay the 2-cycle penalty:

```
CPI = 1 + 0.10 + 0.15 x 0.10 x 2 = 1 + 0.10 + 0.03 = 1.13
```

Time = 339 ns. The predictor bought 12 percent.

**Example 4: deeper pipeline.** Split each stage in two (10 stages). Clock
period halves to about 180 ps (not 150, because flop overhead is now a
bigger fraction). But the branch penalty doubles to 4 cycles and the
load-use stall becomes 2 or 3 cycles:

```
CPI = 1 + 0.25 x 0.40 x 2 + 0.15 x 0.10 x 4 = 1 + 0.20 + 0.06 = 1.26
Time = 1000 x 1.26 x 180 ps = 227 ns
```

Better than 339 ns, but only 1.5x for 2x the clock. This is the law of
diminishing returns for pipeline depth, and it is why the industry stopped
at about 12 to 20 stages after the Pentium 4's 31-stage experiment ran
into a wall.

---

## 12. Beyond one instruction per cycle

Everything above tops out at CPI = 1. Modern cores do better, with
techniques that are the subject of a whole further course. The ideas in
one page:

### 12.1 Superscalar

Fetch, decode, and execute *two or more* instructions per cycle. A 2-wide
superscalar has two ALUs, a register file with four read ports and two
write ports, and a decoder that looks at two instructions at once and
checks they are independent. Ideal CPI = 0.5 (often quoted as IPC =
instructions per cycle = 2). The hazard unit grows: now it must check
dependencies between the two instructions in the *same* cycle as well as
across cycles. Most 32-bit embedded cores are single-issue; most
application cores are 3 to 8 wide.

### 12.2 Out-of-order execution

In an in-order pipeline, a stalled instruction stalls everything behind
it, even instructions that do not depend on it. **Out-of-order (OoO)**
execution lets independent later instructions run past a stalled one.

The classic mechanism is **Tomasulo's algorithm** (Robert Tomasulo, IBM
360/91, 1967). Instructions are decoded in order and placed in
**reservation stations**, one per functional unit. Each reservation station
entry holds the operation and either the operand values (if available) or
a *tag* naming the instruction that will produce them. When a functional
unit finishes, it broadcasts its result and its tag on a **common data
bus**; every reservation station waiting for that tag grabs the value.
An instruction fires as soon as both its operands have arrived, regardless
of program order. Register renaming (giving each result a fresh physical
register) removes false dependencies caused by reusing the same
architectural register name.

The problem Tomasulo left open was exceptions: if instruction 5 completes
before instruction 3, and instruction 3 then faults, the machine state is
wrong. The **reorder buffer (ROB)** fixes this. Every instruction gets a
ROB entry at decode, in program order. Instructions execute out of order
and write results into their ROB entry, not into the architectural
register file. A separate **commit** (or retire) stage walks the ROB in
order and copies results to the architectural state only when the
instruction is the oldest and has no exception. From outside, the machine
looks perfectly in-order; inside, hundreds of instructions may be in
flight. The ROB is also what makes branch misprediction recovery clean:
squash every ROB entry younger than the branch.

### 12.3 How real cores compare

| Core (year)                  | ISA      | Pipeline depth | Issue width | OoO? | Notes |
|------------------------------|----------|----------------|-------------|------|-------|
| Shakti E-class, Ibex         | RV32     | 2 to 3         | 1           | no   | microcontroller class |
| Shakti C-class, CVA6, Rocket | RV64     | 5 to 6         | 1           | no   | runs Linux |
| Arm Cortex-M0/M4             | Armv6/7-M| 2 to 3         | 1           | no   | microcontroller |
| Arm Cortex-A53               | Armv8-A  | 8              | 2           | no   | phone efficiency core |
| Arm Cortex-A78 / X-series    | Armv8/9-A| 13             | 4 to 6      | yes  | phone performance core |
| Apple Firestorm (M1, A14)    | Armv8-A  | about 16       | 8           | yes  | 600+ entry ROB |
| Intel Golden Cove (12th gen) | x86-64   | 12 to 14 (from uop cache) | 6 | yes | 512 entry ROB |
| Intel Pentium 4 (2004)       | x86      | 31             | 3           | yes  | too deep; abandoned |
| SiFive P870, Ventana Veyron  | RV64     | 12 to 15       | 6 to 8      | yes  | RISC-V server class |

The pattern: depth around 10 to 16 for high performance, width 4 to 8, and
large ROBs (hundreds of entries) to find enough independent work. Apple's
cores are notable for very wide issue and enormous windows at moderate
depth and clock, which is where their performance-per-watt comes from.
Microcontroller cores stay at 2 to 3 stages because their memories are
on-chip SRAM with single-cycle access, so deep pipelines would gain
nothing and would cost area, power, and interrupt latency.

---

## 13. Pitfalls

1. **Forgetting to pipeline the control signals.** If `RegWrite` from the
   decoder is wired directly to the register file's write enable, the
   register file writes during ID with garbage data. Every control signal
   must travel through the pipeline registers to the stage that uses it.

2. **Forwarding the wrong stage first.** If you check WB before MEM, an
   instruction that reads a register written by *both* the previous two
   instructions gets the older value. MEM (the more recent) must have
   priority.

3. **Forwarding into x0.** Without the `!= 0` check, `add x0, x1, x2`
   followed by `add x3, x0, x4` forwards x1 + x2 into what should be a
   constant 0. Compilers generate `addi x0, x0, 0` as a nop all the time.

4. **Forwarding for stores.** The store data (`RD2E`) also needs the
   forwarding mux. A common bug is to forward only the ALU inputs, so
   `add x5, ...; sw x5, 0(x6)` stores stale data.

5. **Flushing without stalling, or stalling without flushing.** A load-use
   stall must both freeze IF and ID *and* clear EX. If you freeze but do
   not clear, the half-decoded `add` executes twice. If you clear but do
   not freeze, the `add` is lost entirely.

6. **The stall and the flush fighting.** If a branch resolves in EX
   (`PCSrcE = 1`) in the same cycle a load-use stall is detected
   (`lwStall = 1`), the branch wins: the instruction in ID is on the wrong
   path anyway. Make sure `FlushD` is asserted and that the PC is *not*
   frozen in that case. The code above has this bug: `stall_f = lw_stall`
   should be `stall_f = lw_stall && !pc_src_e`. Fix it (exercise M3).

7. **Reading the register file after a flush.** The IF/ID register is
   cleared to instruction 0. Instruction 0 has rs1 = rs2 = rd = 0. That is
   harmless only because x0 is hardwired; with a different nop encoding you
   might read uninitialised registers and see X in the waveform.

8. **Trusting the pipeline diagram.** The tables in this document assume
   one memory access per stage and single-cycle memories. With a cache
   miss (05-memory-hierarchy.md) a MEM stage can take 100 cycles, and the
   whole pipeline stalls behind it. Real CPI is dominated by memory, not by
   the hazards discussed here.

9. **Testing only with hazard-free programs.** Your pipelined core will
   pass the 5 + 7 test from 03-single-cycle-datapath.md even with no
   hazard unit at all, because that program happens to have a load-use
   pair with the compare one instruction later. Write tests that
   *deliberately* create each hazard: back-to-back dependent ALU ops,
   load then immediate use, store of a just-computed value, taken branch
   with dependent instructions after it.

---

## 14. Exercises

### Easy

**E1.** Draw the pipeline diagram for these five instructions with full
forwarding and a write-through register file, and mark every forwarding
event.

```
add x1, x2, x3
sub x4, x1, x5
and x6, x1, x7
or  x8, x1, x9
xor x10, x1, x11
```

*Answer:*

```
cycle:       1   2   3   4   5   6   7   8   9
add x1       IF  ID  EX  MEM WB
sub x4,x1        IF  ID  EX  MEM WB          <- cycle 4: x1 from MEM (ForwardAE=10)
and x6,x1            IF  ID  EX  MEM WB      <- cycle 5: x1 from WB  (ForwardAE=01)
or  x8,x1                IF  ID  EX  MEM WB  <- cycle 5: reads regfile in ID; write-through gives new x1
xor x10,x1                   IF  ID  EX  MEM WB <- no hazard
```

No stalls. 9 cycles for 5 instructions.

**E2.** A program has 20 percent loads, and 50 percent of those are followed
immediately by a dependent instruction. Branches are 15 percent, 70 percent
taken, 2-cycle penalty, no predictor. What is the CPI?

*Answer:* CPI = 1 + 0.20 x 0.50 x 1 + 0.15 x 0.70 x 2 = 1 + 0.10 + 0.21 =
1.31.

**E3.** Why does the hazard unit compare Rs1E (from the EX stage) with RdM
and not Rs1D with RdM?

*Answer:* Forwarding delivers values to the ALU inputs, which are in EX.
The instruction in EX is the one whose sources must be checked, and its
source register numbers were latched into ID/EX as Rs1E and Rs2E. Rs1D
belongs to the instruction one behind, which is not yet at the ALU.

### Medium

**M1.** Rewrite this sequence by reordering instructions (without changing
the result) so that no stall occurs. Then say how many cycles are saved.

```
lw   x5, 0(x1)
add  x6, x5, x2
lw   x7, 4(x1)
add  x8, x7, x3
sub  x9, x10, x11
```

*Answer:*

```
lw   x5, 0(x1)
lw   x7, 4(x1)
add  x6, x5, x2      # x5 loaded two instructions ago: no stall
sub  x9, x10, x11    # independent filler
add  x8, x7, x3      # x7 loaded three instructions ago: no stall
```

The original has two load-use stalls (2 cycles). The reordered version has
none. Saved: 2 cycles. This is exactly what a compiler's instruction
scheduler does.

**M2.** With a 1-bit predictor, how many mispredictions occur for this loop
over one complete run, and what is the accuracy? Same for a 2-bit predictor
starting at "weakly taken" (10).

```
loop:  ... 8 iterations ...
       bne x1, x2, loop
```

The loop is entered once and the `bne` is executed 8 times (taken 7 times,
not-taken the last time). Assume the predictor entry starts as "taken" for
the 1-bit case.

*Answer:* 1-bit: predicts taken all 8 times. Correct 7, wrong on the last:
1 mispredict, 87.5 percent. But the entry is now "not-taken", so on the
*next* run of this loop the first `bne` mispredicts too, giving 2 per run
in steady state = 75 percent. 2-bit starting at 10: first taken moves to
11; stays 11 for 6 more taken; last not-taken moves to 10, predicted taken,
mispredict: 1 per run. Next run starts at 10 (predict taken), correct. So
steady state 1 mispredict per 8 = 87.5 percent.

**M3.** Fix the hazard unit so that a branch resolving in EX during a
load-use stall is handled correctly. Explain each changed line.

*Answer:* When `pc_src_e = 1`, the instructions in IF and ID are both on
the wrong path and must be discarded; any stall computed from the
(wrong-path) instruction in ID is meaningless.

```verilog
assign lw_stall = result_src_e0 && ((rs1_d == rd_e) || (rs2_d == rd_e)) && !pc_src_e;
assign stall_f  = lw_stall;
assign stall_d  = lw_stall;
assign flush_d  = pc_src_e;
assign flush_e  = lw_stall || pc_src_e;
```

Gating `lw_stall` with `!pc_src_e` means the PC is not frozen (so the
branch target is fetched), IF/ID is flushed (not held), and ID/EX is
flushed. Without the gate, the PC would freeze for a cycle and the fetch of
the branch target would be delayed by one cycle, and worse, `pc_next_f`
might have moved on by then and the target would be lost.

**M4.** The MEM stage of our pipeline takes 300 ps and the ID stage 200 ps.
A colleague proposes splitting MEM into two stages (MEM1, MEM2) to raise
the clock. What is the new clock period, what happens to the load-use
stall, and is it worth it for the program mix of section 11 example 2?

*Answer:* New slowest stage is IF at 300 ps (imem is also 200 ps + 100
overhead), so the clock does not improve unless IF is also split. Assume
both are split: slowest is EX at 270 ps. Load-use stall becomes 2 cycles
(the value arrives one stage later). CPI = 1 + 0.25 x 0.40 x 2 + 0.15 x
0.60 x 2 = 1 + 0.20 + 0.18 = 1.38 (branch penalty unchanged since EX did
not move). Time per 1000 instructions: 1.38 x 270 = 373 ns versus 1.28 x
300 = 384 ns. A 3 percent gain for 7 pipeline stages, more flops, and more
complex hazard logic. Marginal; a real team would look for a way to speed
up memory instead.

### Hard

**H1.** Trace this program through the pipeline with forwarding, stalls,
and flushes (branch resolved in EX, no predictor). Assume x1 = 0, x2 = 1.
Give the cycle in which each instruction reaches WB, and the total cycles.

```
0x00  addi x1, x1, 1
0x04  lw   x3, 0(x4)
0x08  add  x5, x3, x1
0x0C  beq  x1, x2, 0x18
0x10  sub  x6, x7, x8
0x14  or   x9, x10, x11
0x18  and  x12, x13, x14
```

*Answer:* Work one column (cycle) at a time.

```
cycle:         1   2   3   4   5   6   7   8   9   10  11  12
addi x1        IF  ID  EX  MEM WB
lw   x3            IF  ID  EX  MEM WB
add  x5,x3,x1          IF  ID  ID* EX  MEM WB
beq  x1,x2                 IF  IF* ID  EX  MEM WB
sub  x6                        IF  ID  xx                      (flushed at end of cycle 7)
or   x9                            IF  xx                      (flushed at end of cycle 7)
and  x12                               IF  ID  EX  MEM WB
```

Cycle 4: `add` is in ID and needs x3; `lw` is in EX and is a load with
RdE = x3, so `lwStall = 1`. Cycle 5: `add` repeats ID, `beq` repeats IF, a
bubble goes through EX; `addi` is in WB writing x1, and the write-through
register file lets `add` (in ID) read the new x1. Cycle 6: `add` is in EX;
x3 is forwarded from WB (`ForwardAE = 01`, `ResultW = ReadDataW`). Cycle 7:
`beq` is in EX; x1 = 1 equals x2 = 1, so `PCSrcE = 1`. `sub` (in ID) and
`or` (in IF) are on the wrong path: IF/ID and ID/EX are cleared at the end
of cycle 7 and PC becomes 0x18. Cycle 8: `and` is fetched.

WB cycles: `addi` 5, `lw` 6, `add` 8, `beq` 9, `and` 12. Total 12 cycles.
The ideal for 5 useful instructions is 5 + 4 = 9, so 3 cycles were lost:
one load-use stall and two flushed slots for the taken branch. Drawing the
diagram column by column is the only reliable way to get this right; doing
it row by row is how people end up off by one.

**H2.** In section 9.2, moving branch resolution to ID reduces the penalty
to 1 cycle but requires forwarding into ID. Write the forwarding conditions
for the two comparator inputs in ID, and explain why a load immediately
followed by a dependent branch now needs a 2-cycle stall.

*Answer:* The comparator in ID reads Rs1D and Rs2D. Values might be
produced by the instruction in EX (its ALU result is being computed *this*
cycle, so not yet available at the start of ID: cannot forward, must
stall), in MEM (ALUResultM available: forward), or in WB (ResultW:
forward). Conditions for input 1:

```
if      (Rs1D != 0) and (Rs1D == RdM) and RegWriteM  -> use ALUResultM (but NOT if MEM is a load: ReadDataM is not ready until end of cycle -> stall)
else if (Rs1D != 0) and (Rs1D == RdW) and RegWriteW  -> use ResultW
else                                                  -> use RD1D
Additionally: if (Rs1D == RdE) and RegWriteE -> stall 1 cycle (ALU result not yet available)
```

A load in EX followed by a dependent branch in ID: stall 1 cycle (now load
in MEM, branch still in ID), but the load's data is only ready at the end
of MEM, so stall again (load in WB, forward ResultW). Two stalls. This is
the trade: shorter branch penalty, longer load-branch penalty, and a longer
ID critical path. Compilers try to keep loads away from the branches that
use them.

**H3.** Estimate the number of flip-flops in the four pipeline registers
using the table in section 5, and compare with the 1024 flops of the
register file. Then explain why pipelining nevertheless costs much less
than "doubling the processor".

*Answer:* IF/ID 96 + ID/EX 185 + EX/MEM 105 + MEM/WB 104 = 490 flops,
roughly half a register file. The datapath logic (ALU, adders, muxes,
memories) is not duplicated at all; it is merely sliced. A 5-stage pipeline
therefore costs about 500 flops plus the hazard unit (a few hundred gates)
to gain 2 to 3x throughput. Superscalar, by contrast, does duplicate the
ALUs and adds register file ports, which is why it costs far more area per
unit of speedup.

---

## 15. Where this shows up in a real chip

The 5-stage in-order pipeline of this document is, with small variations,
the Shakti C-class, lowRISC Ibex (which is 2-stage with a 3-stage option),
CVA6 (6-stage), the Berkeley Rocket core, and the classic Arm Cortex-A53
(8-stage, dual issue, but the same hazard concepts). When you open the
RTL of any of them you will find a file named `hazard`, `forward`,
`bypass`, or `controller` containing the exact comparisons of section 10.
Verification engineers spend a disproportionate amount of effort on the
hazard cases, because they are where bugs hide: the random instruction
generators used at every CPU company are tuned to produce back-to-back
dependencies, load-use pairs, and branches with dependent shadows, and
formal tools are used to prove that the forwarding logic is equivalent to
an in-order reference. The CPI arithmetic of section 11 is the daily
language of performance architects; a real "performance model" is a
cycle-accurate simulator that produces exactly those numbers for real
workloads, and design decisions (add a predictor? deepen the pipeline?)
are made by comparing its output. The 2-bit predictor of section 9 is the
ancestor of the TAGE predictors in Apple, Arm, and Intel cores, which are
among the most closely guarded designs in the industry because prediction
accuracy is worth more performance than almost anything else. And the
Tomasulo/ROB machinery of section 12 is what a "big core" team in
Bengaluru (Arm, Qualcomm, Intel, AMD, Samsung, and several RISC-V startups
all have such teams there) works on for years at a time.
