# Project 09: A 5-stage pipelined RISC-V CPU

**What you will learn**
- How to split the single-cycle CPU from project 08 into five stages that
  work on five different instructions at the same time.
- How pipelining creates hazards (data, load-use, control) and how forwarding,
  stalling and flushing fix them.
- How to build a hazard unit from a truth table and prove it with directed
  tests that target each hazard by name.
- How to verify a redesign by showing it produces exactly the same final
  state as the old design on the same programs.

**Prerequisites**
- Project 08 (a working single-cycle RV32I CPU with a passing program suite).
- ../03-computer-architecture/03-single-cycle-datapath.md and
  ../03-computer-architecture/04-pipelining.md.
- ../02-verilog/04-design-patterns.md (registers with enable and synchronous
  clear) and ../02-verilog/05-testbenches-and-simulation.md.
- Tools: iverilog, vvp, GTKWave or Surfer, the RISC-V GNU toolchain
  (see ../06-tools/01-toolchain-setup-macos.md).

Lesson directory: ../../lessons/09-pipelined-riscv/

---

## 1. Goal

Build `cpu_pipe`, a 5-stage in-order RV32I processor that:

1. Executes every program that project 08's `cpu_single` executes, and ends
   with an identical register file and identical data memory.
2. Runs at a much higher clock frequency after synthesis, because the longest
   combinational path is now one stage, not the whole instruction.
3. Handles all hazards in hardware. Software never has to insert `nop`s.

The deliverable is a directory `lessons/09-pipelined-riscv/` containing the
RTL, a testbench that loads a program hex file, a directory of test programs
with expected final register dumps, and a `make regress` target that runs them
all and prints a pass/fail table.

## 2. Background

Why pipeline at all? In the single-cycle design of project 08 the clock period
must be long enough for the slowest instruction: fetch from instruction memory,
read registers, go through the ALU, read data memory, and write back. That is
five slow things in series. Every instruction pays for the slowest one, even an
`addi` that never touches data memory.

Pipelining is the assembly line idea. Chop the work into five stations. Each
station does one fifth of the work in one clock cycle and passes its results to
the next station through a pipeline register (a bank of flip-flops). Now five
instructions are in flight, one per station, and the clock only has to be long
enough for the slowest single station.

The price: instructions are no longer independent. Instruction 2 might need a
value that instruction 1 has computed but not yet written to the register file.
That is a hazard, and dealing with hazards is the whole project. Read
../03-computer-architecture/04-pipelining.md for the theory before you write
any Verilog; this document is about turning that theory into a working chip.

The five stages:

| Stage | Name | What it does |
|---|---|---|
| IF | Instruction Fetch | Read `imem[pc]`, compute `pc + 4` |
| ID | Instruction Decode | Decode opcode, read `rs1` and `rs2` from the register file, extend immediate |
| EX | Execute | ALU operation, branch comparison, branch target address |
| MEM | Memory | Load or store to data memory |
| WB | Write Back | Write ALU result or loaded data into `rd` |

## 3. Specification

### 3.1 Ports

The top-level ports are identical to project 08 so the same testbench harness
works.

```verilog
module cpu_pipe #(
    parameter IMEM_WORDS = 1024,
    parameter DMEM_WORDS = 1024
)(
    input  wire        clk,
    input  wire        rst_n,      // active-low synchronous reset
    // Debug/observation ports (used by the testbench only)
    output wire [31:0] dbg_pc_if,  // PC of the instruction in IF
    output wire        dbg_wb_valid, // 1 when an instruction retires this cycle
    output wire [31:0] dbg_wb_pc,  // PC of the retiring instruction
    output wire [4:0]  dbg_wb_rd,
    output wire [31:0] dbg_wb_data
);
```

Instruction and data memory are inside the module, loaded by the testbench
with `$readmemh` through hierarchical references, exactly as in project 08.

### 3.2 Instruction set

RV32I base integer, the same subset as project 08:

- ALU register: `add sub sll slt sltu xor srl sra or and`
- ALU immediate: `addi slti sltiu xori ori andi slli srli srai`
- `lui auipc`
- Loads: `lw lh lhu lb lbu`. Stores: `sw sh sb`
- Branches: `beq bne blt bge bltu bgeu`
- Jumps: `jal jalr`
- `ecall` is treated as a halt signal to the testbench (sets a `halted` flag).

