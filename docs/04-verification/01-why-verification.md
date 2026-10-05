# Why verification exists

**What you will learn**
- Why a bug in a chip costs vastly more than a bug in software, with real
  numbers from history.
- The vocabulary of verification: verification plan, coverage, regression,
  scoreboard, reference model, signoff.
- How a professional testbench is organised and why each part exists.
- How bugs are found, triaged, fixed, and prevented from coming back.

**Prerequisites**
- You can write a small Verilog module and a testbench that uses `$display`
  and `#delay` (see the `lessons/01-gates` tree).
- You have seen a counter or a FIFO in Verilog and know what a clock edge is.
- Basic Python. No verification background at all is assumed.

---

## 1. The problem: silicon cannot be patched

When you write a Python program and it has a bug, you edit the file and run
it again. The cost of the mistake is a few minutes of your time.

When a chip has a bug, the situation is completely different. The chip is
made by etching patterns into a silicon wafer using photomasks. Once the
masks are made and the wafer is in the fab (the factory), nothing can be
edited. If the design is wrong, the chips that come out are wrong, and every
one of them is wrong in exactly the same way.

To fix a chip you have to change the design, make a new set of masks, and
run the wafers through the fab again. This is called a **respin**. The
numbers are sobering:

| Item                                 | Typical cost (modern process) |
|--------------------------------------|-------------------------------|
| One full mask set at 7 nm            | 15 to 30 million US dollars   |
| One full mask set at 28 nm           | 2 to 5 million US dollars     |
| Time from tapeout to first silicon   | 3 to 6 months                 |
| Engineering time lost during respin  | Whole team, 3 to 6 months     |
| Missed market window                 | Can be the entire product     |

"Tapeout" is the moment the finished design is sent to the fab. The name is
historical: the design data used to be sent on magnetic tape.

A respin caused by a logic bug therefore costs **tens of millions of
dollars and months of schedule**. That is why every serious chip company
spends more effort on verification than on design.

### 1.1 The Pentium FDIV bug

In 1994 Intel shipped the Pentium processor. The floating point divide
instruction, FDIV, used a lookup table to speed up division. Five entries in
that table were accidentally left empty when the table was loaded. Most
divisions were still correct, but about one in nine billion random divisions
gave a slightly wrong answer.

A mathematics professor, Thomas Nicely, noticed the wrong results while
computing prime number reciprocals. The story reached the press. Intel first
argued that the bug would affect a typical user once every 27,000 years. The
public did not accept that argument. Intel eventually offered to replace
every affected processor and took a charge of **475 million US dollars**
(in 1994 money) against its earnings.

The technical bug was tiny: five missing table entries out of 1066. The
verification lesson is enormous:

1. The bug was in a **corner case**: rare input combinations that ordinary
   tests never hit.
2. A directed test (one that a person writes by hand) would only find it if
   the person happened to think of exactly the right inputs. Nobody did.
3. Random testing with a **reference model** (compare hardware division
   against a known good software division on millions of random inputs)
   would very likely have found it before tapeout.

Every idea in this document exists because of stories like this one.

### 1.2 Other well known respins

- Many early GPU and network chips had "A0" silicon that could not be
  shipped, and "A1" or "B0" revisions were required. The letter is the
  metal-only fix count, the number is the full respin count.
- Security bugs like Spectre and Meltdown (2018) were not simple logic
  errors but architectural oversights, and they could not be fixed in
  silicon already in the field. They were mitigated in software at a
  performance cost.

---

## 2. The verification gap

Every year the number of transistors you can place on a chip grows. The
number of things a verification team can check per engineer per day grows
much more slowly. The difference is called the **verification gap**.

```
   effort
     ^
     |                                         ,--- design complexity
     |                                    ,---'    (transistors, features)
     |                               ,---'
     |                          ,---'
     |                     ,---'
     |                ,---'          ........ verification capacity
     |           ,---'    ..........          (engineers x tools)
     |      ,---'.........
     |  ,--'.....
     |.'
     +----------------------------------------------------> year
```

The gap is why verification methodology exists. Simply writing more
testbenches by hand does not scale. You need:

- automation (random stimulus, self-checking tests, regression farms),
- measurement (coverage tells you what has not been tested),
- reuse (the same testbench components used across projects),
- and formal methods (mathematical proof instead of simulation) for the
  parts where simulation cannot reach.

