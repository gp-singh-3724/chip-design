# What is a computer

**What you will learn:** what "stored program" really means, how a processor
repeats fetch-decode-execute forever, why registers and memory are different
things, what an Instruction Set Architecture (ISA) is and why it is a contract,
where RISC-V came from and why it matters to an Indian designer, and how a
line of C becomes bits that flip gates.

**Prerequisites:** binary and hexadecimal numbers
(01-foundations/01-number-systems.md), the idea of a register and a clock
(01-foundations/05-sequential-logic.md), and a rough idea of what a
multiplexer and an adder are (01-foundations/04-combinational-building-blocks.md).
You do not need to know any Verilog yet for this document.

---

## 1. The problem a computer solves

Everything you built in the foundations section was a *fixed function*
circuit. A 4-bit adder adds. A traffic light FSM (finite state machine) cycles
through its states. If you want the adder to subtract, you build a different
circuit. If you want the traffic light to add a pedestrian phase, you redraw
the state diagram, re-synthesise, and re-fabricate. On a real chip that costs
months and crores of rupees.

The question that started the whole field in the 1940s was:

> Can we build ONE circuit that does DIFFERENT things depending on data we
> load into it, without rewiring anything?

The answer is yes, and the trick is to treat *instructions as data*. Instead
of wiring the sequence of operations into the hardware, you write the sequence
of operations into memory, as numbers, and build hardware whose only fixed job
is: "read the next number from memory, interpret it as a command, do it,
repeat."

That hardware is a **processor** (also called a CPU, central processing unit).
The numbers in memory are a **program**. The idea that programs live in the
same kind of memory as data, and can be changed without touching the wiring,
is the **stored program concept**. It is credited to John von Neumann's 1945
report on the EDVAC, although Eckert, Mauchly, Turing and others had the idea
around the same time.

A useful way to think about it:

| Fixed-function circuit         | Stored-program computer               |
|--------------------------------|----------------------------------------|
| Behaviour is in the wiring     | Behaviour is in the memory contents    |
| Change = new chip              | Change = new bytes in memory           |
| Very fast, very efficient      | Slower, more general                   |
| Example: a UART, an adder      | Example: the CPU in your phone         |

Modern chips contain both. A phone SoC (System on Chip) has several
stored-program processors *and* dozens of fixed-function blocks (video
decoders, radio modems, image pipelines). Knowing when to use which is a
large part of what an architect does. But the processor is the piece that
makes the rest programmable, so it is the piece we study first.

---

## 2. The three things every computer has

Strip any computer down and you find three parts connected by wires:

```
            +-------------------+
            |     PROCESSOR     |
            |  (datapath +      |
            |   control)        |
            +---------+---------+
                      |
          address     |     data
       ---------------+--------------
       |                            |
+------v-------+            +-------v-------+
|    MEMORY    |            |  INPUT/OUTPUT |
| (instructions|            |  (keyboard,   |
|  and data)   |            |   screen,     |
+--------------+            |   UART, GPIO) |
                            +---------------+
```

1. **Memory** is a big array of numbered boxes. Each box holds one byte
   (8 bits). The box number is the **address**. Give memory an address and it
   gives you back the byte stored there (a **read**); give it an address and
   a byte and it stores it (a **write**). Memory does not know or care whether
   a byte is part of a program, a picture, or a temperature reading. It is
   just bytes.

2. **The processor** reads instructions from memory, one after another, and
   carries them out. Internally it has a small number of very fast storage
   locations called **registers**, an arithmetic and logic unit (**ALU**) that
   does the actual adding and comparing, and a **control unit** that looks at
   each instruction and decides which wires to activate.

3. **Input/Output (I/O)** is everything else: the way the computer talks to
   the outside world. From the processor's point of view I/O devices usually
   look like special memory addresses (we will see this idea, called
   memory-mapped I/O, in 05-memory-hierarchy.md).

Everything you will build in lessons 08 and 09 is the processor box. Memory
you will model as a Verilog array. I/O you will add in lesson 06 (the UART)
and in 06-soc-and-beyond.md.

---

## 3. Von Neumann versus Harvard

There are two classic ways to wire memory to the processor.

### 3.1 Von Neumann: one memory for everything

```
                +-----------+
                | PROCESSOR |
                +-----+-----+
                      |  one bus: address + data
                +-----v-----+
                |  MEMORY   |  <- instructions AND data live here
                +-----------+
```

One memory holds both the program and the data. One set of wires (a **bus**)
connects it to the processor. This is simple and flexible: a program can even
write new instructions into memory and then run them (this is how a compiler
or a JIT works, and also how a virus works).

The cost is the **von Neumann bottleneck**: in one clock cycle the processor
can either fetch an instruction OR read/write data, not both, because there
is only one path to memory.

### 3.2 Harvard: separate instruction and data memories

