# The single-cycle RV32I datapath

**What you will learn:** how to build a working RISC-V processor one
instruction at a time, the way Harris & Harris do it: program counter,
instruction memory, register file, ALU, immediate generator, data memory,
then the control unit that steers them. You will get the full datapath
diagram, the complete control truth tables, a complete Verilog
implementation with a testbench, and an understanding of why this simple
design is slow (which motivates pipelining in 04-pipelining.md).

**Prerequisites:** 02-risc-v-isa.md (formats, encodings, immediates), the
register file and memory patterns from 02-verilog/04-design-patterns.md,
multiplexers and the ALU from 01-foundations/04-combinational-building-blocks.md,
and testbenches from 02-verilog/05-testbenches-and-simulation.md.

---

## 1. The plan

A **single-cycle** processor executes one complete instruction per clock
cycle. On the rising edge, the PC (program counter) updates. During the
cycle, the instruction is fetched, decoded, executed, memory is accessed,
and the result travels back to the register file input. On the next rising
edge, the register file and PC capture their new values. Nothing is
overlapped. It is the simplest correct processor you can build, and it is
the reference against which you will later check the pipelined version.

We will build it in the order Harris & Harris use, because it is the order
that teaches the most:

1. `lw`: forces us to build PC, instruction memory, register file, immediate
   generator, ALU (for the address), and data memory.
2. `sw`: adds a second register read path and the memory write port.
3. R-type (`add`, `sub`, `and`, `or`, `slt`): adds the ALU source mux and the
   result mux.
4. `beq`: adds the branch adder and the PC mux.
5. `addi` (and the other I-type ALU ops): costs almost nothing, just control.
6. `jal`: adds PC+4 as a possible result and a jump path.

Then we write the control unit, analyse timing, and code everything in
Verilog.

Throughout, the design is split into two halves:

- The **datapath** is the set of registers, memories, ALU, adders, and
  multiplexers through which data flows. It is 32 bits wide.
- The **control unit** is the combinational logic that looks at the
  instruction's opcode and funct fields and sets every mux select and
  write-enable in the datapath. Its signals are 1 or 2 bits wide.

Keeping these separate is not just tidiness. It is how every real processor
is organised, and it is what lets you add an instruction by changing only
one truth table.

---

## 2. State elements

A single-cycle processor has exactly three pieces of state (things that
remember values across cycles):

```
    +--------+        +----------------+        +---------------+
    |   PC   |        | Register file  |        |  Data memory  |
    | 32-bit |        | 32 x 32 bits   |        |  N x 32 bits  |
    | reg    |        | 2 read, 1 write|        |  1 read/write |
    +--------+        +----------------+        +---------------+
      clk               clk, WE3                  clk, WE
```

Plus the instruction memory, which for now is read-only (a ROM loaded from a
file), so it holds state but never changes it during execution.

Conventions used in every diagram below:

- Signals in CAPITALS like `RegWrite` are control signals (from the control
  unit).
- Signals like `SrcA`, `ALUResult` are 32-bit data.
- Every state element is clocked by the same `clk`; edge-triggered on the
  rising edge.
- Memories are word-addressed internally; we use address bits [31:2] as the
  word index and ignore [1:0] (we assume aligned accesses).

---

## 3. Step 1: `lw` (load word)

`lw rd, imm(rs1)`: read register rs1, add the sign-extended 12-bit
immediate, read the word at that address from data memory, write it to rd.

What we need, in order of data flow:

1. PC feeds instruction memory; instruction memory outputs `Instr[31:0]`.
2. `Instr[19:15]` (rs1) feeds register file read port 1; it outputs `RD1`.
3. `Instr[31:20]` (the I-type immediate) feeds the immediate generator; it
   outputs `ImmExt[31:0]`, sign-extended.
4. The ALU adds `RD1 + ImmExt` giving `ALUResult`, the memory address.
5. Data memory reads at `ALUResult` giving `ReadData`.
6. `ReadData` feeds the register file write data port; `Instr[11:7]` (rd)
   feeds the write address; `RegWrite = 1` enables the write.
7. Meanwhile PC + 4 is computed and fed back to the PC input.

```
                                                     RegWrite=1
                                                          |
  +----+   PC    +--------+  Instr  +-----------+  RD1    v    +-----+ ALUResult +--------+ ReadData
  | PC |-------->| Instr  |---+---->|A1  RegFile|------->|  A  |--------->| Data   |-----------+
  |    |         | Mem    |   |     |           |        | ALU |          | Mem    |           |
  +----+         +--------+   |     |A3      WD3|<--+    |  B  |          | A   RD |           |
    ^                         |     +-----------+   |    +-----+          +--------+           |
    |                         |       ^             |       ^                                  |
    |    +-----+              |       |             |       |                                  |
    +----| +4  |<--PC         +-------+ Instr[11:7] |    +-------+  ImmExt                     |
         +-----+              |       (rd)          |    | Imm   |<---- Instr[31:20]           |
                              +---------------------|--->| Gen   |                             |
                                Instr[19:15] (rs1)  |    +-------+                             |
                                                    |                                          |
                                                    +------------------------------------------+
```

The ALU is told to add by `ALUControl = 000`. That is all `lw` needs.

**Worked example.** `lw t3, 0(t2)` with t2 = 0x100 and M[0x100] = 10.
`Instr = 0x0003AE03`. rs1 = bits [19:15] = 00111 = x7 = t2, so RD1 = 0x100.
Immediate = bits [31:20] = 0, ImmExt = 0. ALUResult = 0x100 + 0 = 0x100.
Data memory word index = 0x100 >> 2 = 64. ReadData = M[64 words] = 10. rd =
bits [11:7] = 11100 = x28 = t3. On the next clock edge, t3 <= 10 and PC <=
PC + 4.

---

## 4. Step 2: `sw` (store word)

`sw rs2, imm(rs1)`: address = rs1 + imm as before, but now write the
contents of rs2 to memory, and do *not* write the register file.

New hardware:
- Register file read port 2, addressed by `Instr[24:20]` (rs2), outputs
  `RD2`.
- `RD2` goes to data memory's write data input `WD`.
- A `MemWrite` control signal enables the memory write.
- The immediate is now S-type: bits [31:25] and [11:7]. The immediate
  generator needs a select input `ImmSrc` to choose between I and S.

