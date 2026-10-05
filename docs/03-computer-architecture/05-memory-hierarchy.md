# Memory hierarchy and caches

**What you will learn:** why memory, not the processor, limits performance;
how an SRAM cell and a DRAM cell work at the transistor level; the
principle of locality; how a cache is organised (direct mapped, set
associative, fully associative) with the address broken into tag, index,
and offset; replacement and write policies; the three kinds of misses; how
to compute average memory access time; multi-level caches; cache coherence
(MESI) for multicore; virtual memory and the TLB; memory-mapped I/O; how a
bus with valid/ready handshaking works; and what a DRAM controller does.

**Prerequisites:** 03-single-cycle-datapath.md and 04-pipelining.md (you
should know what the MEM stage does and why a stall there hurts), the
transistor basics of 01-foundations/02-transistors-and-cmos.md, and the
memory patterns of 02-verilog/04-design-patterns.md.

---

## 1. The problem: memory is far away

In 04-pipelining.md every memory access took one cycle. That was a lie of
convenience. Here are realistic numbers for a modern processor at about 3
GHz (one cycle = 0.33 ns):

| Level                       | Size          | Latency          | Cycles at 3 GHz | Built from     |
|-----------------------------|---------------|------------------|-----------------|----------------|
| Register                    | 32 x 4 bytes  | 0.3 ns           | 1               | flip-flops     |
| L1 cache (instruction/data) | 32 to 64 KiB  | 1 ns             | 3 to 4          | SRAM           |
| L2 cache                    | 256 KiB to 2 MiB | 4 ns          | 12 to 14        | SRAM           |
| L3 cache (shared)           | 8 to 64 MiB   | 12 ns            | 35 to 40        | SRAM           |
| Main memory (DRAM)          | 4 to 64 GiB   | 80 to 100 ns     | 250 to 300      | DRAM           |
| NVMe SSD                    | 1 TiB         | 20 to 100 us     | 60,000+         | NAND flash     |
| Hard disk                   | many TiB      | 5 to 10 ms       | 20,000,000      | magnetic       |

A `lw` that goes all the way to DRAM stalls the pipeline for about 300
cycles. In that time the processor could have executed 300 instructions.
If one instruction in twenty were such a load, CPI would be 1 + 0.05 x 300
= 16. The 5-stage pipeline with all its forwarding logic would be
irrelevant.

This is the **memory wall**. Processor speed improved roughly 50 percent a
year from 1985 to 2005; DRAM latency improved about 7 percent a year. The
gap is now a factor of several hundred. Every technique in this document
exists to hide it.

The physical reason the gap exists is in the next section: the memory
cells that are fast are big, and the cells that are small are slow. You
cannot have a memory that is both large and fast, so you build a hierarchy
of small-fast and large-slow levels and arrange for most accesses to hit
the small-fast ones.

---

## 2. Two kinds of memory cell

### 2.1 SRAM: the 6-transistor cell

**SRAM (static random access memory)** stores one bit in a pair of
cross-coupled inverters, which is exactly the bistable element from
01-foundations/05-sequential-logic.md, plus two access transistors.

```
            VDD                   VDD
             |                     |
           [P1]                  [P2]
             |                     |
   BL ---[N3]--+----- Q ----+-----+---[N4]--- BLB
             |              |     |
             +---- QB ------|-----+
             |              |     |
           [N1]             |   [N2]
             |              |     |
            GND             |    GND
                            |
    WL ----+----------------+------------+
           |                             |
        gate of N3                    gate of N4
```

- P1/N1 form one inverter, P2/N2 the other. Q and QB are always opposite;
  the loop holds itself as long as power is on ("static").
- N3 and N4 are the **access transistors**, controlled by the **word line
  (WL)**. When WL is high, Q is connected to the **bit line (BL)** and QB
  to **BLB** (bit line bar).
- **Read:** precharge BL and BLB to VDD, raise WL. Whichever side holds 0
  pulls its bit line down slightly. A **sense amplifier** detects the
  small difference and produces a full-swing output. The cell is not
  disturbed (if sized correctly).
- **Write:** drive BL and BLB to the desired values (one high, one low)
  with strong drivers, raise WL. The drivers overpower the small
  inverters and flip the cell.

Six transistors per bit. A 32 KiB L1 cache is 262,144 bits, about 1.6
million transistors for the cells alone, plus decoders, sense amplifiers,
and tag logic. The cell is fast (read in under a nanosecond) because it
actively drives its bit lines. It is large because six transistors is a
lot, and it burns leakage power constantly because the inverters are
always on.

The **register file** in your processor, when synthesised for an FPGA or
an ASIC, is built either from flip-flops (larger, but multi-ported easily)
or from SRAM macros generated by a "memory compiler" tool.

### 2.2 DRAM: the 1-transistor 1-capacitor cell

**DRAM (dynamic random access memory)** stores one bit as charge on a tiny
capacitor, with a single access transistor.

```
            BL
             |
   WL ---[ N ]
             |
             +---||--- (plate, held at VDD/2)
             C
```

- **Write:** drive BL to VDD (for 1) or 0 (for 0), raise WL, the capacitor
  charges or discharges through the transistor.
- **Read:** precharge BL to VDD/2, raise WL. The capacitor shares its
  charge with the bit line. If the capacitor held VDD, the bit line rises
  slightly; if 0, it falls slightly. A sense amplifier detects the tiny
  change (tens of millivolts) and amplifies it to a full 0 or 1.
- **The read destroys the data:** after charge sharing, the capacitor
  holds VDD/2, which is neither 0 nor 1. So the sense amplifier's output
  must be written back into the cell. Every read is followed by a
  restore.
- **The capacitor leaks:** charge drains away through the transistor's
  off-state leakage in tens of milliseconds. So every row must be read and
  restored ("refreshed") periodically, typically every 64 ms. That is what
  "dynamic" means. The refresh is done by the memory controller (section
  13) and steals a few percent of bandwidth.

One transistor and one capacitor per bit. The capacitor is built as a deep
trench or a tall stack to get enough capacitance (about 20 to 30
femtofarads) in a tiny area. The cell is about 6 to 10 times smaller than
SRAM per bit, which is why you can buy 16 GiB of DRAM for the price of
a few MiB of SRAM. It is slow because the signal is tiny, the sense
amplifier takes time, the restore takes time, and the wires across a
gigabit array are long. DRAM is also built on a different manufacturing
process from logic (optimised for capacitors, not transistors), which is
why it is a separate chip and not on the same die as the processor.

