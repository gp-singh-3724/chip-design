# Number systems: how a chip represents numbers

**What you will learn**
- How to read and write numbers in binary, octal, and hexadecimal, and convert between them and decimal by hand.
- How a chip stores negative numbers (two's complement), why that scheme works, and how to detect overflow.
- How to add, subtract, and multiply binary numbers on paper the way the hardware does it.
- What bit widths, ranges, sign extension, and shifting mean for the circuits you will design.
- How numbers are written in Verilog so that your code means what you think it means.

**Prerequisites**
- Section 9 of `lessons/00-theory/README.md` (the short introduction to binary).
- Comfort with decimal arithmetic and the idea of "place value" (the 3 in 300 means three hundreds).

---

## 1. Why this matters: a chip is nothing but numbers

Every wire in a digital chip carries either a 0 or a 1. A group of wires carries a pattern of 0s and 1s. Whether that pattern means the number 200, the letter "A", a pixel colour, or a CPU instruction is entirely a matter of interpretation. The hardware does not know. It only shifts patterns around and combines them.

So before you can design an adder, a counter, or a processor, you must be fluent in the language those patterns speak. This document is that fluency. It looks like a maths lesson, but everything in it corresponds directly to wires, gates, and the bugs you will make if you get it wrong.

A very common category of real chip bugs is "the number was one bit too narrow" or "the designer forgot that the value was signed". Those bugs cost companies months. Learn this properly once.

---

## 2. Place value: the one idea behind every number system

In decimal (base 10) the number 4072 means:

```
4072 = 4 x 1000 + 0 x 100 + 7 x 10 + 2 x 1
     = 4 x 10^3 + 0 x 10^2 + 7 x 10^1 + 2 x 10^0
```

Each position is worth ten times the position to its right. The digits available are 0 to 9 (ten of them).

Every other number system is the same idea with a different base. In base B, each position is worth B times the one to its right, and the digits available are 0 to B-1.

| Base | Name        | Digits                  | Why chips use it                      |
|------|-------------|-------------------------|---------------------------------------|
| 2    | Binary      | 0, 1                    | Matches on/off transistors            |
| 8    | Octal       | 0 to 7                  | One digit per 3 bits (old systems)    |
| 10   | Decimal     | 0 to 9                  | Human habit                           |
| 16   | Hexadecimal | 0 to 9, A to F          | One digit per 4 bits (very common)    |

Hexadecimal is usually shortened to "hex". Its extra digits are:

```
A = 10   B = 11   C = 12   D = 13   E = 14   F = 15
```

Case does not matter: `ff` and `FF` are the same value.

### 2.1 Powers of two you should memorise

You will use these constantly. The table below is worth knowing cold.

```
2^0  = 1        2^8  = 256        2^16 = 65,536
2^1  = 2        2^9  = 512        2^20 = 1,048,576   (about 1 million, "1 Mi")
2^2  = 4        2^10 = 1,024      2^24 = 16,777,216
2^3  = 8        2^11 = 2,048      2^30 = 1,073,741,824 (about 1 billion, "1 Gi")
2^4  = 16       2^12 = 4,096      2^32 = 4,294,967,296
2^5  = 32       2^13 = 8,192      2^40 = about 1.1 trillion
2^6  = 64       2^14 = 16,384     2^64 = about 1.8 x 10^19
2^7  = 128      2^15 = 32,768
```

Useful rule of thumb: 2^10 is about 10^3. So 2^20 is about 10^6 and 2^30 is about 10^9.

---

## 3. Binary to decimal

Write the place values above each bit, then add up the places that hold a 1.

### Worked example: 1011 0110 (binary) to decimal

```
place:   128  64  32  16   8   4   2   1
bit:       1   0   1   1   0   1   1   0
```

Add the place values where the bit is 1:

```
128 + 32 + 16 + 4 + 2 = 182
```

So `10110110` in binary is 182 in decimal.

### Worked example: 1111 1111 to decimal

All eight bits set:

```
128 + 64 + 32 + 16 + 8 + 4 + 2 + 1 = 255
```

Shortcut: n ones in a row equals 2^n - 1. Eight ones is 2^8 - 1 = 255. This shortcut comes up constantly when reasoning about the maximum value a register can hold.

---

## 4. Decimal to binary

There are two methods. Learn both. The subtraction method is faster for small numbers; the division method is mechanical and works for any size.

### 4.1 Method A: repeated subtraction of powers of two

Find the largest power of two that fits, subtract it, repeat.

**Worked example: 157 to binary**

```
157 - 128 = 29     -> bit 7 (128) is 1
 29 -  64  (does not fit) -> bit 6 is 0
 29 -  32  (does not fit) -> bit 5 is 0
 29 -  16 = 13     -> bit 4 is 1
 13 -   8 =  5     -> bit 3 is 1
  5 -   4 =  1     -> bit 2 is 1
  1 -   2  (does not fit) -> bit 1 is 0
  1 -   1 =  0     -> bit 0 is 1
```

Reading the bits from bit 7 down to bit 0: `1001 1101`.

Check: 128 + 16 + 8 + 4 + 1 = 157. Correct.

### 4.2 Method B: repeated division by two

Divide by 2, write down the remainder, repeat with the quotient until it reaches 0. The remainders read from last to first are the binary digits.

**Worked example: 157 to binary**

```
157 / 2 = 78  remainder 1    <- least significant bit (bit 0)
 78 / 2 = 39  remainder 0
 39 / 2 = 19  remainder 1
 19 / 2 =  9  remainder 1
  9 / 2 =  4  remainder 1
  4 / 2 =  2  remainder 0
  2 / 2 =  1  remainder 0
  1 / 2 =  0  remainder 1    <- most significant bit (bit 7)
```

Reading the remainders from bottom to top: `1001 1101`. Same answer.

Why does this work? Dividing by 2 and taking the remainder asks "is this number odd?", which is exactly "is bit 0 set?". Dividing again shifts every bit one place right, so the next remainder is bit 1, and so on.

### 4.3 Terminology: MSB and LSB

- **MSB** (most significant bit): the leftmost bit, worth the most. In an 8-bit number it is bit 7.
- **LSB** (least significant bit): the rightmost bit, worth 1. It is bit 0.

In Verilog and in this whole curriculum, bit 0 is on the right and is the LSB. A bus is written `[7:0]`, meaning bit 7 down to bit 0.

---

## 5. Hexadecimal: the shorthand you will actually use

Nobody reads 32-bit values as 32 binary digits. Hex packs each group of 4 bits into one digit. Since 16 = 2^4, the grouping is exact.

### 5.1 The 4-bit table (memorise it)

```
bin   hex  dec       bin   hex  dec
0000   0    0        1000   8    8
0001   1    1        1001   9    9
0010   2    2        1010   A   10
0011   3    3        1011   B   11
0100   4    4        1100   C   12
0101   5    5        1101   D   13
0110   6    6        1110   E   14
0111   7    7        1111   F   15
```

### 5.2 Binary to hex

Group the bits into fours starting from the right (the LSB). Pad the leftmost group with zeros if needed. Replace each group with its hex digit.

**Worked example: 1 0110 1110 1011 to hex**

```
Pad to a multiple of 4:   0001 0110 1110 1011
Convert each group:         1    6    E    B
```

Result: `16EB`.

### 5.3 Hex to binary

Replace each hex digit with its 4-bit pattern.

**Worked example: 3F8 to binary**

```
3    F    8
0011 1111 1000
```

Result: `0011 1111 1000`, or dropping leading zeros, `11 1111 1000`.

### 5.4 Hex to decimal

Place values are powers of 16: 1, 16, 256, 4096, 65536, ...

**Worked example: 3F8 to decimal**

```
3 x 256 + F x 16 + 8 x 1
= 3 x 256 + 15 x 16 + 8
= 768 + 240 + 8
= 1016
```

### 5.5 Decimal to hex

Repeated division by 16, or go through binary first.

**Worked example: 1016 to hex (division method)**

```
1016 / 16 = 63  remainder 8    -> last digit 8
  63 / 16 =  3  remainder 15   -> F
   3 / 16 =  0  remainder 3    -> 3
```

Read bottom to top: `3F8`. Matches the previous example.

### 5.6 Common hex values you will see everywhere

```
0xF        = 15         all ones in 4 bits
0xFF       = 255        all ones in 8 bits (a byte)
0xFFFF     = 65,535     all ones in 16 bits
0xFFFFFFFF = 4,294,967,295   all ones in 32 bits
0x80       = 128        only the MSB of a byte set
0x8000_0000 = 2^31      only the MSB of a 32-bit word set
0x1000     = 4,096      2^12, a common page size
0x400      = 1,024      2^10
```

The prefix `0x` is the C and Python convention for hex. Verilog uses `'h` instead (section 14).

---

## 6. Octal

Octal groups bits in threes. It was common when machines had 12-bit, 18-bit, or 36-bit words (all multiples of 3). It survives today mostly in Unix file permissions (`chmod 755`) and occasionally in old Verilog.

**Worked example: 1101 0110 (binary) to octal**

```
Group in threes from the right, pad left:  011 010 110
Convert:                                     3   2   6
```

Result: `326` octal. Check via decimal: 3 x 64 + 2 x 8 + 6 = 192 + 16 + 6 = 214. And 1101 0110 = 128 + 64 + 16 + 4 + 2 = 214. Correct.

You will rarely need octal. Know it exists and how it works.

---

## 7. Bit widths and ranges

A physical register has a fixed number of wires. That fixed width decides which numbers it can hold.

An n-bit **unsigned** number can hold 2^n distinct values, from 0 to 2^n - 1.

| Width | Distinct values | Unsigned range           | Typical use                     |
|-------|-----------------|--------------------------|---------------------------------|
| 1     | 2               | 0 to 1                   | A flag                          |
| 4     | 16              | 0 to 15                  | A hex digit, a "nibble"         |
| 8     | 256             | 0 to 255                 | A byte, a character, a colour   |
| 12    | 4,096           | 0 to 4,095               | Some ADC outputs                |
| 16    | 65,536          | 0 to 65,535              | Audio samples, short ints       |
| 32    | about 4.29 x 10^9 | 0 to 4,294,967,295     | Addresses, ints                 |
| 64    | about 1.8 x 10^19 | 0 to 18,446,744,073,709,551,615 | Modern addresses, timestamps |

ADC means analog to digital converter, a block that turns a voltage into a number.

### 7.1 How many bits do I need?

To hold values 0 to N, you need the smallest n such that 2^n > N. Equivalently, n = ceil(log2(N + 1)).

**Worked example**: a counter counts 0 to 999. 2^9 = 512 is too small. 2^10 = 1024 > 999. So 10 bits.

**Worked example**: a memory has 4096 locations. Addresses run 0 to 4095. 2^12 = 4096, so 12 address bits. (Memory sizes are almost always exact powers of two for this reason.)

### 7.2 Wrap-around

If you add 1 to the maximum value of an n-bit register, the result does not fit. The hardware simply drops the bit that fell off the top. The value wraps to 0.

```
8-bit:  1111 1111 + 1 = 1 0000 0000
                        ^ this 9th bit has no wire to live on, it is lost
        result stored:    0000 0000 = 0
```

This is called **modular arithmetic**: all results are taken modulo 2^n. It is not a bug in the hardware; it is how the hardware works. Whether it is a bug in your design depends on whether you intended it. Counters that deliberately wrap are common. Money calculations that accidentally wrap are catastrophic.

---

## 8. Binary addition by hand

Exactly like decimal column addition, but the only digits are 0 and 1 and you carry when a column reaches 2.

```
0 + 0 = 0
0 + 1 = 1
1 + 0 = 1
1 + 1 = 0, carry 1       (that is, 2 = "10" in binary)
1 + 1 + 1 = 1, carry 1   (that is, 3 = "11" in binary)
```

### Worked example: 0101 1011 + 0011 0110

Write the carries above. Work from the right.

```
carry:    1 1 1 1   1 1 0
          0 1 0 1   1 0 1 1      (= 91)
        + 0 0 1 1   0 1 1 0      (= 54)
        -------------------
          1 0 0 1   0 0 0 1      (= 145)
```

Step by step, from bit 0 (rightmost):

```
bit 0:  1 + 0         = 1, carry 0
bit 1:  1 + 1         = 0, carry 1
bit 2:  0 + 1 + 1     = 0, carry 1
bit 3:  1 + 0 + 1     = 0, carry 1
bit 4:  1 + 1 + 1     = 1, carry 1
bit 5:  0 + 1 + 1     = 0, carry 1
bit 6:  1 + 0 + 1     = 0, carry 1
bit 7:  0 + 0 + 1     = 1, carry 0
```

Check in decimal: 91 + 54 = 145. And 1001 0001 = 128 + 16 + 1 = 145. Correct.

Every one of those eight steps is exactly what one **full adder** circuit does: take two bits and a carry-in, produce a sum bit and a carry-out. Chain eight of them and you have the adder from `04-combinational-building-blocks.md`.

---

## 9. Signed numbers: the problem

Unsigned numbers cannot represent -5. But a chip needs negative numbers for subtraction, for audio (waveforms go below zero), for coordinates, for control loops. We need a way to represent sign using only 0s and 1s.

Three schemes have been used historically. Two are bad and one is used everywhere. Understanding why the bad ones are bad is the fastest way to understand why the good one is good.

### 9.1 Sign-magnitude (bad)

Use the MSB as a sign flag (0 = positive, 1 = negative) and the remaining bits as the magnitude.

```
4-bit sign-magnitude:
0101 = +5
1101 = -5
0000 = +0
1000 = -0    <- two representations of zero. Wasteful and confusing.
```

Worse, addition does not work with an ordinary adder. To compute +5 + (-3) you must compare magnitudes, subtract the smaller from the larger, and pick a sign. That is a separate, slower circuit.

### 9.2 One's complement (bad)

Negate by flipping every bit.

```
0101 = +5
1010 = -5   (flip every bit)
0000 = +0
1111 = -0   <- still two zeros
```

Addition almost works with an ordinary adder, but you have to add the carry-out back into the result ("end-around carry"). Still an extra step.

### 9.3 Two's complement (good, universal)

Negate by flipping every bit and then adding 1.

```
+5  = 0101
flip: 1010
+1:   1011  = -5
```

This has one zero, and ordinary unsigned addition hardware gives the correct signed result with no extra steps. Every CPU, every DSP (digital signal processor), every Verilog `signed` type uses two's complement. The rest of this document assumes it.

---

## 10. Two's complement in depth

### 10.1 The definition that explains everything

In an n-bit two's complement number, the MSB has a **negative** place value of -2^(n-1). All other bits have their usual positive place values.

For 4 bits:

```
place:   -8   4   2   1
```

That is the entire trick. Let us read some 4-bit patterns with it:

```
0000 =  0
0111 =  4 + 2 + 1       = +7   (largest positive)
1000 = -8               = -8   (most negative)
1111 = -8 + 4 + 2 + 1   = -1
1011 = -8 + 2 + 1       = -5
0101 =  4 + 1           = +5
```

Notice:
- If the MSB is 0, the number is non-negative and reads exactly like unsigned.
- If the MSB is 1, the number is negative.
- The range is -2^(n-1) to +2^(n-1) - 1. It is asymmetric: there is one more negative number than positive, because zero takes one of the "positive" slots.

| Width | Signed range                                   |
|-------|------------------------------------------------|
| 4     | -8 to +7                                       |
| 8     | -128 to +127                                   |
| 16    | -32,768 to +32,767                             |
| 32    | -2,147,483,648 to +2,147,483,647               |
| 64    | about -9.2 x 10^18 to +9.2 x 10^18             |

### 10.2 Why "flip and add 1" is the same as the negative place value

Take any n-bit pattern x. Flipping every bit gives (2^n - 1) - x, because a pattern of all ones is 2^n - 1 and flipping subtracts each bit from 1. Adding 1 then gives 2^n - x.

So "flip and add 1" computes 2^n - x. Modulo 2^n (which is what n-bit hardware does), 2^n - x is the same as -x. That is the whole proof: two's complement negation is subtraction from 2^n, and n-bit hardware works modulo 2^n, so it behaves exactly like -x.

**Worked example (4-bit, 2^n = 16)**: x = 5. 16 - 5 = 11 = 1011. And 1011 with the negative-MSB reading is -8 + 3 = -5. Both views agree.

### 10.3 Why ordinary addition just works

Because a negative number -x is stored as 16 - x (in 4 bits), adding it to y gives y + 16 - x = (y - x) + 16. The +16 is a carry out of the top bit, which the 4-bit hardware drops. The remaining 4 bits are y - x. Subtraction has happened using only an adder.

**Worked example: 7 + (-5) in 4 bits**

```
   0111   (+7)
 + 1011   (-5)
 ------
 1 0010
 ^ carry out, discarded
```

Result: 0010 = +2. Correct, 7 - 5 = 2.

**Worked example: -3 + (-4) in 4 bits**

```
-3 = flip(0011) + 1 = 1100 + 1 = 1101
-4 = flip(0100) + 1 = 1011 + 1 = 1100

   1101
 + 1100
 ------
 1 1001
 ^ discarded
```

Result: 1001 = -8 + 1 = -7. Correct.

### 10.4 Negation, worked both ways

Negation is its own inverse. Apply flip-and-add-1 twice and you get the original back.

```
+6  = 0110
flip  1001
+1    1010  = -6           (check: -8 + 2 = -6)

-6  = 1010
flip  0101
+1    0110  = +6           back where we started
```

**Shortcut for negation by hand**: copy bits from the right up to and including the first 1, then flip everything to the left of it.

```
x     = 0010 1000
                ^ rightmost 1 is bit 3
copy bits 0..3 as they are:      ...1000
flip bits 4..7:            1101 1000
-x    = 1101 1000
```

Check: 0010 1000 = 40. 1101 1000 = -128 + 64 + 16 + 8 = -40. Correct.

### 10.5 The two special cases

**Negating zero**: flip(0000) = 1111, +1 = 1 0000, drop the carry, get 0000. Good: -0 = 0, only one zero.

**Negating the most negative number**: in 4 bits, -8 = 1000. flip = 0111, +1 = 1000. We get -8 back. +8 does not exist in 4-bit signed, so negation overflowed and silently returned the wrong answer. This is a real trap: in C, `-INT_MIN` is undefined behaviour for exactly this reason, and in hardware you must decide what your negate block does with this input. Many designs add a "saturate" option that clamps to +2^(n-1) - 1 instead.

---

## 11. Subtraction using two's complement

Hardware never builds a separate subtractor. To compute a - b, it computes a + (-b) = a + flip(b) + 1. The "+1" is fed in as the carry-in to the adder, which costs nothing. So a subtractor is an adder plus a row of inverters (or XOR gates) on the b input.

### Worked example: 9 - 4 in 8 bits

```
 9 = 0000 1001
 4 = 0000 0100
flip(4) = 1111 1011

   0000 1001    (9)
 + 1111 1011    (flip of 4)
 +         1    (carry-in)
 -----------
 1 0000 0101
 ^ discarded
```

Result: 0000 0101 = 5. Correct.

### Worked example: 4 - 9 in 8 bits (negative result)

```
flip(9) = 1111 0110

   0000 0100    (4)
 + 1111 0110    (flip of 9)
 +         1
 -----------
 0 1111 1011    (no carry out this time)
```

Result: 1111 1011. Negative MSB, so read it as -128 + 64 + 32 + 16 + 8 + 2 + 1 = -5. Correct.

Note the carry-out was 1 when the result was non-negative and 0 when the result was negative. For **unsigned** subtraction that carry-out is the "no borrow" flag: carry-out = 1 means a >= b. CPUs expose this as the carry flag.

---

## 12. Overflow detection

Overflow means the true result does not fit in the available bits. The rules differ for unsigned and signed, and confusing them is a classic bug.

### 12.1 Unsigned overflow

Simple: overflow happened if and only if there is a carry out of the MSB.

```
   1111 1111   (255)
 + 0000 0001   (1)
 -----------
 1 0000 0000   carry out = 1 -> unsigned overflow. Stored result 0 is wrong.
```

### 12.2 Signed overflow

The carry out tells you nothing useful for signed numbers (in section 10.3, 7 + (-5) produced a carry out and was perfectly correct). Instead, use this rule:

> Signed overflow happens only when adding two numbers of the same sign produces a result of the opposite sign.

Adding a positive and a negative can never overflow, because the true result is between them and both fit.

**Worked example: 5 + 6 in 4 bits (range is -8 to +7)**

```
   0101   (+5)
 + 0110   (+6)
 ------
   1011
```

Both inputs have MSB 0 (positive). Result has MSB 1 (negative, reads as -5). Positive + positive gave negative: **overflow**. The true answer, 11, does not fit in 4-bit signed.

**Worked example: -7 + (-3) in 4 bits**

```
-7 = 1001,  -3 = 1101
   1001
 + 1101
 ------
 1 0110   -> result 0110 = +6
```

Negative + negative gave positive: **overflow**. True answer -10 is below -8.

### 12.3 The hardware formula

Let c_msb be the carry **into** the MSB position and c_out be the carry **out of** the MSB. Then:

```
signed_overflow = c_msb XOR c_out
```

Why: if both carries are equal, the MSB was computed consistently with the rest. If they differ, the sign bit received a carry it should not have (or missed one it needed).

Check on 5 + 6: bit 3 receives carry 1 from bit 2 (since 1 + 1 in bit 2 carries), and produces carry out 0. 1 XOR 0 = 1. Overflow. Correct.

Check on 7 + (-5) from section 10.3: carry into bit 3 was 1, carry out was 1. 1 XOR 1 = 0. No overflow. Correct.

An equivalent formula using only the sign bits, where a3, b3, s3 are the MSBs of the two inputs and the sum:

```
signed_overflow = (a3 AND b3 AND NOT s3) OR (NOT a3 AND NOT b3 AND s3)
```

This is exactly the "same sign in, opposite sign out" rule written as gates. Both forms appear in real ALU designs; the XOR-of-carries form is cheaper.

---

## 13. Sign extension and zero extension

Frequently you must move a narrow number into a wider register. An 8-bit value into a 32-bit register, for instance. How do you fill the extra bits?

### 13.1 Zero extension (for unsigned)

Fill the new upper bits with 0.

```
8-bit unsigned 1001 0110 (150)
16-bit:   0000 0000 1001 0110   still 150. Correct.
```

### 13.2 Sign extension (for signed)

Copy the MSB into all the new upper bits.

```
8-bit signed 1001 0110  = -128 + 16 + 4 + 2 = -106
16-bit:   1111 1111 1001 0110

Check: -32768 + 16384 + 8192 + 4096 + 2048 + 1024 + 512 + 256 + 128 + 16 + 4 + 2
     = -32768 + 32640 + 22 = -106. Correct.
```

If you had zero-extended instead, you would get 0000 0000 1001 0110 = +150. Wrong sign, wrong value. This is one of the most common bugs in Verilog written by beginners, because Verilog zero-extends by default unless you tell it the value is signed (section 14.4).

Why does copying the sign bit work? In the 8-bit number the MSB is worth -128. In the 16-bit number we want the same value. The new MSB is worth -32768, and the new bits 8 to 14 together are worth +32640. Setting all of them to 1 gives -32768 + 32640 = -128. So the combined contribution of the extended bits is exactly what the old MSB contributed. Nothing changed.

### 13.3 Truncation (going narrower)

Dropping upper bits is safe only if the value fits in the narrower width. For signed values that means all the dropped bits plus the new MSB must be identical (all 0 or all 1).

```
16-bit 1111 1111 1001 0110 (-106) -> drop top 8 -> 1001 0110 (-106). Safe.
16-bit 0000 0001 0010 1100 (300)  -> drop top 8 -> 0010 1100 (44).   Wrong, 300 does not fit in 8 bits.
```

---

## 14. Shifting as multiply and divide

Moving all bits one position to the left doubles the number (each bit moves to a place worth twice as much). Moving right halves it.

```
0000 0110 (6)  << 1  = 0000 1100 (12)
0000 0110 (6)  << 2  = 0001 1000 (24)
0001 1000 (24) >> 1  = 0000 1100 (12)
0001 1000 (24) >> 3  = 0000 0011 (3)
```

In general: `x << k` = x times 2^k, and `x >> k` = floor(x / 2^k) for unsigned x.

Shifting is free in hardware: it is just wiring, no gates. Multiplying by 2^k costs nothing. This is why hardware designers arrange for buffer sizes, memory pages, and block sizes to be powers of two.

### 14.1 Logical vs arithmetic right shift

For right shifts, what fills the vacated MSB?

- **Logical shift right**: fill with 0. Correct for unsigned.
- **Arithmetic shift right**: fill with a copy of the old MSB (sign extension). Correct for signed.

```
signed 1111 1000 (-8)
logical >> 1:     0111 1100 = +124     WRONG for signed
arithmetic >> 1:  1111 1100 = -4       CORRECT, -8 / 2 = -4
```

Arithmetic right shift rounds toward negative infinity, not toward zero:

```
signed 1111 1001 (-7)
arithmetic >> 1:  1111 1100 = -4     (true -7/2 = -3.5, rounded down to -4)
```

C and most CPUs behave this way. If you need round-toward-zero, you need extra logic.

Left shifts are the same for signed and unsigned (fill with 0 from the right), but a signed left shift can overflow by pushing a significant bit into or out of the sign position.

### 14.2 Multiply by constants using shifts and adds

Synthesis tools turn `x * 10` into shifts and adds because a shift is free and an adder is much cheaper than a multiplier:

```
x * 10 = x * 8 + x * 2 = (x << 3) + (x << 1)
x * 7  = x * 8 - x     = (x << 3) - x
```

---

## 15. Binary multiplication by hand

Same as decimal long multiplication, but each partial product is either the top number (times 1) or zero (times 0), shifted left by its position.

### Worked example: 1101 (13) x 1011 (11), unsigned

```
            1 1 0 1        (13)
          x 1 0 1 1        (11)
          ---------
            1 1 0 1        13 x 1, shift 0
          1 1 0 1          13 x 1, shift 1
        0 0 0 0            13 x 0, shift 2
    + 1 1 0 1              13 x 1, shift 3
    ---------------
    1 0 0 0 1 1 1 1
```

Let us add the partial products column by column (with carries shown):

```
carry:     1 1 1 1 1
             0 0 0 1 1 0 1
             0 0 1 1 0 1 0
             0 0 0 0 0 0 0
           + 1 1 0 1 0 0 0
           ---------------
           1 0 0 0 1 1 1 1
```

Result: 1000 1111 = 128 + 8 + 4 + 2 + 1 = 143. Check: 13 x 11 = 143. Correct.

Key fact: multiplying an n-bit number by an m-bit number produces up to n + m bits. 4 x 4 needed 8 bits here. In Verilog, if you declare the product as only 4 bits wide, you silently keep only the low 4 bits (1111 = 15) and lose the rest.

### 15.1 Signed multiplication

Two's complement multiplication needs care: you must sign-extend both operands to the full product width before multiplying, or use a dedicated signed multiplier algorithm (Booth's algorithm). If you feed signed numbers into an unsigned multiplier you get garbage. Verilog handles this correctly only if **both** operands are declared `signed` (section 14.4).

