# Project 08: A single-cycle RISC-V CPU

**What you will learn**
- How the pieces from the last seven projects (ALU, mux, register file, memory, FSM) become a processor
- The RV32I instruction set, all 37 user-level instructions, and how they are encoded
- How a datapath and a control unit divide the work, and how to derive the control table
- How to compile real programs with the RISC-V GCC toolchain and load them into your simulation
- How to make test programs check themselves so that a regression can run unattended

**Prerequisites**
- The RISC-V ISA (Instruction Set Architecture): [../03-computer-architecture/02-risc-v-isa.md](../03-computer-architecture/02-risc-v-isa.md)
- The single-cycle datapath, read it twice: [../03-computer-architecture/03-single-cycle-datapath.md](../03-computer-architecture/03-single-cycle-datapath.md)
- Project 05 (register file and memory), Project 02 (ALU and muxes)
- The RISC-V GCC toolchain installed: [../06-tools/01-toolchain-setup-macos.md](../06-tools/01-toolchain-setup-macos.md)
- Working directory for this lesson: `../../lessons/08-riscv-single/`

## 1. Goal

Build `riscv_core`, a 32-bit processor that executes the full RV32I base integer
instruction set, one instruction per clock cycle. Connect it to an instruction memory and
a data memory in a testbench, compile small assembly and C programs with GCC, load them
with `$readmemh`, and run a regression of self-checking programs that prints PASS or FAIL
for each. At the end you will have written a computer.

## 2. Background

A processor is a machine that reads an instruction from memory, does what it says, and
moves on to the next one. "What it says" is always one of a small number of things: do
arithmetic on two registers, load from memory into a register, store a register to memory,
or change which instruction comes next. RV32I has 37 such instructions (plus a few system
ones we treat as no-ops), and each is 32 bits long with the fields in fixed places, which
is what makes the decoder simple enough to build in a lesson.

"Single-cycle" means every instruction takes exactly one clock cycle: the program counter
(PC) updates once per cycle, and in that cycle the instruction is fetched, decoded,
executed, memory is accessed, and the result is written back. It is the slowest sensible
design (the clock must be long enough for the longest instruction, a load) but the easiest
to understand and to get right, and it is the direct ancestor of the pipelined CPU in
Project 09. Every part of it is a block you have already built.

Read these before starting:
- What a computer is, the fetch-execute idea: [../03-computer-architecture/01-what-is-a-computer.md](../03-computer-architecture/01-what-is-a-computer.md)
- The instruction encodings and register conventions: [../03-computer-architecture/02-risc-v-isa.md](../03-computer-architecture/02-risc-v-isa.md)
- The datapath and control derivation: [../03-computer-architecture/03-single-cycle-datapath.md](../03-computer-architecture/03-single-cycle-datapath.md)
- Memory modelling and `$readmemh`: [../02-verilog/04-design-patterns.md](../02-verilog/04-design-patterns.md)

## 3. Specification

### 3.1 Instructions to support

| Group     | Instructions                                              | Count |
|-----------|-----------------------------------------------------------|-------|
| R-type    | ADD SUB SLL SLT SLTU XOR SRL SRA OR AND                   | 10    |
| I-type ALU| ADDI SLTI SLTIU XORI ORI ANDI SLLI SRLI SRAI              | 9     |
| Loads     | LB LH LW LBU LHU                                          | 5     |
| Stores    | SB SH SW                                                  | 3     |
| Branches  | BEQ BNE BLT BGE BLTU BGEU                                 | 6     |
| Jumps     | JAL JALR                                                  | 2     |
| Upper imm | LUI AUIPC                                                 | 2     |
| System    | FENCE ECALL EBREAK, and CSR instructions: treat as NOP    | (3+)  |

Treating the system instructions as NOP (no operation: the PC advances and nothing else
changes) is acceptable for this project. A real core traps on ECALL; that is Project 09
territory or later.

### 3.2 Interface

| Port         | Dir | Width | Meaning                                                   |
|--------------|-----|-------|-----------------------------------------------------------|
| `clk`        | in  | 1     | Clock                                                     |
| `rst_n`      | in  | 1     | Active-low reset; PC becomes 0                            |
| `imem_addr`  | out | 32    | Address of the instruction to fetch (the PC)              |
| `imem_rdata` | in  | 32    | The instruction at that address, combinational (same cycle)|
| `dmem_addr`  | out | 32    | Byte address for loads and stores                         |
| `dmem_wdata` | out | 32    | Store data, already replicated into the right byte lanes  |
| `dmem_we`    | out | 4     | Byte write enables, one per lane, all zero when not storing|
| `dmem_rdata` | in  | 32    | Word at `dmem_addr` with the low two bits ignored, combinational |

The memories live outside the core (in the testbench for now, in an SoC wrapper later)
and must return read data in the same cycle. This is a Harvard arrangement: separate
instruction and data memories, so the CPU cannot execute from data memory.