Everything else raises `illegal_instr` on a debug output and is executed as a
`nop`.

### 3.3 Pipeline register contents

This table is the heart of the design. Write it down before writing code, and
keep it next to you while debugging. Names follow the convention
`<stage>_<signal>` for values living in that stage.

| Register | Field | Width | Meaning |
|---|---|---|---|
| IF/ID | `id_pc` | 32 | PC of this instruction |
| IF/ID | `id_pc4` | 32 | `pc + 4` |
| IF/ID | `id_instr` | 32 | raw instruction word |
| IF/ID | `id_valid` | 1 | 0 when this slot is a bubble |
| ID/EX | `ex_pc`, `ex_pc4` | 32 each | carried forward for `auipc`, `jal`, branches |
| ID/EX | `ex_rs1_data`, `ex_rs2_data` | 32 each | register file read values |
| ID/EX | `ex_imm` | 32 | sign-extended immediate |
| ID/EX | `ex_rs1`, `ex_rs2`, `ex_rd` | 5 each | register numbers (needed by the forwarding unit) |
| ID/EX | `ex_alu_op` | 4 | ALU operation |
| ID/EX | `ex_alu_src_a` | 1 | 0 = rs1, 1 = pc |
| ID/EX | `ex_alu_src_b` | 1 | 0 = rs2, 1 = imm |
| ID/EX | `ex_branch`, `ex_jump`, `ex_jalr` | 1 each | control flow type |
| ID/EX | `ex_funct3` | 3 | branch condition and load/store size |
| ID/EX | `ex_mem_read`, `ex_mem_write` | 1 each | memory control |
| ID/EX | `ex_reg_write` | 1 | this instruction writes `rd` |
| ID/EX | `ex_wb_sel` | 2 | 0 = ALU, 1 = memory, 2 = pc4 |
| ID/EX | `ex_valid` | 1 | 0 when bubble |
| EX/MEM | `mem_alu_result` | 32 | address for loads/stores, or result |
| EX/MEM | `mem_store_data` | 32 | value of rs2 (after forwarding) |
| EX/MEM | `mem_rd`, `mem_reg_write`, `mem_wb_sel` | | as above |
| EX/MEM | `mem_mem_read`, `mem_mem_write`, `mem_funct3` | | as above |
| EX/MEM | `mem_pc4` | 32 | for `jal`/`jalr` link |
| EX/MEM | `mem_valid` | 1 | |
| MEM/WB | `wb_alu_result`, `wb_load_data`, `wb_pc4` | 32 each | |
| MEM/WB | `wb_rd`, `wb_reg_write`, `wb_wb_sel` | | |
| MEM/WB | `wb_valid` | 1 | |

Rule: a signal is only allowed to be used in a stage if it lives in that
stage's input pipeline register (or is computed combinationally in that stage).
If the EX stage needs the PC, the PC must be carried through IF/ID and ID/EX.
Reaching "backwards" for `id_pc` from EX is the number one bug.

### 3.4 Block diagram

```
        +------+   +------+   +------+   +------+   +------+
  pc -->|  IF  |-->|  ID  |-->|  EX  |-->| MEM  |-->|  WB  |--> regfile write
        +------+   +------+   +------+   +------+   +------+
           ^          |  ^       |  ^        |          |
           |          |  |       |  |        |          |
           |      hazard |    fwd|  |     fwd|          |
           |       unit  |    mux|  +--------+ (EX/MEM -> EX)
           |          |  |       |                      |
           |     stall/flush     +----------------------+ (MEM/WB -> EX)
           +-------------------- branch taken (from EX): new pc, flush IF/ID and ID/EX
```

### 3.5 Timing diagram, no hazards

Each row is an instruction, each column a clock cycle.

```
cycle:      1    2    3    4    5    6    7    8
addi x1     IF   ID   EX   MEM  WB
addi x2          IF   ID   EX   MEM  WB
addi x3               IF   ID   EX   MEM  WB
addi x4                    IF   ID   EX   MEM  WB
```

Four instructions finish by cycle 8. The single-cycle CPU would have needed
four cycles but each of those cycles is roughly five times longer.

## 4. Hazards and their fixes

### 4.1 Data hazard: read-after-write (RAW)