**Worked example: -3 x 2 in 4 bits, result in 8 bits**

Sign-extend first: -3 = 1101 -> 1111 1101. 2 = 0010 -> 0000 0010.

Multiply the 8-bit values and keep the low 8 bits of the result:

```
1111 1101 x 0000 0010 = 1111 1101 << 1 = 1 1111 1010, keep 8 bits: 1111 1010
```

1111 1010 = -128 + 64 + 32 + 16 + 8 + 2 = -6. Correct.

---

## 16. Fixed-point numbers

Chips often need fractions (audio gain of 0.75, a filter coefficient of 0.3125) but floating-point hardware is large and slow. **Fixed point** stores a fraction as an integer with an implied binary point at a fixed position.

### 16.1 Q notation

"Qm.n" means m integer bits and n fractional bits. The stored integer I represents the real value I / 2^n.

**Worked example: unsigned Q4.4 (8 bits, 4 integer, 4 fraction)**

```
place:   8   4   2   1  .  1/2  1/4  1/8  1/16
bits:    0   1   1   0  .   1    1    0    0
```

Value = 4 + 2 + 0.5 + 0.25 = 6.75. As an integer the pattern 0110 1100 is 108, and 108 / 16 = 6.75. Same thing.

Resolution (smallest step) = 1/16 = 0.0625. Maximum = 15.9375.