### 3.3 The datapath

```
                 +------------------------------------------------------------------+
                 |                                                                  |
        +-----+  |   +--------+    +--------------+                                 |
 pc_next|     |  +-->|  imem  |    |   regfile    |   +-------+                     |
 ------>| PC  |----->|        |--+>| rs1  -> rd1  |-->|  A    |                     |
        +-----+  pc  +--------+  | | rs2  -> rd2  |-+ |  ALU  |-- alu_y ---+------->| dmem_addr
           ^                     | | rd <- wb     | | |  B    |            |        |
           |                     | +--------------+ | +-------+            |  +-----+------+
           |                     |                  |     ^                |  |    dmem    |
     +-----+-----+               |  +----------+    |     |  alu_b mux     |  | rdata      |
     | pc_plus4  |<-- pc + 4     +->| imm_gen  |-imm|-----+--- imm/rd2     |  +------------+
     | pc + imm  |<---------------  +----------+    |                      |        |
     | rs1 + imm |<-- alu_y (jalr)                  +---> dmem_wdata       |     load_data
     +-----------+                                                         |        |
       pc_sel = jump | (branch & taken)         +-----------+        +-----v--------v----+
                                                | control   |        |  wb mux           |
     instr[6:0]  opcode --------------------->  | unit      |        |  alu_y / load /   |
     instr[14:12] funct3 -------------------->  |           |        |  pc_plus4         |
     instr[30]   funct7[5] ------------------>  +-----------+        +----------+--------+
                                                   |||||||                     |
                                     control signals to every mux         wb_data -> regfile
```

Ten blocks. Data flows left to right within one cycle; the only state is the PC, the
register file, and the memories. The control unit looks at three fields of the instruction
and sets every mux.

### 3.4 Instruction formats and immediates

All six formats keep `opcode` in bits 6:0, `rd` in 11:7, `funct3` in 14:12, `rs1` in
19:15, `rs2` in 24:20 whenever those fields exist. Only the immediate moves around, and it
moves around precisely so that the sign bit is always `instr[31]` and the fields that do
exist stay in place. That is the whole reason the decoder is cheap.

| Format | Used by            | Immediate bits, from the instruction                                        | Value            |
|--------|--------------------|-----------------------------------------------------------------------------|------------------|
| R      | ALU reg-reg        | none                                                                        |                  |
| I      | ALU imm, loads, JALR | `imm[11:0] = instr[31:20]`                                                | sign-extended    |
| S      | stores             | `imm[11:5] = instr[31:25]`, `imm[4:0] = instr[11:7]`                        | sign-extended    |
| B      | branches           | `imm[12] = instr[31]`, `imm[11] = instr[7]`, `imm[10:5] = instr[30:25]`, `imm[4:1] = instr[11:8]`, `imm[0] = 0` | sign-extended, even |
| U      | LUI, AUIPC         | `imm[31:12] = instr[31:12]`, low 12 bits zero                               | not extended     |
| J      | JAL                | `imm[20] = instr[31]`, `imm[19:12] = instr[19:12]`, `imm[11] = instr[20]`, `imm[10:1] = instr[30:21]`, `imm[0] = 0` | sign-extended, even |

Worked example. `beq x5, x6, -8` (branch back two instructions). The offset is -8 =
`1_1111_1111_1000` in 13 bits. `imm[12] = 1`, `imm[11] = 1`, `imm[10:5] = 111111`,
`imm[4:1] = 1100`, `imm[0] = 0`. Place them: `instr[31] = 1`, `instr[7] = 1`,
`instr[30:25] = 111111`, `instr[11:8] = 1100`. With rs1 = 5, rs2 = 6, funct3 = 000, opcode
= 1100011: `1 111111 00110 00101 000 1100 1 1100011` = `0xFE628CE3`. Check it with
`riscv64-unknown-elf-objdump -d` on a program that contains it.

```verilog
// imm_gen.v : extracts and sign-extends the immediate for each format.
module imm_gen (
    input  wire [31:0] instr,
    input  wire [2:0]  imm_src,
    output reg  [31:0] imm
);
    localparam [2:0] IMM_I = 3'd0, IMM_S = 3'd1, IMM_B = 3'd2, IMM_U = 3'd3, IMM_J = 3'd4;
    always @* begin
        case (imm_src)
            IMM_I:   imm = {{20{instr[31]}}, instr[31:20]};
            IMM_S:   imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};
            IMM_B:   imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
            IMM_U:   imm = {instr[31:12], 12'b0};
            IMM_J:   imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
            default: imm = 32'b0;
        endcase
    end
endmodule
```

### 3.5 The control table

