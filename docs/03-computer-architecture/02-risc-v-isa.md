# The RISC-V instruction set (RV32I)

**What you will learn:** every register and every instruction of RV32I, the
six encoding formats and exactly where each bit goes, how immediates are
scrambled and sign-extended (and why), the pseudo-instructions you will see
in real code, how to assemble an instruction by hand, how memory is
addressed, what the M/C/A/F/D extensions add, and what privilege levels and
CSRs are. You will trace a real loop instruction by instruction.

**Prerequisites:** 01-what-is-a-computer.md (fetch-decode-execute, the idea
that instructions are bit patterns), two's complement arithmetic
(01-foundations/01-number-systems.md). Keep a copy of the official RISC-V
Unprivileged Specification open alongside; this document follows its
chapter order for RV32I.

---

## 1. Why learn the ISA at bit level

You could build a processor by reading only the assembly-language view of
RISC-V. You would fail. The hardware does not see `add a0, a0, a1`; it sees
32 wires, and the datapath you draw is entirely determined by *which* wires
carry *which* field. If you do not know that the destination register is
bits [11:7] in every format, you cannot wire the register file. If you do not
know that the B-format immediate has its bits shuffled, your branches will
jump to the wrong place and you will spend a weekend in GTKWave wondering
why.

So this document is deliberately bit-level. Read it once, then use it as a
reference while building the datapath in 03-single-cycle-datapath.md.

---

## 2. The 32 registers

RV32I has 32 integer registers, each 32 bits wide, named x0 to x31. The
hardware only knows the numbers. The **ABI (Application Binary Interface)**,
which is the convention compilers and operating systems agree to follow,
gives them friendly names and roles.

| Number | ABI name | Role                                  | Saved by |
|--------|----------|---------------------------------------|----------|
| x0     | zero     | Hardwired to 0. Writes are ignored.   | n/a      |
| x1     | ra       | Return address                        | caller   |
| x2     | sp       | Stack pointer                         | callee   |
| x3     | gp       | Global pointer                        | n/a      |
| x4     | tp       | Thread pointer                        | n/a      |
| x5     | t0       | Temporary 0                           | caller   |
| x6     | t1       | Temporary 1                           | caller   |
| x7     | t2       | Temporary 2                           | caller   |
| x8     | s0 / fp  | Saved register 0 / frame pointer      | callee   |
| x9     | s1       | Saved register 1                      | callee   |
| x10    | a0       | Argument 0 / return value 0           | caller   |
| x11    | a1       | Argument 1 / return value 1           | caller   |
| x12    | a2       | Argument 2                            | caller   |
| x13    | a3       | Argument 3                            | caller   |
| x14    | a4       | Argument 4                            | caller   |
| x15    | a5       | Argument 5                            | caller   |
| x16    | a6       | Argument 6                            | caller   |
| x17    | a7       | Argument 7 (also syscall number)      | caller   |
| x18    | s2       | Saved register 2                      | callee   |
| x19    | s3       | Saved register 3                      | callee   |
| x20    | s4       | Saved register 4                      | callee   |
| x21    | s5       | Saved register 5                      | callee   |
| x22    | s6       | Saved register 6                      | callee   |
| x23    | s7       | Saved register 7                      | callee   |
| x24    | s8       | Saved register 8                      | callee   |
| x25    | s9       | Saved register 9                      | callee   |
| x26    | s10      | Saved register 10                     | callee   |
| x27    | s11      | Saved register 11                     | callee   |
| x28    | t3       | Temporary 3                           | caller   |
| x29    | t4       | Temporary 4                           | caller   |
| x30    | t5       | Temporary 5                           | caller   |
| x31    | t6       | Temporary 6                           | caller   |

### 2.1 What the roles mean

**zero (x0).** Reading it always gives 0. Writing it does nothing. This one
trick removes the need for many instructions: "move" is `add rd, rs, zero`,
"load constant" is `addi rd, zero, imm`, "unconditional jump without saving"
is `jal zero, offset`, "compare to zero" is `beq rs, zero, ...`. In hardware
it means the register file must return 0 for address 0 regardless of what
was written; you implement that with one comparator on the read port or by
simply never writing to entry 0.

**ra (x1).** When you call a function with `jal`, the address of the
instruction after the call is placed here. `ret` jumps back to it.

**sp (x2).** Points to the top of the stack, the region of memory used for
local variables and saved registers. Grows downward (toward lower
addresses). Must stay 16-byte aligned at function calls by convention.

**a0 to a7.** Function arguments go here, in order. Return values come back
in a0 (and a1 for 64-bit results on RV32). If a function has more than 8
integer arguments the rest go on the stack.

**t0 to t6, "caller-saved".** A function may freely overwrite these. So if
*you* have something valuable in t0 and you call a function, *you* must save
it first (the caller saves). Cheap to use for scratch work.

**s0 to s11, "callee-saved".** A function that wants to use these must save
the old value on entry and restore it before returning (the callee saves).
So a caller can trust that s-registers survive a call. Good for loop
counters that must survive function calls in the loop body.

**gp, tp.** Set once by the startup code and left alone. gp points into the
global data area so that globals can be reached with one instruction; tp
identifies the current thread. You can ignore both for a bare-metal core.

### 2.2 Why 32?

Five bits address 32 registers. Three register fields cost 15 bits, leaving
17 bits of a 32-bit instruction for opcode and immediate. Sixteen registers
would save 3 bits but cause far more loads and stores (measured on real
programs). Sixty-four would cost 3 more bits and make the register file
bigger and slower. Thirty-two is the sweet spot almost every RISC found
independently. The RV32E variant has only 16 for tiny embedded cores.

---

## 3. The six instruction formats

Every RV32I instruction is exactly 32 bits, and the low 7 bits are always the
**opcode**. The remaining 25 bits are laid out in one of six ways.

```
        31        25 24     20 19     15 14  12 11      7 6       0
       +------------+---------+---------+------+---------+---------+
R-type |   funct7   |   rs2   |   rs1   |funct3|   rd    | opcode  |
       +------------+---------+---------+------+---------+---------+
       |      imm[11:0]       |   rs1   |funct3|   rd    | opcode  |  I-type
       +----------------------+---------+------+---------+---------+
       | imm[11:5]  |   rs2   |   rs1   |funct3| imm[4:0]| opcode  |  S-type
       +------------+---------+---------+------+---------+---------+
       |imm[12|10:5]|   rs2   |   rs1   |funct3|imm[4:1|11]| opcode|  B-type
       +------------+---------+---------+------+---------+---------+
       |                 imm[31:12]                      |   rd    | opcode  |  U-type
       +-------------------------------------------------+---------+---------+
       |     imm[20|10:1|11|19:12]                       |   rd    | opcode  |  J-type
       +-------------------------------------------------+---------+---------+
```

The formats exist because different instructions need different things:

| Format | Used by                          | Has rd? | Has rs1? | Has rs2? | Immediate bits |
|--------|----------------------------------|---------|----------|----------|----------------|
| R      | register-register ALU ops        | yes     | yes      | yes      | none           |
| I      | ALU with constant, loads, jalr   | yes     | yes      | no       | 12             |
| S      | stores                           | no      | yes      | yes      | 12             |
| B      | conditional branches             | no      | yes      | yes      | 12 (x2 = 13)   |
| U      | lui, auipc                       | yes     | no       | no       | 20 (upper)     |
| J      | jal                              | yes     | no       | no       | 20 (x2 = 21)   |