### 16.2 Converting a decimal fraction to fixed point

Multiply by 2^n and round to an integer.

**Worked example: 3.3 in Q4.4**

3.3 x 16 = 52.8. Round to 53. 53 = 0011 0101. Stored value represents 53/16 = 3.3125. The error of 0.0125 is the quantisation error; more fraction bits reduce it.

### 16.3 Arithmetic rules

- **Add/subtract**: both operands must have the same n (same binary point). Then add as integers.
- **Multiply**: Qa.b x Qc.d = Q(a+c).(b+d). The binary point moves. You usually shift right by d afterwards to get back to b fraction bits, dropping precision.

**Worked example: 1.5 x 2.25 in Q4.4**

```
1.5  x 16 = 24  = 0001 1000
2.25 x 16 = 36  = 0010 0100
24 x 36 = 864 (this is a Q8.8 value)
864 / 256 = 3.375. Correct: 1.5 x 2.25 = 3.375.
To store in Q4.4: 864 >> 4 = 54 = 0011 0110 = 3.375. Fits exactly this time.
```

Signed fixed point uses two's complement on the integer part in the usual way. Q1.15 (one sign/integer bit, 15 fraction bits, range -1 to just under +1) is the workhorse format of 16-bit audio DSP.

---

## 17. Common bit tricks