```
+-------------+          +-----------+          +-------------+
| INSTRUCTION |  <------ | PROCESSOR | ------>  |    DATA     |
|   MEMORY    |  addr/   +-----------+  addr/   |   MEMORY    |
+-------------+  instr                 data     +-------------+
```

Two memories, two buses. The processor can fetch the next instruction while
it is simultaneously loading data for the current one. This is exactly what a
pipelined processor wants (04-pipelining.md), and it is what you will build:
your single-cycle CPU in 03-single-cycle-datapath.md has a separate
instruction memory and data memory.

### 3.3 What real chips do

Almost every modern processor is **von Neumann at the outside, Harvard on the
inside**. There is one big unified main memory (DRAM), but the processor has
a separate **instruction cache** (I-cache) and **data cache** (D-cache)
sitting between itself and that memory. The caches give it the Harvard-style
parallel access; the unified DRAM gives it von Neumann flexibility. This is
sometimes called a "modified Harvard architecture". Small microcontrollers
(the chips inside a washing machine or a keyboard) are often true Harvard,
with program in flash and data in SRAM (static random access memory), on
separate buses.

---

## 4. Registers versus memory

This distinction confuses every software person the first time. In Python
you have "variables" and that is it. In hardware there are two very different
kinds of storage, and the difference drives everything about how instructions
are designed.

| Property         | Registers                     | Memory                        |
|------------------|-------------------------------|-------------------------------|
| How many         | Very few (RISC-V has 32)      | Millions to billions of bytes |
| Where            | Inside the processor          | Outside, separate chip(s)     |
| Access time      | Same clock cycle, well under 1 ns | 10s to 100s of ns for DRAM |
| How addressed    | By a 5-bit number in the instruction | By a 32 or 64-bit address computed at run time |
| What they hold   | Values being worked on right now | Everything else             |
| Built from       | Flip-flops (see 01-foundations/05) | SRAM or DRAM cells (see 05-memory-hierarchy.md) |

A register is a group of flip-flops, one per bit. A 32-bit register is 32
flip-flops sharing a clock and a write-enable. A **register file** is a
collection of such registers plus multiplexers so you can pick which one to
read or write by number. You will build one in lesson 05.

Why not just use memory for everything? Because memory is slow and far away.
Reading a value from DRAM takes on the order of 100 clock cycles at modern
speeds. If every `a + b` had to go to memory for `a`, for `b`, and to write
the result, the processor would spend 99 percent of its time waiting.
Registers are the processor's "hands": the few things it is holding right
now. Memory is the "shelf".

The consequence for the instruction set is the **load/store principle**:
arithmetic instructions only ever operate on registers. To use a value from
memory you first **load** it into a register, work on it, then **store** it
back. RISC-V is a strict load/store architecture. The x86 architecture in
your laptop is not (an x86 `add` can take one operand straight from memory),
and that difference is a big part of the CISC versus RISC story in section 9.

---

## 5. The fetch-decode-execute cycle

Here is the entire job of a processor, as an infinite loop:

```
forever:
    instruction = memory[PC]          # 1. FETCH
    fields      = split_bits(instruction)   # 2. DECODE
    do what the fields say            # 3. EXECUTE
    PC = PC + 4  (or a jump target)   # 4. advance
```

**PC** is the **program counter**: a register that holds the address of the
instruction currently being executed. It is the single most important
register in the machine, because it is the only thing that gives the machine
a notion of "where am I in the program".

Let us walk through one iteration in detail on a machine whose instructions
are 4 bytes (32 bits) wide, like RV32I.

```
                          +----------------------------+
      +----+  address     |        INSTRUCTION         |  32-bit
      | PC |------------->|          MEMORY            |------------+
      +----+              +----------------------------+            |
        ^                                                           |
        |  PC + 4                                                   v
        +----------[ +4 ]------------------------------+  +--------------+
                                                       |  |   DECODE     |
                                                       |  |  which op?   |
                                                       |  |  which regs? |
                                                       |  +------+-------+
                                                       |         |
                                              +--------+---------v--------+
                                              |         EXECUTE           |
                                              |  read regs -> ALU -> write|
                                              +---------------------------+
```

**Fetch.** The PC drives the address input of instruction memory. Memory
answers with the 32 bits stored at that address. Those 32 bits *are* the
instruction.

**Decode.** The 32 bits are not a mysterious blob. They are chopped into
fixed fields: some bits say *what* to do (the opcode), some say *which
registers* to use, some hold a small constant. Decoding means routing those
fields to the right places: register numbers go to the register file's read
ports, the opcode goes to the control unit, which sets the ALU's operation
and the multiplexer selects.

**Execute.** The register file outputs the two values named by the
instruction. The ALU combines them. The result is written back into the
register named as the destination, or used as a memory address, or used to
decide whether to branch.