| opcode (bits 6:0) | Name    | reg_write | imm_src | alu_a=pc | alu_b=imm | mem_write | result_src | branch | jump | alu_op        |
|-------------------|---------|-----------|---------|----------|-----------|-----------|------------|--------|------|---------------|
| 0110011           | R-type  | 1         | -       | 0        | 0         | 0         | ALU        | 0      | 0    | from funct3/7 |
| 0010011           | I-ALU   | 1         | I       | 0        | 1         | 0         | ALU        | 0      | 0    | from funct3/7 |
| 0000011           | load    | 1         | I       | 0        | 1         | 0         | MEM        | 0      | 0    | ADD           |
| 0100011           | store   | 0         | S       | 0        | 1         | 1         | -          | 0      | 0    | ADD           |
| 1100011           | branch  | 0         | B       | 0        | 0         | 0         | -          | 1      | 0    | -             |
| 1101111           | JAL     | 1         | J       | -        | -         | 0         | PC+4       | 0      | 1    | -             |
| 1100111           | JALR    | 1         | I       | 0        | 1         | 0         | PC+4       | 0      | 1    | ADD           |
| 0110111           | LUI     | 1         | U       | -        | 1         | 0         | ALU        | 0      | 0    | COPY_B        |
| 0010111           | AUIPC   | 1         | U       | 1        | 1         | 0         | ALU        | 0      | 0    | ADD           |
| 0001111, 1110011  | system  | 0         | -       | -        | -         | 0         | -          | 0      | 0    | -             |

`result_src`: ALU = 0, MEM = 1, PC+4 = 2. A dash means "do not care"; pick whatever makes
the logic smallest, but write a definite value in the code so simulation never shows X.

The ALU operation for R-type and I-ALU comes from `funct3`, with bit 30 of the
instruction (`funct7[5]`) choosing SUB over ADD and SRA over SRL. One trap: for ADDI,
bit 30 is part of the immediate and may be 1, so SUB must be selected only for R-type.
SRAI, however, does use bit 30 as a flag, so SRA/SRL selection is valid for both.

```verilog
// control.v : main decoder plus ALU decoder.
module control (
    input  wire [6:0] opcode,
    input  wire [2:0] funct3,
    input  wire       funct7_5,
    output reg        reg_write,
    output reg  [2:0] imm_src,
    output reg        alu_a_pc,
    output reg        alu_b_imm,
    output reg        mem_write,
    output reg  [1:0] result_src,
    output reg        branch,
    output reg        jump,
    output reg  [3:0] alu_op
);
    localparam [3:0] ALU_ADD = 4'd0,  ALU_SUB = 4'd1, ALU_AND = 4'd2, ALU_OR  = 4'd3,
                     ALU_XOR = 4'd4,  ALU_SLL = 4'd5, ALU_SRL = 4'd6, ALU_SRA = 4'd7,
                     ALU_SLT = 4'd8,  ALU_SLTU = 4'd9, ALU_COPYB = 4'd10;
    localparam [2:0] IMM_I = 3'd0, IMM_S = 3'd1, IMM_B = 3'd2, IMM_U = 3'd3, IMM_J = 3'd4;

    // ALU operation implied by funct3/funct7 for R-type and I-ALU.
    reg [3:0] funct_alu;
    always @* begin
        case (funct3)
            3'b000: funct_alu = (opcode[5] && funct7_5) ? ALU_SUB : ALU_ADD; // SUB only if R-type
            3'b001: funct_alu = ALU_SLL;
            3'b010: funct_alu = ALU_SLT;
            3'b011: funct_alu = ALU_SLTU;
            3'b100: funct_alu = ALU_XOR;
            3'b101: funct_alu = funct7_5 ? ALU_SRA : ALU_SRL;                // SRAI also uses bit 30
            3'b110: funct_alu = ALU_OR;
            default: funct_alu = ALU_AND;
        endcase
    end

    always @* begin
        // Safe defaults: an unknown opcode is a NOP.
        reg_write = 1'b0; imm_src = IMM_I; alu_a_pc = 1'b0; alu_b_imm = 1'b0;
        mem_write = 1'b0; result_src = 2'd0; branch = 1'b0; jump = 1'b0; alu_op = ALU_ADD;
        case (opcode)
            7'b0110011: begin reg_write = 1'b1; alu_op = funct_alu; end                          // R
            7'b0010011: begin reg_write = 1'b1; alu_b_imm = 1'b1; alu_op = funct_alu; end           // I-ALU
            7'b0000011: begin reg_write = 1'b1; alu_b_imm = 1'b1; result_src = 2'd1; end            // load
            7'b0100011: begin imm_src = IMM_S; alu_b_imm = 1'b1; mem_write = 1'b1; end             // store
            7'b1100011: begin imm_src = IMM_B; branch = 1'b1; end                                // branch
            7'b1101111: begin imm_src = IMM_J; reg_write = 1'b1; result_src = 2'd2; jump = 1'b1; end // JAL
            7'b1100111: begin reg_write = 1'b1; alu_b_imm = 1'b1; result_src = 2'd2; jump = 1'b1; end  // JALR
            7'b0110111: begin imm_src = IMM_U; reg_write = 1'b1; alu_b_imm = 1'b1; alu_op = ALU_COPYB; end // LUI
            7'b0010111: begin imm_src = IMM_U; reg_write = 1'b1; alu_a_pc = 1'b1; alu_b_imm = 1'b1; end // AUIPC
            default: ;                                                                        // system, NOP
        endcase
    end
endmodule
```