### 2.1 The 2:1 ratio

In a typical modern digital chip team, for every one design engineer there
are roughly two verification engineers. Industry surveys (for example the
Wilson Research Group studies commissioned by Siemens) have shown for years
that verification consumes more than half of the total project effort, and
that the median project has more verification engineers than designers.

This surprises newcomers. The intuition is:

- A designer writes a block once.
- A verifier must imagine every way that block can be used wrongly, every
  timing relationship between its inputs, every reset and error condition,
  and must build the infrastructure to check all of them automatically.

If you are learning chip design to become a professional, there is a good
chance your first job is in verification. That is not a lesser job. It is
the job where you learn how everything actually behaves.

---

## 3. The verification plan (vplan)

Before writing a single test, a verification team writes a **verification
plan**, usually called the vplan. It is a document (often a spreadsheet)
that answers: "What does this block have to do, and how will we know it
does it?"

A vplan has four main sections.

### 3.1 Features

Every behaviour in the specification becomes a numbered feature. For a
simple FIFO (first in, first out queue) the feature list might be:

| ID    | Feature                                                  |
|-------|----------------------------------------------------------|
| F1    | Data written is read out in the same order               |
| F2    | `full` asserts when DEPTH entries are stored             |
| F3    | `empty` asserts when zero entries are stored             |
| F4    | Writes when `full` are ignored and do not corrupt data   |
| F5    | Reads when `empty` return no data and do not corrupt     |
| F6    | Simultaneous read and write when neither full nor empty  |
| F7    | Simultaneous read and write when full                    |
| F8    | Simultaneous read and write when empty                   |
| F9    | Reset clears the FIFO to empty                           |
| F10   | Occupancy count is correct at all times                  |

Notice F7 and F8. These are the cases a designer forgets because they are
"obviously the same as F6". They are not. They are exactly where bugs live.

### 3.2 Test list

Each feature maps to one or more tests. A test is a scenario, not a single
input.

| Test name            | Features covered | Type              |
|----------------------|------------------|-------------------|
| `t_reset`            | F9, F3           | directed          |
| `t_fill_then_drain`  | F1, F2, F3       | directed          |
| `t_write_when_full`  | F4               | directed          |
| `t_read_when_empty`  | F5               | directed          |
| `t_random_traffic`   | F1, F6, F7, F8   | constrained random|
| `t_occupancy_check`  | F10              | random with check |

### 3.3 Coverage goals

Coverage is the measurement of what the tests have actually exercised. The
vplan states numeric targets, for example:

- Code coverage: 100 percent of lines and branches in the FIFO RTL.
- Functional coverage: every occupancy value from 0 to DEPTH observed; the
  cross of (write, read, full, empty) fully observed except for the
  impossible combinations, which are explicitly listed.
- Assertion coverage: every assertion has fired at least once in a passing
  test (so we know it is actually being evaluated).

### 3.4 Signoff criteria

Signoff is the formal decision that a block is verified enough to tape out.
Typical criteria:

- All tests in the regression pass.
- Coverage goals met, or every hole has a written waiver explaining why it
  is unreachable or acceptable.
- No open bugs of severity "critical" or "major".
- Gate-level simulation of the key tests passes.
- Review meeting held with design, verification, and the architect present.

A vplan is a living document. When a bug is found that no test covered, the
first fix is to the vplan: add the feature and the test, then fix the RTL.

---

## 4. Levels of verification

Verification happens at several levels, from a single module to the finished
silicon. Each level catches different bugs.

```
   +-------------------------------------------------------------+
   |  Post-silicon: real chip on a board, real software           |
   |  +-------------------------------------------------------+  |
   |  |  Full chip: all blocks, boot ROM, firmware, pads       |  |
   |  |  +-------------------------------------------------+  |  |
   |  |  |  Subsystem: CPU + caches + interconnect          |  |  |
   |  |  |  +-------------------------------------------+  |  |  |
   |  |  |  |  Unit / block: one FIFO, one ALU, one FSM  |  |  |  |
   |  |  |  +-------------------------------------------+  |  |  |
   |  |  +-------------------------------------------------+  |  |
   |  +-------------------------------------------------------+  |
   +-------------------------------------------------------------+
```