The three design rules that make the hardware simple:

1. **rd is always bits [11:7]. rs1 is always bits [19:15]. rs2 is always
   bits [24:20].** Whenever a field exists, it is in the same place. The
   register file can be wired straight to the instruction with no
   multiplexers.

2. **The sign bit of every immediate is always bit 31.** Sign extension
   (copying the sign bit into all the upper bits) can start the moment the
   instruction arrives, from one fixed wire, regardless of format.

3. **The immediate bits are placed to minimise multiplexing.** The S and B
   formats have their immediates split so that rs2 stays at [24:20]. The B
   and J formats look scrambled, but if you compare them to the I and U
   formats you find most immediate bits are in the same physical positions.
   That is deliberate: the immediate generator (section 6) becomes a few
   wires and one small mux instead of five separate shifters.

---

## 4. The instructions, grouped

Below, `rd`, `rs1`, `rs2` are registers; `imm` is the sign-extended
immediate; `R[x]` means the contents of register x; `M[a]` means memory at
byte address a; `sext(v)` means sign-extend v to 32 bits; `zext` means
zero-extend. All arithmetic wraps modulo 2^32; there is no overflow trap in
RV32I.

### 4.1 Integer register-immediate (I-type, opcode 0010011)

| Instruction         | funct3 | Semantics                                    |
|---------------------|--------|----------------------------------------------|
| addi rd, rs1, imm   | 000    | R[rd] = R[rs1] + imm                         |
| slti rd, rs1, imm   | 010    | R[rd] = (signed R[rs1] < signed imm) ? 1 : 0 |
| sltiu rd, rs1, imm  | 011    | R[rd] = (unsigned R[rs1] < unsigned imm) ? 1 : 0 |
| xori rd, rs1, imm   | 100    | R[rd] = R[rs1] ^ imm                         |
| ori rd, rs1, imm    | 110    | R[rd] = R[rs1] \| imm                        |
| andi rd, rs1, imm   | 111    | R[rd] = R[rs1] & imm                         |
| slli rd, rs1, shamt | 001    | R[rd] = R[rs1] << shamt (funct7 field = 0000000) |
| srli rd, rs1, shamt | 101    | R[rd] = R[rs1] >> shamt, logical (funct7 = 0000000) |
| srai rd, rs1, shamt | 101    | R[rd] = R[rs1] >>> shamt, arithmetic (funct7 = 0100000) |

Notes:
- The immediate is 12 bits, sign-extended, so it ranges from -2048 to +2047.
- For shifts only the low 5 bits (bits [24:20]) are the shift amount; bits
  [31:25] act like funct7 and distinguish srli from srai. This is why shifts
  are sometimes drawn as a special "I-type with funct7".
- `sltiu rd, rs1, 1` is "set rd if rs1 == 0" (only 0 is unsigned-less-than
  1). The assembler calls that `seqz`.
- Note that `sltiu` sign-extends the immediate first and *then* compares
  unsigned, so `sltiu rd, rs1, -1` compares against 0xFFFFFFFF.

### 4.2 Integer register-register (R-type, opcode 0110011)

| Instruction        | funct3 | funct7  | Semantics                             |
|--------------------|--------|---------|---------------------------------------|
| add rd, rs1, rs2   | 000    | 0000000 | R[rd] = R[rs1] + R[rs2]               |
| sub rd, rs1, rs2   | 000    | 0100000 | R[rd] = R[rs1] - R[rs2]               |
| sll rd, rs1, rs2   | 001    | 0000000 | R[rd] = R[rs1] << R[rs2][4:0]         |
| slt rd, rs1, rs2   | 010    | 0000000 | R[rd] = signed(R[rs1]) < signed(R[rs2]) |
| sltu rd, rs1, rs2  | 011    | 0000000 | R[rd] = unsigned(R[rs1]) < unsigned(R[rs2]) |
| xor rd, rs1, rs2   | 100    | 0000000 | R[rd] = R[rs1] ^ R[rs2]               |
| srl rd, rs1, rs2   | 101    | 0000000 | R[rd] = R[rs1] >> R[rs2][4:0] logical |
| sra rd, rs1, rs2   | 101    | 0100000 | R[rd] = R[rs1] >>> R[rs2][4:0] arithmetic |
| or rd, rs1, rs2    | 110    | 0000000 | R[rd] = R[rs1] \| R[rs2]              |
| and rd, rs1, rs2   | 111    | 0000000 | R[rd] = R[rs1] & R[rs2]               |

Notes:
- Only one bit of funct7 (bit 30 of the instruction) ever varies in RV32I.
  It distinguishes add/sub and srl/sra. Your ALU decoder needs only funct3
  and instruction bit 30. (The M extension uses funct7 = 0000001.)
- Shift amounts use only the low 5 bits of rs2; a shift by 35 is a shift by 3.
- There is no `not`, `neg`, or `mov`. They are pseudo-instructions built from
  these (section 5).

### 4.3 Loads (I-type, opcode 0000011)

| Instruction         | funct3 | Semantics                                    |
|---------------------|--------|----------------------------------------------|
| lb rd, imm(rs1)     | 000    | R[rd] = sext(M[R[rs1]+imm][7:0])             |
| lh rd, imm(rs1)     | 001    | R[rd] = sext(M[R[rs1]+imm][15:0])            |
| lw rd, imm(rs1)     | 010    | R[rd] = M[R[rs1]+imm][31:0]                  |
| lbu rd, imm(rs1)    | 100    | R[rd] = zext(M[R[rs1]+imm][7:0])             |
| lhu rd, imm(rs1)    | 101    | R[rd] = zext(M[R[rs1]+imm][15:0])            |

The address is base register plus a signed 12-bit offset. That is the *only*
addressing mode in RISC-V. There is no "register plus register", no
"scaled index", no auto-increment. Anything fancier is done with a separate
add.

Bit 2 of funct3 says "unsigned"; bits [1:0] say the size (00 byte, 01
halfword, 10 word). A hardware decoder can use this directly.

### 4.4 Stores (S-type, opcode 0100011)

| Instruction         | funct3 | Semantics                                    |
|---------------------|--------|----------------------------------------------|
| sb rs2, imm(rs1)    | 000    | M[R[rs1]+imm][7:0] = R[rs2][7:0]             |
| sh rs2, imm(rs1)    | 001    | M[R[rs1]+imm][15:0] = R[rs2][15:0]           |
| sw rs2, imm(rs1)    | 010    | M[R[rs1]+imm] = R[rs2]                       |

Read `sw rs2, imm(rs1)` as "store the word in rs2 to the address rs1 + imm".
The value comes from rs2, the base address from rs1. New learners swap them
constantly; the mnemonic is that rs1 is *always* the base address in every
load and store.

### 4.5 Conditional branches (B-type, opcode 1100011)