```
                                       RegWrite=0            MemWrite=1
                                            |                     |
  PC-->[IMem]--Instr--+--->|A1   RD1|------>[ALU add]--ALUResult->|A      |
                      |    |        |                             | DMem  |
                      +--->|A2   RD2|---------------------------->|WD     |
                      |    |A3   WD3|                             +-------+
                      |    +--------+
                      +--->[ImmGen, ImmSrc=S]--ImmExt-->(ALU B input)
```

**Worked example.** `sw t0, 8(sp)` = 0x00512423, sp = 0x1000, t0 = 42. RD1
= 0x1000 (sp). RD2 = 42 (t0). ImmExt = 8. ALUResult = 0x1008. MemWrite = 1,
so on the clock edge M[0x1008] <= 42. RegWrite = 0, so no register changes.

---

## 5. Step 3: R-type

`add rd, rs1, rs2` and friends: ALU operates on two *registers*, result goes
to rd. Memory untouched.

New hardware:
- A 2:1 mux on the ALU's B input, selected by `ALUSrc`: 0 = RD2 (R-type),
  1 = ImmExt (lw/sw).
- A mux on the register file write data, selected by `ResultSrc`: 0 =
  ALUResult (R-type), 1 = ReadData (lw).
- The ALU now needs to do more than add: `ALUControl` selects add, sub,
  and, or, slt, etc., based on funct3 and funct7.

```
                                                ALUSrc     ALUControl
                                                   |            |
  Instr[19:15]-->|A1  RD1|------------------------>|A           |
                 |       |               +-------+ |   +-----+  |
  Instr[24:20]-->|A2  RD2|--+----------->|0      | +-->|     |  |
                 |       |  |            |  MUX  |---->|B ALU|--+--ALUResult--+
  Instr[11:7]--->|A3     |  |  ImmExt--->|1      |     |     |  |             |
                 |    WD3|<-|--+         +-------+     +-----+  |             |
                 +-------+  |  |                                |             |
                            |  |     ResultSrc                  |  +------+   |
                            |  |         |      +-------+       +->|A  RD |---+-->|1     |
                            |  +---------|------|0      |          | DMem |       | MUX  |--> Result
                            +------------|----->|WD     |          +------+       |0     |
                                         |      +-------+                         +------+
```

**Worked example.** `add a0, a0, a1` with a0 = 5, a1 = 7. RD1 = 5, RD2 = 7.
ALUSrc = 0 selects RD2. ALUControl = add. ALUResult = 12. ResultSrc = 0
selects ALUResult. RegWrite = 1, rd = a0. Next edge: a0 <= 12.

`sub` differs only in ALUControl (001). `and`, `or`, `slt` likewise.

---

## 6. Step 4: `beq`

`beq rs1, rs2, offset`: if R[rs1] == R[rs2], PC = PC + offset (B-type
immediate, sign-extended, times 2 built into the encoding).

New hardware:
- The ALU computes RD1 - RD2 and outputs a `Zero` flag (1 if the result is
  zero, meaning the registers were equal).
- A second adder computes `PCTarget = PC + ImmExt`.
- A mux on the PC input, selected by `PCSrc`: 0 = PC + 4, 1 = PCTarget.
- `PCSrc = Branch AND Zero`, where `Branch` is a control signal that is 1
  only for branch instructions.
- ImmSrc gains a third option, B-type.

```
                         PCSrc = Branch & Zero
                              |
   +-------+   PCNext   +----+   PC
   | MUX   |<-----------| PC |------+----------> IMem
   |       |            +----+      |
   | 0  1  |                        |    +-----+
   +-------+                        +--->| +4  |----> PCPlus4 ----> mux input 0
     ^   ^                          |    +-----+
     |   |                          |    +-----+
     |   +--PCTarget----------------+--->|  +  |<---- ImmExt (B-type)
     |                                   +-----+
     +--PCPlus4
```

**Worked example.** `beq t0, a0, +8` at PC = 0x14 with t0 = 12, a0 = 12.
ALU computes 12 - 12 = 0, Zero = 1. Branch = 1, so PCSrc = 1. ImmExt = 8,
PCTarget = 0x14 + 8 = 0x1C. Next edge: PC <= 0x1C. If t0 had been 13, Zero =
0, PCSrc = 0, PC <= 0x18.

Notice the ALU is being used for the comparison, so the ALUSrc mux must
select RD2 (register), and ALUControl must be subtract. The control unit
must know this even though `beq` is not an R-type instruction.

---

## 7. Step 5: `addi` and the I-type ALU instructions

`addi rd, rs1, imm`: like `add` but the second operand is the I-type
immediate. We already have everything: ALUSrc = 1 (immediate), ResultSrc =
0 (ALU result), RegWrite = 1, ImmSrc = I. Only the control unit changes.