| Level             | What is simulated             | Typical bug found                        | Speed      |
|-------------------|-------------------------------|------------------------------------------|------------|
| Unit / block      | One module, all ports driven  | Off by one, wrong flag, bad reset        | Fast       |
| Subsystem         | Several blocks wired together | Protocol mismatch between blocks         | Medium     |
| Full chip         | Entire RTL, often with firmware | Clock domain crossing, address map errors | Slow       |
| Gate-level        | Synthesised netlist with delays | Timing races, X on uninitialised flops   | Very slow  |
| Post-silicon      | The physical chip             | Analog effects, process variation, anything missed | Real time |

**Unit level** is where most bugs are found and where they are cheapest to
find, because you can drive every input directly and see every internal
signal.

**Gate-level simulation** (GLS) uses the netlist produced by synthesis
rather than your RTL. It is needed because synthesis and place-and-route
tools transform your design, and because the RTL simulator's convenient
behaviours (for example, a `reg` starting at X but your code assuming it is
0) can hide bugs that the real gates will expose. It is covered in more
detail in `05-debugging-and-waveforms.md`.

**Post-silicon** validation happens after the chip comes back from the fab.
It is expensive to debug (you cannot see inside the chip except through
special debug ports) so the goal of all pre-silicon verification is to make
post-silicon boring.

---

## 5. Directed versus constrained-random testing

### 5.1 Directed tests

A directed test is one where you, the human, choose the exact stimulus.

```verilog
// Directed: write three values, read three values, check order.
wr_data = 8'hA1; wr_en = 1; @(posedge clk);
wr_data = 8'hB2; wr_en = 1; @(posedge clk);
wr_data = 8'hC3; wr_en = 1; @(posedge clk);
wr_en = 0;
rd_en = 1; @(posedge clk); if (rd_data !== 8'hA1) $error("bad 1");
           @(posedge clk); if (rd_data !== 8'hB2) $error("bad 2");
           @(posedge clk); if (rd_data !== 8'hC3) $error("bad 3");
```

Strengths: easy to write, easy to understand, easy to debug, perfect for
bring-up and for checking a specific feature (like F4 "write when full").

Weakness: it only tests what you thought of. The Pentium FDIV bug survived
because no directed test thought of those inputs.

### 5.2 Constrained-random tests

A constrained-random test generates stimulus using a random number
generator, but within **constraints** that keep the stimulus legal and
interesting.

```
   Unconstrained random          Constrained random
   -------------------           -------------------
   any 32-bit address            address in the valid range,
                                 aligned to 4 bytes,
                                 70 percent within one 1 KB page,
                                 never the reserved region
```

Because the stimulus is random, the test cannot know the expected result in
advance. So constrained-random testing **requires** a self-checking
mechanism: a reference model or scoreboard (section 7) that computes the
expected output independently.

A single constrained-random test, run with a thousand different random
seeds, explores a thousand different scenarios. Directed tests cannot
compete with that for breadth.

### 5.3 Which to use

| Situation                                  | Use                       |
|--------------------------------------------|---------------------------|
| First simulation of a new block            | Directed                  |
| A specific tricky corner from the vplan    | Directed                  |
| Reproducing a bug report exactly           | Directed                  |
| Exploring interactions and ordering        | Constrained random        |
| Reaching coverage goals                    | Constrained random        |
| Proving a property for all inputs          | Formal (see `04-uvm-and-formal.md`) |

Real projects use all three. A common split is: 20 percent of tests
directed, 80 percent constrained random, plus formal on the control logic.

---

## 6. The testbench architecture

A professional testbench is not one long `initial` block. It is a set of
cooperating components, each with a single job. Here is the standard
picture. DUT means "design under test".

```
  +-------------------------------------------------------------------+
  |  Testbench                                                        |
  |                                                                   |
  |  +-----------+     +--------+                                     |
  |  | Stimulus  |---->| Driver |--------------------+                |
  |  | generator |     +--------+                    |                |
  |  +-----------+                                   v                |
  |        |                                   +-----------+          |
  |        |                                   |    DUT    |          |
  |        |                                   +-----------+          |
  |        |                                     |       |            |
  |        |                                +----+       +----+       |
  |        |                                v                v        |
  |        |                         +---------+       +---------+    |
  |        |                         | Monitor |       | Monitor |    |
  |        |                         | (input) |       | (output)|    |
  |        |                         +---------+       +---------+    |
  |        |                              |                 |         |
  |        v                              v                 v         |
  |  +-----------+  expected      +---------------------------------+ |
  |  | Reference |--------------->|          Scoreboard             | |
  |  |  model    |                |   compare expected vs actual    | |
  |  +-----------+                +---------------------------------+ |
  |                                        |                          |
  |                     +------------------+-----------------+        |
  |                     v                                    v        |
  |              +-------------+                    +----------------+|
  |              |  Checker /  |                    |    Coverage    ||
  |              |  assertions |                    |    collector   ||
  |              +-------------+                    +----------------+|
  +-------------------------------------------------------------------+
```