| Instruction          | funct3 | Branch taken if                     |
|----------------------|--------|-------------------------------------|
| beq rs1, rs2, offset | 000    | R[rs1] == R[rs2]                    |
| bne rs1, rs2, offset | 001    | R[rs1] != R[rs2]                    |
| blt rs1, rs2, offset | 100    | signed R[rs1] < signed R[rs2]       |
| bge rs1, rs2, offset | 101    | signed R[rs1] >= signed R[rs2]      |
| bltu rs1, rs2, offset| 110    | unsigned R[rs1] < unsigned R[rs2]   |
| bgeu rs1, rs2, offset| 111    | unsigned R[rs1] >= unsigned R[rs2]  |

If taken, `PC = PC + offset`, where PC is the address of the branch itself
and offset is a signed 13-bit multiple of 2 (the encoding stores bits
[12:1]; bit 0 is implicitly zero). Range: -4096 to +4094 bytes.

There is no `bgt` or `ble`; swap the operands and use `blt`/`bge`. The
assembler does this for you (section 5).

### 4.6 Unconditional jumps

**jal rd, offset** (J-type, opcode 1101111): `R[rd] = PC + 4; PC = PC +
offset`. The offset is a signed 21-bit multiple of 2, so range is plus or
minus 1 MiB. With rd = ra this is a function call; with rd = zero it is a
plain `goto`.

**jalr rd, imm(rs1)** (I-type, opcode 1100111, funct3 000): `R[rd] = PC +
4; PC = (R[rs1] + imm) & ~1`. Jump to a computed address. With rs1 = ra,
rd = zero, imm = 0 this is `ret`. The low bit of the target is forced to
zero. Note the order: the old PC + 4 is written to rd *and* the new PC is
computed from the old rs1; if rd == rs1 the hardware must read rs1 before
writing rd.

### 4.7 Upper immediates (U-type)

**lui rd, imm20** (opcode 0110111): `R[rd] = imm20 << 12`. "Load upper
immediate". Puts a 20-bit value in the top 20 bits and zeros in the bottom
12. Combined with addi, this lets you build any 32-bit constant in two
instructions.

**auipc rd, imm20** (opcode 0010111): `R[rd] = PC + (imm20 << 12)`. "Add
upper immediate to PC". Combined with an I-type instruction, lets you reach
any address within plus or minus 2 GiB of the current PC. This is how
position-independent code and long calls work.

### 4.8 System and memory ordering

| Instruction | Encoding                                      | Meaning |
|-------------|-----------------------------------------------|---------|
| fence       | opcode 0001111, funct3 000                    | Order memory operations (matters for multicore and I/O; a simple core treats it as a nop) |
| ecall       | opcode 1110011, funct3 000, imm = 0           | Environment call: trap to the operating system / higher privilege |
| ebreak      | opcode 1110011, funct3 000, imm = 1           | Breakpoint: trap to the debugger |

Together with the six CSR instructions (section 12, technically the Zicsr
extension but universally implemented) that is the entire RV32I set: 40
instructions in the base, all of which fit on one page.

---

## 5. Pseudo-instructions

The assembler accepts many convenient spellings that are not real
instructions. Each becomes one or two real ones. You will see these in
every disassembly, so learn the mapping.

| Pseudo              | Expands to                          | Meaning                    |
|---------------------|-------------------------------------|----------------------------|
| nop                 | addi x0, x0, 0                      | do nothing                 |
| li rd, imm          | addi rd, x0, imm (if -2048..2047)   | load immediate             |
| li rd, imm          | lui rd, hi20; addi rd, rd, lo12     | load 32-bit immediate      |
| mv rd, rs           | addi rd, rs, 0                      | copy register              |
| not rd, rs          | xori rd, rs, -1                     | bitwise not                |
| neg rd, rs          | sub rd, x0, rs                      | negate                     |
| seqz rd, rs         | sltiu rd, rs, 1                     | set if == 0                |
| snez rd, rs         | sltu rd, x0, rs                     | set if != 0                |
| sltz rd, rs         | slt rd, rs, x0                      | set if < 0                 |
| sgtz rd, rs         | slt rd, x0, rs                      | set if > 0                 |
| beqz rs, off        | beq rs, x0, off                     | branch if == 0             |
| bnez rs, off        | bne rs, x0, off                     | branch if != 0             |
| blez rs, off        | bge x0, rs, off                     | branch if <= 0             |
| bgez rs, off        | bge rs, x0, off                     | branch if >= 0             |
| bltz rs, off        | blt rs, x0, off                     | branch if < 0              |
| bgtz rs, off        | blt x0, rs, off                     | branch if > 0              |
| bgt rs, rt, off     | blt rt, rs, off                     | branch if rs > rt          |
| ble rs, rt, off     | bge rt, rs, off                     | branch if rs <= rt         |
| bgtu rs, rt, off    | bltu rt, rs, off                    | unsigned >                 |
| bleu rs, rt, off    | bgeu rt, rs, off                    | unsigned <=                |
| j off               | jal x0, off                         | jump                       |
| jal off             | jal x1, off                         | call (rd defaults to ra)   |
| jr rs               | jalr x0, 0(rs)                      | jump to register           |
| jalr rs             | jalr x1, 0(rs)                      | call register              |
| ret                 | jalr x0, 0(x1)                      | return                     |
| call label          | auipc x1, hi; jalr x1, lo(x1)       | call far function          |
| la rd, symbol       | auipc rd, hi; addi rd, rd, lo       | load address               |
| csrr rd, csr        | csrrs rd, csr, x0                   | read CSR                   |
| csrw csr, rs        | csrrw x0, csr, rs                   | write CSR                  |

### 5.1 The `li` sign trap

Loading a 32-bit constant is `lui` for the top 20 bits then `addi` for the
bottom 12. But `addi` *sign-extends* its 12-bit immediate. If the low 12
bits have bit 11 set, the addi will *subtract*. The assembler compensates
by adding 1 to the upper part.

Example: `li a0, 0x12345FFF`.
- Low 12 bits = 0xFFF. As a signed 12-bit number that is -1.
- So we need upper = 0x12345 + 1 = 0x12346, then `addi a0, a0, -1`.
- Check: 0x12346000 + (-1) = 0x12345FFF. Correct.

Naive `lui a0, 0x12345; addi a0, a0, 0xFFF` would give 0x12345000 - 1 =
0x12344FFF, which is wrong. If you ever write an assembler or a linker
relocation, this "hi20/lo12 with carry" adjustment is the first bug you will
have.

---

## 6. Immediate encoding and sign extension in full

This is the section people skip and then regret. Let us do it properly.

### 6.1 I-type: 12 bits, straightforward

```
instruction bits:  31 30 29 28 27 26 25 24 23 22 21 20
immediate bits:    11 10  9  8  7  6  5  4  3  2  1  0
```

The 12-bit value in bits [31:20] is the immediate. To get a 32-bit value,
copy bit 31 into bits [31:12] of the result:

```
imm32 = { {20{instr[31]}}, instr[31:20] }
```

### 6.2 S-type: 12 bits, split in two

```
instruction bits:  31 30 29 28 27 26 25 | 11 10  9  8  7
immediate bits:    11 10  9  8  7  6  5 |  4  3  2  1  0
```