| Property           | SRAM (6T)                  | DRAM (1T1C)                  |
|--------------------|----------------------------|------------------------------|
| Transistors/bit    | 6                          | 1 + capacitor                |
| Area/bit           | large                      | small (about 1/8 of SRAM)    |
| Access time        | under 1 ns                 | 10s of ns (plus 50+ ns row open) |
| Needs refresh      | no                         | yes, every 64 ms             |
| Read destructive   | no                         | yes, must restore            |
| Where used         | caches, register files, on-chip buffers | main memory (separate chips) |
| Process            | same as logic              | specialised DRAM process     |

---

## 3. Locality: why caches work at all

A cache is a small SRAM that holds a copy of recently used data from the
big slow memory. It only helps if the processor is likely to reuse what it
recently touched. Fortunately real programs are extremely predictable in
two ways:

**Temporal locality:** if you accessed address X, you will probably access
X again soon. Loop counters, stack variables, the loop body's own
instructions.

**Spatial locality:** if you accessed X, you will probably access X + 4,
X + 8, and so on soon. Arrays, structures, and straight-line code.

Measure a program and you find that 90 percent of its accesses go to
about 10 percent of its addresses. Put those addresses in a cache and the
average access time drops toward the cache's speed.

The array-sum loop from 02-risc-v-isa.md demonstrates both: the 9
instructions of the loop body are fetched again every iteration (temporal),
and the array elements are read at consecutive addresses (spatial).

Caches exploit spatial locality by moving data in **blocks** (also called
**lines**) of 32 or 64 bytes, not single words. When the processor asks
for the word at 0x1000, the cache fetches bytes 0x1000 to 0x103F. The next
15 words are then already present.

---

## 4. Cache anatomy

Every cache answers one question on every access: "is the data for this
address here, and if so, where?" The answer must come in about a cycle, so
the cache cannot search. It must *compute* where the data would be from
the address bits, look there, and check.

Three quantities describe a cache:

- **Block size** B (bytes per line). Typical: 32 or 64. Your first cache
  might use 16.
- **Number of sets** S. The address determines the set.
- **Associativity** N (ways). Each set holds N blocks. N = 1 is "direct
  mapped"; N = number of blocks is "fully associative".

Capacity C = S x N x B bytes.

The address is split into three fields:

```
   31                          12 11              4 3        0
  +-------------------------------+-----------------+----------+
  |             TAG               |      INDEX      |  OFFSET  |
  +-------------------------------+-----------------+----------+
     identifies which block          which set        which byte
     among all that map here                          within block
```

- **Offset:** log2(B) bits. Which byte within the block.
- **Index:** log2(S) bits. Which set.
- **Tag:** the remaining upper bits. Stored alongside the data so the
  cache can check that the block in this set is the one you want and not
  some other block that maps to the same set.

Each line also has a **valid bit** (1 if the line holds real data) and,
for write-back caches, a **dirty bit** (1 if the line has been modified
and must be written to memory before being evicted).

---

## 5. Direct-mapped cache: worked example

Specification: 4 KiB capacity, 16-byte blocks, direct mapped (N = 1).

- Blocks: 4096 / 16 = 256. Sets = 256 (one block per set).
- Offset: log2(16) = 4 bits.
- Index: log2(256) = 8 bits.
- Tag: 32 - 8 - 4 = 20 bits.

```
   31                     12 11         4 3    0
  +-------------------------+------------+------+
  |       TAG (20 bits)     | INDEX (8)  |OFF(4)|
  +-------------------------+------------+------+
```

Structure:

```
             +---+---------------+----------------------------------+
   set 0     | V |   tag (20)    |   data: 4 words = 16 bytes       |
   set 1     | V |   tag         |   data                           |
   ...       |   |               |                                  |
   set 255   | V |   tag         |   data                           |
             +---+---------------+----------------------------------+
                    ^                       ^
   address --index--+                       |
   address --tag--> [ == ] --+              +--- offset[3:2] selects word --> data out
                             |
   valid ------------------> [AND] ----> HIT
```

**Access 1: `lw` from 0x12345678.** Break it down:

```
0x12345678 = 0001 0010 0011 0100 0101 0110 0111 1000
offset  = bits [3:0]   = 1000            = 8   (word 2 of the block, since 8/4 = 2)
index   = bits [11:4]  = 0110 0111       = 0x67 = 103
tag     = bits [31:12] = 0001 0010 0011 0100 0101 = 0x12345
```

Look at set 103. If V = 1 and stored tag = 0x12345, **hit**: output word 2
of that line. Otherwise **miss**: fetch the 16 bytes at 0x12345670 (the
address with offset zeroed) from the next level, store them in set 103 with
tag 0x12345, set V = 1, and output word 2.

**Access 2: `lw` from 0x1234567C.** Offset = 0xC (word 3), index = 0x67,
tag = 0x12345. Same set, same tag: **hit**. This is spatial locality
paying off.

**Access 3: `lw` from 0x00ABC670.** Offset = 0, index = 0x67, tag =
0x00ABC. Same set, *different* tag: **miss**. The block for 0x12345670 is
evicted (overwritten) even though the cache has 255 other empty sets. This
is the weakness of direct mapping: two addresses that happen to share
index bits fight over one slot. If a program alternates between these two
addresses, every access misses. That is called **thrashing** and the
misses are **conflict misses**.

### 5.1 Direct-mapped cache in Verilog

A read-only (instruction) cache to make the structure concrete. Complete
and compiles with `iverilog -g2012`. The memory-side interface is a simple
request/response.

```verilog
// icache_dm.sv : direct-mapped instruction cache, 256 lines x 16 bytes = 4 KiB
module icache_dm (
    input  logic         clk, reset,
    // processor side
    input  logic [31:0]  addr,
    input  logic         req,
    output logic [31:0]  rdata,
    output logic         hit,
    // memory side: request one 16-byte block, receive it a few cycles later
    output logic         mem_req,
    output logic [31:0]  mem_addr,
    input  logic         mem_valid,
    input  logic [127:0] mem_data
);
    logic         valid [0:255];
    logic [19:0]  tag   [0:255];
    logic [127:0] data  [0:255];

    logic [3:0]  offset;
    logic [7:0]  index;
    logic [19:0] tag_in;

    assign offset = addr[3:0];
    assign index  = addr[11:4];
    assign tag_in = addr[31:12];

    assign hit = req && valid[index] && (tag[index] == tag_in);

    // select the word within the block
    always_comb
        case (offset[3:2])
            2'd0: rdata = data[index][31:0];
            2'd1: rdata = data[index][63:32];
            2'd2: rdata = data[index][95:64];
            2'd3: rdata = data[index][127:96];
        endcase

    // on a miss, request the block; on refill, store it
    assign mem_req  = req && !hit;
    assign mem_addr = {addr[31:4], 4'b0};

    integer i;
    always_ff @(posedge clk)
        if (reset) begin
            for (i = 0; i < 256; i = i + 1) valid[i] <= 1'b0;
        end else if (mem_valid) begin
            valid[index] <= 1'b1;
            tag[index]   <= tag_in;
            data[index]  <= mem_data;
        end
endmodule
```