Each box:

**Stimulus generator.** Decides *what* to send: "write value 0x3C", "read",
"idle for 3 cycles". It knows nothing about pins or clock edges. In a
constrained-random test this is where the randomness lives.

**Driver.** Turns an abstract stimulus item into pin wiggles on the DUT
inputs, obeying the protocol (for example, hold `valid` high until `ready`
is seen). This is the only component that knows the input timing rules.

**Monitor.** Watches DUT pins and reconstructs abstract transactions from
them: "at cycle 137 the DUT accepted a write of 0x3C". A monitor never
drives anything. Usually there is one monitor per interface, so an input
monitor and an output monitor.

**Reference model.** A separate, simpler, obviously correct implementation
of what the DUT should do. For a FIFO it is a Python list or a SystemVerilog
queue. For an ALU it is the `+`, `-`, `&` operators of the testbench
language. For a CPU it is an instruction set simulator. The reference model
takes the same input transactions as the DUT (from the input monitor) and
produces expected output transactions.

**Scoreboard.** Compares expected transactions (from the reference model)
with actual transactions (from the output monitor). If they differ, the test
fails, with a message that says what was expected and what was seen.

**Checker / assertions.** Rules that must always hold, checked every cycle:
"`full` and `empty` are never both 1", "`valid` stays high until `ready`".
These catch protocol violations that a scoreboard (which only looks at data)
would miss.

**Coverage collector.** Records which interesting events happened, so that
at the end you can answer "did we ever test a write when full?" without
reading every log.

The reason for this separation is reuse and debugging. When the output data
is wrong, you know to look at the DUT or the reference model, not at the
driver. When the FIFO block is reused in a new chip, the driver and monitor
are reused unchanged.

### 6.1 A minimal example in plain Verilog

Here is the whole architecture, compressed into one testbench for a 4-bit
adder so that you can see each role. It is not how you would write a real
one (the later documents show cocotb and SystemVerilog versions) but every
box above is present.

```verilog
`timescale 1ns/1ps

module adder4 (
    input  wire [3:0] a,
    input  wire [3:0] b,
    output wire [4:0] sum
);
    assign sum = a + b;
endmodule

module tb_adder4;
    reg  [3:0] a, b;
    wire [4:0] sum;
    integer i;
    integer errors;
    integer seen_carry;   // coverage: did we ever produce a carry out?

    adder4 dut (.a(a), .b(b), .sum(sum));

    // Reference model: the testbench's own arithmetic, computed independently.
    function [4:0] ref_add;
        input [3:0] x, y;
        begin
            ref_add = {1'b0, x} + {1'b0, y};
        end
    endfunction

    initial begin
        errors = 0;
        seen_carry = 0;

        // Stimulus generator + driver: random inputs.
        for (i = 0; i < 200; i = i + 1) begin
            a = $urandom % 16;
            b = $urandom % 16;
            #1;  // let combinational logic settle

            // Monitor + scoreboard: compare DUT against reference.
            if (sum !== ref_add(a, b)) begin
                errors = errors + 1;
                $display("FAIL a=%0d b=%0d dut=%0d expected=%0d",
                         a, b, sum, ref_add(a, b));
            end

            // Checker: an invariant that must always hold.
            if (sum > 30) begin
                errors = errors + 1;
                $display("FAIL sum out of range: %0d", sum);
            end

            // Coverage collector.
            if (sum[4]) seen_carry = 1;
        end

        if (!seen_carry)
            $display("WARNING: coverage hole, carry out never observed");

        if (errors == 0) $display("PASS: 200 random vectors");
        else             $display("FAIL: %0d errors", errors);
        $finish;
    end