The upper 7 bits sit where funct7 would be; the lower 5 sit where rd would
be. Why split? So that rs2 (the data to store) stays at [24:20], where the
register file expects it. Reassemble:

```
imm32 = { {20{instr[31]}}, instr[31:25], instr[11:7] }
```

### 6.3 B-type: 13 bits, bit 0 implied, one bit relocated

Branch offsets are always even (instructions are 2-byte aligned even with
the C extension), so bit 0 is not stored. That leaves 12 stored bits
representing a 13-bit offset. Compared to S-type, RISC-V moves *one* bit:
what was imm[0]'s slot (instruction bit 7) now holds imm[11], and imm[4:1]
take instruction bits [11:8].

```
instruction bits:  31 | 30 29 28 27 26 25 | 11 10  9  8 | 7
immediate bits:    12 | 10  9  8  7  6  5 |  4  3  2  1 | 11
```

Reassemble, remembering bit 0 is zero:

```
imm32 = { {19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0 }
```

Why this odd arrangement instead of simply shifting the S-type immediate
left by one? Because with this arrangement, 11 of the 12 stored bits are in
the *same physical wires* as the S-type immediate (instr[30:25] are imm[10:5]
in both; instr[11:8] are imm[4:1] in both; instr[31] is the sign in both).
Only instr[7] changes meaning. The immediate generator hardware for S and B
therefore differs by two wires and one mux bit. If you shifted, every wire
would move and you would need a full 12-bit mux.

### 6.4 U-type: 20 bits, already in place

```
imm32 = { instr[31:12], 12'b0 }
```

No sign extension needed because the value already fills bits [31:12]. The
low 12 bits are zero.

### 6.5 J-type: 21 bits, bit 0 implied, scrambled

Same philosophy as B-type but relative to U-type: keep as many bits as
possible in the same wires as the U-type immediate, and relocate a few.

```
instruction bits:  31 | 30 29 28 27 26 25 24 23 22 21 | 20 | 19 18 17 16 15 14 13 12
immediate bits:    20 | 10  9  8  7  6  5  4  3  2  1 | 11 | 19 18 17 16 15 14 13 12
```

Reassemble:

```
imm32 = { {11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0 }
```

Note instr[19:12] are imm[19:12] in both U and J formats, and instr[31] is
the sign in both. instr[30:21] holding imm[10:1] matches the I-type where
instr[30:21] hold imm[10:1] too. Only instr[20] is repurposed (from imm[0]
in I-type to imm[11] in J-type).

### 6.6 The immediate generator in Verilog

Putting sections 6.1 to 6.5 together gives the block that every RISC-V
datapath contains. This module is complete and compiles with
`iverilog -g2012`.

```verilog
// imm_gen.v : extract and sign-extend the immediate from an RV32I instruction
module imm_gen (
    input  logic [31:0] instr,
    input  logic [2:0]  imm_sel,   // 0=I 1=S 2=B 3=U 4=J
    output logic [31:0] imm
);
    always_comb begin
        case (imm_sel)
            3'd0: imm = {{20{instr[31]}}, instr[31:20]};                                   // I
            3'd1: imm = {{20{instr[31]}}, instr[31:25], instr[11:7]};                      // S
            3'd2: imm = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0}; // B
            3'd3: imm = {instr[31:12], 12'b0};                                             // U
            3'd4: imm = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0}; // J
            default: imm = 32'b0;
        endcase
    end
endmodule
```

Count the concatenation widths to convince yourself each case is exactly 32
bits. For B: 19 + 1 + 1 + 6 + 4 + 1 = 32. For J: 11 + 1 + 8 + 1 + 10 + 1 =
32. Getting a width wrong here is silent in Verilog (it pads or truncates)
and produces a processor that branches to random places.

---

## 7. Hand-assembling: three worked examples

The recipe is always the same:

1. Identify the format from the mnemonic.
2. Look up opcode, funct3, funct7.
3. Convert register names to 5-bit numbers.
4. Convert the immediate to binary, two's complement if negative, then
   scatter it into the format's positions.
5. Write the 32 bits from bit 31 to bit 0, group into nibbles, convert to
   hex.

### 7.1 Example 1: `sw t0, 8(sp)`

S-type. Store the word in t0 to address sp + 8.

- opcode = 0100011, funct3 = 010 (word)
- rs2 = t0 = x5 = 00101 (the data)
- rs1 = sp = x2 = 00010 (the base)
- imm = 8 = 000000001000 (12 bits). imm[11:5] = 0000000, imm[4:0] = 01000.

Layout: `imm[11:5] | rs2 | rs1 | funct3 | imm[4:0] | opcode`

```
0000000 00101 00010 010 01000 0100011
0000 0000 0101 0001 0010 0100 0010 0011
  0    0    5    1    2    4    2    3
```

Result: `0x00512423`.

### 7.2 Example 2: `beq ra, sp, -8` (branch back two instructions)

B-type. Offset -8 bytes.

- opcode = 1100011, funct3 = 000
- rs1 = ra = x1 = 00001, rs2 = sp = x2 = 00010
- imm = -8. As a 13-bit two's complement: +8 = 0000000001000, invert =
  1111111110111, add 1 = 1111111111000. So imm[12:0] = 1111111111000.
  - imm[12] = 1
  - imm[11] = 1
  - imm[10:5] = 111111
  - imm[4:1] = 1100
  - imm[0] = 0 (not stored)

Layout: `imm[12] imm[10:5] | rs2 | rs1 | funct3 | imm[4:1] imm[11] | opcode`

```
1 111111 00010 00001 000 1100 1 1100011
1111 1110 0010 0000 1000 1100 1110 0011
  F    E    2    0    8    C    E    3
```

Result: `0xFE208CE3`. Notice the leading F and E: a negative branch
immediate always produces an instruction starting with 0xF (bit 31 set,
bits [30:25] mostly ones).

### 7.3 Example 3: `jal ra, 32` (call a function 32 bytes ahead)

J-type. Offset +32.

- opcode = 1101111
- rd = ra = x1 = 00001
- imm = 32 = 0b100000. In 21 bits: 000000000000000100000.
  - imm[20] = 0
  - imm[19:12] = 00000000
  - imm[11] = 0
  - imm[10:1] = bits 10 down to 1 of 32. 32 = bit 5 set, so imm[10:1] =
    0000010000 (bit 5 is the sixth from the right in a 10-bit field
    indexed 10..1: positions 10,9,8,7,6,5,4,3,2,1 give 0,0,0,0,0,1,0,0,0,0).

Layout: `imm[20] imm[10:1] imm[11] imm[19:12] | rd | opcode`

```
0 0000010000 0 00000000 00001 1101111
0000 0010 0000 0000 0000 0000 1110 1111
  0    2    0    0    0    0    E    F
```

Result: `0x020000EF`.

### 7.4 Bonus: `lui a0, 0x12345`

U-type. Immediate goes straight into bits [31:12], rd = a0 = x10 = 01010,
opcode = 0110111.

```
0x12345 << 12          = 0x12345000
rd = 10, shifted << 7  = 0x00000500
opcode                 = 0x00000037
sum                    = 0x12345537
```