```
cycle:      1    2    3    4    5    6
add x5,x1,x2   IF   ID   EX   MEM  WB
sub x6,x5,x3        IF   ID   EX   MEM  WB
                         ^
                         reads x5 here, but x5 is written in cycle 5
```

`sub` reads `x5` in cycle 3. The value is only written at the end of cycle 5.
Without help, `sub` uses the stale `x5`.

Fix: forwarding. The correct value of `x5` already exists at the output of the
ALU at the end of cycle 3, and it sits in `mem_alu_result` during cycle 4.
Route it straight to the ALU input in EX instead of waiting for the register
file.

```
add x5      IF   ID   EX   MEM  WB
                      |    |
                      |    +---- mem_alu_result forwarded to EX of sub
                      +--------- (not possible yet: not in a register)
sub x6           IF   ID   EX   MEM  WB
```

Two forwarding sources into each ALU operand:

- From EX/MEM (the instruction one ahead): `mem_alu_result`.
- From MEM/WB (the instruction two ahead): the WB write data.

The forwarding unit is a truth table over five things: does the instruction in
EX/MEM write a register, is its `rd` non-zero, does it equal `ex_rs1`; and the
same for MEM/WB. The EX/MEM source has priority because it is the more recent
write.

| `mem_reg_write & mem_rd!=0 & mem_rd==ex_rs1` | `wb_reg_write & wb_rd!=0 & wb_rd==ex_rs1` | `fwd_a` |
|---|---|---|
| 1 | x | `2'b10` (from EX/MEM) |
| 0 | 1 | `2'b01` (from MEM/WB) |
| 0 | 0 | `2'b00` (from register file) |

The same table with `ex_rs2` gives `fwd_b`.

```verilog
// forwarding_unit.v
module forwarding_unit (
    input  wire [4:0] ex_rs1,
    input  wire [4:0] ex_rs2,
    input  wire [4:0] mem_rd,
    input  wire       mem_reg_write,
    input  wire [4:0] wb_rd,
    input  wire       wb_reg_write,
    output reg  [1:0] fwd_a,
    output reg  [1:0] fwd_b
);
    always @(*) begin
        fwd_a = 2'b00;
        fwd_b = 2'b00;
        if (mem_reg_write && mem_rd != 5'd0 && mem_rd == ex_rs1)
            fwd_a = 2'b10;
        else if (wb_reg_write && wb_rd != 5'd0 && wb_rd == ex_rs1)
            fwd_a = 2'b01;
        if (mem_reg_write && mem_rd != 5'd0 && mem_rd == ex_rs2)
            fwd_b = 2'b10;
        else if (wb_reg_write && wb_rd != 5'd0 && wb_rd == ex_rs2)
            fwd_b = 2'b01;
    end
endmodule
```

Note the `rd != 0` check. `x0` is hardwired to zero; an instruction with
`rd = x0` must never forward, otherwise `add x0,x1,x2` followed by `add x3,x0,x0`
would give a non-zero `x3`.

Note also: the store data (`rs2` of a `sw`) must go through the same
forwarding mux. `add x5,...` followed by `sw x5,0(x6)` is a RAW hazard on the
store data path, and it is the one most people forget.

### 4.2 Load-use hazard

```
cycle:      1    2    3    4    5    6
lw  x5,0(x1)   IF   ID   EX   MEM  WB
add x6,x5,x2        IF   ID   EX   MEM  WB
                              ^
                              needs x5 in cycle 4, but the load data
                              only leaves memory at the end of cycle 4
```

Forwarding cannot fix this: the value does not exist yet when it is needed.
The only fix is to stall `add` by one cycle, then forward from MEM/WB.

```
lw  x5         IF   ID   EX   MEM  WB
add x6              IF   ID   ID*  EX   MEM  WB      (* = stalled, repeated)
next                     IF   IF*  ID   EX   MEM  WB
                              ^ bubble inserted into EX
```

Hazard unit detection: the instruction in EX is a load (`ex_mem_read`) and its
`ex_rd` equals `id_rs1` or `id_rs2` of the instruction in ID.

Stall action, all in the same cycle:

1. Freeze the PC (`pc_en = 0`).
2. Freeze the IF/ID register (`ifid_en = 0`).
3. Clear the ID/EX register's control signals (`idex_flush = 1`) so a bubble
   enters EX.