The processor must stall while `req && !hit` until `mem_valid` arrives.
That stall is the "cache miss stall" that dominates real CPI.

---

## 6. Set-associative and fully associative caches

The fix for conflict misses is to give each set more than one slot.

### 6.1 N-way set associative

Same capacity, but each set holds N blocks (ways). An address can go in
any of the N ways of its set. On lookup, all N tags are compared in
parallel.

Same 4 KiB, 16-byte blocks, now **2-way**:

- Blocks: 256. Sets: 256 / 2 = 128.
- Offset: 4 bits. Index: log2(128) = 7 bits. Tag: 32 - 7 - 4 = 21 bits.

```
             way 0                            way 1
   +---+----------+----------+     +---+----------+----------+
   | V | tag (21) | data(16B)|     | V | tag (21) | data(16B)|   set 0
   | V | tag      | data     |     | V | tag      | data     |   set 1
   ...                                                          ...
   | V | tag      | data     |     | V | tag      | data     |   set 127
   +---+----------+----------+     +---+----------+----------+
         |                               |
   tag --+--[==]--+               tag ---+--[==]--+
                  |                               |
                 hit0                            hit1
                  |                               |
                  +---------- [OR] ---------------+ -----> HIT
                  +--- select way for data out ---+
```

Redo access 3 from section 5: 0x00ABC670 now has index = bits [10:4] =
0x67 = 103 (7 bits, so 0x67 still fits), tag = bits [31:11] = 0x00ABC << 1
| 0 = 0x1578. It goes into way 1 of set 103 while 0x12345670 stays in way
0. Both now hit. Conflict resolved.

Costs: N comparators instead of 1, a mux to select among N data outputs,
slightly longer hit time, and a replacement policy to choose which way to
evict when all are full. Typical: L1 is 4 or 8-way, L2 is 8 to 16-way.

### 6.2 Fully associative

N = number of blocks, S = 1. No index bits at all; the tag is everything
above the offset. A block can go anywhere. Every tag is compared in
parallel, which for 256 blocks means 256 comparators of 28 bits each. Too
expensive for a general cache, but exactly right for small, critical
structures like the TLB (section 11) where you cannot afford conflict
misses.

### 6.3 Summary of address splits (4 KiB, 16-byte blocks)

| Organisation        | Sets | Ways | Tag bits | Index bits | Offset bits | Comparators |
|---------------------|------|------|----------|------------|-------------|-------------|
| Direct mapped       | 256  | 1    | 20       | 8          | 4           | 1           |
| 2-way               | 128  | 2    | 21       | 7          | 4           | 2           |
| 4-way               | 64   | 4    | 22       | 6          | 4           | 4           |
| 8-way               | 32   | 8    | 23       | 5          | 4           | 8           |
| Fully associative   | 1    | 256  | 28       | 0          | 4           | 256         |

Each doubling of associativity moves one bit from index to tag.

---

## 7. Replacement policies

When a set is full and a new block arrives, which way is evicted?

**LRU (least recently used).** Evict the block that has gone longest
without being accessed. Best exploits temporal locality. For 2-way it is a
single bit per set: "way 0 was used more recently than way 1". Flip it on
every hit. For 4-way, true LRU needs to track a full ordering (log2(4!) =
5 bits per set) and gets complicated; real caches use **pseudo-LRU**, a
tree of bits that approximates it (3 bits for 4-way).

```
   2-way LRU:  each set has 1 bit, lru.
      on hit to way 0:  lru <= 1  (way 1 is now least recently used)
      on hit to way 1:  lru <= 0
      on miss:          victim = lru; fill it; flip lru
```

**Random.** Pick a way at random (from a small pseudo-random counter).
Surprisingly close to LRU in practice for higher associativity, and much
cheaper. Arm's Cortex cores used random replacement for years.

**FIFO / round-robin.** Evict in the order filled. Simple, slightly worse
than LRU.

Direct-mapped caches have no choice and no policy.

---

## 8. Write policies

Reads are simple: hit gives data, miss fetches a block. Writes raise two
questions.

### 8.1 On a write hit: write-through or write-back?

**Write-through:** write the data to the cache *and* to the next level
immediately. Memory is always up to date. Simple, but every store costs a
slow memory access, and stores are 10 percent of instructions. Needs a
**write buffer** (a small FIFO) so the processor does not stall waiting
for memory; the buffer drains in the background.

**Write-back:** write only to the cache and set the line's **dirty bit**.
The line is written to memory only when it is evicted (and only if dirty).
Many stores to the same line cost one memory write. This is what every
modern cache does at L1 and beyond. Cost: a dirty bit per line, and
eviction of a dirty line takes two memory operations (write old, read new).

### 8.2 On a write miss: allocate or not?

**Write-allocate:** fetch the block into the cache, then write into it
(like a read miss followed by a write hit). Pairs naturally with
write-back: subsequent writes to the same line will hit.

**No-write-allocate (write-around):** send the write straight to memory,
do not bring the block into the cache. Pairs naturally with write-through.

The common combinations: write-back + write-allocate (L1 data caches
today), or write-through + no-write-allocate (some simple or older
designs, and caches that must be kept simple for coherence reasons).

---

## 9. The three kinds of miss

Architects classify misses to know what would fix them. The "three Cs":

**Compulsory (cold) misses.** The first access to a block can never hit;
the data has never been in the cache. Reduced by larger blocks (fetch
more per miss) and prefetching (guess what is needed and fetch it early).
Unaffected by cache size or associativity.

**Capacity misses.** The program's working set is bigger than the cache,
so blocks are evicted and later needed again. Would have been hits in an
infinitely large cache of the same block size. Reduced only by a bigger
cache.