endmodule
```

Run it with:

```
iverilog -g2012 -o adder.vvp adder.v
vvp adder.vvp
```

Note three things:

1. The test is **self-checking**. Nobody reads 200 lines of output. The
   test prints PASS or FAIL.
2. The reference model (`ref_add`) is written independently of the DUT. It
   happens to use the same `+` operator here, which is fine for a trivial
   adder, but for a real block the reference is written in a different
   style (or language) so that the same misunderstanding is not made twice.
3. Coverage is measured. If `seen_carry` stayed 0, the test would still say
   PASS, but you would know your stimulus was weak.

---

## 7. Black box versus white box

**Black box** testing treats the DUT as sealed. You may only drive its
inputs and observe its outputs. Advantages: your test does not break when
the designer restructures the internals; it tests the specification, not
the implementation.

**White box** testing reaches inside. You read internal signals (with
hierarchical references such as `dut.wr_ptr`) or even force them. Advantages:
you can check things that are invisible from outside (is the internal
pointer really wrapping correctly?) and you can put the DUT into a hard to
reach state instantly instead of simulating for a million cycles to get
there.

```
   Black box                         White box
   +-------------+                  +-------------+
   | ??????????? |                  | wr_ptr rd_ptr|
   | ??????????? |                  | count  state |
   | ??????????? |                  | mem[0..15]   |
   +-------------+                  +-------------+
     ^         |                      ^   ^     |
   inputs    outputs                inputs  peek/poke  outputs
```

**Grey box** is the practical middle: black box stimulus and checking, with
a few white box assertions on internal state. Most industry testbenches are
grey box.

Rule of thumb: check behaviour from the outside, but use internal
visibility for coverage and for assertions about invariants.

---

## 8. The golden reference model

A golden reference model (often just "golden model" or "ref model") is an
implementation of the specification that the whole team agrees is correct,
and against which the RTL is judged.

Properties of a good reference model:

- **Written independently** of the RTL, ideally by a different person, from
  the specification and not from the RTL.
- **Simpler** than the RTL. It does not need to be fast or synthesisable. A
  FIFO reference model is a list with `append` and `pop(0)`.
- **Untimed or loosely timed.** It usually says what the output will be, not
  which exact cycle. The scoreboard handles the ordering.
- **Trusted more than the RTL** but not blindly. When the scoreboard reports
  a mismatch, roughly one time in five the reference model is the one that
  is wrong. That is still a bug worth finding, because it usually means the
  specification was ambiguous.

For a CPU the golden model is an instruction set simulator (ISS) such as
Spike for RISC-V. The RTL and the ISS execute the same program, and after
every instruction their register files are compared. This is called
**lock-step** or **trace comparison** and it is the standard way CPUs are
verified.

---

## 9. Coverage and coverage closure

Coverage answers the question: "How do we know we are done?"

There are three kinds.

### 9.1 Code coverage

Measured automatically by the simulator. Did every line execute? Did every
`if` take both branches? Did every bit of every signal toggle 0 to 1 and 1
to 0? Did every FSM state and transition occur?

Code coverage is necessary but not sufficient. A line can execute with the
wrong values and still count as covered.

### 9.2 Functional coverage

Written by the verification engineer to match the vplan features. Each
"coverpoint" records which values or events occurred. A "cross" records
combinations. For the FIFO:

```
coverpoint occupancy: bins 0, 1, 2 ... DEPTH
coverpoint op: bins write, read, both, idle
cross occupancy x op
    illegal bins: (occupancy == 0 and op == read) ... etc
```

100 percent functional coverage means every scenario the vplan cared about
was actually exercised.

### 9.3 Assertion coverage

Every assertion should have been evaluated (its precondition satisfied) at
least once. An assertion whose precondition never occurs is not checking
anything.

### 9.4 Coverage closure

**Coverage closure** is the process of driving all three coverage numbers to
their targets. It is a loop:

```
   +-----------------------+
   | run regression        |
   +-----------+-----------+
               v
   +-----------------------+
   | merge coverage from   |
   | all seeds and tests   |
   +-----------+-----------+
               v
   +-----------------------+     yes    +----------------+
   | all goals met?        |----------->| signoff review |
   +-----------+-----------+            +----------------+
               | no
               v
   +-----------------------+
   | inspect holes:        |
   |  - unreachable? waive |
   |  - reachable? write   |
   |    new test or tune   |
   |    constraints        |
   +-----------+-----------+
               |
               +----------------> back to run regression