The other I-type ALU instructions (`andi`, `ori`, `xori`, `slti`, `slli`,
`srli`) are identical except for ALUControl, which the ALU decoder derives
from funct3 exactly as for R-type. The one catch: for `srai` bit 30 of the
instruction is 1 (looks like `sub`'s funct7), so the ALU decoder must know
whether it is looking at an R-type or an I-type before it uses bit 30. We
pass it `op[5]` (bit 5 of the opcode, which is 1 for R-type and 0 for
I-type) for that reason.

---

## 8. Step 6: `jal`

`jal rd, offset`: R[rd] = PC + 4; PC = PC + offset (J-type immediate).

New hardware:
- `PCPlus4` becomes a third input to the result mux, so `ResultSrc` grows
  to 2 bits: 00 = ALUResult, 01 = ReadData, 10 = PCPlus4.
- `PCSrc` becomes `(Branch AND Zero) OR Jump`.
- ImmSrc gains a fourth option, J-type. That makes ImmSrc 2 bits: 00 I,
  01 S, 10 B, 11 J.

The branch adder already computes PC + ImmExt, so `jal` reuses it with the
J-type immediate. That is the design elegance of RISC-V: `jal` and `beq`
share the target adder because both are PC-relative.

**Worked example.** `jal ra, 32` at PC = 0x20. ImmExt (J-type) = 32.
PCTarget = 0x40. Jump = 1, PCSrc = 1. PCPlus4 = 0x24. ResultSrc = 10 selects
PCPlus4, RegWrite = 1, rd = ra. Next edge: ra <= 0x24, PC <= 0x40.

---

## 9. The complete datapath

Here is everything together. Read it left to right: fetch, decode/register
read, execute, memory, writeback. This is the diagram to memorise; the
pipelined version in 04-pipelining.md is this diagram with four registers
cut across it.

```
                                       CONTROL UNIT
        +------------------------------------------------------------------+
        |  op = Instr[6:0]  funct3 = Instr[14:12]  funct7_5 = Instr[30]   |
        |  outputs: PCSrc RegWrite ImmSrc[1:0] ALUSrc ALUControl[2:0]      |
        |           MemWrite ResultSrc[1:0]                                 |
        +---+-------+--------+------+------+---------+---------+------------+
            |       |        |      |      |         |         |
    PCSrc   |  RegWrite   ImmSrc  ALUSrc ALUControl MemWrite ResultSrc
            |       |        |      |      |         |         |
  +------+  |       |        |      |      |         |         |
  | MUX  |<-+       |        |      |      |         |         |
  |PCNext|          |        |      |      |         |         |
  |0    1|          |        |      |      |         |         |
  +-+--+-+          |        |      |      |         |         |
    ^  ^            |        |      |      |         |         |
    |  |            v        |      v      v         v         v
    |  |    +----+   +--------------------+   +-----+  +-----+   +--------+
    |  |    | PC |-->| Instr Mem          |   |     |  |     |   |        |
    |  |    +----+   | A            RD    |   |     |  | ALU |   | Data   |
    |  |      |      +--------+-----------+   |     |  |     |   | Mem    |
    |  |      |               | Instr        |     |  |     |   |        |
    |  |      v               |              |     |  |     |   |        |
    |  |   +-----+            +-[19:15]--->|A1  RD1|-----+---->|A     |--ALUResult-+-->|A    RD|--ReadData-+
    |  |   | +4  |            +-[24:20]--->|A2  RD2|--+  |  +->|B     |  (Zero)    |   |       |           |
    |  |   +--+--+            +-[11:7]---->|A3     |  |  |  |  +-----+     |       |   |WD     |           |
    |  |      |               |            |    WD3|<-|--|--|-------------|-------|---|--------|-----+     |
    |  |      | PCPlus4       |            +-------+  |  |  |             |       +-->|WD     |     |     |
    |  |      |               |                       |  |  |             |           +-------+     |     |
    |  +------+ ------------- | ----------------------|--|--|-------------|-----------------------+ |     |
    |         |               |                       |  |  |             |                       | |     |
    |         |               +-[31:7]-->+--------+   |  |  |             |                       | |     |
    |         |                          | ImmGen |---+--|--+ (ALUSrc=1)  |                       | |     |
    |         |                          +--------+   |  |    (ALUSrc=0 uses RD2) <---------------+ |     |
    |         |                              |ImmExt  |  |                |                         |     |
    |         |                              v        |                   v                         |     |
    |         |    +-----+                +-----+     |            +-------------+                  |     |
    |         +--->|     |                |  +  |<----+-- PC       | Result MUX  |<-----------------+     |
    |              |     |                +-----+                  | 00 ALUResult|<-----------------------+
    +--PCTarget----|-----|-------------------+                     | 01 ReadData |
                   |     |                                         | 10 PCPlus4  |<-- PCPlus4
                   +-----+                                         +------+------+
                                                                          |
                                                                          +---> Result ---> WD3 (RegFile)
```

The diagram is dense, so here is the same thing as a list of nets, which is
also exactly the list of wires in the Verilog:

| Net          | Width | From                          | To                                       |
|--------------|-------|-------------------------------|------------------------------------------|
| PC           | 32    | PC register                   | IMem.A, PC+4 adder, PCTarget adder        |
| PCPlus4      | 32    | +4 adder                      | PCNext mux (0), Result mux (10)           |
| PCTarget     | 32    | PC + ImmExt adder             | PCNext mux (1)                            |
| PCNext       | 32    | PCNext mux                    | PC register D input                       |
| Instr        | 32    | IMem.RD                       | control unit, regfile A1/A2/A3, ImmGen    |
| RD1          | 32    | RegFile.RD1                   | ALU.A (SrcA)                              |
| RD2          | 32    | RegFile.RD2                   | ALUSrc mux (0), DMem.WD (WriteData)       |
| ImmExt       | 32    | ImmGen                        | ALUSrc mux (1), PCTarget adder            |
| SrcB         | 32    | ALUSrc mux                    | ALU.B                                     |
| ALUResult    | 32    | ALU                           | DMem.A, Result mux (00)                   |
| Zero         | 1     | ALU                           | control (PCSrc = Branch & Zero \| Jump)   |
| ReadData     | 32    | DMem.RD                       | Result mux (01)                           |
| Result       | 32    | Result mux                    | RegFile.WD3                               |

---

## 10. The control unit

The control unit is two combinational blocks: the **main decoder** (looks
at the 7-bit opcode) and the **ALU decoder** (looks at funct3, bit 30, and
a 2-bit `ALUOp` from the main decoder). Splitting it this way keeps each
truth table small.

### 10.1 Main decoder

| Instruction | opcode  | RegWrite | ImmSrc | ALUSrc | MemWrite | ResultSrc | Branch | ALUOp | Jump |
|-------------|---------|----------|--------|--------|----------|-----------|--------|-------|------|
| lw          | 0000011 | 1        | 00 (I) | 1      | 0        | 01        | 0      | 00    | 0    |
| sw          | 0100011 | 0        | 01 (S) | 1      | 1        | xx        | 0      | 00    | 0    |
| R-type      | 0110011 | 1        | xx     | 0      | 0        | 00        | 0      | 10    | 0    |
| beq         | 1100011 | 0        | 10 (B) | 0      | 0        | xx        | 1      | 01    | 0    |
| I-type ALU  | 0010011 | 1        | 00 (I) | 1      | 0        | 00        | 0      | 10    | 0    |
| jal         | 1101111 | 1        | 11 (J) | x      | 0        | 10        | 0      | xx    | 1    |

Reading the `lw` row: write the register file (RegWrite = 1); the immediate
is I-type (ImmSrc = 00); the ALU's second input is the immediate (ALUSrc =
1); do not write memory (MemWrite = 0); the value written back comes from
data memory (ResultSrc = 01); it is not a branch (Branch = 0); the ALU
should add (ALUOp = 00); it is not a jump (Jump = 0).

`x` means "don't care": the signal has no effect for that instruction, so
synthesis may pick whatever makes the logic smallest. In Verilog you still
have to assign *something*; pick 0 to keep simulation clean.