For U-type you can do it with hex arithmetic directly, no bit scattering
needed.

---

## 8. Memory: addressing, byte order, alignment

### 8.1 Byte addressing

Memory is an array of bytes. Address 0 is the first byte, address 1 the
second. A 32-bit word occupies four consecutive addresses. `lw` from address
100 reads bytes 100, 101, 102, 103.

The address space of RV32 is 2^32 bytes = 4 GiB. A real small core might
have only 64 KiB of actual memory and simply ignore the upper address bits,
or trap on access to unmapped regions.

### 8.2 Little-endian

RISC-V is **little-endian**: the byte at the lowest address is the least
significant. Storing 0x11223344 at address 0x100 gives:

```
address:  0x100  0x101  0x102  0x103
byte:     0x44   0x33   0x22   0x11
```

`lb` from 0x100 returns 0x44 (sign-extended: 0x00000044). `lh` from 0x100
returns 0x3344. `lb` from 0x103 returns 0x11.

Why little-endian? Historically because it makes multi-precision arithmetic
simpler (the low byte is where the carry starts) and because x86 and ARM are
little-endian so all existing software assumes it. The consequence for
hardware: if your data memory is organised as 32-bit words with 4 byte
enables, `sb` to address 0x101 must assert byte-enable 1 and place the data
on bits [15:8].

### 8.3 Alignment

A "naturally aligned" access has an address that is a multiple of its size:
words at multiples of 4, halfwords at multiples of 2. RV32I *allows*
misaligned loads and stores at the ISA level but permits an implementation
to trap on them (raise an exception) and let software emulate. Nearly all
small cores trap. Your single-cycle core should simply assume alignment (and
your testbench should never generate a misaligned access).

Instruction fetch must be 4-byte aligned in RV32I (2-byte with the C
extension). A `jalr` to an address that is not aligned raises an
"instruction address misaligned" exception.

### 8.4 Memory-mapped I/O preview

Since the only way to reach the outside world is through loads and stores,
peripherals are given addresses. Writing a byte to address 0x10000000 might
send it out a UART. 05-memory-hierarchy.md and 06-soc-and-beyond.md cover
this. For now note that from the ISA's perspective, `sw` to a UART and `sw`
to RAM are identical instructions.

---

## 9. The M extension

RV32M adds 8 instructions, all R-type with opcode 0110011 and funct7 =
0000001:

| Instruction          | funct3 | Result                                        |
|----------------------|--------|-----------------------------------------------|
| mul rd, rs1, rs2     | 000    | low 32 bits of rs1 * rs2                       |
| mulh rd, rs1, rs2    | 001    | high 32 bits of signed * signed                |
| mulhsu rd, rs1, rs2  | 010    | high 32 bits of signed * unsigned              |
| mulhu rd, rs1, rs2   | 011    | high 32 bits of unsigned * unsigned            |
| div rd, rs1, rs2     | 100    | signed quotient                                |
| divu rd, rs1, rs2    | 101    | unsigned quotient                              |
| rem rd, rs1, rs2     | 110    | signed remainder                               |
| remu rd, rs1, rs2    | 111    | unsigned remainder                             |

Division by zero does *not* trap: `div` returns -1 (all ones), `divu` returns
0xFFFFFFFF, `rem` and `remu` return the dividend. Signed overflow (-2^31 /
-1) returns -2^31 for div and 0 for rem. This "no traps" rule keeps the
hardware simple and is a classic RISC-V design choice.

Why an extension? A 32x32 multiplier is roughly as many gates as the entire
rest of an RV32I core, and a divider is slow (typically 32 cycles). A tiny
control chip may not need them. In your own core, `mul` is a good first
extension to add once the base works; a single-cycle multiplier in Verilog
is just `assign product = a * b;` and synthesis will build it (slowly).

---

## 10. Other extensions, briefly

**C (compressed).** Adds 16-bit encodings of the most common instructions
(those with small immediates or using the 8 most popular registers). Reduces
code size by 25 to 30 percent, which matters because instruction fetch
bandwidth and cache size are expensive. The hardware cost is a decompressor
in front of the decoder and the ability to fetch on 2-byte boundaries. Most
commercial RISC-V cores implement C; it is required for Linux distributions
(RV64GC).

**A (atomic).** Adds `lr.w`/`sc.w` (load-reserved / store-conditional) and
`amoadd.w`, `amoswap.w`, etc. for building locks and lock-free data
structures on multicore. Needed for any core running an OS with multiple
harts (hardware threads).

**F and D (floating point).** Add 32 separate floating-point registers
f0 to f31 and the IEEE 754 single (F) and double (D) precision operations.
An FPU (floating-point unit) is large; many embedded cores skip it and use
software emulation.

**Zicsr and Zifencei.** Control and status register instructions, and the
instruction-fetch fence. Split out from the base in 2019 but almost always
implemented.

**V (vector).** Variable-length vector operations for signal processing and
machine learning. Complex; the specification alone is longer than the rest
combined.

**B (bit manipulation), Zk (crypto), and many others.** RISC-V lets you pick.
A commercial core's "ISA string" might read RV64IMAFDCV_Zicsr_Zifencei_Zba_Zbb.

---

## 11. RV32 versus RV64

RV64I has the same 32 registers and same instructions, but registers are 64
bits wide and addresses are 64 bits. Additions:

- `lwu` (load word unsigned), `ld` (load doubleword), `sd` (store
  doubleword).
- `addw`, `subw`, `sllw`, `srlw`, `sraw`, `addiw`, `slliw`, `srliw`, `sraiw`:
  32-bit operations that sign-extend the 32-bit result into 64 bits. These
  exist because C's `int` is still 32 bits on RV64.
- Shift amounts are 6 bits.

The encoding formats are identical, so an RV64 decoder is the RV32 decoder
with a few more cases. Everything in this document applies to RV64 with "32"
read as "64" for register width. You will build RV32 because it is smaller
and because a 32-bit datapath is easier to see in a waveform viewer.

---

## 12. Privilege levels and CSRs (introductory)

### 12.1 Three privilege modes

| Mode | Name        | Who runs here                          |
|------|-------------|----------------------------------------|
| M    | Machine     | Firmware, bootloader, bare-metal code. Always present. Has access to everything. |
| S    | Supervisor  | Operating system kernel (Linux). Optional. Manages virtual memory. |
| U    | User        | Applications. Optional. Cannot touch hardware directly. |

A microcontroller-class core often implements only M-mode. Your core will be
M-mode only: everything is allowed, there is no memory protection.

An **exception** (an error such as an illegal instruction, or a deliberate
`ecall`) or an **interrupt** (an external event such as a timer or UART
byte arrival) is called a **trap**. A trap switches to a higher privilege
mode and jumps to a handler address. The hardware records what happened in
CSRs so the handler can figure out what to do and return with `mret`.

### 12.2 Control and Status Registers (CSRs)

CSRs are a separate 12-bit address space of up to 4096 registers, accessed
only by the six Zicsr instructions (I-type, opcode 1110011; the 12-bit
immediate field holds the CSR address):