```

The last few percent of coverage are always the hardest. Those are the
corner cases, and they are exactly where the bugs are.

---

## 10. Regression testing

A **regression** is the complete set of tests run together, usually every
night and on every change to the RTL. The name comes from the goal: to
detect when a change makes something that used to work stop working (a
"regression").

A regression run for a block might be 500 tests times 10 seeds each, taking
several hours on a compute farm. A full chip regression might take days.

What a regression system does:

1. Compiles the RTL and testbench once.
2. Launches each test with each seed as a separate job.
3. Collects pass/fail, log files, coverage databases.
4. Produces a report: which tests failed, with which seeds, and the first
   error message from each.
5. Merges coverage and updates the coverage dashboard.

Rules that teams follow:

- **Never commit RTL that breaks the regression.** A short "smoke" subset
  (a few minutes) is run before every commit.
- **A failing seed must be reproducible.** Every test prints its seed at the
  top of its log so that `make test SEED=1234567` recreates the failure
  exactly.
- **Tests are triaged, not ignored.** A failing test either becomes a bug
  report or a testbench fix, within a day.

---

## 11. How a bug is triaged and fixed

Here is the lifecycle of a bug in a real team.

```
   test fails in regression
            |
            v
   +---------------------+
   | 1. Reproduce        |  same seed, same test, same RTL revision
   +---------------------+
            |
            v
   +---------------------+
   | 2. Localise         |  first wrong output; walk back through waveform
   +---------------------+
            |
            v
   +---------------------+      testbench bug     +----------------------+
   | 3. Classify         |----------------------->| fix testbench, rerun |
   +---------------------+                        +----------------------+
            | RTL bug or spec ambiguity
            v
   +---------------------+
   | 4. File bug report  |  title, severity, steps to reproduce,
   |                     |  expected vs actual, waveform screenshot,
   |                     |  suspected cause, test and seed
   +---------------------+
            |
            v
   +---------------------+
   | 5. Designer fixes   |  RTL change reviewed by a second person
   +---------------------+
            |
            v
   +---------------------+
   | 6. Verifier confirms|  failing seed now passes;
   |                     |  a directed test for this exact case is added
   |                     |  to the regression so it can never return
   +---------------------+
            |
            v
   +---------------------+
   | 7. Update vplan     |  was this a feature we forgot to list?
   +---------------------+