### 4.3 Control hazard

Branches are resolved in EX. By the time we know a branch is taken, two more
instructions (the ones in IF and ID) have already been fetched from the
fall-through path.

```
cycle:      1    2    3    4    5    6
beq ...        IF   ID   EX   MEM  WB
next1               IF   ID   --   (flushed)
next2                    IF   --   (flushed)
target                        IF   ID   EX ...
```

Fix: when `ex_branch_taken` is 1, load the PC with the target and flush IF/ID
and ID/EX (turn them into bubbles) in the same cycle. Cost: two wasted cycles
per taken branch. Not-taken branches cost nothing because we predict
not-taken by default (we just keep fetching `pc + 4`).

Both `jal` and `jalr` are treated as always-taken branches resolved in EX.
`jalr` is the one to watch: its target is `rs1 + imm`, and `rs1` must come
through the forwarding mux. A `lw x1` followed by `jalr x1` is a load-use
hazard on the jump target, so the hazard unit must stall it too. That is why
the hazard unit looks at `id_rs1` for `jalr` even though it does not go through
the ALU in the usual way.

### 4.4 Hazard unit truth table

Inputs: `ex_mem_read`, `ex_rd`, `id_rs1`, `id_rs2`, `id_uses_rs1`,
`id_uses_rs2`, `ex_branch_taken`.

| Condition | `pc_en` | `ifid_en` | `ifid_flush` | `idex_flush` |
|---|---|---|---|---|
| `ex_branch_taken` | 1 | 1 | 1 | 1 |
| load-use: `ex_mem_read && ex_rd!=0 && (ex_rd==id_rs1 && id_uses_rs1 \|\| ex_rd==id_rs2 && id_uses_rs2)` | 0 | 0 | 0 | 1 |
| otherwise | 1 | 1 | 0 | 0 |

Branch taken has priority: if the load in EX is on the wrong path of a branch
that is also in EX, that cannot happen (only one instruction is in EX), but if
a load-use stall and a taken branch coincide in different stages the branch
must win because the stalled instruction is being discarded anyway.

```verilog
// hazard_unit.v
module hazard_unit (
    input  wire       ex_mem_read,
    input  wire [4:0] ex_rd,
    input  wire [4:0] id_rs1,
    input  wire [4:0] id_rs2,
    input  wire       id_uses_rs1,
    input  wire       id_uses_rs2,
    input  wire       ex_branch_taken,
    output reg        pc_en,
    output reg        ifid_en,
    output reg        ifid_flush,
    output reg        idex_flush
);
    wire load_use = ex_mem_read && (ex_rd != 5'd0) &&
                    ((id_uses_rs1 && ex_rd == id_rs1) ||
                     (id_uses_rs2 && ex_rd == id_rs2));
    always @(*) begin
        pc_en      = 1'b1;
        ifid_en    = 1'b1;
        ifid_flush = 1'b0;
        idex_flush = 1'b0;
        if (ex_branch_taken) begin
            ifid_flush = 1'b1;
            idex_flush = 1'b1;
        end else if (load_use) begin
            pc_en      = 1'b0;
            ifid_en    = 1'b0;
            idex_flush = 1'b1;
        end
    end
endmodule
```

`id_uses_rs1` is 0 for `lui`, `auipc`, `jal`. `id_uses_rs2` is 1 only for
R-type, branches and stores. Without these two signals you will stall on
immediates that happen to match a register number, which is harmless but slow
and confusing in waveforms.

### 4.5 Register file write-before-read

The register file is read in ID and written in WB. When the instruction three
ahead is in WB and writes `x7` while the instruction in ID reads `x7`, the
forwarding unit does not cover it (it only forwards into EX). Two options:

1. Make the register file forward internally: if `wb_reg_write` and
   `wb_rd == rs1` then output `wb_data` instead of the stored value.
2. Write on the falling clock edge so the write completes before the read.

Use option 1. Option 2 works in simulation but halves the available time for
the write and is disliked by synthesis and timing tools.

```verilog
// Inside regfile.v
assign rs1_data = (we && rd != 5'd0 && rd == rs1) ? wd :
                  (rs1 == 5'd0) ? 32'd0 : mem[rs1];
```

## 5. Step-by-step build plan

Do not write all five stages at once. Each step ends with the regression
passing (or a known, expected subset passing).