ALUOp meanings: 00 = "add, for address calculation", 01 = "subtract, for
branch compare", 10 = "look at funct3/funct7 to decide".

### 10.2 ALU decoder

| ALUOp | funct3 | {op[5], funct7[5]} | ALUControl | Operation |
|-------|--------|--------------------|------------|-----------|
| 00    | x      | x                  | 000        | add (lw, sw) |
| 01    | x      | x                  | 001        | sub (beq) |
| 10    | 000    | 00, 01, 10         | 000        | add (add, addi) |
| 10    | 000    | 11                 | 001        | sub |
| 10    | 001    | x                  | 110        | sll, slli |
| 10    | 010    | x                  | 101        | slt, slti |
| 10    | 100    | x                  | 100        | xor, xori |
| 10    | 101    | x                  | 111        | srl, srli |
| 10    | 110    | x                  | 011        | or, ori |
| 10    | 111    | x                  | 010        | and, andi |

The `{op[5], funct7[5]}` column is the `sub` detector. `op[5]` is 1 for
R-type (opcode 0110011) and 0 for I-type (0010011). `funct7[5]` is
instruction bit 30. Only when *both* are 1 is it a `sub`. For `addi`,
bit 30 is part of the immediate and could be anything, which is why we
cannot look at bit 30 alone.

(For a full RV32I you would add `sra`/`srai` and `sltu`/`sltiu`, which need
the same trick with bit 30 and one more ALUControl code. Left as exercise
H1.)

### 10.3 The PC source logic

```
PCSrc = (Branch AND Zero) OR Jump
```

One AND gate and one OR gate. For `bne` you would need `Branch AND NOT Zero`,
so a real design passes funct3 to this logic too (exercise M2).

---

## 11. Timing: why single-cycle is slow

The clock period must be long enough for the *slowest* instruction to get
all the way through the datapath, because every instruction gets the same
one cycle. Let us find that instruction.

Assume these delays (illustrative numbers for an older process; the ratios
are what matter):

| Element                           | Symbol      | Delay (ps) |
|-----------------------------------|-------------|------------|
| PC register clock-to-Q            | t_pcq       | 40         |
| Memory read (instruction or data) | t_mem       | 200        |
| Register file read                | t_RFread    | 100        |
| 2:1 or 3:1 multiplexer            | t_mux       | 30         |
| ALU                               | t_ALU       | 120        |
| Adder (PC+4 or PC+Imm)            | t_add       | 100        |
| Register file setup time          | t_RFsetup   | 60         |
| AND/OR gate (PCSrc)               | t_gate      | 20         |

**Path for `lw`** (the longest): PC -> IMem -> RegFile read -> ALUSrc mux ->
ALU -> DMem -> Result mux -> RegFile setup.

```
t_lw = t_pcq + t_mem + t_RFread + t_mux + t_ALU + t_mem + t_mux + t_RFsetup
     = 40 + 200 + 100 + 30 + 120 + 200 + 30 + 60
     = 780 ps
```

**Path for R-type:** same but no data memory: 780 - 200 = 580 ps.

**Path for `beq`:** PC -> IMem -> RegFile -> mux -> ALU (Zero) -> AND/OR ->
PCNext mux -> PC setup. Assume PC setup 60 ps: 40 + 200 + 100 + 30 + 120 +
20 + 30 + 60 = 600 ps. In parallel PC -> adder -> mux -> PC is shorter.

The clock period is set by `lw`: T_c = 780 ps, so f_max = 1 / 780 ps = 1.28
GHz in this imaginary process. Every `add`, which could have finished in
580 ps, sits idle for the last 200 ps. Every `beq` wastes 180 ps.

Two lessons:

1. **The slowest instruction sets the clock for everyone.** Roughly half
   the instructions in a typical program are simple ALU ops that need only
   about 75 percent of the cycle. That waste is inherent to single-cycle.
2. **Memory is on the critical path twice** (instruction fetch and data
   access). Real memories are far slower relative to logic than the table
   suggests, which makes this worse.

The fix is to cut the datapath into stages and let different instructions
be in different stages at the same time. That is pipelining, and it is the
subject of the next document. Before going there, though, build this one
and make it work. A pipelined core is debugged by comparing it against a
known-good single-cycle core.

---

## 12. The Verilog

Now the complete implementation. Every module below compiles with
`iverilog -g2012`. The module hierarchy:

```
top
+-- riscv_single           (the processor)
|   +-- controller
|   |   +-- main_decoder
|   |   +-- alu_decoder
|   +-- datapath
|       +-- regfile
|       +-- imm_gen
|       +-- alu
|       (+ flops, muxes, adders written inline)
+-- imem                   (instruction memory, $readmemh)
+-- dmem                   (data memory)
```

Keeping the memories *outside* the processor module mirrors reality: on a
real chip the core has an instruction bus and a data bus, and the memories
(or caches) hang off them.

### 12.1 Register file

```verilog
// regfile.sv : 32 x 32-bit register file, two read ports, one write port.
// Reads are combinational; write happens on the rising clock edge.
// x0 always reads as zero.
module regfile (
    input  logic        clk,
    input  logic        we3,
    input  logic [4:0]  a1, a2, a3,
    input  logic [31:0] wd3,
    output logic [31:0] rd1, rd2
);
    logic [31:0] rf [31:0];

    always_ff @(posedge clk)
        if (we3 && a3 != 5'd0) rf[a3] <= wd3;

    assign rd1 = (a1 != 5'd0) ? rf[a1] : 32'd0;
    assign rd2 = (a2 != 5'd0) ? rf[a2] : 32'd0;
endmodule
```

Two ways to make x0 zero are shown: never write it, *and* force reads of it
to 0. Either alone is enough; both together cost nothing and protect against
an uninitialised `rf[0]` reading as X in simulation.

### 12.2 Immediate generator

```verilog
// imm_gen.sv : sign-extend the immediate. ImmSrc: 00=I 01=S 10=B 11=J
module imm_gen (
    input  logic [31:7] instr,
    input  logic [1:0]  imm_src,
    output logic [31:0] imm_ext
);
    always_comb
        case (imm_src)
            2'b00: imm_ext = {{20{instr[31]}}, instr[31:20]};                                   // I
            2'b01: imm_ext = {{20{instr[31]}}, instr[31:25], instr[11:7]};                      // S
            2'b10: imm_ext = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0};     // B
            2'b11: imm_ext = {{12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0};   // J
            default: imm_ext = 32'bx;
        endcase
endmodule
```