```

Severity levels commonly used:

| Severity | Meaning                                                 |
|----------|---------------------------------------------------------|
| Critical | Chip would not function; blocks tapeout                 |
| Major    | Feature broken; must fix before tapeout                 |
| Minor    | Wrong in a rare case with a software workaround          |
| Cosmetic | Naming, comments, lint warnings                          |

A good bug report is a gift to the designer. A bad one ("FIFO broken, see
log") wastes a day. The minimum content is: exact test and seed, the first
cycle at which behaviour diverged from expectation, what was expected, what
was observed, and which signals to look at.

---

## 12. The culture: designers do not verify their own block

This is the single most important rule in verification, and it is a rule
about people, not tools.

If you design a block, you have a mental model of how it works. When you
write tests for it, you write tests for that mental model. If the mental
model is wrong (say, you misread the specification and believe `full` should
assert one entry early), your tests will check for the wrong behaviour and
pass.

An independent verifier reads the specification fresh. They build a second
mental model. Where the two models disagree, one of them is wrong, and that
disagreement is exactly what finds bugs.

Consequences in a real team:

- The verifier writes the vplan and the designer reviews it, not the other
  way round.
- The reference model is written by the verifier from the specification,
  never by copying the RTL.
- Designers *do* write basic sanity tests to make sure their block does
  something before handing it over. That is expected. But those tests are
  not signoff.
- When the scoreboard mismatches, the designer and verifier debug together.
  The bug might be in either side, or in the specification.

If you are learning alone, you cannot have a second person. The next best
thing is to **write the reference model before the RTL**, from the
specification, and to write it in a different language (Python, via cocotb)
so that you cannot copy and paste your own mistakes.

---

## 13. Pitfalls

1. **Tests that cannot fail.** A testbench that prints values but never
   compares them is not a test. Every test must end with an explicit PASS or
   FAIL and a non-zero exit status on failure. Try deliberately breaking the
   DUT and confirm the test notices.

2. **Using `==` instead of `!==` for checks.** In Verilog `==` returns X
   (unknown) if either side contains X, and an `if (x)` on an X condition
   is treated as false. So `if (sum == expected)` may silently skip a check
   when `sum` is X. Use `!==` and `===` in testbenches.

3. **Reference model copied from the RTL.** If you translate the RTL line by
   line into Python, both have the same bug. Write from the specification.

4. **Random tests without a seed printed.** A random failure that cannot be
   reproduced is nearly useless. Always print the seed.

5. **Coverage as a target instead of a measurement.** It is possible to hit
   100 percent code coverage with a test that checks nothing. Coverage tells
   you what you have not tested, not that what you tested is correct.

6. **Skipping the vplan because the block is small.** Small blocks with
   handshakes (FIFOs, arbiters, synchronisers) are where the most expensive
   bugs live, because they are reused everywhere.

7. **Checking only the happy path.** Reset in the middle of a transfer,
   back-to-back operations, writes when full, reads when empty: these need
   explicit features in the vplan.

8. **Debugging from the last error message.** The last error is usually a
   consequence. Always find the **first** divergence (see
   `05-debugging-and-waveforms.md`).

---

## 14. Exercises

### Easy

**E1.** A chip taped out on a 7 nm process has a logic bug found in
post-silicon. Using the table in section 1, estimate the minimum direct cost
of the respin in dollars and months. Then list two indirect costs that are
not in the table.

*Answer.* Mask set 15 to 30 million dollars plus 3 to 6 months of fab time.
Indirect: the whole engineering team's salary for those months (they are
mostly waiting or debugging), the missed market window (a competitor ships
first), damaged customer trust, and the cost of any silicon already
manufactured that must be scrapped.

**E2.** In the adder testbench of section 6.1, identify which lines play the
role of driver, monitor, reference model, scoreboard, checker, and coverage
collector.

*Answer.* Driver: the two `$urandom` assignments to `a` and `b`. Monitor:
reading `sum` after `#1`. Reference model: `ref_add`. Scoreboard: the
`if (sum !== ref_add(a, b))` comparison and error count. Checker: the
`if (sum > 30)` invariant. Coverage: `seen_carry`.

**E3.** Why does the adder testbench use `!==` rather than `!=`?

*Answer.* If `sum` were X (for example because a port was left
unconnected), `sum != expected` would evaluate to X, the `if` would treat X
as false, and the mismatch would not be reported. `!==` compares 4-state
values exactly, so X versus a known value is reported as a mismatch.

### Medium

**M1.** Write a vplan (features, tests, coverage goals) for a 4-bit up/down
counter with synchronous reset, an enable input, and a `wrap` output pulse
that asserts for one cycle when the counter goes from 15 to 0 (counting up)
or from 0 to 15 (counting down).

*Answer (one acceptable version).*

Features: F1 counts up by one per enabled cycle; F2 counts down by one per
enabled cycle; F3 holds value when enable is low; F4 reset forces zero on
the next edge; F5 wrap pulses exactly once on 15 to 0 when counting up; F6
wrap pulses exactly once on 0 to 15 when counting down; F7 wrap never
asserts otherwise; F8 direction can change on any cycle without losing
count; F9 reset during a wrap cycle suppresses the wrap.

Tests: `t_reset` (F4), `t_up_full_cycle` (F1, F5, F7), `t_down_full_cycle`
(F2, F6, F7), `t_enable_gaps` (F3), `t_random_dir_en` with a Python or
Verilog reference counter (F1, F2, F3, F7, F8), `t_reset_at_wrap` (F9).

Coverage: every count value 0 to 15 seen while counting up and while
counting down; the cross of (direction, enable, value in {0, 15, other});
the wrap output observed in both directions; reset observed while the
counter is at 0, 15, and a middle value.

**M2.** Modify the adder testbench of section 6.1 so that it runs a
directed phase (all four combinations of the extreme values 0 and 15 for
`a` and `b`) before the random phase, and so that it reports the seed used.
Note: with Icarus, use `$urandom(seed)` once at the start to seed.

*Answer.* Declare `integer seed;` next to the other integers, and put
the seeding at the top of the existing `initial` block (not in a separate
`initial`, which would race with the main one):

```verilog
initial begin
    errors = 0;
    seen_carry = 0;
    if (!$value$plusargs("seed=%d", seed)) seed = 1;
    $display("seed = %0d", seed);
    i = $urandom(seed);   // seeds the generator; return value discarded
    ...
```