These show up in hardware and in the software that talks to hardware. Each is one or two gates or a piece of wiring.

| Goal                                  | Expression            | Why it works                                    |
|---------------------------------------|-----------------------|-------------------------------------------------|
| Is x even?                            | `x[0] == 0`           | Bit 0 is the only odd place value               |
| x modulo 2^k                          | `x & ((1 << k) - 1)`  | Mask keeps the low k bits                        |
| Is x a power of two (x > 0)?          | `(x & (x - 1)) == 0`  | Subtracting 1 clears the lowest set bit         |
| Clear the lowest set bit              | `x & (x - 1)`         | Same fact                                        |
| Isolate the lowest set bit            | `x & (-x)`            | -x flips everything left of the lowest 1        |
| Set bit k                             | `x \| (1 << k)`       | OR with a one-hot mask                           |
| Clear bit k                           | `x & ~(1 << k)`       | AND with an inverted one-hot mask                |
| Toggle bit k                          | `x ^ (1 << k)`        | XOR flips                                        |
| Test bit k                            | `(x >> k) & 1`        | Shift it to bit 0                                |
| Swap a and b without a temp           | `a ^= b; b ^= a; a ^= b` | XOR is its own inverse                       |
| Absolute value (signed)               | `(x ^ s) - s` where s = x >> (n-1) arithmetic | s is all 0s or all 1s; XOR with all 1s flips, minus -1 adds 1 |
| Round up to multiple of 2^k           | `(x + (1<<k) - 1) & ~((1<<k) - 1)` | Add almost one block, then mask   |