1. **Copy project 08.** Rename the module to `cpu_pipe`. Run the regression;
   everything passes. Commit.
2. **Insert the IF/ID register.** PC and instruction now arrive one cycle late.
   The CPU is a 2-stage pipeline with no hazards possible yet except control:
   a taken branch must flush IF/ID. Add `ifid_flush`. Regression passes.
   Commit.
3. **Insert ID/EX.** Move the register file read and immediate generation into
   ID; everything else stays in EX. Now RAW hazards exist. Add the forwarding
   unit from MEM (there is no EX/MEM yet, so "MEM" is the same cycle as EX;
   forward from the output of the previous cycle's ALU result register). Some
   tests fail until forwarding is correct. Commit.
4. **Insert EX/MEM and MEM/WB.** Full five stages. Extend the forwarding unit
   to two sources. Add register file internal forwarding. Add the hazard unit
   with load-use stall. Regression passes. Commit.
5. **Add the retire debug port** (`dbg_wb_valid`, `dbg_wb_pc`, `dbg_wb_rd`,
   `dbg_wb_data`) so the testbench can print an instruction trace in the same
   format as project 08. Diff the traces. They should be identical except for
   the cycle numbers.
6. **Write the directed hazard tests** (section 6.2). Fix what they find.
7. **Synthesize with Yosys** (`make syn`) and compare cell count and the
   longest path estimate against project 08. Record both numbers in the
   README.

Directory layout:

```
lessons/09-pipelined-riscv/
  rtl/
    cpu_pipe.v          top: stages, pipeline registers, memories
    regfile.v
    alu.v               reused from 08
    imm_gen.v           reused from 08
    control.v           reused from 08, outputs registered into ID/EX
    forwarding_unit.v
    hazard_unit.v
  tb/
    cpu_pipe_tb.v       loads prog.hex, runs until ecall, dumps regs
  tests/
    asm/*.S             test programs
    expected/*.txt      expected final register file, one hex per line
    link.ld, crt0.S
  sim/                  build outputs, git-ignored
  Makefile
  README.md
```

## 6. Verification plan

### 6.1 Equivalence with project 08

The strongest argument that the pipeline is correct is that it agrees with the
non-pipelined CPU on real programs. Reuse every program from project 08's
`tests/asm/` unchanged. For each program, the testbench:

1. Loads `prog.hex` into `imem` (and `dmem` if the program has data).
2. Runs until `halted` (an `ecall` retires) or a 100,000 cycle timeout.
3. Dumps `x1` to `x31` as 31 lines of 8 hex digits to `sim/<test>.regs`.
4. The Makefile diffs against `tests/expected/<test>.txt`.

Program list (carried over from 08): `add_sub`, `logic_ops`, `shifts`,
`slt_family`, `lui_auipc`, `loads_stores`, `byte_halfword`, `branches`,
`jal_jalr`, `fibonacci`, `bubble_sort`, `memcpy`, `factorial_recursive`.

The expected files were generated from project 08. If a test fails on the
pipeline but passes on 08, the pipeline is wrong. If both fail, your expected
file was wrong; regenerate with Spike or by hand.

### 6.2 Directed hazard tests

Each test targets one hazard by name. Keep them short (under 30 instructions)
so the waveform is readable when they fail.

| Test | Program sketch | Checks |
|---|---|---|
| `raw_dist1` | `addi x1,x0,5; add x2,x1,x1` | EX/MEM forwarding: `x2 == 10` |
| `raw_dist2` | `addi x1,x0,5; nop; add x2,x1,x1` | MEM/WB forwarding: `x2 == 10` |
| `raw_dist3` | `addi x1,x0,5; nop; nop; add x2,x1,x1` | regfile internal forwarding: `x2 == 10` |
| `raw_both_operands` | `addi x1,x0,3; addi x2,x0,4; add x3,x1,x2` | `fwd_a` from MEM/WB and `fwd_b` from EX/MEM at the same time: `x3 == 7` |
| `raw_x0` | `add x0,x1,x2; add x3,x0,x0` | `x3 == 0` (no forwarding of x0) |
| `store_data_fwd` | `addi x1,x0,42; sw x1,0(x5); lw x2,0(x5)` | store data forwarded: `x2 == 42` |
| `load_use` | `lw x1,0(x5); add x2,x1,x1` | one-cycle stall inserted, `x2` correct |
| `load_use_rs2` | `lw x1,0(x5); add x2,x3,x1` | stall detected on `rs2` too |
| `load_store_back_to_back` | `lw x1,0(x5); sw x1,4(x5)` | stall then forward into store data |
| `branch_taken` | `beq x0,x0,skip; addi x1,x0,1; addi x2,x0,2; skip: addi x3,x0,3` | `x1==0, x2==0, x3==3`: both shadow instructions flushed |
| `branch_not_taken` | `bne x0,x0,skip; addi x1,x0,1; skip: ...` | `x1==1`: no flush |
| `branch_fwd_operand` | `addi x1,x0,7; beq x1,x2,...` with `x2=7` | branch compares forwarded value |
| `jalr_after_load` | `la x1,target; sw x1,0(x5); lw x2,0(x5); jalr x0,0(x2)` | stall + forward on jump target |
| `jal_link` | `jal x1,f; ...` | `x1 == pc_of_jal + 4` through the pipeline |
| `loop_10` | count to 10 with a backward `bne` | many taken branches in a row |

The testbench counts retired instructions and total cycles. The README reports
CPI (cycles per instruction) for each program. For `add_sub` it should be
close to 1.0 plus pipeline fill; for `loop_10` it will be higher because of
branch flushes.

### 6.3 Trace comparison

Add a `+trace` plusarg. When set, the testbench prints one line per retired
instruction:

```
pc=00000010 rd=x05 data=0000000a
```

Run both CPUs on the same program with `+trace`, redirect to files, and `diff`.
The single-cycle CPU retires one instruction per cycle so the sequences must
be identical line for line. This is your best debugging tool: the first
differing line points directly at the broken instruction.

### 6.4 Makefile targets

```makefile
# Excerpt. See ../06-tools/02-tool-reference.md for the full template.
TESTS = $(basename $(notdir $(wildcard tests/asm/*.S)))

regress: $(addprefix sim/,$(addsuffix .pass,$(TESTS)))
	@echo "All $(words $(TESTS)) tests passed"

sim/%.pass: sim/%.regs tests/expected/%.txt
	@diff -q $^ > /dev/null && touch $@ && echo "PASS $*" || (echo "FAIL $*"; exit 1)

sim/%.regs: sim/%.hex sim/cpu_pipe.vvp
	vvp sim/cpu_pipe.vvp +hex=$< +regs=$@ +timeout=100000
```

## 7. Acceptance criteria

- [ ] All 13 project-08 programs pass with byte-identical register dumps.
- [ ] All 15 directed hazard tests pass.
- [ ] `+trace` output matches project 08 on every program.
- [ ] `verilator --lint-only -Wall` reports zero warnings on `rtl/`.
- [ ] `yosys` synthesizes the design with no latches (grep the log for
  `$dlatch`; there must be none).
- [ ] Reported CPI for `add_sub` is below 1.2.
- [ ] A waveform screenshot in the README shows a load-use stall: PC frozen for
  one cycle and a bubble (`ex_valid = 0`) in EX.
- [ ] A waveform screenshot shows a taken branch with two flushed slots.
- [ ] README lists Yosys cell count and estimated critical path for both
  `cpu_single` and `cpu_pipe`.

## 8. Stretch goals

1. **Resolve branches in ID.** Add a comparator in ID so a taken branch only
   flushes one instruction. This introduces a new hazard: the comparator needs
   forwarded operands from EX/MEM, and a load followed by a dependent branch
   now needs a two-cycle stall. Extend the hazard unit table.
2. **Static branch prediction: backward taken, forward not taken.** Loops
   become nearly free. Measure CPI on `loop_10` before and after.
3. **A 2-bit branch history table** with 16 entries indexed by `pc[5:2]`.
4. **Add the `M` extension** (`mul`, `mulh`, `div`, `rem`) with a multi-cycle
   unit that stalls the pipeline while busy.
5. **CSR support** for `mcycle` and `minstret` so software can measure CPI.
6. **Run it on an FPGA** with a UART from project 06 memory-mapped at
   `0x1000_0000`, and print "hello" from C code compiled with `riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32`.

## 9. Common mistakes

1. **Using a signal from the wrong stage.** `ex_alu_result` used in ID, or
   `id_pc` used in EX. Every cross-stage use must go through a pipeline
   register. Name signals by stage and lint by eye.
2. **Forgetting the `rd != 0` check** in forwarding. Symptom: `raw_x0` fails.
3. **Not forwarding into the store data path.** Symptom: `store_data_fwd`
   fails, `bubble_sort` corrupts memory.
4. **Flushing control but not `valid`.** If you only clear `reg_write` and
   `mem_write` but leave `valid` set, the retire counter and the trace are
   wrong and CPI looks too good.
5. **Stalling by gating the clock.** Never `assign clk_gated = clk & en`. Use
   an enable input on the register. See ../02-verilog/06-lint-and-pitfalls.md.
6. **Reading the register file after the write in the same `always` block.**
   Blocking versus non-blocking confusion: the register file array must be
   written with `<=` and read combinationally.
7. **Branch flush and load-use stall in the same cycle** with the wrong
   priority. The branch must win. Test `jalr_after_load` inside a loop to
   expose this.
8. **Off-by-one in `pc4` for `jal`.** The link value must be the PC of the
   `jal` itself plus 4, which by the time you are in EX is `ex_pc4`, not the
   current fetch PC.
9. **Resetting only the PC.** Every pipeline register's `valid` bit must reset
   to 0, otherwise garbage retires in the first four cycles.
10. **Timeouts that are too short** for `bubble_sort` on the pipeline (it takes
    more cycles than on 08 because of stalls and flushes).

## 10. What to write in the README for the portfolio

Recruiters and reviewers spend under two minutes on a repository. Put these
in order:

1. One paragraph: "A 5-stage in-order RV32I pipeline with full forwarding,
   load-use interlock and branch flush. Verified against a single-cycle
   reference on 13 programs and 15 directed hazard tests. Synthesizes to N
   cells in Yosys with an estimated critical path of X ns (SKY130)."
2. The block diagram (ASCII or an image).
3. The pipeline register table from section 3.3.
4. The hazard unit truth table.
5. A table of programs with cycles, instructions and CPI.
6. Two waveform screenshots: a load-use stall and a taken branch flush, with
   the interesting signals annotated.
7. "How to run": `make regress`, `make wave TEST=load_use`.
8. What you would do next (the stretch goals you did not finish). Honesty
   about scope is valued more than pretending everything is done.
9. Yosys statistics for `cpu_single` versus `cpu_pipe` side by side.

## 11. Exercises

**Easy**
1. Write a program where forwarding from MEM/WB is needed but forwarding from
   EX/MEM is not. Run it with the EX/MEM forwarding path disabled (temporarily
   force `fwd_a` never to be `2'b10`) and confirm it still passes.
2. Count how many cycles `branch_taken` takes. Explain every cycle.

**Medium**
3. Remove `id_uses_rs2` from the hazard unit (treat it as always 1). Which
   test still passes but takes more cycles? Why?
4. Draw the pipeline diagram for `lw x1,0(x2); beq x1,x3,L` with branches
   resolved in EX. How many stall cycles? Now redo it with branches resolved
   in ID.

**Hard**
5. Implement stretch goal 1 (branches in ID) and update the hazard truth table.
   Show the new CPI for `loop_10`.
6. Make the data memory take two cycles (a registered read) and extend the
   pipeline to six stages (MEM1, MEM2). Update the forwarding unit and the
   load-use stall to two cycles.

## 12. Where this shows up in a real chip

Every commercial CPU is pipelined, and the in-order 5-stage design here is not
a toy: it is the structure of the ARM Cortex-M3, the SiFive E31, the lowRISC
Ibex (which is 2 or 3 stages but uses the same hazard ideas) and the
IIT Madras Shakti E-class. When you read the Ibex source you will find a
`forwarding` mux and a `stall_ld_hz` signal that map one-for-one onto this
project. Larger cores (Cortex-A, Apple M-series, the BOOM RISC-V core) go
out-of-order with 10 to 20 stages and hundreds of instructions in flight, but
the verification technique is unchanged: run the same programs on a simple
reference model and compare the retired instruction trace line by line. In
industry that reference is Spike or an ISS (instruction set simulator), and
the comparison is done by a checker in the UVM testbench on every simulation,
which is exactly what you set up in project 10.