**Advance.** Normally PC becomes PC + 4 (the next instruction is 4 bytes
further on). For a branch or jump, PC becomes some other address, which is
how loops and function calls work.

In the single-cycle processor of 03-single-cycle-datapath.md, all four steps
happen in one clock cycle. In the pipelined one of 04-pipelining.md, they are
spread over five cycles but overlapped so that a new instruction still
finishes every cycle.

### 5.1 A tiny worked example

Suppose memory holds this at addresses 0, 4, 8:

```
address   contents (hex)   meaning
0x0000    0x00500513       addi a0, zero, 5     # a0 = 0 + 5
0x0004    0x00700593       addi a1, zero, 7     # a1 = 0 + 7
0x0008    0x00B50533       add  a0, a0, a1      # a0 = a0 + a1
```

Trace:

| Cycle | PC   | Fetched     | Decoded as           | Effect          | Next PC |
|-------|------|-------------|----------------------|-----------------|---------|
| 1     | 0x00 | 0x00500513  | addi a0, zero, 5     | a0 = 5          | 0x04    |
| 2     | 0x04 | 0x00700593  | addi a1, zero, 7     | a1 = 7          | 0x08    |
| 3     | 0x08 | 0x00B50533  | add a0, a0, a1       | a0 = 12         | 0x0C    |

After three cycles register `a0` holds 12. Nothing in the hardware "knows"
this program computes 5 + 7. The hardware only knows how to fetch a word,
split it into fields, and follow the fields. The *meaning* is entirely in the
bits we put in memory. That is the stored program concept in action.

---

## 6. Instructions are bit patterns

Take the third instruction, `add a0, a0, a1`, encoded as `0x00B50533`. Write
it out in binary and chop it into fields:

```
hex:    0    0    B    5    0    5    3    3
bin:  0000 0000 1011 0101 0000 0101 0011 0011

bit:  31      25 24  20 19  15 14 12 11   7 6      0
     +---------+------+------+-----+------+---------+
     | 0000000 | 01011| 01010| 000 | 01010| 0110011 |
     +---------+------+------+-----+------+---------+
       funct7    rs2    rs1   funct3  rd    opcode
       "add,      x11    x10   "add"   x10   "R-type
        not sub"  = a1   = a0          = a0   arithmetic"
```

Six fields. Reading them:

- `opcode = 0110011` means "register-register arithmetic". The control unit
  sees this and knows: read two registers, feed them to the ALU, write the
  result to a register, do not touch memory.
- `funct3 = 000` together with `funct7 = 0000000` selects "add" within that
  group (`funct7 = 0100000` would mean "sub").
- `rs1 = 01010` = 10, so source register 1 is x10, whose friendly name is
  `a0`.
- `rs2 = 01011` = 11, so source register 2 is x11 = `a1`.
- `rd = 01010` = 10, so the destination is x10 = `a0`.

Every single instruction in the machine is a pattern like this. The
**assembler** is just a program that turns the text `add a0, a0, a1` into
`0x00B50533`. The **disassembler** does the reverse. Once you have done it
by hand three or four times (02-risc-v-isa.md walks you through several) the
mystery disappears entirely.

Notice one thing that will matter enormously when you build hardware: the
register fields `rs1`, `rs2`, and `rd` are in the *same bit positions* for
every instruction type that uses them. That is not an accident. It means the
register file's address inputs can be wired directly to bits [19:15],
[24:20], and [11:7] of the instruction with no multiplexer and no decoding
delay. The people who designed RISC-V were thinking about the datapath when
they laid out the bits. You will appreciate this in 03-single-cycle-datapath.md.

---

## 7. What an ISA is, and why it is a contract

The **Instruction Set Architecture (ISA)** is the complete specification of:

- what registers exist and how wide they are,
- what instructions exist, what each one does, and how each is encoded in
  bits,
- how memory is addressed and in what byte order,
- what happens on errors, interrupts, and at reset,
- privilege levels (which instructions are allowed for the operating system
  versus ordinary programs).

The ISA says nothing about *how* the hardware achieves this. It does not say
whether the processor is single-cycle or pipelined, whether it has a cache,
how many transistors it uses, or what clock frequency it runs at. Those are
**microarchitecture** decisions.

That separation is the whole point. The ISA is a **contract between software
and hardware**:

- Software (compilers, operating systems, applications) promises to only use
  instructions in the ISA, with the documented meanings.
- Hardware promises that any implementation, however it is built inside,
  will produce exactly the documented results.

Because of this contract, a program compiled in 2005 for an Intel Pentium 4
still runs on a 2025 Intel Core Ultra, even though not one transistor of the
internal design is the same. Both chips implement the x86-64 ISA. Likewise
the tiny 2-stage RISC-V core you build in lesson 09 and a 20-stage
out-of-order server core from SiFive or Ventana run the *same* binary,
because both implement RV32I or RV64GC.