**Worked example: is 64 a power of two?**

```
x     = 0100 0000
x - 1 = 0011 1111
x & (x-1) = 0000 0000 -> yes
```

**Worked example: is 80 a power of two?**

```
x     = 0101 0000
x - 1 = 0100 1111
x & (x-1) = 0100 0000 -> not zero -> no
```

### 17.1 Gray code

A **Gray code** is an ordering of binary patterns where consecutive values differ in exactly one bit. Converting binary to Gray is a single row of XOR gates:

```
gray = bin ^ (bin >> 1)
```

```
bin   gray
000   000
001   001
010   011
011   010
100   110
101   111
110   101
111   100
```

Why care: when a multi-bit counter value crosses between two clock domains, only one bit changing at a time means a partial read can never produce a wildly wrong value. This is used in every asynchronous FIFO (first in, first out buffer). It reappears in `05-sequential-logic.md` and `06-finite-state-machines.md`.

### 17.2 Parity and population count

- **Parity** of x: XOR of all bits. 1 if an odd number of bits are set. Used for cheap error detection. In Verilog, `^x` (a unary XOR) computes it.
- **Population count** (popcount): number of 1 bits. Used in cryptography, in compression, and in some CPU instructions.

---

## 18. How numbers are written in Verilog

Verilog literal syntax is `<width>'<base><digits>`.

```
4'b1010     4 bits, binary, value 10
8'hFF       8 bits, hex, value 255
8'hff       same (case does not matter)
32'd100     32 bits, decimal, value 100
12'o777     12 bits, octal, value 511
16'h1_2AB   underscores are ignored, used for readability: 0x12AB
1'b1        a single 1 bit
```

### 18.1 Width rules

- If the digits need fewer bits than the width, the value is zero-extended (for unsigned) to the width. `8'b101` is `0000 0101`.
- If the digits need more bits than the width, the upper bits are **silently truncated**. `4'hFF` becomes `4'hF`. Most tools warn; do not ignore the warning.
- A literal with no width, like `100` or `'d100`, is at least 32 bits wide. Writing `x + 1` where x is 8 bits creates a 32-bit intermediate, which is fine but can produce width-mismatch warnings.
- `'h` with no width in front (for example `'hFF`) means "as wide as the context needs, at least 32". Avoid it in synthesisable code.

### 18.2 Special digits: x and z

```
4'bx        all four bits unknown (simulation only)
4'bz        all four bits high-impedance (not driven)
8'b1010_xxxx  upper nibble known, lower unknown
```

`x` means "unknown" in simulation. It is what an uninitialised register holds before reset. `z` means the wire is not being driven by anything, used for tri-state buses. Neither exists in real silicon; a real wire is always some voltage. They are simulation tools for catching mistakes.