| Instruction           | funct3 | Effect                                    |
|-----------------------|--------|-------------------------------------------|
| csrrw rd, csr, rs1    | 001    | rd = csr; csr = rs1 (swap)                |
| csrrs rd, csr, rs1    | 010    | rd = csr; csr = csr \| rs1 (set bits)     |
| csrrc rd, csr, rs1    | 011    | rd = csr; csr = csr & ~rs1 (clear bits)   |
| csrrwi rd, csr, uimm5 | 101    | same as csrrw with 5-bit constant         |
| csrrsi rd, csr, uimm5 | 110    | same as csrrs with 5-bit constant         |
| csrrci rd, csr, uimm5 | 111    | same as csrrc with 5-bit constant         |

The CSRs a minimal M-mode core must have:

| CSR      | Address | Purpose                                              |
|----------|---------|------------------------------------------------------|
| mstatus  | 0x300   | Global interrupt enable (MIE bit) and mode state     |
| misa     | 0x301   | Which extensions are implemented (read-only bits)    |
| mie      | 0x304   | Which interrupts are enabled                         |
| mtvec    | 0x305   | Address of the trap handler                          |
| mscratch | 0x340   | Scratch register for the handler                     |
| mepc     | 0x341   | PC of the instruction that trapped (return address)  |
| mcause   | 0x342   | Why the trap happened (code number)                  |
| mtval    | 0x343   | Extra info (e.g., faulting address)                  |
| mip      | 0x344   | Which interrupts are pending                         |
| mhartid  | 0xF14   | Which hardware thread this is (0 on a single core)   |
| cycle    | 0xC00   | Cycle counter (read-only shadow)                     |
| instret  | 0xC02   | Instructions retired counter                         |

A trap does, in hardware: `mepc = PC; mcause = code; PC = mtvec; mode = M;
mstatus.MIE = 0`. `mret` does: `PC = mepc; mode = previous; restore MIE`.
Adding this to a core is a lesson in itself; for your first core you may
implement only `cycle` and `mhartid` so that simple test programs work.

---

## 13. Worked program: summing an array

Here is a complete function, traced instruction by instruction, with every
encoding. It computes the sum of an array of 32-bit integers.

```c
int sum_array(int *arr, int n) {
    int sum = 0;
    for (int i = 0; i < n; i++)
        sum += arr[i];
    return sum;
}
```

### 13.1 Assembly

```
# a0 = arr (base address), a1 = n. Returns sum in a0.
# t0 = sum, t1 = i, t2 = &arr[i], t3 = arr[i]
sum_array:
    addi  t0, zero, 0        # 0x00  sum = 0
    addi  t1, zero, 0        # 0x04  i = 0
loop:
    bge   t1, a1, done       # 0x08  if i >= n goto done   (offset +28)
    slli  t2, t1, 2          # 0x0C  t2 = i * 4
    add   t2, a0, t2         # 0x10  t2 = arr + i*4 = &arr[i]
    lw    t3, 0(t2)          # 0x14  t3 = arr[i]
    add   t0, t0, t3         # 0x18  sum += t3
    addi  t1, t1, 1          # 0x1C  i++
    j     loop               # 0x20  goto loop             (offset -24)
done:
    mv    a0, t0             # 0x24  return value = sum
    ret                      # 0x28
```

### 13.2 Encodings

| Addr | Assembly           | Format | Fields (from bit 31)                          | Hex        |
|------|--------------------|--------|-----------------------------------------------|------------|
| 0x00 | addi t0, zero, 0   | I      | 000000000000 00000 000 00101 0010011          | 0x00000293 |
| 0x04 | addi t1, zero, 0   | I      | 000000000000 00000 000 00110 0010011          | 0x00000313 |
| 0x08 | bge t1, a1, +28    | B      | 0 000000 01011 00110 101 1110 0 1100011       | 0x00B35E63 |
| 0x0C | slli t2, t1, 2     | I      | 0000000 00010 00110 001 00111 0010011         | 0x00231393 |
| 0x10 | add t2, a0, t2     | R      | 0000000 00111 01010 000 00111 0110011         | 0x007503B3 |
| 0x14 | lw t3, 0(t2)       | I      | 000000000000 00111 010 11100 0000011          | 0x0003AE03 |
| 0x18 | add t0, t0, t3     | R      | 0000000 11100 00101 000 00101 0110011         | 0x01C282B3 |
| 0x1C | addi t1, t1, 1     | I      | 000000000001 00110 000 00110 0010011          | 0x00130313 |
| 0x20 | jal zero, -24      | J      | 1 1111110100 1 11111111 00000 1101111         | 0xFE9FF06F |
| 0x24 | addi a0, t0, 0     | I      | 000000000000 00101 000 01010 0010011          | 0x00028513 |
| 0x28 | jalr zero, 0(ra)   | I      | 000000000000 00001 000 00000 1100111          | 0x00008067 |

Let us check the two tricky ones.

**bge at 0x08, target 0x24.** Offset = 0x24 - 0x08 = 0x1C = 28. 28 =
0b0000000011100 (13 bits). imm[12] = 0, imm[11] = 0, imm[10:5] = 000000,
imm[4:1] = 1110, imm[0] = 0. Fields: `0 000000 | 01011 | 00110 | 101 |
1110 0 | 1100011`. Nibbles: `0000 0000 1011 0011 0101 1110 0110 0011` =
0x00B35E63.

**jal at 0x20, target 0x08.** Offset = 0x08 - 0x20 = -24. 21-bit two's
complement of 24 = 000000000000000011000, invert = 111111111111111100111,
add 1 = 111111111111111101000. So imm[20] = 1, imm[19:12] = 11111111,
imm[11] = 1, imm[10:1] = bits 10..1 = 1111110100, imm[0] = 0. Fields:
`1 1111110100 1 11111111 | 00000 | 1101111`. Nibbles: `1111 1110 1001 1111
1111 0000 0110 1111` = 0xFE9FF06F.

### 13.3 The hex file for `$readmemh`

```
00000293
00000313
00B35E63
00231393
007503B3
0003AE03
01C282B3
00130313
FE9FF06F
00028513
00008067
```

### 13.4 Trace with arr = {10, 20, 30} at address 0x100, n = 3

Initial: a0 = 0x100, a1 = 3, ra = some return address, everything else
unknown.