**Conflict misses.** Blocks are evicted because too many map to the same
set, even though the cache has room elsewhere. Would have been hits in a
fully associative cache of the same size. Reduced by higher associativity.

The way to measure them: run the program against a simulator with (a) the
real cache, (b) the same size fully associative, (c) infinite size. The
misses in (c) are compulsory; (b) minus (c) are capacity; (a) minus (b) are
conflict.

There is a fourth C for multicore, **coherence misses** (section 10.3).

---

## 10. Average memory access time (AMAT)

The single most useful formula in memory system design:

```
AMAT = hit_time + miss_rate x miss_penalty
```

**Example 1.** L1 hit time 1 cycle, miss rate 5 percent, miss penalty to
DRAM 100 cycles.

```
AMAT = 1 + 0.05 x 100 = 1 + 5 = 6 cycles
```

Six cycles per memory access on average, even though 95 percent hit in one
cycle. The 5 percent misses dominate. That is why architects obsess over
miss rate.

**Example 2: add an L2.** L1 as before but now a miss goes to L2 (hit time
10 cycles) and only L2 misses go to DRAM (100 cycles). L2 **local miss
rate** (fraction of L2 accesses that miss) is 20 percent.

```
AMAT = hit_L1 + miss_L1 x (hit_L2 + miss_L2 x penalty_DRAM)
     = 1 + 0.05 x (10 + 0.20 x 100)
     = 1 + 0.05 x (10 + 20)
     = 1 + 0.05 x 30
     = 1 + 1.5
     = 2.5 cycles
```

The L2 cut AMAT from 6 to 2.5. Note the L2's **global miss rate** (fraction
of *all* accesses that go to DRAM) is 0.05 x 0.20 = 1 percent.

**Example 3: effect on CPI.** A program has 1.3 memory accesses per
instruction (1 instruction fetch + 0.3 data). Base CPI (no memory stalls)
is 1.2. With AMAT = 2.5, each access costs 1.5 cycles beyond the ideal 1.

```
CPI = 1.2 + 1.3 x (2.5 - 1) = 1.2 + 1.95 = 3.15
```

Memory stalls more than doubled the CPI. Compare to no L2: CPI = 1.2 + 1.3
x 5 = 7.7.

**Example 4: is a bigger, slower L1 worth it?** Option A: 32 KiB, hit time
1 cycle, miss rate 4 percent. Option B: 64 KiB, hit time 2 cycles, miss
rate 3 percent. Miss penalty 30 cycles (to a good L2).

```
A: AMAT = 1 + 0.04 x 30 = 2.2
B: AMAT = 2 + 0.03 x 30 = 2.9
```

A is better. The extra hit cycle on every access outweighs the miss
savings. This is why L1 caches have stayed at 32 to 64 KiB for twenty
years: they are sized for hit time, not for hit rate. The lower levels
are sized for hit rate.

---

## 11. Multi-level caches and coherence

### 11.1 The hierarchy in a real core

```
   +--------------------------------------------------------------+
   |  CORE 0                        CORE 1                         |
   |  +------+   +--------+         +------+   +--------+          |
   |  | L1 I |   | L1 D   |         | L1 I |   | L1 D   |          |
   |  | 32K  |   | 32K    |         | 32K  |   | 32K    |          |
   |  +--+---+   +---+----+         +--+---+   +---+----+          |
   |     +---+-------+                 +---+-------+               |
   |         |  L2 private 512K            |  L2 private 512K      |
   |     +---+-------+                 +---+-------+               |
   |         |                              |                      |
   |  +------+------------------------------+-------------------+  |
   |  |              L3 shared 8 MiB (sliced, on ring or mesh)   |  |
   |  +----------------------------+-----------------------------+  |
   +-------------------------------|------------------------------+
                                   |
                          +--------+--------+
                          | Memory controller|
                          +--------+--------+
                                   |
                            DRAM (DDR4/DDR5)
```

- **L1** is split into instruction and data (Harvard, for pipeline
  bandwidth), small, fast, 4 to 8-way, write-back.
- **L2** is unified, private per core, bigger, slower, 8 to 16-way.
- **L3** is shared by all cores, largest, slowest, often "sliced" so each
  core has a nearby piece, connected by a ring or mesh.

**Inclusive** hierarchies guarantee that everything in L1 is also in L2
(simplifies coherence: L2 can answer for L1). **Exclusive** hierarchies
never duplicate (more total capacity). Both exist.

### 11.2 The coherence problem