Then a directed loop before the random one:

```verilog
for (i = 0; i < 4; i = i + 1) begin
    a = i[0] ? 4'd15 : 4'd0;
    b = i[1] ? 4'd15 : 4'd0;
    #1;
    if (sum !== ref_add(a, b)) begin
        errors = errors + 1;
        $display("FAIL directed a=%0d b=%0d dut=%0d", a, b, sum);
    end
end
```

Run with `vvp adder.vvp +seed=42`.

**M3.** Explain, with an example, how a reference model can be "too close"
to the RTL and what harm that does.

*Answer.* Suppose the specification says a FIFO's `full` flag means "no more
writes will be accepted". The designer implements `full = (count == DEPTH)`.
If the verifier writes the reference model by reading the RTL and coding
`full = (count == DEPTH)`, both agree. But suppose the specification also
says that the FIFO must accept a write in the same cycle that a read
happens even when full (feature F7 in section 3.1). The RTL ignores the
write because `full` is 1. The reference model, copied from the RTL, also
ignores it. The scoreboard sees agreement and the bug ships. A reference
model written from the specification would have accepted the write and
flagged the mismatch.

### Hard

**H1.** A regression of 300 tests times 20 seeds fails in 4 seeds of one
random test. The failing seeds all show a scoreboard mismatch roughly 50,000
cycles into the test. Describe a procedure to reduce the failure to a
directed test of fewer than 100 cycles, and explain why you want such a test
even after the bug is fixed.

*Answer.* (1) Rerun one failing seed with waveform dumping on, and find the
first cycle where the scoreboard's expected and actual differ. (2) Walk the
waveform backwards from that output to find the input transactions that led
to it; typically it is a short sequence such as "write, write, read and
write in the same cycle while count == DEPTH - 1". (3) Note the DUT state
just before that sequence (occupancy, pointer values). (4) Write a directed
test that reaches that state quickly (for example, by filling the FIFO with
DEPTH - 1 writes) and then applies the exact sequence. (5) Confirm the
directed test fails on the current RTL with the same symptom. (6) After the
fix, confirm it passes. You keep the directed test in the regression
permanently because it is a fast, deterministic guard against the same bug
being reintroduced by a future change, and because a 100-cycle test is far
easier for the next engineer to understand than a 50,000-cycle random one.

**H2.** Your team has 100 percent code coverage and 100 percent functional
coverage on a block, yet a bug is found in post-silicon. Give three distinct
ways this can happen and, for each, the process change that would catch it
next time.

*Answer.* (a) The coverage model was incomplete: a scenario was never listed
in the vplan so no coverpoint existed for it. Change: add a vplan review
with the architect and with software engineers who will use the block.
(b) The scenario was covered but the check was weak: the scoreboard only
compared data, and the bug was in timing (for example, a flag asserting one
cycle late). Change: add assertions on the timing relationships and make
sure the scoreboard checks them or a checker does. (c) The bug is not
visible in RTL simulation: it comes from synthesis (a wrong constraint, an
X that RTL treated as 0), from a clock domain crossing that RTL simulation
does not model realistically, or from an analog effect. Change: gate-level
simulation with X-pessimism on, dedicated clock domain crossing checks, and
post-layout timing analysis reviewed against the vplan.

---

## 15. Where this shows up in a real chip

In a real chip project the verification plan is the first document written
after the specification and the last one closed before tapeout. A team
building, for example, a Bluetooth controller has a block-level vplan for
every module (the FIFOs, the encryption engine, the packet parser), a
subsystem vplan for the radio interface, and a full-chip vplan that includes
booting real firmware. Each vplan is reviewed with the architect. Regression
runs on a compute farm every night; the morning starts with the failure
list. Bugs are tracked in a database with severity and owner, and the weekly
project meeting reports the count of open critical bugs and the coverage
percentage. Tapeout is a signoff meeting where the verification lead
presents the coverage report, the open bug list, and the waivers, and the
project lead decides whether to spend the mask cost. The 2:1 ratio means
that if you join such a team, you will spend most of your early career
inside the architecture drawn in section 6, and the habits in this document
(self-checking tests, first divergence, printed seeds, independence from the
designer) are what will get you trusted with a block of your own.