### 3.6 The ALU and register file

```verilog
// alu.v : eleven operations. Shift amount is the low 5 bits of b, as the ISA requires.
module alu (
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [3:0]  op,
    output reg  [31:0] y
);
    always @* begin
        case (op)
            4'd0:    y = a + b;
            4'd1:    y = a - b;
            4'd2:    y = a & b;
            4'd3:    y = a | b;
            4'd4:    y = a ^ b;
            4'd5:    y = a << b[4:0];
            4'd6:    y = a >> b[4:0];
            4'd7:    y = $signed(a) >>> b[4:0];
            4'd8:    y = {31'b0, $signed(a) < $signed(b)};
            4'd9:    y = {31'b0, a < b};
            4'd10:   y = b;
            default: y = 32'b0;
        endcase
    end
endmodule

// regfile.v : 32 x 32-bit, two read ports, one write port, x0 reads as zero.
module regfile (
    input  wire        clk,
    input  wire        we,
    input  wire [4:0]  ra1,
    input  wire [4:0]  ra2,
    input  wire [4:0]  wa,
    input  wire [31:0] wd,
    output wire [31:0] rd1,
    output wire [31:0] rd2
);
    reg [31:0] regs [0:31];
    integer i;
    initial for (i = 0; i < 32; i = i + 1) regs[i] = 32'b0;   // simulation and FPGA only

    always @(posedge clk)
        if (we && wa != 5'd0) regs[wa] <= wd;

    assign rd1 = (ra1 == 5'd0) ? 32'b0 : regs[ra1];
    assign rd2 = (ra2 == 5'd0) ? 32'b0 : regs[ra2];
endmodule
```

### 3.7 The core

```verilog
// riscv_core.v : single-cycle RV32I.
module riscv_core (
    input  wire        clk,
    input  wire        rst_n,
    output wire [31:0] imem_addr,
    input  wire [31:0] imem_rdata,
    output wire [31:0] dmem_addr,
    output wire [31:0] dmem_wdata,
    output wire [3:0]  dmem_we,
    input  wire [31:0] dmem_rdata
);
    reg  [31:0] pc;
    wire [31:0] instr    = imem_rdata;
    wire [6:0]  opcode   = instr[6:0];
    wire [4:0]  rd       = instr[11:7];
    wire [2:0]  funct3   = instr[14:12];
    wire [4:0]  rs1      = instr[19:15];
    wire [4:0]  rs2      = instr[24:20];
    wire        funct7_5 = instr[30];

    wire        reg_write, alu_a_pc, alu_b_imm, mem_write, branch, jump;
    wire [2:0]  imm_src;
    wire [1:0]  result_src;
    wire [3:0]  alu_op;
    control u_ctl (.opcode(opcode), .funct3(funct3), .funct7_5(funct7_5),
        .reg_write(reg_write), .imm_src(imm_src), .alu_a_pc(alu_a_pc), .alu_b_imm(alu_b_imm),
        .mem_write(mem_write), .result_src(result_src), .branch(branch), .jump(jump), .alu_op(alu_op));

    wire [31:0] imm;
    imm_gen u_imm (.instr(instr), .imm_src(imm_src), .imm(imm));

    wire [31:0] rs1_data, rs2_data, wb_data;
    regfile u_rf (.clk(clk), .we(reg_write), .ra1(rs1), .ra2(rs2), .wa(rd), .wd(wb_data),
        .rd1(rs1_data), .rd2(rs2_data));

    wire [31:0] alu_a = alu_a_pc  ? pc  : rs1_data;
    wire [31:0] alu_b = alu_b_imm ? imm : rs2_data;
    wire [31:0] alu_y;
    alu u_alu (.a(alu_a), .b(alu_b), .op(alu_op), .y(alu_y));

    // Branch comparison, separate from the ALU so the ALU is free for the address.
    reg branch_taken;
    always @* begin
        case (funct3)
            3'b000:  branch_taken = (rs1_data == rs2_data);                   // BEQ
            3'b001:  branch_taken = (rs1_data != rs2_data);                   // BNE
            3'b100:  branch_taken = ($signed(rs1_data) <  $signed(rs2_data)); // BLT
            3'b101:  branch_taken = ($signed(rs1_data) >= $signed(rs2_data)); // BGE
            3'b110:  branch_taken = (rs1_data <  rs2_data);                   // BLTU
            3'b111:  branch_taken = (rs1_data >= rs2_data);                   // BGEU
            default: branch_taken = 1'b0;
        endcase
    end

    // Next PC.
    wire [31:0] pc_plus4  = pc + 32'd4;
    wire        is_jalr   = (opcode == 7'b1100111);
    wire [31:0] pc_target = is_jalr ? {alu_y[31:1], 1'b0} : (pc + imm);
    wire        pc_sel    = jump || (branch && branch_taken);
    wire [31:0] pc_next   = pc_sel ? pc_target : pc_plus4;

    always @(posedge clk or negedge rst_n)
        if (!rst_n) pc <= 32'b0;
        else        pc <= pc_next;

    assign imem_addr = pc;

    // Data memory: stores replicate the data into every lane and enable the right ones.
    reg [31:0] store_data;
    reg [3:0]  be;
    always @* begin
        case (funct3[1:0])
            2'b00:   begin store_data = {4{rs2_data[7:0]}};  be = 4'b0001 << alu_y[1:0]; end // SB
            2'b01:   begin store_data = {2{rs2_data[15:0]}}; be = 4'b0011 << alu_y[1:0]; end // SH
            default: begin store_data = rs2_data;            be = 4'b1111;                end // SW
        endcase
    end
    assign dmem_addr  = alu_y;
    assign dmem_wdata = store_data;
    assign dmem_we    = mem_write ? be : 4'b0000;

    // Loads: shift the addressed byte down, then extend.
    wire [31:0] rword = dmem_rdata >> (8 * alu_y[1:0]);
    reg  [31:0] load_data;
    always @* begin
        case (funct3)
            3'b000:  load_data = {{24{rword[7]}},  rword[7:0]};   // LB
            3'b001:  load_data = {{16{rword[15]}}, rword[15:0]};  // LH
            3'b100:  load_data = {24'b0, rword[7:0]};             // LBU
            3'b101:  load_data = {16'b0, rword[15:0]};            // LHU
            default: load_data = dmem_rdata;                      // LW
        endcase
    end

    // Write-back mux.
    assign wb_data = (result_src == 2'd1) ? load_data :
                     (result_src == 2'd2) ? pc_plus4  : alu_y;
endmodule
```