### 18.3 Declaring widths

```verilog
wire        a;          // 1 bit
wire [7:0]  b;          // 8 bits, b[7] is MSB, b[0] is LSB
reg  [31:0] c;          // 32 bits
wire [3:0]  d = 4'hA;   // 4 bits initialised to 1010
```

Slicing: `b[3:0]` is the low nibble, `b[7]` is the MSB. Concatenation: `{b[3:0], b[7:4]}` swaps the nibbles. Replication: `{8{1'b1}}` is eight ones, `8'hFF`.

### 18.4 Signed arithmetic in Verilog (read this twice)

By default, every `wire`, `reg`, and literal in Verilog is **unsigned**. Arithmetic, comparison, and right shifts are all unsigned unless **every** operand in the expression is signed.

```verilog
wire signed [7:0] s = -8'sd5;   // signed 8-bit, value -5, stored as 8'hFB
wire        [7:0] u = 8'hFB;    // unsigned, value 251, same bit pattern

// Comparisons:
//   s < 0   is TRUE   (signed compare)
//   u < 0   is FALSE  (unsigned, 251 is not less than 0)

// Right shift:
//   s >>> 1  is 8'hFD = -3     (arithmetic shift, >>> operator, sign-extended)
//   s >>  1  is 8'h7D = 125    (logical shift, even on a signed wire)
//   u >>> 1  is 8'h7D          (>>> on unsigned acts as logical)
```

The `>>>` operator is arithmetic shift right. It only sign-extends when the left operand is signed.

Mixing signed and unsigned in one expression makes the **whole expression unsigned**. This is the single most common signed-arithmetic bug:

```verilog
wire signed [7:0] a = -8'sd4;
wire        [7:0] b = 8'd2;
wire signed [8:0] r1 = a + b;   // WRONG: b is unsigned, so a is treated as 252, r1 = 254
wire signed [8:0] r2 = a + $signed(b);   // RIGHT: r2 = -2
```

Use `$signed()` and `$unsigned()` to convert explicitly. The literal form `8'sd5` (note the `s`) makes a signed literal.

Sign extension in Verilog when assigning to a wider signed target happens automatically **only if the source is signed**:

```verilog
wire signed [7:0]  n8  = -8'sd106;      // 1001 0110
wire signed [15:0] n16 = n8;            // sign-extended: 1111 1111 1001 0110 = -106
wire        [15:0] z16 = n8;            // target unsigned -> zero-extended: 0000 0000 1001 0110 = 150
```

When in doubt, write the extension by hand with replication. This is unambiguous:

```verilog
wire [15:0] ext = {{8{n8[7]}}, n8};     // explicit sign extension, works regardless of signedness
```

### 18.5 A complete example you can run

Save this as `numbers_demo.v` and run `iverilog -g2012 -o numbers_demo numbers_demo.v && vvp numbers_demo`.

```verilog
// numbers_demo.v : demonstrates literals, signed/unsigned, and shifts
module numbers_demo;
    reg        [7:0] u;
    reg signed [7:0] s, a, b;
    reg        [7:0] sum;
    reg              carry;
    reg              ovf;

    initial begin
        u = 8'hFB;
        s = -8'sd5;
        $display("u = %d (unsigned), s = %d (signed), same bits: %b", u, s, u);

        $display("u >>  1 = %b", u >> 1);
        $display("s >>> 1 = %b = %d", s >>> 1, s >>> 1);

        // 9-bit add to capture the carry out
        {carry, sum} = 8'd200 + 8'd100;
        $display("200 + 100: carry=%b sum=%d (unsigned overflow: %b)", carry, sum, carry);

        // signed overflow check: 100 + 50 does not fit in -128..127
        a = 8'sd100;
        b = 8'sd50;
        s = a + b;
        // same sign in, opposite sign out
        ovf = (~a[7] & ~b[7] & s[7]) | (a[7] & b[7] & ~s[7]);
        $display("100 + 50 (signed 8-bit) = %d, overflow=%b", s, ovf);

        // sign extension
        $display("explicit ext of 8'h96: %b", {{8{1'b1}}, 8'h96});
        $finish;
    end
endmodule
```

Expected output:

```
u = 251 (unsigned), s =  -5 (signed), same bits: 11111011
u >>  1 = 01111101
s >>> 1 = 11111101 =  -3
200 + 100: carry=1 sum= 44 (unsigned overflow: 1)
100 + 50 (signed 8-bit) = -106, overflow=1
explicit ext of 8'h96: 1111111110010110
```

Study the line `200 + 100`. The true sum 300 is 1 0010 1100. The 8-bit result is 0010 1100 = 44. That is 300 - 256. Modular arithmetic in action.

---

## 19. Pitfalls

1. **Forgetting Verilog is unsigned by default.** `if (x < 0)` on an unsigned `x` is never true. Declare `signed` or use `$signed()`.

2. **Mixing signed and unsigned in one expression.** One unsigned operand makes the whole thing unsigned. The compiler will not stop you.

3. **Using `>>` when you mean `>>>`.** Logical right shift of a negative number produces a large positive number.

4. **Product too narrow.** n-bit times m-bit needs n+m bits. `wire [7:0] p = a * b;` with 8-bit a and b silently drops the high byte.

5. **Sum too narrow.** Adding two n-bit numbers needs n+1 bits to hold the carry. If you do not want the carry, that is fine, but decide deliberately.

6. **Assuming carry-out means signed overflow.** It does not. Use the XOR-of-carries rule or the sign-bit rule.

7. **Negating the most negative number.** -(-128) in 8 bits is -128. Handle or saturate.

8. **Zero-extending a signed value.** The value changes sign. Copy the MSB instead.

9. **Off-by-one on ranges.** n bits hold 0 to 2^n - 1, not 0 to 2^n. A 4-bit counter goes to 15, not 16.

10. **Trusting `4'hFF`.** The literal is truncated to `4'hF`. Read tool warnings.

11. **Confusing bit index with bit count.** A `[7:0]` bus has 8 bits. Its top bit is bit 7. A `[8:0]` bus has 9 bits.

12. **Fixed-point binary point drift.** After a multiply, the point moves. Track Qm.n explicitly in comments on every signal.

---

## 20. Exercises

Work every one on paper. Answers are in section 21. Do not look until you have committed to an answer.

### Easy

**E1.** Convert to decimal: (a) 0110 1001 (b) 1111 0000 (c) 0x2C (d) 0x1F4 (e) octal 17.

**E2.** Convert to 8-bit binary and to hex: (a) 37 (b) 200 (c) 255 (d) 128.

**E3.** What is the unsigned range of a 12-bit number? What is the signed range?

**E4.** Write the two's complement 8-bit representation of: (a) -1 (b) -128 (c) -37 (d) +37.

**E5.** Compute in 8-bit binary and show the carries: 0011 0111 + 0100 1010. Give the result in decimal.