| Step | PC   | Instruction        | Registers read      | Action                       | Register written | Next PC |
|------|------|--------------------|---------------------|------------------------------|------------------|---------|
| 1    | 0x00 | addi t0, zero, 0   | x0 = 0              | 0 + 0                        | t0 = 0           | 0x04    |
| 2    | 0x04 | addi t1, zero, 0   | x0 = 0              | 0 + 0                        | t1 = 0           | 0x08    |
| 3    | 0x08 | bge t1, a1, +28    | t1 = 0, a1 = 3      | 0 >= 3? no, not taken        | none             | 0x0C    |
| 4    | 0x0C | slli t2, t1, 2     | t1 = 0              | 0 << 2 = 0                   | t2 = 0           | 0x10    |
| 5    | 0x10 | add t2, a0, t2     | a0 = 0x100, t2 = 0  | 0x100 + 0                    | t2 = 0x100       | 0x14    |
| 6    | 0x14 | lw t3, 0(t2)       | t2 = 0x100          | M[0x100] = 10                | t3 = 10          | 0x18    |
| 7    | 0x18 | add t0, t0, t3     | t0 = 0, t3 = 10     | 0 + 10                       | t0 = 10          | 0x1C    |
| 8    | 0x1C | addi t1, t1, 1     | t1 = 0              | 0 + 1                        | t1 = 1           | 0x20    |
| 9    | 0x20 | jal zero, -24      |                     | PC + (-24) = 0x08            | x0 (ignored)     | 0x08    |
| 10   | 0x08 | bge t1, a1, +28    | t1 = 1, a1 = 3      | 1 >= 3? no                   | none             | 0x0C    |
| 11   | 0x0C | slli t2, t1, 2     | t1 = 1              | 1 << 2 = 4                   | t2 = 4           | 0x10    |
| 12   | 0x10 | add t2, a0, t2     | a0 = 0x100, t2 = 4  | 0x104                        | t2 = 0x104       | 0x14    |
| 13   | 0x14 | lw t3, 0(t2)       | t2 = 0x104          | M[0x104] = 20                | t3 = 20          | 0x18    |
| 14   | 0x18 | add t0, t0, t3     | t0 = 10, t3 = 20    | 30                           | t0 = 30          | 0x1C    |
| 15   | 0x1C | addi t1, t1, 1     | t1 = 1              | 2                            | t1 = 2           | 0x20    |
| 16   | 0x20 | jal zero, -24      |                     | 0x08                         |                  | 0x08    |
| 17   | 0x08 | bge t1, a1, +28    | t1 = 2, a1 = 3      | 2 >= 3? no                   |                  | 0x0C    |
| 18   | 0x0C | slli t2, t1, 2     | t1 = 2              | 8                            | t2 = 8           | 0x10    |
| 19   | 0x10 | add t2, a0, t2     |                     | 0x108                        | t2 = 0x108       | 0x14    |
| 20   | 0x14 | lw t3, 0(t2)       | t2 = 0x108          | M[0x108] = 30                | t3 = 30          | 0x18    |
| 21   | 0x18 | add t0, t0, t3     | t0 = 30, t3 = 30    | 60                           | t0 = 60          | 0x1C    |
| 22   | 0x1C | addi t1, t1, 1     | t1 = 2              | 3                            | t1 = 3           | 0x20    |
| 23   | 0x20 | jal zero, -24      |                     | 0x08                         |                  | 0x08    |
| 24   | 0x08 | bge t1, a1, +28    | t1 = 3, a1 = 3      | 3 >= 3? YES, taken           |                  | 0x24    |
| 25   | 0x24 | addi a0, t0, 0     | t0 = 60             | 60                           | a0 = 60          | 0x28    |
| 26   | 0x28 | jalr zero, 0(ra)   | ra                  | PC = ra                      |                  | ra      |

Twenty-six instructions executed for a 3-element array: 2 setup, 3 x 7 loop
body, 1 exit branch, 2 return. The result 60 = 10 + 20 + 30 is in a0. This
table is exactly what your testbench should print, and exactly what a
reference model produces; comparing the two is how you will debug your core.

Note the byte addresses: arr[1] is at 0x104, not 0x101, because each `int`
is 4 bytes. The `slli t2, t1, 2` (multiply by 4) is the compiler doing that
scaling explicitly because RISC-V has no scaled addressing mode.

---

## 14. Pitfalls

1. **B and J immediates.** The single most common bug in student cores. Bit
   0 is implied zero, bit 11 (B) or bit 11 (J) is in an unexpected place, and
   sign extension must use instruction bit 31. Copy the `imm_gen` module
   above exactly, then test it with the three examples of section 7 before
   connecting anything else.

2. **Branch offset is relative to the branch, not the next instruction.**
   Some ISAs (ARM) compute PC-relative offsets from PC + 8. RISC-V uses the
   address of the branch itself. If your loop jumps one instruction too far,
   check this.

3. **Store operand order.** `sw rs2, imm(rs1)`: data in rs2, base in rs1.
   The datapath must send `rs2` to the data memory's write-data port and
   `rs1` to the ALU for the address.

4. **Writing to x0.** Your register file must ignore writes to x0 (or always
   read 0). `jal zero, offset` and `addi zero, zero, 0` (nop) both target
   x0 and will corrupt it in a naive register file.

5. **jalr with rd == rs1.** `jalr ra, 0(ra)` must jump to the *old* ra and
   then write PC + 4 into ra. Read before write. In a single-cycle datapath
   this is automatic; in a pipeline it is automatic too as long as you do
   not add a shortcut.

6. **slti vs sltiu with negative immediates.** `sltiu` sign-extends the
   immediate before the unsigned compare. `sltiu t0, t1, -1` sets t0 if t1
   is not 0xFFFFFFFF. This is intentional but surprising.

7. **Shifts by more than 31.** `sll` uses only rs2[4:0]. Shifting by 32
   shifts by 0. If your Verilog does `a << b` with b 32 bits wide it will
   produce 0 for b = 32, which is wrong. Slice: `a << b[4:0]`.

8. **The lui/addi carry.** Loading 0x12345FFF needs `lui 0x12346`, not
   `lui 0x12345`. If you write your own assembler, handle bit 11 of the low
   part.

9. **Assuming `li` is one instruction.** For a constant outside -2048..2047
   it is two. Counting cycles or addresses in a hand-written program by
   assuming one instruction per line will be off.

10. **Forgetting that funct7 bit 30 matters for srai/sub only.** Do not
    decode all 7 bits of funct7 with a full comparison for every R-type
    instruction; only bit 30 changes in RV32I. Decoding more bits wastes
    gates and, worse, may reject M-extension instructions later.

---

## 15. Exercises

### Easy

**E1.** Assemble `addi sp, sp, -16`.

*Answer:* I-type. imm = -16 = 111111110000 (12 bits: 16 = 000000010000,
invert 111111101111, add 1 = 111111110000). rs1 = rd = sp = x2 = 00010.
funct3 = 000, opcode = 0010011. `111111110000 00010 000 00010 0010011` =
`1111 1111 0000 0001 0000 0001 0001 0011` = 0xFF010113.

**E2.** What does `xori a0, a0, -1` compute? What pseudo-instruction is it?

*Answer:* -1 sign-extends to 0xFFFFFFFF; XOR with all ones inverts every
bit. It is `not a0, a0`.

**E3.** Disassemble `0x00A12223`. (Low 7 bits first.)

*Answer:* `0000 0000 1010 0001 0010 0010 0010 0011`. opcode = 0100011 =
store. funct3 = bits [14:12] = 010 = word. rs1 = bits [19:15] = 00010 =
sp. rs2 = bits [24:20] = 01010 = a0. imm[11:5] = bits [31:25] = 0000000,
imm[4:0] = bits [11:7] = 00100 = 4. So `sw a0, 4(sp)`.

**E4.** Which register holds the return value of a function? Which holds the
address to return to? Which of them must a called function preserve?

*Answer:* a0 holds the return value. ra holds the return address. Neither is
callee-saved: a function may (and does) overwrite a0, and if it calls
another function it must save ra itself. The s-registers and sp are the
callee-saved ones.

### Medium