### 3.8 Timing

```
  clk      _|‾‾‾|___|‾‾‾|___|‾‾‾|___|‾‾‾|___
  pc        0x00    | 0x04    | 0x08    | 0x0C
  instr     addi t0 | addi t1 | add t2  | bne
  alu_y     5       | 7        | 12      | (unused)
  regs[t0]  ------- | 5 ------------------------   written at the edge ending cycle 1
  regs[t1]  ----------------- | 7 ----------------
  regs[t2]  --------------------------- | 12 -----
```

Everything for one instruction happens between two rising edges. The state elements (PC,
register file, data memory) capture at the edge. The clock period must be longer than the
longest path, which is a load: PC to imem to decode to regfile read to ALU to dmem read to
the write-back mux to the regfile write port.

## 4. Step by step build plan

Build in this order, and do not move to the next step until the current one runs a
program correctly. Each step adds a few instructions and a test.

1. **`addi` only.** PC, imem, decoder for opcode 0010011, imm_gen I-format, regfile, ALU
   add. Program: `addi t0, x0, 5; addi t1, t0, 7`. Look at the waveform: `regs[6]` must be
   12 after two cycles. No branches yet, so put the program at the end of the memory or
   accept that it runs into zeros (which decode as an illegal instruction and, with your
   defaults, act as NOPs).
2. **R-type.** Add the ALU decoder and all ten operations. Test each with a known pair
   of values, including `sub` giving a negative result, `sra` of a negative number, and
   `sltu` with a value that is negative when signed.
3. **Loads and stores, word only.** Add `dmem` and `result_src`. Test `sw` then `lw` of
   the same address.
4. **Branches.** Add the comparator and `pc_sel`. Test forward and backward branches,
   taken and not taken, all six kinds. A backward branch that counts down a loop is the
   best test: `addi t0, x0, 3; loop: addi t0, t0, -1; bne t0, x0, loop`.
5. **JAL and JALR.** Test a call and return: `jal ra, func` and `jalr x0, ra, 0`. Check
   `ra` holds the return address (PC + 4 of the `jal`).
6. **LUI and AUIPC.** Now `li` with large constants works, and so does `la`.
7. **Byte and halfword loads and stores.** Test `sb` to each of the four byte offsets and
   `lb`/`lbu` back, including a byte with bit 7 set to check sign extension.
8. **System instructions as NOP.** Check `ecall` and `fence` advance the PC and touch
   nothing.
9. **Compile C.** A program with a loop and a function call, compiled with `-O1`. If it
   passes, you have a working computer.