Note the B-type line: `{20{instr[31]}}` followed by `instr[7]` gives the
sign in bits [31:12] and imm[11] in bit 11. This is equivalent to the
version in 02-risc-v-isa.md but written the way Harris & Harris do. Count
the bits: 20 + 1 + 6 + 4 + 1 = 32. For J: 12 + 8 + 1 + 10 + 1 = 32.

### 12.3 ALU

```verilog
// alu.sv : 32-bit ALU. alu_control: 000 add, 001 sub, 010 and, 011 or,
//          100 xor, 101 slt (signed), 110 sll, 111 srl
module alu (
    input  logic [31:0] a, b,
    input  logic [2:0]  alu_control,
    output logic [31:0] result,
    output logic        zero
);
    logic [31:0] sum;
    logic        is_sub;

    assign is_sub = alu_control[0] & ~alu_control[1] & ~alu_control[2]; // 001
    assign sum    = a + (is_sub ? ~b : b) + {31'b0, is_sub};           // a - b = a + ~b + 1

    always_comb
        case (alu_control)
            3'b000: result = sum;                                      // add
            3'b001: result = sum;                                      // sub
            3'b010: result = a & b;
            3'b011: result = a | b;
            3'b100: result = a ^ b;
            3'b101: result = {31'b0, $signed(a) < $signed(b)};         // slt
            3'b110: result = a << b[4:0];
            3'b111: result = a >> b[4:0];
            default: result = 32'bx;
        endcase

    assign zero = (result == 32'd0);
endmodule
```

