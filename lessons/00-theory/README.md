# Lesson 0: Basic theory of digital chips

Read this before touching any tool. Everything later builds on these ideas.

## 1. Why chips use only 0 and 1

A chip is a slab of silicon with billions of tiny electrically controlled
switches on it, called transistors. A switch is either on or off. Wires
carry either a high voltage (call it 1) or a low voltage (call it 0).

We could in principle use ten voltage levels for decimal digits, but noise,
heat, and manufacturing variation make it unreliable to tell 0.6V from 0.7V.
Telling "near 0V" from "near 1V" is easy and robust. So we use two levels.
Everything else, numbers, text, images, instructions, is encoded as patterns
of 0s and 1s.

One 0-or-1 is a bit. Eight bits is a byte. A 64-bit CPU moves 64 bits at once.

## 2. The transistor as a switch

A MOSFET has three terminals: gate, source, drain. Voltage on the gate
decides whether current can flow between source and drain.

- nMOS: gate at 1 -> switch closed (conducts). gate at 0 -> open.
- pMOS: the opposite. gate at 0 -> closed. gate at 1 -> open.

CMOS, the technology in essentially every modern chip, always pairs them:
pMOS pulls the output up to 1, nMOS pulls it down to 0, and only one of
them is ever on. That is why CMOS uses almost no power when idle.

The simplest CMOS circuit is the inverter (NOT gate), 2 transistors:

        VDD (1)
         |
       [pMOS]  <- on when in = 0, connects out to 1
         |
   in ---+--- out
         |
       [nMOS]  <- on when in = 1, connects out to 0
         |
        GND (0)

in = 0: pMOS on, nMOS off, out = 1
in = 1: pMOS off, nMOS on, out = 0

A NAND gate is 4 transistors. That is the whole physical basis of computing.

## 3. Logic gates and truth tables

A gate takes 1 or more bits in and produces 1 bit out. A truth table lists
the output for every possible input. With 2 inputs there are 4 rows.

    a b | AND  OR  XOR  NAND  NOR
    ----+--------------------------
    0 0 |  0   0    0    1     1
    0 1 |  0   1    1    1     0
    1 0 |  0   1    1    1     0
    1 1 |  1   1    0    0     0

    a | NOT
    --+----
    0 |  1
    1 |  0

Verilog operators:  AND &   OR |   XOR ^   NOT ~   NAND ~(a&b)   NOR ~(a|b)

Ways to remember:
- AND: both. OR: at least one. XOR: exactly one (they differ).
- NAND/NOR: the N means "then invert".

## 4. Boolean algebra: the math of gates

Gates obey algebra rules, which let you simplify circuits on paper before
building them. Fewer gates = smaller, faster, cooler chip.

Notation: AND is written as multiplication (ab), OR as addition (a+b),
NOT as a bar or a prime (a').

Key identities:
    a + 0 = a          a . 1 = a
    a + 1 = 1          a . 0 = 0
    a + a = a          a . a = a
    a + a' = 1         a . a' = 0
    (a')' = a
    a(b + c) = ab + ac                       distributive
    a + bc = (a + b)(a + c)                  distributive (the other way, unlike normal algebra)
    (ab)' = a' + b'                          De Morgan
    (a + b)' = a' b'                         De Morgan

De Morgan is the one you will use constantly. It says a NAND is the same
as an OR of inverted inputs, and a NOR is an AND of inverted inputs.

## 5. NAND is universal

Every gate can be built from NAND alone:
    NOT a     = NAND(a, a)
    AND(a,b)  = NOT(NAND(a,b)) = NAND(NAND(a,b), NAND(a,b))
    OR(a,b)   = NAND(NOT a, NOT b)          <- De Morgan

So a chip fab really only has to make one gate well. In practice they make
a library of a few hundred cells, but this is why "NAND gate count" is a
real unit of chip size.

## 6. From truth table to circuit

Any truth table can be turned into gates mechanically:
1. Find each row where the output is 1.
2. For each such row, write an AND term that is true only for that input
   combination (use a' for a 0, a for a 1).
3. OR all the terms together.

Example, XOR:  output is 1 on rows 01 and 10.
    row 01 -> a' b
    row 10 -> a  b'
    XOR = a'b + ab'

This is called sum-of-products. It is exactly what synthesis tools do,
then they apply the algebra rules to shrink it.

## 7. Combinational vs sequential logic

Combinational: output depends only on current inputs. No memory.
Gates, adders, multiplexers. Change the input, the output changes after a
tiny delay. Lesson 1 and 2 are all combinational.

Sequential: output depends on current inputs AND on stored state.
Requires memory elements (flip-flops). Counters, registers, CPUs.

The bridge between the two is the clock.

## 8. The clock

A clock is a signal that flips 0,1,0,1 at a fixed rate. 3 GHz means
3 billion cycles per second.

A flip-flop is a 1-bit memory. It ignores its input except at the instant
the clock rises from 0 to 1 (the "rising edge"). At that instant it copies
the input to its output and holds it until the next edge.

    input  ___/‾‾‾‾‾‾‾‾‾‾‾‾‾\_______
    clock  __/‾‾\__/‾‾\__/‾‾\__/‾‾\_
    output _______/‾‾‾‾‾‾‾‾‾‾‾‾\____
                  ^ copied at this edge

Why this matters: between clock edges, combinational logic has time to
settle. The clock chops time into discrete steps so a chip behaves
predictably. The maximum clock speed of a chip is set by the slowest
combinational path between two flip-flops. Making that path shorter is
most of what "making a chip faster" means.

A digital chip is therefore just:
    flip-flops -> combinational logic -> flip-flops -> combinational logic ...
all stepping forward together on each clock edge.

## 9. Numbers in binary

    decimal  binary(4-bit)  hex
       0       0000          0
       1       0001          1
       2       0010          2
       5       0101          5
      10       1010          A
      15       1111          F

n bits can hold 2^n values. 8 bits: 0 to 255. 32 bits: about 4 billion.
Hex is just shorthand: one hex digit = 4 bits.

Adding in binary works like decimal with carries:
    0+0=0   0+1=1   1+0=1   1+1=0 carry 1

The circuit that does 1+1=0 carry 1 is:  sum = a XOR b,  carry = a AND b.
That is a "half adder", two gates. Chain them and you have an adder, and
you are most of the way to an ALU, the heart of a CPU.

## Exercises

1. Write the truth table for a 3-input AND and a 3-input OR (8 rows each).
2. Use De Morgan to show that NOR(a,b) = AND(NOT a, NOT b).
3. Build XOR out of only NAND gates. (Answer: it takes 4.)
4. Design, from truth table, a circuit whose output is 1 when the
   2-bit input is 2 or 3. Simplify it. (You should get a single wire.)
5. A flip-flop's input is 1 for a moment between two rising clock edges,
   then goes back to 0 before the next edge. What does the output do?
6. Convert to binary: 7, 12, 100. Convert to decimal: 1011, 11111111.

## What comes next

Lesson 1 puts section 3 into Verilog and runs it in a simulator.
Lesson 2 builds the half adder, full adder, and multiplexer from section 9.
Lesson 3 builds the flip-flop and counter from section 8.