An analogy: the ISA is like the rules of cricket. A village team and the
Indian national team play by the same rules, and a scorecard from one game is
meaningful to someone who watched the other. How each team trains, what
equipment they use, what strategy they follow, that is "microarchitecture".

For a chip designer this matters in a very practical way. When you are asked
to "build a RISC-V core", the ISA document tells you exactly what "correct"
means. You can write a testbench that compares your core against a reference
model (a simple Python or C simulator of the ISA) instruction by
instruction. If they disagree, your core is wrong. That kind of golden
reference is a luxury most hardware designers do not have.

---

## 8. Levels of abstraction: from C to gates

You are learning a discipline that spans an enormous range of scales. Here is
the ladder, top to bottom, with the same example carried all the way down.

### Level 1: High-level language (C)

```c
int add_two(int x, int y) {
    return x + y;
}
```

Says *what* to compute. Says nothing about registers or memory.

### Level 2: Assembly language (RISC-V)

```
add_two:
    add  a0, a0, a1     # a0 = a0 + a1 (RISC-V convention: args in a0, a1;
    ret                 #   return value in a0)
```

Produced by the compiler. Human-readable names for machine instructions. Now
we have committed to a specific ISA and its register conventions: the first
two integer arguments arrive in `a0` and `a1`, the result goes back in `a0`,
and `ret` jumps back to whoever called us.

### Level 3: Machine code

```
address    bits (hex)    binary
0x0000     0x00B50533    00000000101101010000010100110011   add a0,a0,a1
0x0004     0x00008067    00000000000000001000000001100111   ret
```