**M1.** Write the RV32I assembly for `bgt a0, a1, label` and `ble a0, a1,
label` using only real instructions.

*Answer:* `bgt a0, a1, label` = `blt a1, a0, label` (a0 > a1 is the same as
a1 < a0). `ble a0, a1, label` = `bge a1, a0, label`.

**M2.** Assemble `bne t0, t1, +12` and `jal ra, -4096`.

*Answer:* bne: B-type, funct3 = 001. +12 = 0000000001100. imm[12]=0,
imm[11]=0, imm[10:5]=000000, imm[4:1]=0110. rs1 = t0 = 00101, rs2 = t1 =
00110. `0 000000 00110 00101 001 0110 0 1100011` = `0000 0000 0110 0010
1001 0110 0110 0011` = 0x00629663.

jal: J-type. -4096 in 21 bits: 4096 = bit 12 set = 000000001000000000000;
negate = 111111111000000000000. imm[20]=1, imm[19:12]=11111111, imm[11]=0,
imm[10:1]=0000000000. Reading 111111111000000000000 again: bit 20 = 1, bits
19..13 = 1111111, bit 12 = 1, bits 11..0 = 0. So imm[19:12] = 11111111,
imm[11] = 0, imm[10:1] = 0000000000. rd = ra = 00001. `1 0000000000 0
11111111 00001 1101111` = `1000 0000 0000 1111 1111 0000 1110 1111` =
0x800FF0EF.

**M3.** The array-sum program uses `slli` then `add` to compute the address,
then `lw` with offset 0: three instructions per element just for the
address and load. Rewrite the loop to use a running pointer instead of an
index so the loop body is 4 instructions. What changes in the exit
condition?

*Answer:*

```
sum_array:
    addi  t0, zero, 0        # sum = 0
    slli  t1, a1, 2          # t1 = n * 4
    add   t1, a0, t1         # t1 = end pointer = arr + n*4
loop:
    bge   a0, t1, done       # if p >= end goto done (unsigned would be safer: bgeu)
    lw    t3, 0(a0)          # t3 = *p
    add   t0, t0, t3         # sum += t3
    addi  a0, a0, 4          # p += 4
    j     loop
done:
    mv    a0, t0
    ret
```

Loop body is now bge, lw, add, addi, j = 5 including the branch and jump,
4 "work" instructions. The exit compares the pointer to a precomputed end
pointer. Since addresses are unsigned, `bgeu` is strictly more correct than
`bge` (matters only if the array crosses 0x80000000).

**M4.** A 32-bit constant 0x0000ABCD must be loaded into a5. Show the
`lui`/`addi` pair, including the sign adjustment if needed.

*Answer:* Low 12 bits = 0xBCD. Bit 11 of 0xBCD is 1 (0xBCD = 1011 1100 1101),
so as a signed 12-bit value it is 0xBCD - 0x1000 = -0x433 = -1075. Adjust
upper: 0x0000A + 1 = 0x0000B. So `lui a5, 0xB` then `addi a5, a5, -1075`.
Check: 0xB000 - 1075 = 45056 - 1075 = 43981 = 0xABCD. Correct.

### Hard

**H1.** Write a complete RV32I function `strlen(char *s)` that returns the
length of a NUL-terminated string in a0. Then count the instructions
executed for the string "abc".

*Answer:*

```
strlen:
    mv    t0, a0             # t0 = start
loop:
    lbu   t1, 0(a0)          # t1 = *p (unsigned byte)
    beqz  t1, done           # if *p == 0 goto done
    addi  a0, a0, 1          # p++
    j     loop
done:
    sub   a0, a0, t0         # length = p - start
    ret
```

For "abc": mv (1), then 3 iterations of lbu/beqz/addi/j (12), then the
final lbu/beqz that exits (2), then sub, ret (2). Total 17. Note `lbu` not
`lb`: characters above 127 must not sign-extend to a negative number,
although for the zero test it would not matter.

**H2.** The B-type immediate places imm[11] in instruction bit 7. Suppose a
designer proposed instead to simply shift the S-type immediate left by one
(so instruction bits [31:25] hold imm[12:6] and bits [11:7] hold imm[5:1]).
Explain, counting wires, why the RISC-V choice makes the immediate generator
cheaper.

*Answer:* In the RISC-V scheme, compare the S and B decodings:
S: imm[10:5] = instr[30:25], imm[4:1] = instr[11:8], sign = instr[31].
B: imm[10:5] = instr[30:25], imm[4:1] = instr[11:8], sign = instr[31].
Ten immediate bits plus the sign come from identical instruction bits in
both formats; only imm[0] (instr[7] in S; constant 0 in B) and imm[11]
(sign-copy in S; instr[7] in B) differ. So the S/B mux is 2 bits wide. In
the proposed shifted scheme, every one of the 12 immediate bits would come
from a different instruction bit in B versus S (each shifted by one
position), so the mux would be 12 bits wide, plus the sign would still be
instr[31]. Twelve 2:1 muxes versus two. Also, in the RISC-V scheme the sign
bit is instr[31] in every format, so sign extension needs zero muxes; in
the shifted scheme it is still instr[31], so that part is equal. Net: RISC-V
saves ten 2-input muxes and, more importantly, keeps the fan-out on the
instruction register lower and the immediate path shorter.

**H3.** Implement `mul` in software using only RV32I (shift-and-add), as a
function taking a0 and a1 and returning the low 32 bits in a0. Do not worry
about speed.

*Answer:*

```
mul32:
    addi  t0, zero, 0        # result = 0
    addi  t1, zero, 32       # 32 iterations
loop:
    andi  t2, a1, 1          # t2 = low bit of multiplier
    beqz  t2, skip
    add   t0, t0, a0         # result += multiplicand
skip:
    slli  a0, a0, 1          # multiplicand <<= 1
    srli  a1, a1, 1          # multiplier >>= 1
    addi  t1, t1, -1
    bnez  t1, loop
    mv    a0, t0
    ret
```

Because everything wraps modulo 2^32, this gives the same low 32 bits for
signed and unsigned inputs, which is exactly the definition of `mul`.

---

## 16. Where this shows up in a real chip

The decoder of every RISC-V core is a direct transcription of the tables in
sections 3 and 4: a `case` on opcode, then on funct3, then on bit 30. The
immediate generator of section 6 is a module with that name in nearly every
open-source core (look for `imm_gen`, `immgen`, or `ImmGen` in the Shakti,
CVA6, Ibex, or PicoRV32 repositories). Compiler engineers at companies like
SiFive and at IIT Madras spend their days on exactly the pseudo-instruction
expansions and lui/addi sign adjustments of section 5, because a wrong
relocation in the linker breaks every program. The ABI table of section 2
is what makes a binary built by GCC on one company's RISC-V core run on
another's: both compilers agree that arguments are in a0 to a7 and that s0
to s11 survive calls. When a verification engineer writes a random
instruction generator (04-verification/01-why-verification.md), the six
formats are the six generator templates, and the sign-extension rules are
the first thing the checker verifies. The 40 instructions of RV32I are small
enough to know by heart, and the engineers who do know them by heart are the
ones who find bugs in a waveform in minutes rather than days.