Core 0 loads X into its L1 and reads it. Core 1 loads X into *its* L1 and
writes a new value (write-back: only Core 1's L1 changes). Core 0 reads X
again: hits in its own L1 and gets the *old* value. Two cores disagree
about what memory contains. Programs that share data between threads
(every operating system, every multithreaded application) break.

**Cache coherence** is the set of rules and hardware that guarantee every
core sees a single consistent value for each address.

### 11.3 MESI

The standard protocol gives every cache line one of four states:

| State         | Meaning                                                            |
|---------------|--------------------------------------------------------------------|
| **M**odified  | This cache has the only copy, and it is dirty (differs from memory) |
| **E**xclusive | This cache has the only copy, and it is clean (matches memory)     |
| **S**hared    | This and possibly other caches have clean copies                   |
| **I**nvalid   | This line holds nothing useful                                     |

Rules:
- A core may **read** a line in M, E, or S.
- A core may **write** only a line in M or E (E becomes M on write). To
  write a line in S, it must first tell every other cache to **invalidate**
  their copy (S -> I in them), then it goes to M.
- When a core wants to read a line another core holds in M, that core
  must first write it back (or supply it directly) and drop to S.

The transitions, from one cache's point of view:

```
                 local read miss
                 (no other copy)
        +------------------------------> E <---------+
        |                                |           | local write
        I                     local read |           | (no invalidation needed)
        ^  ^                  by another |           v
        |  |                    core     +---------> M
        |  |                             |           |
        |  | remote write                v           | remote read
        |  | (invalidation)              S <---------+ (write back, downgrade)
        |  |                             |
        |  +-----------------------------+
        |        remote write (invalidation)
        +------------------------------------- local read miss (others have copies) --> S
```

**Worked example.** X = 0 in memory. Both L1s start with X invalid.

| Step | Action              | Core 0 state | Core 1 state | Bus activity                         |
|------|---------------------|--------------|--------------|--------------------------------------|
| 1    | Core 0 reads X      | E            | I            | read from memory; no other copy      |
| 2    | Core 1 reads X      | S            | S            | Core 0 sees the read, downgrades to S; supplies or memory supplies |
| 3    | Core 1 writes X = 5 | I            | M            | Core 1 broadcasts invalidate; Core 0 drops to I |
| 4    | Core 0 reads X      | S            | S            | Core 0 misses; Core 1 writes back 5 (or forwards), both S |
| 5    | Core 0 writes X = 7 | M            | I            | invalidate; Core 1 drops to I        |

Step 4 is a **coherence miss**: Core 0 had X, lost it only because Core 1
wrote it. When two cores alternately write the same line (or even
*different* words in the same line, called **false sharing**), the line
ping-pongs between them, each transfer costing tens of cycles. Software
people who know this pad their per-thread data to 64-byte boundaries.

How does Core 0 "see" Core 1's write? In small systems every cache
**snoops** a shared bus and watches every transaction. In large systems a
**directory** (often attached to the L3 or memory controller) records
which cores hold each line and sends targeted messages. Either way, the
protocol is a state machine per line, and it is one of the most
bug-prone pieces of a multicore chip.

---

## 12. Virtual memory and the TLB

### 12.1 Why

Three problems that appear the moment you run more than one program:

1. Two programs both want to use address 0x1000. They cannot both have
   it.
2. A buggy program writes to an address that belongs to the operating
   system and crashes the machine.
3. A program wants 6 GiB but the machine has 4 GiB of DRAM.

**Virtual memory** solves all three by adding a layer of indirection.
Every program sees its own private **virtual address space** (all 4 GiB
of it on RV32). The hardware translates each virtual address to a
**physical address** in real DRAM on every access, using a **page table**
maintained by the operating system.

### 12.2 Pages

Address space is divided into **pages**, typically 4 KiB. A virtual
address splits as:

```
   31                  12 11           0
  +-----------------------+-------------+
  | virtual page number   | page offset |
  |      (VPN, 20 bits)   |  (12 bits)  |
  +-----------------------+-------------+
```

The page table maps VPN to **physical page number (PPN)**; the offset is
unchanged. The page table entry also holds permission bits (readable,
writable, executable, user-accessible) and a valid bit. If a program
touches a page it has no permission for, the hardware raises a **page
fault** exception and the OS decides what to do (kill the program, or
fetch the page from disk, or allocate a fresh page).

On RV32 with the "Sv32" scheme, the page table is two levels: the top 10
bits of the VPN index a root table (whose base address is in the `satp`
CSR), that entry points to a second table indexed by the next 10 bits,
and that entry holds the PPN. Two memory reads per translation.

### 12.3 The TLB

Two extra memory reads per access would be catastrophic. So translations
are cached in the **TLB (translation lookaside buffer)**: a small (16 to
64 entry), fully associative cache of recent VPN -> PPN mappings. A TLB
hit costs nothing extra; a TLB miss triggers a **page table walk** (in
hardware on RISC-V and x86, in software on old MIPS) and then a refill.

```
   virtual addr
       |
   +---+---+
   | VPN   |----> TLB (fully assoc, ~32 entries) ---hit---> PPN ---+
   +-------+           |                                          |
       |               miss                                       +---> physical addr ---> cache
   offset ---------------------------------------------------------------^
                       |
                       v
                 page table walker (reads memory) --> refill TLB
```

The TLB is why the cache's index bits are usually chosen to lie entirely
within the page offset (bits [11:0]): then the cache lookup can begin with
the *virtual* address in parallel with the TLB lookup, and only the tag
compare needs the physical address. This is the "virtually indexed,
physically tagged" (VIPT) L1 design, and it is why L1 caches are 32 KiB
8-way rather than 64 KiB 4-way: 32 KiB / 8 ways = 4 KiB per way = exactly
one page.

For a microcontroller-class core running bare metal there is no virtual
memory. Your core will run with `satp = 0` (translation off), physical
addresses everywhere.

---

## 13. Memory-mapped I/O

The processor only knows `lw` and `sw`. To talk to a UART, a timer, or a
GPIO pin, those devices are given addresses. A load from a device address
reads a **register** in the device; a store writes one.

```
   address space (RV32, physical)
   0x0000_0000 +------------------+
               |  boot ROM        |
   0x0001_0000 +------------------+
               |  SRAM (64 KiB)   |
   0x0002_0000 +------------------+
               |  (unmapped)      |
   0x1000_0000 +------------------+
               |  UART            |  0x1000_0000 TX data   (write a byte to send it)
               |                  |  0x1000_0004 RX data   (read a received byte)
               |                  |  0x1000_0008 STATUS    (bit 0 = tx busy, bit 1 = rx ready)
   0x1000_1000 +------------------+
               |  TIMER           |  0x1000_1000 counter, 0x1000_1004 compare
   0x1000_2000 +------------------+
               |  GPIO            |  0x1000_2000 output, 0x1000_2004 input, 0x1000_2008 direction
   0x8000_0000 +------------------+
               |  DRAM (if any)   |
               +------------------+
```

Sending a character over the UART in assembly:

```
    li   t0, 0x10000000        # UART base
wait:
    lw   t1, 8(t0)             # read STATUS
    andi t1, t1, 1             # tx busy?
    bnez t1, wait              # spin until not busy
    li   t1, 'A'
    sw   t1, 0(t0)             # write TX data: the UART starts shifting it out
```

Hardware side: an **address decoder** looks at the upper address bits and
routes the access to SRAM, UART, TIMER, or GPIO. Each peripheral has a
small register block and ignores addresses not in its range.

Two rules that trip people up:

- **Device registers must not be cached.** If the STATUS read above hit in
  the data cache, the loop would spin forever on a stale value. Regions
  holding devices are marked uncacheable (in the page table, or by a
  fixed address-range rule in a simple core).
- **The compiler must not optimise the access away.** In C the pointer is
  declared `volatile` so that every read and write really happens.

You will build the UART in lesson 06 and connect it to your core in
06-soc-and-beyond.md.

---

## 14. How a bus works: valid/ready

Inside a chip, the processor, caches, memories, and peripherals are joined
by a **bus** or **interconnect**. The industry standards are Arm's **AMBA**
family (**AHB**, the older simple one; **AXI**, the current
high-performance one; **APB**, for slow peripherals) and the open
**Wishbone** and **TileLink** (used by RISC-V projects). They differ in
detail, but the core idea is identical: a **handshake** that lets either
side pause.

### 14.1 The valid/ready handshake

A transfer of data from a **source** to a **sink** happens on a clock edge
where *both* `valid` (source has data) and `ready` (sink can accept) are
high.

```
clk    _|~|_|~|_|~|_|~|_|~|_|~|_
valid  ____|~~~~~~~~~~~|________
ready  ________|~~~~~~~~~~~~____
data   ----<   D0      >--------
                   ^
                   transfer happens here (valid & ready both 1)
```

Rules that make it composable:
- Once the source raises `valid`, it must hold `valid` and `data` stable
  until the transfer completes. It may not withdraw.
- The sink may raise or lower `ready` freely, and may raise `ready` before
  `valid` (waiting for data) or after.
- `valid` must not depend combinationally on `ready` (or you get a
  deadlock where each waits for the other). `ready` may depend on `valid`.

A Verilog source that follows the rules:

```verilog
// One-entry source: presents a value, holds it until accepted.
module src_example (
    input  logic        clk, reset,
    input  logic        start,          // pulse to send `payload`
    input  logic [31:0] payload,
    output logic        valid,
    output logic [31:0] data,
    input  logic        ready
);
    always_ff @(posedge clk or posedge reset)
        if (reset) begin
            valid <= 1'b0; data <= 32'd0;
        end else if (start && !valid) begin
            valid <= 1'b1; data <= payload;      // raise valid, latch data
        end else if (valid && ready) begin
            valid <= 1'b0;                        // transfer done, drop valid
        end
endmodule
```

This handshake is the same one your FIFO in lesson 07 uses (`write` &
`!full`, `read` & `!empty`), which is not a coincidence: a FIFO is the
standard way to join two valid/ready interfaces that run at different
rates.

### 14.2 AXI in one paragraph

AXI has five independent channels, each with its own valid/ready pair:
**AW** (write address), **W** (write data), **B** (write response), **AR**
(read address), **R** (read data). A read is: master sends an address on
AR, slave returns data on R. A write is: master sends address on AW and
data on W (in either order), slave replies on B. Because the channels are
independent, many reads and writes can be outstanding at once, each tagged
with an ID so responses can return out of order. Bursts let one address
transfer up to 256 data beats, which is how a cache line refill is done in
one transaction. AXI-Lite is the cut-down version (no bursts, no IDs) used
for register access to peripherals.

### 14.3 AHB and Wishbone in one paragraph each

**AHB** has a single address phase followed by a data phase, pipelined so
the next address overlaps the current data. One `HREADY` signal from the
slave stalls everything. Simpler than AXI, used in Cortex-M
microcontrollers. **Wishbone** (open, from OpenCores) is simpler still:
`CYC`, `STB` (strobe = valid), `ACK` (= ready), `ADR`, `DAT`, `WE`. It is
what most hobby and academic RISC-V SoCs use, including many Tiny Tapeout
designs. If you understand valid/ready you understand Wishbone in an
afternoon.

---

## 15. DRAM controller basics

DRAM is not a flat array you can address with a single number in one
step. A DDR4 chip is organised as banks, each a 2D array of rows and
columns:

```
   chip
   +-- bank group 0
   |    +-- bank 0: 65536 rows x 1024 columns x 8 bits
   |    +-- bank 1
   |    ...
   +-- bank group 1
   ...
```

To read data:

1. **ACTIVATE (row open):** copy an entire row (8 KiB) from the capacitors
   into the bank's sense amplifiers (the "row buffer"). Takes tRCD, about
   14 ns.
2. **READ (column):** select 64 bytes from the open row. Data arrives
   after CAS latency, about 14 ns, in a burst of 8 beats.
3. **PRECHARGE (row close):** write the row buffer back and reset the bit
   lines, before a different row in the same bank can be opened. About
   14 ns.

A random access therefore costs ACTIVATE + READ + PRECHARGE, about 45 ns,
plus bus and controller overhead: the 80 to 100 ns of the table in section
1. But a second read to the *same open row* skips ACTIVATE and PRECHARGE
and costs only CAS latency: a "row buffer hit".

The **memory controller** (on the processor die) turns cache-line requests
into this command sequence and is responsible for:

- **Address mapping:** choosing which physical address bits select
  channel, bank, row, and column so that sequential accesses spread across
  banks (parallelism) while staying within open rows (row hits).
- **Scheduling:** reordering pending requests to maximise row hits and
  bank parallelism, while not starving anyone. The classic policy is
  "first-ready, first-come-first-served".
- **Refresh:** issuing a REFRESH command to every row within 64 ms
  (8192 refreshes, one every 7.8 us), during which the bank is
  unavailable.
- **Timing:** obeying dozens of parameters (tRCD, tRP, tRAS, tWR, tRFC,
  tFAW...) that the DRAM datasheet specifies in nanoseconds and the
  controller must count in clock cycles.
- **Training:** at power-up, calibrating the delay of every data line so
  that signals sampled at 3.2 GHz land in the eye of the data.

A DRAM controller plus its PHY (the analog interface that actually drives
the pins) is one of the hardest IP blocks on a SoC, and almost every
company buys it from a specialist rather than building it. On a
microcontroller-class SoC there is no DRAM at all: everything is on-chip
SRAM, which is why those chips are simpler and cheaper.

---

## 16. Pitfalls

1. **Confusing block offset with word offset.** For 16-byte blocks the
   offset is 4 bits, but only bits [3:2] select the word; bits [1:0]
   select the byte within the word and are zero for aligned `lw`. Using
   all 4 bits as a word index gives an array of 16 words per block and
   silently wastes three quarters of the cache.

2. **Index from the wrong end.** Index bits are the low bits *above* the
   offset, not the high bits. Using high bits as the index maps every
   block of a small program to set 0 and thrashes constantly.

3. **Forgetting the valid bit.** After reset the tag array holds garbage.
   Without valid bits, an address whose tag happens to match the garbage
   "hits" and returns garbage data. Reset all valid bits to 0.

4. **Cacheing I/O registers.** The UART status loop spins forever on a
   stale cached value. Mark device ranges uncacheable.

5. **Ignoring the dirty bit on eviction.** A write-back cache that evicts
   a dirty line without writing it to memory loses data. The symptom is
   stores that "sometimes" disappear, usually only when the working set
   exceeds the cache.

6. **Miss rate versus AMAT.** A 3 percent miss rate sounds great until you
   multiply by a 300-cycle penalty. Always compute AMAT, and always
   compute the effect on CPI with the actual accesses-per-instruction.

7. **Local versus global miss rate for L2.** A 50 percent L2 local miss
   rate is normal (the L1 already filtered the easy hits). Do not panic;
   compute the global rate.

8. **Combinational valid-depends-on-ready.** If a source's `valid` is
   `ready && something`, and the sink's `ready` is `valid && something
   else`, nothing ever transfers. Register `valid`.

9. **Assuming a DRAM access is one number.** Row hits and row misses
   differ by 3x. Sequential access patterns are fast; random pointer
   chasing is catastrophically slow. This matters more to performance
   than almost anything the compiler does.

10. **False sharing.** Two threads updating different variables that
    share a cache line. Each write invalidates the other core's copy.
    Symptom: a parallel program that gets *slower* with more cores.

---

## 17. Exercises

### Easy

**E1.** A cache is 8 KiB, direct mapped, with 32-byte blocks. How many
lines does it have, and how many bits of tag, index, and offset for a
32-bit address?

*Answer:* Lines = 8192 / 32 = 256. Offset = log2(32) = 5 bits. Index =
log2(256) = 8 bits. Tag = 32 - 8 - 5 = 19 bits.

**E2.** For the cache in E1, split the address 0xABCD1234 into tag, index,
offset.

*Answer:* Binary: 1010 1011 1100 1101 0001 0010 0011 0100. Offset = bits
[4:0] = 10100 = 0x14 = 20. Index = bits [12:5] = 1 0001 001 = 10001001 =
0x91 = 145. Tag = bits [31:13] = 1010 1011 1100 1101 000 = 0x55E68.
Check: 0x55E68 << 13 = 0xABCD0000; plus 0x91 << 5 = 0x1220; plus 0x14 =
0xABCD1234. Correct.

**E3.** Hit time 2 cycles, miss rate 8 percent, miss penalty 50 cycles.
AMAT?

*Answer:* 2 + 0.08 x 50 = 2 + 4 = 6 cycles.

**E4.** Why does a DRAM cell need refreshing and an SRAM cell does not?

*Answer:* DRAM stores charge on a capacitor that leaks through the
off-state access transistor; the value fades in tens of milliseconds and
must be read and rewritten. SRAM stores the value in a pair of
cross-coupled inverters that actively drive each other; as long as power
is present the state regenerates itself.

### Medium

**M1.** A direct-mapped cache has 4 lines of 16 bytes. The program
accesses these byte addresses in order: 0x00, 0x10, 0x20, 0x30, 0x40,
0x00, 0x10, 0x40, 0x00. Show hit/miss for each access and the final
contents. Then repeat for a 2-way set associative cache of the same size
with LRU.

*Answer:* Direct mapped: 4 lines, offset 4 bits, index 2 bits (bits
[5:4]). Index of each: 0x00 -> 0, 0x10 -> 1, 0x20 -> 2, 0x30 -> 3, 0x40 ->
0 (0x40 = 0100 0000, bits [5:4] = 00).

| Access | Index | Result | Line contents after (by index)      |
|--------|-------|--------|-------------------------------------|
| 0x00   | 0     | miss   | 0: 0x00                             |
| 0x10   | 1     | miss   | 1: 0x10                             |
| 0x20   | 2     | miss   | 2: 0x20                             |
| 0x30   | 3     | miss   | 3: 0x30                             |
| 0x40   | 0     | miss   | 0: 0x40 (evicts 0x00)               |
| 0x00   | 0     | miss   | 0: 0x00 (evicts 0x40)               |
| 0x10   | 1     | hit    |                                     |
| 0x40   | 0     | miss   | 0: 0x40 (evicts 0x00)               |
| 0x00   | 0     | miss   | 0: 0x00 (evicts 0x40)               |

7 misses, 2 hits. Lines 0x00 and 0x40 conflict.

2-way: 2 sets, index 1 bit (bit [4]). 0x00 -> set 0, 0x10 -> set 1, 0x20
-> set 0, 0x30 -> set 1, 0x40 -> set 0.

| Access | Set | Result | Set 0 (LRU order, oldest first) | Set 1          |
|--------|-----|--------|----------------------------------|----------------|
| 0x00   | 0   | miss   | 0x00                             |                |
| 0x10   | 1   | miss   | 0x00                             | 0x10           |
| 0x20   | 0   | miss   | 0x00, 0x20                       | 0x10           |
| 0x30   | 1   | miss   | 0x00, 0x20                       | 0x10, 0x30     |
| 0x40   | 0   | miss   | 0x20, 0x40 (evict 0x00)          | 0x10, 0x30     |
| 0x00   | 0   | miss   | 0x40, 0x00 (evict 0x20)          | 0x10, 0x30     |
| 0x10   | 1   | hit    | 0x40, 0x00                       | 0x30, 0x10     |
| 0x40   | 0   | hit    | 0x00, 0x40                       | 0x30, 0x10     |
| 0x00   | 0   | hit    | 0x40, 0x00                       | 0x30, 0x10     |

6 misses, 3 hits. The first 6 are compulsory or capacity; the 2-way cache
avoided the two conflict misses at the end.

**M2.** A system has L1 (hit 1 cycle, 6 percent miss), L2 (hit 12 cycles,
local miss 30 percent), DRAM 120 cycles. The program does 1.4 memory
accesses per instruction with a base CPI of 1.1. Compute AMAT and CPI.
Then compute how much the CPI improves if the L2 local miss rate is
halved.

*Answer:* AMAT = 1 + 0.06 x (12 + 0.30 x 120) = 1 + 0.06 x (12 + 36) = 1
+ 0.06 x 48 = 1 + 2.88 = 3.88. CPI = 1.1 + 1.4 x (3.88 - 1) = 1.1 + 4.03 =
5.13. With L2 local miss 15 percent: AMAT = 1 + 0.06 x (12 + 18) = 1 + 1.8
= 2.8. CPI = 1.1 + 1.4 x 1.8 = 3.62. A 29 percent improvement in CPI from
halving the L2 miss rate, which is why the L3 exists.

**M3.** Extend the `icache_dm` module to 2-way with LRU. Describe the extra
state and the hit/victim logic (Verilog fragments are fine).

*Answer:* Halve the sets to 128 (index = addr[10:4], tag = addr[31:11], 21
bits). Duplicate `valid`, `tag`, `data` as `[1:0]` per set, add `lru
[0:127]` (1 bit).

```verilog
assign hit0 = valid[index][0] && (tag[index][0] == tag_in);
assign hit1 = valid[index][1] && (tag[index][1] == tag_in);
assign hit  = req && (hit0 || hit1);
assign rblock = hit0 ? data[index][0] : data[index][1];
// victim on miss: the LRU way
assign victim = lru[index];
always_ff @(posedge clk)
    if (hit0) lru[index] <= 1'b1;         // way 1 is now LRU
    else if (hit1) lru[index] <= 1'b0;
    else if (mem_valid) begin
        valid[index][victim] <= 1'b1; tag[index][victim] <= tag_in;
        data[index][victim] <= mem_data; lru[index] <= ~victim;
    end
```

**M4.** Two cores share a counter at address X in a spin-lock loop. Core 0
holds the line in M after incrementing. Core 1 now reads it, then
increments it. List the MESI states of both caches after each of the two
Core 1 operations and the bus traffic generated.

*Answer:* Start: Core 0 = M, Core 1 = I. Core 1 read: Core 1 misses and
broadcasts a read; Core 0 snoops it, writes the dirty line back (or
forwards it), downgrades M -> S; Core 1 fills in S. States: S, S. Traffic:
one read request, one write-back/forward. Core 1 write: Core 1 has S, must
gain ownership; broadcasts invalidate; Core 0 drops S -> I; Core 1 S -> M.
States: I, M. Traffic: one invalidate. The line has moved from Core 0 to
Core 1 at a cost of roughly two bus transactions and 50 to 100 cycles;
under contention this repeats every iteration.

### Hard

**H1.** Design the address mapping for a memory controller with 2
channels, 4 banks per channel, 32768 rows, 1024 columns of 8 bytes each.
Which address bits should select the channel and bank so that (a) a
sequential stream of cache lines (64 bytes) alternates channels and banks
for maximum parallelism and (b) a 4 KiB page stays in one row for row
hits? Give the bit ranges.

*Answer:* Column = 1024 x 8 = 8 KiB per row, so the column address is 13
bits; the low 3 are within a beat (always 0 for 8-byte beats) and bits
[5:3] within a 64-byte line. Put line-granular interleave bits just above
the line offset: channel = bit [6], bank = bits [8:7]. Then consecutive
64-byte lines go to channel 0, 1, 0, 1 and bank changes every 128 bytes,
so 8 consecutive lines hit all 8 channel-bank combinations. The remaining
column bits are [12:9] and [5:3] (10 column bits at 8-byte granularity,
matching 1024 columns). Row = bits [27:13] (15 bits = 32768 rows). A 4 KiB
page (bits [11:0]) then spans only column bits and the interleave bits;
its row is fixed by bits [27:13], so all of it lives in the same row of
each bank it touches. (Real controllers XOR higher bits into the bank
select to avoid pathological strides; this is the basic idea.)

**H2.** A VIPT L1 cache must have (size / ways) <= page size. Explain
why, and what goes wrong if a designer builds 64 KiB 4-way with 4 KiB
pages. Propose two fixes.

*Answer:* In a VIPT cache the index comes from the virtual address, and
the tag from the physical one. If the index uses only bits within the
page offset ([11:0]), it is identical in virtual and physical addresses
and the lookup is unambiguous. size / ways = bytes per way = the range
covered by index + offset bits. 64 KiB / 4 = 16 KiB per way = 14 bits of
index + offset, so index bits [13:12] come from the VPN and are
*translated*. Two different virtual addresses mapping to the same physical
page could have different bits [13:12] and land in different sets, so the
same physical data could be cached twice ("aliasing" or "synonyms"); a
write through one alias would not be seen through the other. Fixes: (1)
make it 64 KiB 16-way so each way is 4 KiB; (2) have the OS guarantee
"page colouring", that virtual and physical bits [13:12] always match;
(3) on a miss, check the other 3 possible aliases and invalidate them
(what some Arm cores do). Any of these is acceptable.

**H3.** Write the state machine for a simple write-back, write-allocate
data cache controller with states IDLE, COMPARE, WRITEBACK, ALLOCATE.
Describe the transitions and what happens in each state.

*Answer:*

```
IDLE:      wait for a request. On req -> COMPARE.
COMPARE:   read tag/valid/dirty at index. If hit: serve read, or write
           data and set dirty; -> IDLE. If miss and (valid & dirty):
           -> WRITEBACK. If miss and clean or invalid: -> ALLOCATE.
WRITEBACK: issue write of the old line (tag_old, index) to memory. Wait
           for mem_ready. Then -> ALLOCATE.
ALLOCATE:  issue read of the new line (tag_in, index) from memory. Wait
           for mem_valid. Write data, tag, valid=1, dirty=0. -> COMPARE
           (which will now hit and finish the original request).
```

The CPU is stalled (cache_ready = 0) in every state except a COMPARE hit.
This four-state machine, with its "go back to COMPARE" trick so the hit
path is the only one that serves data, is the standard textbook cache
controller and is a good week-long project after the pipelined core.

---

## 18. Where this shows up in a real chip

On a phone or laptop SoC, caches occupy more silicon area than the
processor cores themselves. The L1 caches are hand-tuned SRAM macros from
the foundry's memory compiler (TSMC, Samsung, and SCL each provide one)
with their own timing models; the tag comparators and replacement logic
of sections 5 to 7 are the RTL that a "memory subsystem" or "load-store
unit" team writes around those macros. The MESI state machine of section
11 exists in every multicore chip from a dual-core Cortex-A53 to a 128-core
server part, and it is verified with dedicated tools because a coherence
bug corrupts data silently. The TLB of section 12 is a fully associative
CAM (content-addressable memory) that a physical design engineer will
recognise as one of the timing-critical blocks in any core. The
valid/ready handshake of section 14 is the basis of AXI, which is the
interconnect in essentially every Arm-based and most RISC-V SoCs; learning
it well means you can read the interface of any IP block on the market.
The memory-mapped I/O map of section 13 is the first table in any SoC's
datasheet, and writing the UART driver for it is the first firmware
anyone writes for a new chip. And the DRAM controller of section 15 is
typically licensed from Synopsys, Cadence, or Rambus at a price that is a
material fraction of the whole SoC's design budget, which tells you how
hard it is. A designer who understands why a row-buffer hit is 3x cheaper
than a miss can make a memory system that a naive one cannot, and that is
the difference between a chip that hits its performance target and one
that does not.