Produced by the assembler. This is what actually sits in memory. `ret` is
not a real instruction; it is an alias for `jalr x0, 0(x1)` ("jump to the
address in register x1"), which is why its encoding does not look like an
"add".

### Level 4: Microarchitecture

The block diagram of a specific processor that can execute those bits:
program counter, instruction memory, register file, ALU, control unit,
multiplexers, and the wires between them. For `add a0, a0, a1`, the
microarchitecture must, in some order, route x10 and x11 out of the register
file, set the ALU to "add", and write the ALU output back to x10. Whether
that happens in one cycle or five is a microarchitecture choice.
03-single-cycle-datapath.md and 04-pipelining.md are entirely about this
level.

### Level 5: Register-transfer level (RTL), in Verilog

```verilog
// A fragment of what the datapath does for an R-type add.
always @(posedge clk) begin
    if (reg_write)
        regs[rd] <= alu_result;   // regs[10] <= regs[10] + regs[11]
end
```

Text that describes the microarchitecture precisely enough that a tool can
turn it into gates. This is the level where you spend most of your working
life as a "front end" designer.

### Level 6: Gates

The synthesis tool turns the RTL into a netlist of AND, OR, XOR, NAND, and
flip-flop cells from a standard cell library. The 32-bit adder inside the ALU
becomes a few hundred gates. The register file becomes 32 x 32 = 1024
flip-flops plus read multiplexers.

### Level 7: Transistors and layout

Each gate is a handful of MOSFETs (metal-oxide-semiconductor field-effect
transistors) drawn as rectangles of polysilicon and metal. Place and route
tools arrange them and connect them with wires. The output is a GDSII file
that the fab (fabrication plant) uses to make masks. See 05-physical-design.

### The ladder as a picture

```
   C source           int add_two(int x, int y) { return x + y; }
        |  compiler
   Assembly           add a0, a0, a1 ; ret
        |  assembler
   Machine code       0x00B50533 0x00008067
        |  ISA contract (this is the line hardware cannot see above)
   Microarchitecture  PC -> IMEM -> regfile -> ALU -> regfile
        |  designer writes
   RTL (Verilog)      always @(posedge clk) regs[rd] <= alu_result;
        |  synthesis
   Gates              AND / OR / XOR / DFF netlist
        |  place and route
   Transistors        polygons in GDSII
        |  fab
   Silicon            a chip
```

Every arrow is a tool or a person. A compiler engineer works at the top. A
physical design engineer works at the bottom. A processor designer works
across the middle three, and must understand the neighbours on both sides.
The ISA line is the one place where the two halves of the world agree not to
look at each other's internals.

---

## 9. CISC versus RISC: a short history

In the 1960s and 1970s, memory was extremely expensive and compilers were
poor. Designers responded by making instruction sets rich: a single
instruction might load two values from memory, multiply them, add to a third
memory location, and update three pointers. The idea was that a "high level"
instruction set would close the gap to high-level languages and save memory.
The DEC VAX had an instruction to evaluate a polynomial. The Intel 8086 (the
ancestor of x86) has instructions of varying length from 1 to 15 bytes, with
dozens of addressing modes. This style was later named **CISC (Complex
Instruction Set Computer)**.

By the early 1980s three things had changed:

1. Measurements showed that compilers barely used the fancy instructions.
   Most executed instructions were simple loads, stores, adds, and branches.
2. The complex instructions made the hardware slower for *everyone*, because
   the control logic to decode variable-length, multi-step instructions sat
   on the critical path.
3. Chip area was becoming cheap enough to spend on on-chip registers and
   caches instead.

John Cocke at IBM (the 801 project), David Patterson at Berkeley (the RISC-I
and RISC-II chips), and John Hennessy at Stanford (MIPS) independently argued
for the opposite: **RISC (Reduced Instruction Set Computer)**. The principles:

- Fixed-length, regular instruction encodings so decoding is trivial.
- Load/store: only loads and stores touch memory; everything else is
  register-to-register.
- Many general-purpose registers (32 rather than 8).
- Simple instructions that each take about one cycle, so the hardware can be
  pipelined (04-pipelining.md).
- Rely on the compiler to combine simple instructions rather than on
  hardware to implement complex ones.

RISC won decisively in every new architecture designed after 1985: MIPS,
SPARC, ARM, PowerPC, Alpha, and RISC-V. The x86 survived by being
enormously successful commercially and by a clever trick: modern x86 chips
translate CISC instructions into RISC-like "micro-ops" inside the chip and
then execute *those* with a RISC-style pipeline. So even x86 is RISC on the
inside. ARM, the RISC ISA in essentially every phone, has over 250 billion
chips shipped.

For a learner the lesson is: RISC makes the hardware understandable. You can
build a working RISC-V processor in a few hundred lines of Verilog. An x86
decoder alone is many thousands of lines and full of historical accidents.

---

## 10. Why RISC-V

**RISC-V** (pronounced "risk five") is an ISA designed at the University of
California, Berkeley, starting in 2010 by Krste Asanovic, Andrew Waterman,
Yunsup Lee, and David Patterson. The "V" is the Roman numeral: it is the
fifth RISC design from Berkeley. Since 2015 it has been governed by RISC-V
International, a non-profit based in Switzerland.

Three properties make it the right ISA to learn and to build with.

### 10.1 Open

The specification is published under a permissive licence. Anyone can build
a RISC-V processor, sell it, and call it RISC-V (subject to passing the
compatibility tests) without paying anyone or asking permission. Compare:

- To build an ARM core you need an architecture licence from Arm Ltd, which
  costs millions of dollars and comes with contractual limits. Only a handful
  of companies (Apple, Qualcomm, Samsung, Nvidia) have one.
- To build an x86 core you effectively cannot; Intel and AMD hold the
  patents and cross-licence only with each other.

For a student, "open" means the full spec is a free PDF you can read tonight,
the toolchain (GCC, LLVM, GDB, QEMU, Spike) is free and mature, and there are
dozens of open-source cores of every size on GitHub to learn from.

### 10.2 Modular

RISC-V is built as a small mandatory **base** plus optional **extensions**:

| Name  | What it adds                                       | Mandatory? |
|-------|----------------------------------------------------|------------|
| RV32I | 32-bit integer base: 40 instructions               | yes (or RV64I / RV32E) |
| M     | integer multiply and divide                        | no         |
| A     | atomic memory operations (for multicore locks)     | no         |
| F     | single-precision floating point                    | no         |
| D     | double-precision floating point                    | no         |
| C     | compressed 16-bit instructions (smaller code)      | no         |
| Zicsr | control and status register access                 | no         |
| V     | vector operations (SIMD, single instruction multiple data) | no |

"RV32IMC" means "32-bit, base integer, with multiply and compressed". "RV64GC"
means 64-bit with G (= IMAFD plus Zicsr and Zifencei) plus C; that is what
Linux distributions target.

Modularity is what makes RISC-V usable for both a 10,000-gate microcontroller
and a 64-core server chip. A microcontroller implements RV32I or RV32E (16
registers instead of 32) and skips everything else. The same compiler, with
different flags, targets both. For you it means your first core only needs
to implement about 40 instructions and it is a *real, complete, useful*
RISC-V processor, not a toy subset.

### 10.3 Relevance to India

India has committed to RISC-V as a strategic direction, and there are real
Indian cores you can read about, download, and in some cases run on an FPGA
(field-programmable gate array):

- **Shakti** (IIT Madras, started 2014 under Prof. V. Kamakoti). A family of
  open-source RISC-V cores: E-class (microcontroller, 3-stage pipeline),
  C-class (5 to 6 stage in-order, runs Linux), and larger I-class and H-class
  designs. The first Shakti silicon was taped out in 2018 on Intel's 22nm
  process, and later on SCL Chandigarh's 180nm line, which is India's own
  fab. The RTL is written in Bluespec SystemVerilog and is public.
- **Vega** (C-DAC, Centre for Development of Advanced Computing,
  Thiruvananthapuram). The ET1035 (32-bit in-order), AS1061 (64-bit
  in-order), AS1161 (64-bit out-of-order), and the THEJAS32 and THEJAS64
  SoCs that put these cores on real boards. Vega is part of the Digital India
  RISC-V (DIR-V) programme launched by the Ministry of Electronics and IT in
  2022.
- **The DIR-V programme** and the India Semiconductor Mission fund
  RISC-V-based SoC development and aim for commercial silicon from Indian
  design houses. Several startups (Mindgrove, InCore Semiconductors, both
  spun out of the Shakti group) sell RISC-V SoCs and IP (intellectual
  property blocks).

The practical point: if you learn RISC-V deeply, there are Indian
institutions and companies whose work you can read line by line, contribute
to, and eventually join. That is not true of ARM or x86.

### 10.4 Industry adoption

RISC-V is not only academic. As of the mid-2020s:

- Nvidia ships over a billion RISC-V cores a year as controllers inside its
  GPUs.
- Western Digital uses RISC-V in its storage controllers.
- Qualcomm, Google (Android), Samsung, and Infineon have public RISC-V
  programmes.
- SiFive, Andes, Codasip, Ventana, Tenstorrent, and others sell RISC-V IP or
  chips, from microcontrollers to laptop and server class.

---

## 11. From C to bits: the complete worked example

Let us carry one slightly bigger program down the entire ladder so nothing is
hidden. The program: compute 5 + 7 and return it.

### 11.1 C source

```c
int main(void) {
    int x = 5;
    int y = 7;
    return x + y;
}
```

### 11.2 RISC-V assembly (what a compiler at low optimisation might emit)

```
main:
    addi  a0, zero, 5      # x lives in a0; a0 = 0 + 5
    addi  a1, zero, 7      # y lives in a1; a1 = 0 + 7
    add   a0, a0, a1       # a0 = a0 + a1 = 12 (return value goes in a0)
    ret                    # return to caller
```

Notes on what the compiler decided:
- `x` and `y` were kept in registers, never in memory. The compiler is free
  to do this because nothing else needs their addresses.
- `zero` is register x0, which is hardwired to 0. "add immediate to zero" is
  how you load a small constant.
- The return value of `main` belongs in `a0` by the RISC-V calling
  convention.
- A real compiler at `-O2` would collapse the whole thing to
  `addi a0, zero, 12` followed by `ret`, because it can fold constants. The
  hardware would run either version correctly; that is the contract.

### 11.3 Hand-assembling each instruction

**`addi a0, zero, 5`.** This is I-type (immediate). The format is:

```
bit:  31          20 19  15 14 12 11   7 6      0
     +--------------+------+-----+------+---------+
     |   imm[11:0]  | rs1  |funct3|  rd  | opcode |
     +--------------+------+-----+------+---------+
```

- opcode for "immediate arithmetic" = `0010011`
- funct3 for addi = `000`
- rd = a0 = x10 = `01010`
- rs1 = zero = x0 = `00000`
- imm = 5 = `000000000101` (12 bits)

Concatenate from bit 31 down to bit 0:

```
000000000101 00000 000 01010 0010011
```

Group into nibbles (4 bits):

```
0000 0000 0101 0000 0000 0101 0001 0011
  0    0    5    0    0    5    1    3
```

Result: `0x00500513`.

**`addi a1, zero, 7`.** Same format. rd = a1 = x11 = `01011`, imm = 7 =
`000000000111`.

```
000000000111 00000 000 01011 0010011
0000 0000 0111 0000 0000 0101 1001 0011
  0    0    7    0    0    5    9    3
```

Result: `0x00700593`.

**`add a0, a0, a1`.** R-type, as shown in section 6: `0x00B50533`.

**`ret`.** This is the pseudo-instruction for `jalr x0, 0(x1)`: jump to the
address held in x1 (the return address register `ra`), and do not save a
return address (destination x0 is discarded). I-type with opcode `1100111`,
funct3 `000`, rd = x0 = `00000`, rs1 = x1 = `00001`, imm = 0.

```
000000000000 00001 000 00000 1100111
0000 0000 0000 0000 1000 0000 0110 0111
  0    0    0    0    8    0    6    7
```

Result: `0x00008067`.

### 11.4 The bytes in memory

RISC-V is **little-endian**: the least significant byte of a word is at the
lowest address. So `0x00500513` at address 0 is stored as:

```
address:  0x00  0x01  0x02  0x03  0x04  0x05  0x06  0x07 ...
byte:     0x13  0x05  0x50  0x00  0x93  0x05  0x70  0x00 ...
           ^-- addi a0,zero,5 --^   ^-- addi a1,zero,7 --^
```

If you dump the program as 32-bit words for a Verilog `$readmemh` file (which
is exactly what you will do in 03-single-cycle-datapath.md), it looks like:

```
00500513
00700593
00B50533
00008067
```

### 11.5 What the hardware does, cycle by cycle

On a single-cycle machine:

| Cycle | PC | Instruction | Control unit sets | ALU computes | Writes |
|---|---|---|---|---|---|
| 1 | 0x0 | addi a0,zero,5 | ALUSrc=imm, ALUop=add, RegWrite=1 | 0 + 5 = 5 | x10 = 5 |
| 2 | 0x4 | addi a1,zero,7 | ALUSrc=imm, ALUop=add, RegWrite=1 | 0 + 7 = 7 | x11 = 7 |
| 3 | 0x8 | add a0,a0,a1 | ALUSrc=reg, ALUop=add, RegWrite=1 | 5 + 7 = 12 | x10 = 12 |
| 4 | 0xC | ret | Jump=1, target = x1 + 0 | x1 + 0 | PC = x1, x0 unchanged |

Four clock cycles. Four instructions. At 100 MHz that is 40 nanoseconds. At
the gate level, cycle 3 is: 32 flip-flops in the PC change on the clock edge,
their outputs propagate through the instruction memory's decoder and read
multiplexers, the resulting bits [19:15] and [24:20] propagate through the
register file's read multiplexers, the two 32-bit values ripple through the
ALU's adder, the sum arrives at the register file's write data input, and on
the next clock edge the 32 flip-flops of x10 capture it. Every one of those
steps is something you have already built in the foundations lessons. A
processor is not magic. It is a large, well-organised pile of the things you
already know.

---

## 12. Pitfalls

1. **Confusing the ISA with a specific chip.** "RISC-V is slow" or "ARM is
   power-efficient" are statements about particular implementations, not
   about the ISA. The same ISA can be implemented as a 2-stage
   microcontroller or a 12-wide out-of-order monster.

2. **Thinking registers are "variables".** A compiler maps variables onto
   registers when it can, but a register is a physical thing with a fixed
   width, and there are only 32. When a function has more live values than
   registers, the extras go to memory (the stack). Register allocation is
   one of the hardest compiler problems precisely because of this.

3. **Forgetting that PC advances by 4, not 1.** Memory is byte-addressed but
   RV32I instructions are 4 bytes. The address of the fifth instruction is
   16, not 5. This bites people in branch offset calculations constantly.

4. **Assuming memory is fast.** Every diagram in this document draws memory
   as a box next to the processor. In reality, a DRAM access is 50 to 100 ns
   while a register access is under 0.5 ns. The whole of
   05-memory-hierarchy.md exists because of this gap.

5. **Believing instructions "know" what they mean.** The bit pattern
   `0x00B50533` means "add" only because the control unit is wired to
   interpret opcode `0110011` that way. Feed the same bits to an ARM chip and
   it is a different instruction, or garbage. Feed data bytes to a CPU as if
   they were code and it will happily execute them (this is the root of most
   security exploits).

6. **Mixing up rs1/rs2/rd order.** In assembly `add rd, rs1, rs2` the
   destination comes first. In the encoding rd is at bits [11:7], which is
   the *right-hand* end. People wire up register file ports backwards all the
   time. Write the field positions on a sticky note.

7. **Assuming Harvard means "no self-modifying code".** It means separate
   *paths*, not necessarily separate *storage*. Most "Harvard" CPUs still
   share one DRAM and just have split caches.

---

## 13. Exercises

### Easy

**E1.** A program has 250 instructions in a straight line (no branches).
Instructions are 4 bytes. If the first instruction is at address 0x1000,
what is the address of the last instruction? What is the value of PC after
the last instruction executes (assuming it is not a jump)?

*Answer:* Last instruction is the 250th, at offset 249 x 4 = 996 = 0x3E4
from the start, so at 0x1000 + 0x3E4 = 0x13E4. After it executes, PC = 0x13E4
+ 4 = 0x13E8.

**E2.** Decode `0x00A00293` by hand. Which instruction is it, and what does it
do? (Hint: look at the low 7 bits first.)

*Answer:* Binary: `0000 0000 1010 0000 0000 0010 1001 0011`. Low 7 bits
`0010011` = immediate arithmetic (I-type). funct3 = bits [14:12] = `000` =
addi. rd = bits [11:7] = `00101` = x5 = t0. rs1 = bits [19:15] = `00000` =
x0. imm = bits [31:20] = `000000001010` = 10. So: `addi t0, zero, 10`, which
sets t0 to 10. (Assemblers write this as `li t0, 10`.)

**E3.** Name the three parts every stored-program computer has, and say in
one sentence what a "program" is in that model.

*Answer:* Processor, memory, and input/output. A program is a sequence of
numbers stored in memory that the processor interprets as instructions.

### Medium

**M1.** Assemble `addi a2, a0, -1` by hand. (You will need two's complement
for the 12-bit immediate.)

*Answer:* -1 in 12-bit two's complement = `111111111111`. rs1 = a0 = x10 =
`01010`. rd = a2 = x12 = `01100`. funct3 = `000`, opcode = `0010011`.
Concatenate: `111111111111 01010 000 01100 0010011`. Nibbles:
`1111 1111 1111 0101 0000 0110 0001 0011` = `0xFFF50613`.

**M2.** Explain why RISC-V puts rs1 and rs2 in the same bit positions in every
format that has them, in terms of the hardware in section 5.

*Answer:* The register file's read address inputs can be wired directly to
instruction bits [19:15] and [24:20] with no multiplexer. Register reads can
therefore start the instant the instruction arrives, in parallel with the
control unit decoding the opcode, instead of waiting for decode to finish
and then selecting which bits are the register numbers. This shortens the
critical path in every cycle.

**M3.** A von Neumann machine has a single memory that can do one access per
cycle. A program's instructions are, on average, 30 percent loads or stores.
What is the maximum instructions per cycle (IPC) this machine can sustain,
even with perfect pipelining? What would a Harvard machine achieve?

*Answer:* Every instruction needs one fetch access. 30 percent need a second
access for data. So 100 instructions need 130 accesses, and at one access per
cycle that is 130 cycles: IPC = 100/130 = 0.77 at best. A Harvard machine
with separate instruction and data ports can do one fetch and one data access
every cycle, so IPC = 1.0 is possible.

### Hard

**H1.** Take the four-instruction program of section 11 and rewrite it so
that `x` and `y` are stored to memory on the stack and loaded back before
the add (which is what a compiler at `-O0` actually does). Use `sp` as the
stack pointer, allocate 16 bytes, and put `x` at `sp+8` and `y` at `sp+12`.
You may use `sw` (store word) and `lw` (load word) with the syntax
`sw rs2, offset(rs1)`. You do not have to encode it, only write the assembly.
Then count how many memory accesses this version makes versus the original.

*Answer:*

```
main:
    addi  sp, sp, -16       # allocate 16 bytes on stack
    addi  t0, zero, 5
    sw    t0, 8(sp)         # x = 5 (in memory)
    addi  t0, zero, 7
    sw    t0, 12(sp)        # y = 7 (in memory)
    lw    t1, 8(sp)         # t1 = x
    lw    t2, 12(sp)        # t2 = y
    add   a0, t1, t2
    addi  sp, sp, 16        # free stack
    ret
```

Ten instructions, ten instruction fetches, plus 4 data accesses (2 stores, 2
loads) = 14 memory accesses. The original: 4 fetches, 0 data accesses = 4.
This is why compilers try so hard to keep things in registers.

**H2.** The ISA is a contract. List three things a microarchitect is free to
change without breaking the contract, and three things they are not. Then
explain how a "reference model" can be used to check a new core.

*Answer:* Free to change: number of pipeline stages; whether there is a
cache and how big; the physical implementation of the multiplier (one cycle
or many); how many instructions are issued per cycle; the clock frequency.
Not free to change: the meaning of any opcode; the width or number of
architectural registers; what value x0 reads as; byte ordering; the results
of overflow (RV32I wraps silently); the encoding of immediates. A reference
model is a simple, obviously-correct simulator of the ISA (often in C or
Python). You run the same program on the core (in Verilog simulation) and on
the model, and after every instruction compare PC and every register. The
first cycle they differ is where the core has a bug. This is called
co-simulation or "lockstep" checking and is how every serious RISC-V core is
verified.

---

## 14. Where this shows up in a real chip

Every processor design team has an "ISA owner" whose job is to know the
specification cold and to say "no" when a microarchitect proposes a shortcut
that would break the contract. At Arm this is the architecture group in
Cambridge; at RISC-V International it is the technical committees whose
meeting minutes are public. In a chip company in Bengaluru or Hyderabad, the
first weeks of a new CPU project are spent choosing exactly which ISA
extensions to implement (RV32IMC? Add F? Add the V vector extension?),
because that choice fixes what compilers can target, what the verification
plan must cover, and roughly how big the core will be. The fetch-decode-
execute loop of section 5 is literally the top-level block diagram of a
core like Shakti's E-class; open its repository and you will find modules
named `fetch`, `decode`, `execute`, and `writeback`. The bit-level encoding
of section 6 is what the decoder module implements, and the hand-assembly
you did in section 11 is exactly what the testbench for that decoder feeds
in. When you start your first job, the first thing you will be handed is the
ISA specification and told to read it. You will be ahead if you already have.