### 4.1 Assembling and loading programs

Install the toolchain as described in [../06-tools/01-toolchain-setup-macos.md](../06-tools/01-toolchain-setup-macos.md).
The commands below assume `riscv64-unknown-elf-gcc` with 32-bit multilib support (the
xPack build has it). If you get "Cannot find suitable multilib set for '-march=rv32i'",
your toolchain was built without rv32 libraries.

A minimal startup file, `start.S`, that sets the stack pointer and calls `main`:

```
    .section .text.start
    .globl _start
_start:
    li   sp, 0x0FF0          # top of the 4 KB data memory
    call main
    li   a1, 0x7F0           # magic address (see 4.2)
    sw   a0, 0(a1)           # main's return value: 1 = pass
1:  j    1b
```

A linker script `link.ld` that puts code at address 0:

```
ENTRY(_start)
SECTIONS {
    . = 0x0;
    .text : { *(.text.start) *(.text*) }
    .data : { *(.data*) *(.rodata*) *(.sdata*) }
    .bss  : { *(.bss*) *(.sbss*) }
}
```

Because instruction and data memories are separate arrays that both start at address 0,
data placed by the linker after the code would land at an address that exists in `dmem`
but was never initialised there. For the self-checking assembly tests this does not
matter (they use only registers and explicit stores). For C programs with global
variables, load the same hex file into **both** memories; the code bytes in `dmem` are
harmless and the data is where the linker expects.

Build, then convert the ELF to a hex file with one 32-bit word per line, which is the
format `$readmemh` wants:

```
riscv64-unknown-elf-gcc -march=rv32i -mabi=ilp32 -nostdlib -nostartfiles -O1 \
    -T link.ld -o prog.elf start.S main.c
riscv64-unknown-elf-objcopy -O binary prog.elf prog.bin
python3 bin2hex.py prog.bin > prog.hex
riscv64-unknown-elf-objdump -d prog.elf > prog.dis     # read this next to the waveform
```

`bin2hex.py` is eight lines:

```python
import sys
data = open(sys.argv[1], "rb").read()
data += b"\0" * ((4 - len(data) % 4) % 4)          # pad to a whole word
for i in range(0, len(data), 4):
    word = int.from_bytes(data[i:i+4], "little")   # RISC-V is little-endian
    print(f"{word:08x}")
```

### 4.2 The self-checking convention

A regression must decide PASS or FAIL without a human reading a waveform. The convention
used here, borrowed from the official `riscv-tests` suite and its `tohost` mechanism:

- Address `0x7F0` in data memory is the **magic address**. The CPU never uses it for
  data.
- A program that finishes stores a word there. Value `1` means PASS. Any other value means
  FAIL, and the value is the number of the sub-test that failed.
- The testbench watches every store; when it sees one to `0x7F0` it prints the verdict
  and ends the simulation. A cycle limit catches programs that never get there.

An assembly test in this style:

```
# test_add.S : checks add, addi, bne. Assemble with the command in 4.1 (no start.S).
    .section .text
    .globl _start
_start:
    addi t0, x0, 5
    addi t1, x0, 7
    add  t2, t0, t1
    addi t3, x0, 12
    bne  t2, t3, fail
    addi t0, x0, -1          # sub-test 2: negative immediates
    addi t1, x0, 1
    add  t2, t0, t1
    bne  t2, x0, fail2
pass:
    addi a0, x0, 1
    addi a1, x0, 0x7F0
    sw   a0, 0(a1)
1:  j    1b
fail:
    addi a0, x0, 2
    j    report
fail2:
    addi a0, x0, 3
report:
    addi a1, x0, 0x7F0
    sw   a0, 0(a1)
1:  j    1b
```

Write one such file per instruction group. Later, the official `riscv-tests` `rv32ui`
programs can be run by providing a replacement `riscv_test.h` whose `RVTEST_PASS` and
`RVTEST_FAIL` macros store to `0x7F0`, and whose `RVTEST_CODE_BEGIN` is just `_start:`.
That gives you several hundred checks per instruction, written by the ISA authors.

## 5. Testbench plan