**E6.** What Verilog literal represents a 16-bit value with only bit 15 set? Give it in binary, hex, and decimal forms.

### Medium

**M1.** Compute 45 - 78 using 8-bit two's complement addition. Show every step: the negation, the addition, the carries, and interpret the result.

**M2.** For each 4-bit signed addition, state whether signed overflow occurs, using both the "same sign" rule and the XOR-of-carries rule: (a) 0110 + 0011 (b) 1010 + 1101 (c) 0111 + 1001 (d) 1000 + 1111.

**M3.** Sign-extend the 6-bit signed value 10 1101 to 12 bits. Give its decimal value before and after to prove they match.

**M4.** Multiply 0111 (7) by 0101 (5) in binary by hand. Show the partial products and the column addition.

**M5.** Represent 5.6875 in unsigned Q4.4. Then represent 0.1 in Q4.4 and state the quantisation error.

**M6.** A Verilog module declares `wire signed [7:0] a; wire [7:0] b; wire signed [8:0] y = a - b;`. With a = -10 and b = 3, what value does y hold, and why? How would you fix it?

### Hard

**H1.** Prove that for any n-bit pattern x, flip(x) + x = 2^n - 1, and use this to show that flip(x) + 1 = -x modulo 2^n. Then explain why a chip does not need a separate subtractor circuit.

**H2.** An 8-bit arithmetic right shift by 1 of -7 gives -4, not -3. Design (in words or gates) a modification that rounds toward zero instead. Hint: when the number is negative and the bit being shifted out is 1, add 1 after shifting. Verify on -7, -8, and +7.

**H3.** Write a Verilog function `function [3:0] popcount8(input [7:0] x);` that returns the number of set bits, using only additions of 1-bit slices. Then explain how a synthesis tool might implement it as a tree of adders and why that is faster than a chain.

**H4.** A 16-bit Gray code counter crosses between two clock domains. Explain in detail why at most one bit changes per increment guarantees the receiving side never sees an invalid intermediate value, and give a specific binary counter transition (with bit patterns) that would fail without Gray code.

**H5.** In Q1.15 signed fixed point, what are the largest and smallest representable values, and what is the resolution? Multiply 0.5 by -0.75 in Q1.15, showing the integer product and the shift needed to bring it back to Q1.15.

---

## 21. Answers

<details>
<summary>Click to expand answers</summary>

### Easy

**E1.**
(a) 0110 1001 = 64 + 32 + 8 + 1 = **105**.
(b) 1111 0000 = 128 + 64 + 32 + 16 = **240**.
(c) 0x2C = 2 x 16 + 12 = **44**.
(d) 0x1F4 = 1 x 256 + 15 x 16 + 4 = 256 + 240 + 4 = **500**.
(e) octal 17 = 1 x 8 + 7 = **15**.

**E2.**
(a) 37 = 32 + 4 + 1 = **0010 0101 = 0x25**.
(b) 200 = 128 + 64 + 8 = **1100 1000 = 0xC8**.
(c) 255 = **1111 1111 = 0xFF**.
(d) 128 = **1000 0000 = 0x80**.

**E3.** Unsigned: 0 to 2^12 - 1 = **0 to 4095**. Signed: -2^11 to 2^11 - 1 = **-2048 to +2047**.

**E4.**
(a) -1 = **1111 1111** (flip 0000 0001 = 1111 1110, +1 = 1111 1111).
(b) -128 = **1000 0000** (the most negative value, only the MSB set).
(c) +37 = 0010 0101, flip = 1101 1010, +1 = **1101 1011**. Check: -128 + 64 + 16 + 8 + 2 + 1 = -37.
(d) +37 = **0010 0101**.

**E5.**
```
carry:    0 1 1 1   1 1 0 0
          0 0 1 1   0 1 1 1     (55)
        + 0 1 0 0   1 0 1 0     (74)
        -------------------
          1 0 0 0   0 0 0 1     (129)
```
Bit 0: 1+0=1. Bit 1: 1+1=0 c1. Bit 2: 1+0+1=0 c1. Bit 3: 0+1+1=0 c1. Bit 4: 1+0+1=0 c1. Bit 5: 1+0+1=0 c1. Bit 6: 0+1+1=0 c1. Bit 7: 0+0+1=1 c0. Result **1000 0001 = 129**. Check: 55 + 74 = 129.

**E6.** `16'b1000_0000_0000_0000`, `16'h8000`, `16'd32768`.

### Medium

**M1.**
45 = 0010 1101. 78 = 0100 1110.
Negate 78: flip = 1011 0001, +1 = 1011 0010 (= -78; check: -128 + 32 + 16 + 2 = -78).
```
carry:    0 0 1 1   1 1 0 0
          0 0 1 0   1 1 0 1     (45)
        + 1 0 1 1   0 0 1 0     (-78)
        -------------------
          1 1 0 1   1 1 1 1
```
No carry out. Result 1101 1111, MSB is 1 so negative: -128 + 64 + 16 + 8 + 4 + 2 + 1 = **-33**. Check: 45 - 78 = -33.

**M2.**
(a) 0110 (+6) + 0011 (+3) = 1001. Carries: into bit 3 = 1 (from 1+1 at bit 2... let us trace: bit0 0+1=1 c0, bit1 1+1=0 c1, bit2 1+0+1=0 c1, bit3 0+0+1=1 c0). Carry in = 1, carry out = 0, XOR = 1. Positive + positive = negative (1001 = -7). **Overflow**. True answer 9 > 7.
(b) 1010 (-6) + 1101 (-3) = 1 0111. Trace: bit0 0+1=1 c0, bit1 1+0=1 c0, bit2 0+1=1 c0, bit3 1+1=0 c1. Carry in = 0, carry out = 1, XOR = 1. Negative + negative = positive (0111 = +7). **Overflow**. True answer -9 < -8.
(c) 0111 (+7) + 1001 (-7) = 1 0000. Mixed signs: **never overflows**. Trace: all bits carry: bit0 1+1=0 c1, bit1 1+0+1=0 c1, bit2 1+0+1=0 c1, bit3 0+1+1=0 c1. Carry in = 1, carry out = 1, XOR = 0. No overflow. Result 0. Correct.
(d) 1000 (-8) + 1111 (-1) = 1 0111. Trace: bit0 0+1=1, bit1 0+1=1, bit2 0+1=1, bit3 1+1=0 c1. Carry in = 0, carry out = 1, XOR = 1. Result 0111 = +7. **Overflow**. True answer -9.

**M3.** 10 1101 in 6-bit signed: -32 + 8 + 4 + 1 = **-19**. Sign-extend to 12 bits: 1111 1110 1101. Value: -2048 + 1024 + 512 + 256 + 128 + 64 + 32 + 8 + 4 + 1 = -2048 + 2029 = **-19**. Match.