The subtract is done by inverting b and adding 1 (two's complement) through
the same adder, which is how a real ALU shares one adder for add and sub.
The `zero` flag is on `result`, so for `beq` (which uses sub) it means
"equal".

### 12.4 Main decoder

```verilog
// main_decoder.sv : opcode -> datapath control signals
module main_decoder (
    input  logic [6:0] op,
    output logic       reg_write,
    output logic [1:0] imm_src,
    output logic       alu_src,
    output logic       mem_write,
    output logic [1:0] result_src,
    output logic       branch,
    output logic [1:0] alu_op,
    output logic       jump
);
    // Pack the outputs so the truth table reads like the one in the text:
    // {reg_write, imm_src, alu_src, mem_write, result_src, branch, alu_op, jump}
    logic [10:0] controls;
    assign {reg_write, imm_src, alu_src, mem_write, result_src, branch, alu_op, jump} = controls;

    always_comb
        case (op)
            7'b0000011: controls = 11'b1_00_1_0_01_0_00_0; // lw
            7'b0100011: controls = 11'b0_01_1_1_00_0_00_0; // sw
            7'b0110011: controls = 11'b1_00_0_0_00_0_10_0; // R-type
            7'b1100011: controls = 11'b0_10_0_0_00_1_01_0; // beq
            7'b0010011: controls = 11'b1_00_1_0_00_0_10_0; // I-type ALU
            7'b1101111: controls = 11'b1_11_0_0_10_0_00_1; // jal
            default:    controls = 11'b0_00_0_0_00_0_00_0; // illegal: do nothing
        endcase
endmodule
```

Compare each line with the truth table of section 10.1, field by field. The
underscores are ignored by Verilog and exist purely so a human can check
the table. The `default` row is a design choice: an unknown opcode does
nothing (a real core would raise an illegal-instruction exception).

### 12.5 ALU decoder

```verilog
// alu_decoder.sv : (alu_op, funct3, op[5], funct7[5]) -> alu_control
module alu_decoder (
    input  logic [1:0] alu_op,
    input  logic [2:0] funct3,
    input  logic       op5,       // instr[5]: 1 for R-type, 0 for I-type
    input  logic       funct7_5,  // instr[30]
    output logic [2:0] alu_control
);
    logic r_type_sub;
    assign r_type_sub = op5 & funct7_5;   // only R-type with bit30 set is sub

    always_comb
        case (alu_op)
            2'b00: alu_control = 3'b000;                    // lw, sw: add
            2'b01: alu_control = 3'b001;                    // beq: sub
            default:                                        // R-type, I-type
                case (funct3)
                    3'b000: alu_control = r_type_sub ? 3'b001 : 3'b000; // add/sub
                    3'b001: alu_control = 3'b110;           // sll
                    3'b010: alu_control = 3'b101;           // slt
                    3'b100: alu_control = 3'b100;           // xor
                    3'b101: alu_control = 3'b111;           // srl
                    3'b110: alu_control = 3'b011;           // or
                    3'b111: alu_control = 3'b010;           // and
                    default: alu_control = 3'bxxx;          // sltu: not implemented
                endcase
        endcase
endmodule
```

### 12.6 Controller (wraps the two decoders)

```verilog
// controller.sv
module controller (
    input  logic [6:0] op,
    input  logic [2:0] funct3,
    input  logic       funct7_5,
    input  logic       zero,
    output logic [1:0] result_src,
    output logic       mem_write,
    output logic       pc_src,
    output logic       alu_src,
    output logic       reg_write,
    output logic [1:0] imm_src,
    output logic [2:0] alu_control
);
    logic [1:0] alu_op;
    logic       branch, jump;

    main_decoder md (
        .op(op), .reg_write(reg_write), .imm_src(imm_src), .alu_src(alu_src),
        .mem_write(mem_write), .result_src(result_src), .branch(branch),
        .alu_op(alu_op), .jump(jump)
    );

    alu_decoder ad (
        .alu_op(alu_op), .funct3(funct3), .op5(op[5]), .funct7_5(funct7_5),
        .alu_control(alu_control)
    );

    assign pc_src = (branch & zero) | jump;
endmodule
```

### 12.7 Datapath

```verilog
// datapath.sv : all 32-bit data flow
module datapath (
    input  logic        clk, reset,
    input  logic [1:0]  result_src,
    input  logic        pc_src, alu_src,
    input  logic        reg_write,
    input  logic [1:0]  imm_src,
    input  logic [2:0]  alu_control,
    output logic        zero,
    output logic [31:0] pc,
    input  logic [31:0] instr,
    output logic [31:0] alu_result, write_data,
    input  logic [31:0] read_data
);
    logic [31:0] pc_next, pc_plus4, pc_target;
    logic [31:0] imm_ext;
    logic [31:0] src_a, src_b;
    logic [31:0] result;

    // ---- next PC logic ----
    always_ff @(posedge clk or posedge reset)
        if (reset) pc <= 32'd0;
        else       pc <= pc_next;

    assign pc_plus4  = pc + 32'd4;
    assign pc_target = pc + imm_ext;
    assign pc_next   = pc_src ? pc_target : pc_plus4;

    // ---- register file ----
    regfile rf (
        .clk(clk), .we3(reg_write),
        .a1(instr[19:15]), .a2(instr[24:20]), .a3(instr[11:7]),
        .wd3(result), .rd1(src_a), .rd2(write_data)
    );

    imm_gen ig (.instr(instr[31:7]), .imm_src(imm_src), .imm_ext(imm_ext));

    // ---- ALU ----
    assign src_b = alu_src ? imm_ext : write_data;

    alu alu_inst (.a(src_a), .b(src_b), .alu_control(alu_control),
                  .result(alu_result), .zero(zero));

    // ---- result mux ----
    always_comb
        case (result_src)
            2'b00:   result = alu_result;
            2'b01:   result = read_data;
            2'b10:   result = pc_plus4;
            default: result = 32'bx;
        endcase
endmodule
```

Every net in the table of section 9 appears here by name. Take a minute to
match them.

### 12.8 The processor

```verilog
// riscv_single.sv : single-cycle RV32I core (subset)
module riscv_single (
    input  logic        clk, reset,
    output logic [31:0] pc,
    input  logic [31:0] instr,
    output logic        mem_write,
    output logic [31:0] alu_result, write_data,
    input  logic [31:0] read_data
);
    logic        alu_src, reg_write, pc_src, zero;
    logic [1:0]  result_src, imm_src;
    logic [2:0]  alu_control;

    controller c (
        .op(instr[6:0]), .funct3(instr[14:12]), .funct7_5(instr[30]), .zero(zero),
        .result_src(result_src), .mem_write(mem_write), .pc_src(pc_src),
        .alu_src(alu_src), .reg_write(reg_write), .imm_src(imm_src),
        .alu_control(alu_control)
    );

    datapath dp (
        .clk(clk), .reset(reset), .result_src(result_src), .pc_src(pc_src),
        .alu_src(alu_src), .reg_write(reg_write), .imm_src(imm_src),
        .alu_control(alu_control), .zero(zero), .pc(pc), .instr(instr),
        .alu_result(alu_result), .write_data(write_data), .read_data(read_data)
    );
endmodule
```

### 12.9 Memories

```verilog
// imem.sv : instruction memory, 64 words, loaded from a hex file
module imem (
    input  logic [31:0] a,
    output logic [31:0] rd
);
    logic [31:0] ram [0:63];

    initial $readmemh("program.hex", ram);

    assign rd = ram[a[31:2]];   // word aligned: drop the low two bits
endmodule

// dmem.sv : data memory, 64 words, synchronous write, combinational read
module dmem (
    input  logic        clk, we,
    input  logic [31:0] a, wd,
    output logic [31:0] rd
);
    logic [31:0] ram [0:63];

    assign rd = ram[a[31:2]];

    always_ff @(posedge clk)
        if (we) ram[a[31:2]] <= wd;
endmodule
```

`$readmemh` reads a text file with one hex word per line (comments with
`//` are allowed) and fills the array starting at index 0. That is why the
hex listings in 02-risc-v-isa.md are formatted the way they are. Note that
`a[31:2]` is 30 bits and the array has 64 entries; iverilog will index out
of range and return X for addresses beyond 256 bytes, which is fine for a
test and a useful warning sign in a waveform.

### 12.10 Top level

```verilog
// top.sv : processor + memories
module top (
    input  logic        clk, reset,
    output logic [31:0] write_data, data_adr,
    output logic        mem_write
);
    logic [31:0] pc, instr, read_data;

    riscv_single rv (
        .clk(clk), .reset(reset), .pc(pc), .instr(instr),
        .mem_write(mem_write), .alu_result(data_adr),
        .write_data(write_data), .read_data(read_data)
    );

    imem im (.a(pc), .rd(instr));
    dmem dm (.clk(clk), .we(mem_write), .a(data_adr), .wd(write_data), .rd(read_data));
endmodule
```

The top module exposes `write_data`, `data_adr`, and `mem_write` so a
testbench can watch what the processor stores to memory. Watching stores is
the simplest way to check a program's result without reaching inside the
core.

---

## 13. Testing with a hex program

### 13.1 The test program

This program computes 5 + 7, stores the result to address 64, loads it
back, compares, and then stores a "done" marker. If the branch is broken it
stores a "fail" marker instead.

```
# program.hex : one 32-bit word per line
00500513   // 0x00  addi a0, zero, 5
00700593   // 0x04  addi a1, zero, 7
00B50533   // 0x08  add  a0, a0, a1        a0 = 12
04A02023   // 0x0C  sw   a0, 64(zero)      M[64] = 12
04002283   // 0x10  lw   t0, 64(zero)      t0 = M[64] = 12
00A28463   // 0x14  beq  t0, a0, +8        equal -> skip to 0x1C
04502223   // 0x18  sw   t0, 68(zero)      FAIL marker (should be skipped)
00100393   // 0x1C  addi t2, zero, 1
04702423   // 0x20  sw   t2, 72(zero)      DONE marker: M[72] = 1
0000006F   // 0x24  jal  zero, 0           halt (loop forever)
```

Check one encoding yourself: `sw a0, 64(zero)`. S-type. imm = 64 =
000001000000, imm[11:5] = 0000010, imm[4:0] = 00000. rs2 = a0 = 01010, rs1 =
00000, funct3 = 010, opcode = 0100011. `0000010 01010 00000 010 00000
0100011` = `0000 0100 1010 0000 0010 0000 0010 0011` = 0x04A02023.

### 13.2 The testbench

```verilog
// tb_top.sv
`timescale 1ns/1ps
module tb_top;
    logic        clk = 0, reset;
    logic [31:0] write_data, data_adr;
    logic        mem_write;
    logic        saw_12 = 0;

    top dut (.clk(clk), .reset(reset), .write_data(write_data),
             .data_adr(data_adr), .mem_write(mem_write));

    always #5 clk = ~clk;          // 100 MHz

    initial begin
        $dumpfile("top.vcd");
        $dumpvars(0, tb_top);
        reset = 1; #22; reset = 0;
    end

    // Watch every store. Pass when the DONE marker is written after the
    // value 12 was stored to address 64. Fail if address 68 is ever written.
    always @(negedge clk) begin
        if (mem_write) begin
            $display("t=%0t store: M[%0d] <= %0d", $time, data_adr, write_data);
            if (data_adr == 64 && write_data == 12) saw_12 = 1;
            if (data_adr == 68) begin
                $display("FAIL: branch not taken");
                $finish;
            end
            if (data_adr == 72 && write_data == 1) begin
                if (saw_12) $display("PASS");
                else        $display("FAIL: result not stored");
                $finish;
            end
        end
    end

    initial begin
        #2000;
        $display("FAIL: timeout");
        $finish;
    end
endmodule
```

### 13.3 Running it

```
iverilog -g2012 -o sim tb_top.sv top.sv riscv_single.sv controller.sv \
    main_decoder.sv alu_decoder.sv datapath.sv regfile.sv imm_gen.sv \
    alu.sv imem.sv dmem.sv
vvp sim
gtkwave top.vcd
```

Expected output:

```
t=50000 store: M[64] <= 12
t=90000 store: M[72] <= 1
PASS
```

(Times are in picoseconds because of the `timescale` precision. The
first store is sampled at the falling edge at 50 ns: reset is released at
22 ns, the PC advances at 25, 35 and 45 ns, and the `sw` at 0x0C is on the
bus during the 45 to 55 ns cycle.) If you see `M[68]` written, the branch
logic is wrong. If you see nothing,
check that `program.hex` is in the directory where you ran `vvp` (the
`$readmemh` path is relative to the working directory, not to the source
file).

### 13.4 What to look at in the waveform

Add `pc`, `instr`, `dut.rv.dp.rf.rf[10]` (a0), `dut.rv.c.pc_src`, `zero`,
`alu_result`, `mem_write`. You should see `pc` count 0, 4, 8, ... 0x14, then
jump to 0x1C, then 0x20, then stick at 0x24. a0 should become 5, then 12.
At pc = 0x14, `zero` should be 1 and `pc_src` should be 1 for exactly one
cycle.

---

## 14. Pitfalls

1. **Reset.** Without a reset the PC starts as X and the whole simulation
   is X forever. Always reset the PC. The register file does *not* need a
   reset (real programs initialise what they use, and 32 x 32 flops with
   reset cost area), but in simulation uninitialised registers read X,
   which is why the testbench program never reads a register before writing
   it.

2. **Byte versus word addressing.** The processor produces byte addresses.
   The memories are arrays of words. Always index with `a[31:2]`. If you
   index with `a`, address 4 hits word 4 (byte 16) and everything is
   silently wrong.

3. **Combinational loops.** `pc_next` depends on `pc_src`, which depends on
   `zero`, which depends on the ALU, which depends on the register file,
   which depends on `instr`, which depends on `pc`. That is fine because
   `pc` is a register: the loop is broken by a flop. But if you accidentally
   make `result` depend on itself (for example by writing the result mux
   with a missing case so it holds its old value), you have a latch and a
   loop, and iverilog will either hang or give X. Every `always_comb` must
   assign every output on every path.

4. **`$readmemh` file path and format.** The file must contain hex digits
   only (plus `//` comments and optional `@address` markers). A stray `0x`
   prefix makes it fail silently and your program is all X. Keep the file
   next to where you run the simulator.

5. **The `beq` immediate is B-type, not I-type.** If your branches land at
   twice or half the intended offset, you used the wrong ImmSrc.

6. **Bit 30 for addi.** If `addi t0, t0, -1` subtracts twice (or does
   nothing), your ALU decoder is using instruction bit 30 for I-type
   instructions. Gate it with `op[5]`.

7. **Write-before-read ordering in the register file.** With the code above,
   a read in the same cycle as a write returns the *old* value (the write
   lands at the clock edge). In single-cycle this never matters because an
   instruction never reads the register it writes in the same cycle. In a
   pipeline it matters a lot (04-pipelining.md).

8. **`logic [31:7] instr` in imm_gen.** The port is declared with a
   non-zero lower bound. That is legal and saves 7 wires, but you must
   connect it with `instr[31:7]` at the instance, not `instr`, or the widths
   mismatch (iverilog warns, but only if you ask with `-Wall`).

9. **Forgetting `default` in case statements.** Without a default in
   `main_decoder`, an illegal opcode leaves `controls` undriven for that
   path, which infers a latch in synthesis and reads X in simulation.

---

## 15. Exercises

### Easy

**E1.** Which control signals differ between `lw` and `sw`? List them with
their values.

*Answer:* RegWrite (lw 1, sw 0), ImmSrc (lw 00, sw 01), MemWrite (lw 0,
sw 1), ResultSrc (lw 01, sw don't care). ALUSrc, Branch, ALUOp, Jump are the
same.

**E2.** In the single-cycle design, what is the clock period if you double
the memory delay to 400 ps (everything else as in section 11)? What is the
new maximum frequency?

*Answer:* t_lw = 40 + 400 + 100 + 30 + 120 + 400 + 30 + 60 = 1180 ps. f_max
= 1 / 1180 ps = 0.85 GHz. Doubling memory delay cost 34 percent of the
frequency because memory is on the path twice.

**E3.** Trace the test program of section 13 and write down the value of
`pc_src` for each of the ten instructions.

*Answer:* 0, 0, 0, 0, 0, 1 (beq taken), (0x18 skipped), 0, 0, 1 (jal). So
in execution order: 0 0 0 0 0 1 0 0 1, and then 1 forever as the `jal
zero, 0` keeps jumping to itself.

### Medium

**M1.** Add `lui` to the design. What new ImmSrc value and what datapath
change are needed? Give the main decoder row.

*Answer:* `lui rd, imm` writes `imm << 12` to rd. ImmSrc needs a fifth
value (U-type), so widen ImmSrc to 3 bits: 100 = U with `imm_ext =
{instr[31:12], 12'b0}`. The simplest datapath change: make the ALU add
`src_a` = 0 to the immediate. Since rs1 field for `lui` is part of the
immediate, you cannot rely on it being x0. Instead add a fourth Result mux
input (ResultSrc = 11) that selects `imm_ext` directly. Row: opcode 0110111,
RegWrite 1, ImmSrc 100, ALUSrc x, MemWrite 0, ResultSrc 11, Branch 0, ALUOp
xx, Jump 0.

**M2.** Extend the branch logic to support `bne` in addition to `beq`. Show
the new `pc_src` equation.

*Answer:* funct3 = 000 for beq, 001 for bne. `pc_src = (branch & (zero ^
funct3[0])) | jump`. When funct3[0] = 0 (beq) this is `branch & zero`; when
funct3[0] = 1 (bne) it is `branch & ~zero`. Pass `funct3[0]` into the
controller's pc_src logic. For `blt`/`bge` you additionally need the ALU's
sign/less-than result, so the general form uses a small comparator block
that outputs `take_branch` based on funct3.

**M3.** The `jal` row of the main decoder sets ALUSrc to don't-care. Explain
why, and say what the ALU actually computes during a `jal` in the code
given.

*Answer:* `jal` uses neither the ALU result nor the Zero flag: ResultSrc =
10 selects PCPlus4, and PCSrc is forced by Jump regardless of Zero. So the
ALU's inputs do not matter. In the given code ALUSrc = 0, so the ALU computes
`rf[rs1] + rf[rs2]` for whatever garbage is in bits [19:15] and [24:20] of
the J-type immediate, and ALUOp = 00 forces add. The result is ignored.

**M4.** Write a testbench check that reads the register file directly
(hierarchical reference) and asserts that a0 == 12 after the third
instruction. Why is watching memory stores usually preferred over this?

*Answer:*

```verilog
always @(negedge clk)
    if (dut.rv.dp.pc == 32'h0C)   // the cycle after add has committed
        if (dut.rv.dp.rf.rf[10] !== 32'd12) begin
            $display("FAIL: a0 = %0d", dut.rv.dp.rf.rf[10]);
            $finish;
        end
```

Watching stores is preferred because it uses only the top-level ports, so
the same testbench works unchanged when the internals are restructured
(pipelined, or synthesised to a gate-level netlist where `rf[10]` no longer
exists by that name).

### Hard

**H1.** Add `sltu`/`sltiu` and `sra`/`srai` to the ALU and ALU decoder. The
ALU currently has only 8 control codes and all are used. Propose an
encoding with 4 bits and give the new decoder cases.

*Answer:* Widen `alu_control` to 4 bits. Keep the existing 8 as 0xxx and
add: 1000 = sltu (`{31'b0, a < b}` unsigned), 1001 = sra (`$signed(a) >>>
b[4:0]`). Decoder additions inside the funct3 case: `3'b011: alu_control =
4'b1000;` and change the `3'b101` line to `alu_control = funct7_5 ? 4'b1001 :
4'b0111;`. Note for the shift-right case bit 30
distinguishes srl/sra for *both* R-type and I-type (`srai` has bit 30 set
as part of its encoding, unlike `addi`), so the `op5` gating must not be
applied to shifts. That subtlety is why the ALU decoder needs funct3 before
deciding whether bit 30 is meaningful.

**H2.** Estimate the critical path of `jal` using the section 11 numbers,
and explain why it is *not* the longest path even though it touches both
the PC target adder and the Result mux.

*Answer:* Two parallel paths. Path A (PC update): PC (40) -> IMem (200) ->
ImmGen (say 20, just wires and a mux) -> PC+Imm adder (100) -> PCNext mux
(30) -> PC setup (60) = 450 ps. Path B (register write): PC (40) -> +4
adder (100) -> Result mux (30) -> RegFile setup (60) = 230 ps. Control:
IMem (200) -> main decoder (say 40) -> OR gate (20) -> mux select (30) ->
setup (60) = 390 ps. All shorter than `lw`'s 780 ps because `jal` never
goes through the register file read, the ALU, or the data memory in
series. The longest paths always go through the most *series* elements,
not the most elements in total.

**H3.** Modify `dmem` to support `sb` and `sh` (byte and halfword stores)
using four byte enables. Sketch the Verilog and explain what new control
signal the processor must produce.

*Answer:* The processor must output a 2-bit `size` (from funct3[1:0]) and
the memory must generate byte enables from `size` and `a[1:0]`:

```verilog
logic [3:0] be;
always_comb
    case (size)
        2'b00: be = 4'b0001 << a[1:0];                  // byte
        2'b01: be = a[1] ? 4'b1100 : 4'b0011;           // halfword
        default: be = 4'b1111;                          // word
    endcase
// write data must be replicated so the byte lands in the right lane:
logic [31:0] wd_lane;
always_comb
    case (size)
        2'b00: wd_lane = {4{wd[7:0]}};
        2'b01: wd_lane = {2{wd[15:0]}};
        default: wd_lane = wd;
    endcase
always_ff @(posedge clk)
    if (we) begin
        if (be[0]) ram[a[31:2]][7:0]   <= wd_lane[7:0];
        if (be[1]) ram[a[31:2]][15:8]  <= wd_lane[15:8];
        if (be[2]) ram[a[31:2]][23:16] <= wd_lane[23:16];
        if (be[3]) ram[a[31:2]][31:24] <= wd_lane[31:24];
    end
```

Loads need the mirror image: select the lane by `a[1:0]` and sign- or
zero-extend based on funct3[2].

---

## 16. Where this shows up in a real chip

Nobody ships a single-cycle processor, but every processor team builds one.
It is the **reference model** in hardware form: small enough to be
obviously correct, and structurally identical to the pipelined core that
will ship (same control signals, same ALU, same immediate generator, same
register file). When the pipelined core disagrees with it on some
instruction, the single-cycle one is assumed right. The two-decoder split
of section 10 is exactly how the decode stage of Ibex (lowRISC's RV32IMC
core, used in Google's OpenTitan security chip) and of the Shakti E-class
is organised: one block maps opcode to datapath controls, another maps
funct fields to ALU operation. The memory interface of section 12.9, with
its word address, write data, and write enable, is a simplified version of
the "load-store unit" that on a real chip talks to a cache or a bus
(05-memory-hierarchy.md, 06-soc-and-beyond.md). The `$readmemh` flow of
section 13 is how firmware teams still test bare-metal boot code on an RTL
simulation before silicon exists: compile with GCC, convert the ELF file to
a hex dump with `objcopy`, load it into the simulated memory, and watch the
stores. And the critical-path arithmetic of section 11 is a static timing
analysis (05-physical-design/03-static-timing-analysis.md) done by hand;
the tool does the same sum over millions of paths and reports the worst
one, which for a naive design will be the `lw` path you just computed.