```verilog
// riscv_tb.v : run: iverilog -g2012 -o sim *.v && vvp sim +prog=test_add.hex [+trace]
`timescale 1ns/1ps
module riscv_tb;
    reg clk = 0, rst_n = 0;
    always #5 clk = ~clk;

    wire [31:0] imem_addr, imem_rdata, dmem_addr, dmem_wdata, dmem_rdata;
    wire [3:0]  dmem_we;

    reg [31:0] imem [0:1023];     // 4 KB each, word addressed by addr[11:2]
    reg [31:0] dmem [0:1023];

    assign imem_rdata = imem[imem_addr[11:2]];
    assign dmem_rdata = dmem[dmem_addr[11:2]];
    always @(posedge clk) begin
        if (dmem_we[0]) dmem[dmem_addr[11:2]][7:0]   <= dmem_wdata[7:0];
        if (dmem_we[1]) dmem[dmem_addr[11:2]][15:8]  <= dmem_wdata[15:8];
        if (dmem_we[2]) dmem[dmem_addr[11:2]][23:16] <= dmem_wdata[23:16];
        if (dmem_we[3]) dmem[dmem_addr[11:2]][31:24] <= dmem_wdata[31:24];
    end

    riscv_core dut (.clk(clk), .rst_n(rst_n),
        .imem_addr(imem_addr), .imem_rdata(imem_rdata),
        .dmem_addr(dmem_addr), .dmem_wdata(dmem_wdata), .dmem_we(dmem_we), .dmem_rdata(dmem_rdata));

    reg [1023:0] prog;
    reg          trace = 0;
    integer      cycle = 0;
    integer      i;

    initial begin
        if (!$value$plusargs("prog=%s", prog)) prog = "test_add.hex";
        if ($test$plusargs("trace")) trace = 1;
        for (i = 0; i < 1024; i = i + 1) begin imem[i] = 32'b0; dmem[i] = 32'b0; end
        $readmemh(prog, imem);
        $readmemh(prog, dmem);            // same image, so C globals are where the linker put them
        $dumpfile("riscv.vcd");
        $dumpvars(0, riscv_tb);
        #12 rst_n = 1;
    end

    // Trace every retired instruction, and watch the magic address.
    always @(posedge clk) if (rst_n) begin
        cycle <= cycle + 1;
        if (trace) $display("%6d pc=%08h instr=%08h", cycle, imem_addr, imem_rdata);
        if (dmem_we == 4'hF && dmem_addr == 32'h0000_07F0) begin
            if (dmem_wdata == 32'd1) $display("PASS %0s after %0d cycles", prog, cycle);
            else                     $display("FAIL %0s sub-test %0d", prog, dmem_wdata);
            $finish;
        end
        if (cycle > 200_000) begin $display("TIMEOUT %0s", prog); $finish; end
    end
endmodule
```

A `Makefile` target that loops over every `.S` file in `tests/`, assembles it, runs it,
and greps the output for PASS gives you a one-command regression. Keep it; you will reuse
it unchanged in Project 09.

| Test file          | What it checks                                                          |
|--------------------|-------------------------------------------------------------------------|
| `test_add.S`       | addi, add, bne, negative immediates                                     |
| `test_rtype.S`     | All ten R-type ops with signed and unsigned corner values               |
| `test_itype.S`     | All nine I-type ALU ops, including srai with a negative value           |
| `test_lsw.S`       | sw then lw, several addresses, address computed from a register plus offset |
| `test_lsbh.S`      | sb/sh/lb/lh/lbu/lhu at all byte offsets, sign extension                 |
| `test_branch.S`    | All six branches, taken and not taken, forward and backward             |
| `test_jump.S`      | jal/jalr call and return, ra value, jalr clears bit 0                   |
| `test_upper.S`     | lui, auipc, li with a 32-bit constant, la                               |
| `test_x0.S`        | Writes to x0 are ignored (`addi x0, x0, 5` then `bne x0, zero, fail`)   |
| `test_fib.c`       | C: iterative Fibonacci, checks fib(20) = 6765, compiled with -O1         |
| `test_call.c`      | C: recursive function using the stack, tests sw/lw with sp offsets      |

## 6. Acceptance criteria

- [ ] Every file compiles with `iverilog -g2012 -Wall` and lints clean with
      `verilator --lint-only -Wall` (fix WIDTH warnings by sizing constants).
- [ ] All eleven test programs print PASS.
- [ ] The trace for `test_add.hex` shows exactly one instruction per cycle with no
      repeated PC except in the final loop.
- [ ] `x0` reads as zero after a write to it.
- [ ] A taken branch changes the PC in the very next cycle (no wasted cycle).
- [ ] `jalr` to an odd address lands on the even address below it.
- [ ] Loads of a byte with bit 7 set give a negative number with `lb` and a positive one
      with `lbu`.
- [ ] `yosys -p "read_verilog *.v; synth; stat"` (excluding the testbench) runs and you
      have recorded the cell count.
- [ ] The regression runs with a single `make test` command.

## 7. Stretch goals

1. **Memory-mapped UART.** Decode address `0x1000_0000` as the UART data register (write
   sends a byte) and `0x1000_0004` as status (`tx_busy`). Wire in Project 06 and 07. Write
   `puts()` in C. Your CPU prints "Hello, world".
2. **Illegal instruction detection.** Add an `illegal` output that goes high for any
   opcode not in the table. Make the testbench fail on it.
3. **A cycle counter CSR.** Implement `rdcycle` (`csrrs rd, cycle, x0`) so programs can
   time themselves. This is the first CSR (Control and Status Register).
4. **FPGA.** Put the core, 4 KB of block RAM, and the UART on a board. Blink an LED from
   C. You will need to convert the memories to synchronous-read block RAM, which forces
   you to think about why a single-cycle CPU cannot use them directly, the perfect
   motivation for Project 09.
5. **Run the official `riscv-tests`.** Set up the `riscv_test.h` replacement described in
   4.2 and pass all of `rv32ui`.

## 8. Common mistakes

- **Immediate bit shuffles.** Off by one in the B or J formats gives branches that land
  two bytes away. Check `imm_gen` alone against `objdump` output for five instructions
  before wiring it in.
- **`sub` selected for `addi` when bit 30 of the immediate is 1.** `addi t0, x0, 1024`
  has bit 30 set. Look at the guard on `opcode[5]`.
- **Shift amount using all 32 bits of `b`.** `sll t0, t1, t2` with `t2 = 33` must shift by
  1. Use `b[4:0]`.
- **Signed comparison with unsigned operators.** `blt` and `slt` need `$signed()` on both
  operands, or Verilog compares as unsigned.
- **`jalr` writing `ra` after computing the target from `ra`.** Not a bug in a single-cycle
  design (the read happens before the edge, the write at it), but it will be in Project
  09. Note it now.
- **Writing `x0`.** Forgetting `wa != 0` in the register file. `test_x0.S` exists for this.
- **`$readmemh` file format.** One word per line, no `0x` prefix, no addresses unless you
  use the `@addr` form. The binary-to-hex script handles it; `objcopy -O verilog` produces
  byte-wide output by default and will load wrongly.
- **Endianness.** RISC-V is little-endian: the byte at the lowest address is the least
  significant. `sb` at offset 0 must write bits 7:0 of the word.
- **Reading dmem with the low address bits.** `dmem[dmem_addr]` indexes by byte and reads
  the wrong word three times out of four. Use `dmem_addr[11:2]`.
- **Reset not applied long enough.** Release reset after at least one full clock edge or
  the first instruction is fetched from an X PC.

## 9. What to write in the README for the portfolio

- One paragraph: RV32I, single-cycle, Harvard memories, the instruction count supported.
- The datapath diagram from section 3.3 and the control table from 3.5, in your words.
- A table of the test programs and what each covers, and the exact regression command.
- The trace of a short program next to its `objdump` listing, showing the PC sequence.
- Synthesis numbers from Yosys: cell count, and the longest path if you ran it through
  OpenSTA. State the clock period this implies and why a load is the critical path.
- A "what I would do differently" section: the single-cycle CPU's inefficiency, and what
  Project 09 fixes. Recruiters read this section first.
- If you did the UART stretch goal, the "Hello, world" screenshot. It is the single most
  convincing image a self-taught designer can put in a portfolio.

## 10. Exercises

**Easy**
1. Encode `addi x5, x0, -1` by hand and check with `objdump`.
2. Which of the eleven control signals could be removed if you dropped AUIPC? Which
   mux would disappear?

**Medium**
3. Add a `retired` output that pulses once per instruction, and an `instr_count` in the
   testbench. For a single-cycle CPU it equals the cycle count; keep it for Project 09,
   where it will not.
4. Compute, from the Yosys `stat` output and an estimate of gate delays, the longest path
   for a load. Which blocks are on it? Which are not?
5. Write `test_branch.S` so that every one of the six branches is tested in both the
   taken and the not-taken direction, with signed and unsigned corner cases
   (`0x80000000` vs `0x7FFFFFFF`).

**Hard**
6. Implement ECALL properly: on ECALL, save the PC to a `mepc` register, jump to a fixed
   trap address `0x100`, and implement `mret` to return. Write a test with a trap handler.
7. Convert the memories to synchronous read (data available the cycle after the address)
   and make the CPU still work by turning it into a two-cycle machine with a tiny FSM
   (fetch, then execute). Measure the change in cycle count for `test_fib`.

## 11. Where this shows up in a real chip

No shipping processor is single-cycle, but every processor is taught, documented, and
often first prototyped this way. The datapath you built is precisely the one in Harris
and Harris and in Patterson and Hennessy, and it is the mental model that engineers use
when they debug a 12-stage out-of-order core: "which instruction is at which stage, and
what does its control say". The control table is also what a verification engineer turns
into a reference model. The RV32I subset you implemented is the base of every RISC-V
core, from the tiny SERV (one bit per cycle) and PicoRV32, through Ibex and VexRiscv used
in real products, up to the 64-bit application cores in SiFive and Ventana chips and the
Shakti cores from IIT Madras. The self-checking `tohost` convention is used unchanged by
the official RISC-V compliance suite, and the "compile with GCC, convert to hex, load with
`$readmemh`" flow is how every hardware team runs software on RTL before silicon exists.