**M4.**
```
          0 1 1 1     (7)
        x 0 1 0 1     (5)
        ---------
          0 1 1 1     7 x 1, shift 0
        0 0 0 0       7 x 0, shift 1
      0 1 1 1         7 x 1, shift 2
  + 0 0 0 0           7 x 0, shift 3
  ---------------
    0 0 1 0 0 0 1 1
```
Column sum: 0111 + 11100 = 100011. Result **0010 0011 = 35**. Check: 7 x 5 = 35.

**M5.** 5.6875 x 16 = 91 exactly. 91 = 0101 1011. So **0101.1011**. Check: 4 + 1 + 0.5 + 0.125 + 0.0625 = 5.6875.
0.1 x 16 = 1.6, round to 2. Stored 0000 0010 = 0000.0010 = 0.125. **Quantisation error 0.025**. (Rounding down to 1 gives 0.0625, error 0.0375, worse.)

**M6.** `b` is unsigned, so the whole expression `a - b` is evaluated as unsigned. `a = -10` is the pattern 1111 0110 = 246 unsigned. 246 - 3 = 243 = 0 1111 0011 in 9 bits. Assigned to signed y, that reads as **+243**, not -13. Fix: `y = a - $signed({1'b0, b});` (zero-extend b to make it a non-negative signed value, then subtract). Or simply `y = a - $signed(b)` if b is known to be less than 128. Then y = -13.

### Hard

**H1.** Each bit position i contributes x_i x 2^i to x and (1 - x_i) x 2^i to flip(x). Summing both gives x_i x 2^i + (1 - x_i) x 2^i = 2^i for every i regardless of x_i. So flip(x) + x = sum over i of 2^i for i = 0 to n-1 = 2^n - 1. Therefore flip(x) + 1 = 2^n - 1 - x + 1 = 2^n - x. Modulo 2^n, 2^n is 0, so flip(x) + 1 = -x (mod 2^n). A subtractor computes a - b = a + (-b) = a + flip(b) + 1. The flip is a row of inverters on b (or XOR gates with a control bit so the same hardware can also add), and the +1 is supplied as the adder's carry-in. So one adder plus one row of inverters does both add and subtract. No separate subtractor is needed.

**H2.** Let x be the 8-bit signed input. Compute s = x >>> 1 (arithmetic). Compute fix = x[7] AND x[0], that is, "negative and odd". Output s + fix.
- -7 = 1111 1001. s = 1111 1100 (-4). x[7] = 1, x[0] = 1, fix = 1. Output -4 + 1 = -3. Correct (toward zero).
- -8 = 1111 1000. s = 1111 1100 (-4). x[0] = 0, fix = 0. Output -4. Correct (-8/2 = -4 exactly).
- +7 = 0000 0111. s = 0000 0011 (3). x[7] = 0, fix = 0. Output 3. Correct (7/2 = 3.5, toward zero is 3).
Hardware cost: one AND gate plus an incrementer on the output (or feed fix as the carry-in of a following adder if one already exists).

**H3.**
```verilog
function [3:0] popcount8(input [7:0] x);
    popcount8 = x[0] + x[1] + x[2] + x[3] + x[4] + x[5] + x[6] + x[7];
endfunction
```
Each 1-bit slice is zero-extended to the width of the result. A naive chain adds x[0]+x[1], then adds x[2] to that, and so on: 7 adders in series, the result must ripple through all 7. A tree first adds pairs (4 additions in parallel, each 1-bit + 1-bit = 2-bit result), then adds pairs of those (2 additions, 2-bit + 2-bit = 3-bit), then one final addition (3-bit + 3-bit = 4-bit). Depth is 3 adder levels instead of 7, so it is faster. Synthesis tools recognise sums of many terms and build balanced trees automatically.

**H4.** The receiving domain samples the counter at an arbitrary instant with its own clock. If two or more bits change "at the same time" on the sending side, they do not actually change at exactly the same instant (different wire delays, different flip-flop delays), so there is a window where the receiver may see some bits old and some bits new. Consider a binary counter going from 7 to 8: 0111 -> 1000. All four bits change. The receiver might capture 1111 (15), or 0000 (0), or 1011 (11), any mixture, none of which are 7 or 8. A FIFO pointer that briefly reads 15 instead of 8 would report wrong full/empty status and corrupt data. With Gray code, 7 -> 8 is 0100 -> 1100. Only bit 3 changes. Whatever instant the receiver samples, it sees either 0100 (old) or 1100 (new). Both are valid, adjacent values. The worst case is being one count stale, which a FIFO design tolerates by construction.

**H5.** Q1.15: 16 bits, MSB is the sign with place value -1, 15 fraction bits. Largest = 0111 1111 1111 1111 = (2^15 - 1) / 2^15 = 32767 / 32768 = **0.999969...**. Smallest = 1000 0000 0000 0000 = **-1.0**. Resolution = 2^-15 = **0.0000305...**.
0.5 in Q1.15 = 0.5 x 32768 = 16384 = 0x4000.
-0.75 in Q1.15 = -0.75 x 32768 = -24576. As 16-bit two's complement: 24576 = 0x6000, negate = 0xA000.
Integer product (signed 16 x 16 = 32-bit): 16384 x (-24576) = -402,653,184. This is a Q2.30 value. Shift right by 15 (arithmetic) to return to Q1.15: -402,653,184 / 32768 = -12288 = 0xD000. Check: -12288 / 32768 = **-0.375**. And 0.5 x -0.75 = -0.375. Correct. (Many DSPs shift by 15 and additionally drop the redundant duplicated sign bit that appears in Q2.30; the result is the same here.)

</details>

---

## 22. Where this shows up in a real chip

Every arithmetic unit in a processor is built on these ideas and nothing else. The integer ALU (arithmetic logic unit) in a CPU core is a two's complement adder with a row of XOR gates on one input so it can subtract, plus flag logic that computes exactly the carry-out and XOR-of-carries overflow signals described in section 12. Those become the C (carry) and V (overflow) flags that branch instructions test. The multiplier is a wider version of the pencil-and-paper method in section 15, with the partial products added by a tree of adders for speed. Signed multiply uses sign extension of exactly the kind in section 13.

Bit widths are a daily design decision. A team designing a video codec chooses 10-bit pixel values instead of 8-bit and every adder, multiplier, and memory in the datapath grows accordingly, costing area and power; choosing wrong in either direction is expensive. Audio and radio chips are full of Q1.15 and Q1.31 fixed-point datapaths because floating point would be too big. Address decoders in memory controllers are the "how many bits" question of section 7.1 asked thousands of times. Gray-coded pointers from section 17.1 sit inside almost every asynchronous FIFO in every chip that has more than one clock, which is essentially all of them. And the Verilog signed/unsigned rules in section 18.4 are the source of a class of silicon bugs that verification teams specifically write tests to catch: a right shift that should have been arithmetic, a comparison that should have been signed, a product truncated to the wrong width. Getting fluent with this material now saves you from being the engineer who ships that bug.
