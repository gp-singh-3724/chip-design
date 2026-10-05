# Boolean algebra: the mathematics of gates

**What you will learn**
- The axioms of Boolean algebra and every identity you will use, each with a proof.
- De Morgan's laws in their general form, and the principle of duality that halves what you need to memorise.
- Sum-of-products and product-of-sums forms, minterms and maxterms, and how to write any truth table as a canonical expression.
- Karnaugh maps for 2, 3, and 4 variables, with fully worked examples including don't-cares and prime implicants.
- What hazards and glitches are, why simplification matters for area and speed, and what synthesis tools actually do instead of drawing maps.

**Prerequisites**
- Sections 3 to 6 of `lessons/00-theory/README.md` (gates, truth tables, the short list of identities, NAND universality, sum of products).
- `01-number-systems.md` for comfort with binary patterns.

---

## 1. Why an algebra for gates

A truth table completely describes a combinational circuit. But a truth table for 20 inputs has over a million rows, and a truth table does not tell you how to build the circuit with the fewest gates. We need a notation for logic functions that we can manipulate on paper, the way we manipulate ordinary algebraic expressions, to transform a correct-but-bulky circuit into a correct-and-small one.

Boolean algebra, invented by George Boole in 1847 and applied to switching circuits by Claude Shannon in 1937, is that notation. Every identity in this document corresponds to a circuit transformation that preserves behaviour while changing the number, type, or arrangement of gates. Fewer gates means smaller, cheaper, cooler, and usually faster silicon.

You will not simplify by hand in your career; tools do it. But you must read the tool's output, argue with it when it does something surprising, and write Verilog that gives it a good starting point. All of that needs fluency here.

---

## 2. Notation

| Operation | Written as        | Also written as | Gate  |
|-----------|-------------------|-----------------|-------|
| AND       | ab or a . b       | a AND b, a & b  | AND   |
| OR        | a + b             | a OR b, a \| b  | OR    |
| NOT       | a' or a with a bar| NOT a, ~a, !a   | NOT   |
| XOR       | a XOR b           | a ^ b           | XOR   |

Precedence: NOT binds tightest, then AND, then OR. So a + bc' means a + (b . (c')). Use parentheses whenever there is any doubt.

We will use the prime notation (a') for NOT throughout because it survives in plain text.

---

## 3. The axioms

Boolean algebra is defined on the set {0, 1} with two operations (+ and .) and one unary operation (') satisfying these axioms. Everything else is derived from them.

**A1. Closure.** a + b and a . b are always 0 or 1.

**A2. Identity elements.**
```
   a + 0 = a
   a . 1 = a
```

**A3. Commutativity.**
```
   a + b = b + a
   a . b = b . a
```

**A4. Distributivity (both ways).**
```
   a . (b + c) = a.b + a.c
   a + (b . c) = (a + b) . (a + c)
```

**A5. Complement.**
```
   a + a' = 1
   a . a' = 0
```

Notice that the axioms come in pairs where + and . are swapped and 0 and 1 are swapped. That symmetry is the principle of duality (section 5). The second distributive law, a + bc = (a + b)(a + c), has no counterpart in ordinary arithmetic and is the one beginners forget.

### 3.1 How to prove an identity

Two methods, both acceptable:

1. **Perfect induction**: build a truth table for both sides. If every row matches, the identity holds. This always works because the variables can only take two values each.
2. **Algebraic derivation**: start from one side and apply axioms or previously proven identities until you reach the other side.

We will use both below. Perfect induction is the tool of last resort and the tool of verification; algebraic derivation is the tool of insight.

---

## 4. The identities, with proofs

### T1. Null elements (annulment)
```
   a + 1 = 1
   a . 0 = 0
```
Proof of a + 1 = 1:
```
   a + 1 = (a + 1) . 1              A2 (x . 1 = x)
         = (a + 1) . (a + a')       A5
         = a + (1 . a')             A4 (second form, reading right to left with b=1, c=a')
         = a + a'                   A2
         = 1                        A5
```
The dual, a . 0 = 0, follows by duality (section 5), or by the mirror derivation.

### T2. Idempotence
```
   a + a = a
   a . a = a
```
Proof of a + a = a:
```
   a + a = (a + a) . 1              A2
         = (a + a) . (a + a')       A5
         = a + (a . a')             A4 second form
         = a + 0                    A5
         = a                        A2
```

### T3. Involution (double negation)
```
   (a')' = a
```
Proof by perfect induction:
```
   a | a' | (a')'
   0 | 1  |  0
   1 | 0  |  1
```
Column (a')' equals column a. Done. Circuit meaning: two inverters in a row cancel. Synthesis tools remove them constantly.

### T4. Absorption
```
   a + a.b = a
   a . (a + b) = a
```
Proof of a + ab = a:
```
   a + ab = a.1 + a.b               A2
          = a . (1 + b)             A4 first form
          = a . 1                   T1
          = a                       A2
```
Circuit meaning: if a signal ORed with anything that already requires it, the extra term is redundant.

### T5. Simplification (the "other" absorption)
```
   a + a'.b = a + b
   a . (a' + b) = a.b
```
Proof of a + a'b = a + b:
```
   a + a'b = (a + a') . (a + b)     A4 second form
           = 1 . (a + b)            A5
           = a + b                  A2
```
This one is used constantly in K-map reasoning. Read it as: "if a is 0 then a'b is just b, and if a is 1 the whole thing is 1 anyway".

### T6. Associativity
```
   (a + b) + c = a + (b + c)
   (a . b) . c = a . (b . c)
```
Proof by perfect induction for OR (8 rows):
```
   a b c | a+b | (a+b)+c | b+c | a+(b+c)
   0 0 0 |  0  |    0    |  0  |    0
   0 0 1 |  0  |    1    |  1  |    1
   0 1 0 |  1  |    1    |  1  |    1
   0 1 1 |  1  |    1    |  1  |    1
   1 0 0 |  1  |    1    |  0  |    1
   1 0 1 |  1  |    1    |  1  |    1
   1 1 0 |  1  |    1    |  1  |    1
   1 1 1 |  1  |    1    |  1  |    1
```
Columns 3 and 5 match. Circuit meaning: a 3-input OR can be built from two 2-input ORs in either order, and gate inputs can be regrouped freely. This is how synthesis builds a 16-input AND as a balanced tree of 2-input ANDs for minimum depth.

### T7. De Morgan's laws
```
   (a + b)' = a' . b'
   (a . b)' = a' + b'
```
Proof of (a + b)' = a'b' by perfect induction:
```
   a b | a+b | (a+b)' | a' | b' | a'b'
   0 0 |  0  |   1    | 1  | 1  |  1
   0 1 |  1  |   0    | 1  | 0  |  0
   1 0 |  1  |   0    | 0  | 1  |  0
   1 1 |  1  |   0    | 0  | 0  |  0
```
Columns (a+b)' and a'b' match.

De Morgan is the bridge between the AND world and the OR world. In circuit terms: a NOR is an AND with inverted inputs; a NAND is an OR with inverted inputs. Section 6 generalises it.

### T8. Consensus
```
   a.b + a'.c + b.c = a.b + a'.c
   (a + b)(a' + c)(b + c) = (a + b)(a' + c)
```
Proof of the first:
```
   ab + a'c + bc = ab + a'c + bc.(a + a')          A2, A5 (multiply bc by 1 = a + a')
                 = ab + a'c + abc + a'bc           A4
                 = (ab + abc) + (a'c + a'bc)       A3, T6 (regroup)
                 = ab.(1 + c) + a'c.(1 + b)        A4
                 = ab + a'c                        T1, A2
```
The term bc is the **consensus** of ab and a'c. It is redundant for logic but, as section 12 shows, it is exactly the term you add back to remove a hazard. Consensus is the one identity that is important in both directions.

### T9. XOR identities
```
   a XOR b = a'b + ab'
   a XOR 0 = a
   a XOR 1 = a'
   a XOR a = 0
   a XOR a' = 1
   (a XOR b)' = ab + a'b'   (this is XNOR, "equivalence")
   a XOR b = b XOR a
   (a XOR b) XOR c = a XOR (b XOR c)
```
The first line is the definition. The others follow by substitution and the earlier identities. Example, a XOR 1 = a'.1 + a.1' = a' + a.0 = a' + 0 = a'.

### 4.1 Summary table

For reference, all identities in one place, in dual pairs:

```
   OR form                        AND form                     name
   ---------------------------    -------------------------    ----------------
   a + 0 = a                      a . 1 = a                    identity
   a + 1 = 1                      a . 0 = 0                    null
   a + a = a                      a . a = a                    idempotence
   a + a' = 1                     a . a' = 0                   complement
   (a')' = a                                                   involution
   a + b = b + a                  ab = ba                      commutativity
   (a+b)+c = a+(b+c)              (ab)c = a(bc)                associativity
   a(b+c) = ab + ac               a + bc = (a+b)(a+c)          distributivity
   a + ab = a                     a(a+b) = a                   absorption
   a + a'b = a + b                a(a'+b) = ab                 simplification
   (a+b)' = a'b'                  (ab)' = a'+b'                De Morgan
   ab + a'c + bc = ab + a'c       (a+b)(a'+c)(b+c) = (a+b)(a'+c)   consensus
```

---

## 5. Duality

Look at the table above. Every identity in the left column becomes the identity in the right column by:

1. Swapping + and .
2. Swapping 0 and 1
3. Leaving variables and complements alone

This is the **principle of duality**: if an equation is a valid Boolean identity, so is its dual. It holds because the axioms themselves are self-dual, so any proof from the axioms can be mirrored step by step.

Practical value: you only have to remember and prove half the identities. And in `02-transistors-and-cmos.md` section 6.3, duality is why the pMOS pull-up network of any CMOS gate is the series/parallel mirror of the nMOS pull-down.

Caution: the dual of a function is not the same as its complement. The dual of f = ab + c is (a + b) . c. The complement is (ab + c)' = (a' + b')c'. These differ. The relationship is: **the complement equals the dual with every variable complemented**. That is the general De Morgan of the next section.

---

## 6. De Morgan generalised

### 6.1 To n variables

By induction from the 2-variable form:
```
   (a + b + c + ... + z)' = a' . b' . c' ... z'
   (a . b . c ... z)'     = a' + b' + c' + ... + z'
```
Proof sketch for 3 variables: (a + b + c)' = ((a + b) + c)' = (a + b)' . c' = a' b' c'. Each step applies the 2-variable law once. Repeat for any n.

Circuit meaning: an n-input NOR equals an n-input AND with all inputs inverted; an n-input NAND equals an n-input OR with all inputs inverted.

### 6.2 To whole expressions

The strongest form: to complement any expression, swap every + with ., swap every . with +, and complement every literal (a variable or its complement). Keep the parenthesisation.

**Worked example**: complement f = a b' + c (d + e').

```
   f'  = (a b' + c (d + e'))'
       = (a b')' . (c (d + e'))'                    De Morgan on the top-level OR
       = (a' + b) . (c' + (d + e')')                De Morgan on each AND
       = (a' + b) . (c' + d' e)                     De Morgan on the inner OR, and (e')' = e
```

Check by the rule: swap operators, complement literals: a b' + c(d + e') becomes (a' + b) . (c' + (d' . e)). Same. This mechanical rule is worth practising until it is automatic.

### 6.3 The bubble-pushing view

Draw an inverter as a small bubble on a gate's input or output. De Morgan says: **a bubble on the output of an AND can be moved to bubbles on all its inputs if you change the AND to an OR**, and vice versa.

```
   a ---|      |o--- y          a --o|      |
        | AND  |          =         | OR   |--- y
   b ---|      |                b --o|      |

   NAND(a, b)             =     OR(a', b')
```

Synthesis tools "push bubbles" through a netlist to cancel pairs of inverters and to turn AND/OR logic into the NAND/NOR that CMOS builds cheaply.

---

## 7. Sum of products and product of sums

### 7.1 Definitions

- A **literal** is a variable or its complement: a, a', b, b'.
- A **product term** is an AND of literals: a b' c.
- A **sum term** is an OR of literals: a + b' + c.
- **Sum of products (SOP)**: an OR of product terms. Example: ab' + a'c + bc.
- **Product of sums (POS)**: an AND of sum terms. Example: (a + b')(a' + c)(b + c).

SOP maps directly to a two-level circuit: a row of AND gates feeding one OR gate. POS maps to a row of OR gates feeding one AND gate. Two-level circuits are the fastest possible structure for a given function (only two gate delays), which is why these forms matter.

```
   SOP:                              POS:
   a ---|AND|---+                    a ---|OR|---+
   b'--|   |    |                    b'--|  |    |
                |--|OR|--- f                     |--|AND|--- f
   a'--|AND|----+  |  |              a'--|OR|----+  |   |
   c ---|   |      |  |              c ---|  |      |   |
                   |  |                             |   |
   b ---|AND|------+                 b ---|OR|------+
   c ---|   |                        c ---|  |
```

### 7.2 Minterms

A **minterm** of n variables is a product term containing every variable exactly once, either complemented or not. For 3 variables there are 8 minterms, one for each truth table row. Minterm m_i is the term that is 1 only on row i.

```
   row  a b c   minterm   name
    0   0 0 0   a'b'c'    m0
    1   0 0 1   a'b'c     m1
    2   0 1 0   a'b c'    m2
    3   0 1 1   a'b c     m3
    4   1 0 0   a b'c'    m4
    5   1 0 1   a b'c     m5
    6   1 1 0   a b c'    m6
    7   1 1 1   a b c     m7
```

Rule: a variable appears complemented if its bit is 0 in the row number, uncomplemented if its bit is 1.

### 7.3 Maxterms

A **maxterm** M_i is a sum term containing every variable, that is 0 only on row i. The rule is reversed: a variable is complemented if its bit is **1**.

```
   row  a b c   maxterm         name
    0   0 0 0   a + b + c       M0
    1   0 0 1   a + b + c'      M1
    2   0 1 0   a + b' + c      M2
    3   0 1 1   a + b' + c'     M3
    4   1 0 0   a' + b + c      M4
    5   1 0 1   a' + b + c'     M5
    6   1 1 0   a' + b' + c     M6
    7   1 1 1   a' + b' + c'    M7
```

Note that M_i = (m_i)' by De Morgan. Check: (a'b'c')' = a + b + c. Yes.

### 7.4 Canonical forms

Any function can be written in exactly one way as an OR of minterms (the **canonical SOP**) and in exactly one way as an AND of maxterms (the **canonical POS**).

- Canonical SOP: OR together the minterms of every row where f = 1.
- Canonical POS: AND together the maxterms of every row where f = 0.

**Worked example**: f(a, b, c) with truth table

```
   row  a b c | f
    0   0 0 0 | 0
    1   0 0 1 | 1
    2   0 1 0 | 0
    3   0 1 1 | 1
    4   1 0 0 | 0
    5   1 0 1 | 0
    6   1 1 0 | 1
    7   1 1 1 | 1
```

f = 1 on rows 1, 3, 6, 7. Canonical SOP:
```
   f = m1 + m3 + m6 + m7
     = a'b'c + a'bc + abc' + abc
```
Shorthand: f = SUM m(1, 3, 6, 7).

f = 0 on rows 0, 2, 4, 5. Canonical POS:
```
   f = M0 . M2 . M4 . M5
     = (a + b + c)(a + b' + c)(a' + b + c)(a' + b + c')
```
Shorthand: f = PROD M(0, 2, 4, 5).

Both are the same function. Verify on row 5 (a=1, b=0, c=1): SOP gives a'b'c = 0, a'bc = 0, abc' = 0, abc = 0, so f = 0. POS: M5 = a' + b + c' = 0 + 0 + 0 = 0, so the product is 0. Match.

### 7.5 Simplifying the canonical SOP algebraically

The canonical form is bulky: 4 three-input AND gates and a 4-input OR. Let us simplify:

```
   f = a'b'c + a'bc + abc' + abc
     = a'c (b' + b) + ab (c' + c)        A4, factoring
     = a'c . 1 + ab . 1                  A5
     = a'c + ab                          A2
```

Two 2-input ANDs and one 2-input OR. The algebra found that rows 1 and 3 differ only in b, and rows 6 and 7 differ only in c, and merged each pair. The Karnaugh map of section 9 is a tool for spotting such pairs visually.

---

## 8. Why simplification matters for area and speed

Compare the two circuits above for f:

| Version         | Gates                              | Transistors (CMOS, approx) | Levels | Inputs to load |
|-----------------|------------------------------------|----------------------------|--------|----------------|
| Canonical SOP   | 4 x AND3, 1 x OR4, 3 inverters     | 4x8 + 10 + 3x2 = 48        | 3      | each var drives 4 gates |
| Simplified      | 2 x AND2, 1 x OR2, 2 inverters     | 2x6 + 6 + 2x2 = 22         | 3      | each var drives 1 or 2  |

More than 2x smaller. Smaller means:

- **Area**: fewer transistors, smaller die, more chips per wafer, lower cost.
- **Power**: fewer nodes switching, less capacitance charged per cycle (section 9 of `02-transistors-and-cmos.md`).
- **Speed**: fewer gate inputs on each signal means less capacitive load, so each gate switches faster. Fewer gate levels means fewer delays in series.

On a 20-million-gate chip, a 10 percent reduction in logic is 2 million gates. That is why logic optimisation is a whole research field and a whole product category.

---

## 9. Karnaugh maps

A **Karnaugh map** (K-map) is the truth table rearranged so that rows adjacent in the map differ in exactly one variable. Then groups of adjacent 1s are exactly the pairs (and quads, and octets) that the algebra merges. You simplify by eye instead of by symbol pushing.

### 9.1 The 2-variable map

```
          b
          0   1
        +---+---+
   a 0  | m0| m1|
        +---+---+
     1  | m2| m3|
        +---+---+
```

Each cell is a minterm. Horizontal neighbours differ only in b; vertical neighbours differ only in a.

**Worked example**: f = a + b. Truth table: f = 0 only at a=0, b=0.

```
          b
          0   1
        +---+---+
   a 0  | 0 | 1 |
        +---+---+
     1  | 1 | 1 |
        +---+---+
```

Groups: the right column (b=1, both values of a) gives the term b. The bottom row (a=1, both values of b) gives a. f = a + b. Each group of 2 cells eliminates 1 variable.

### 9.2 The 3-variable map: the Gray code ordering

With 3 variables, use 2 rows (a) and 4 columns (bc). The columns are ordered **00, 01, 11, 10**, not 00, 01, 10, 11. This is the Gray code from `01-number-systems.md` section 17.1: each column differs from the next in one bit. Crucially, the last column (10) is also adjacent to the first (00): the map **wraps around**.

```
             bc
             00    01    11    10
           +-----+-----+-----+-----+
     a  0  | m0  | m1  | m3  | m2  |
           +-----+-----+-----+-----+
        1  | m4  | m5  | m7  | m6  |
           +-----+-----+-----+-----+
```

Note the minterm numbers: the third column is m3 and m7 (bc = 11), the fourth is m2 and m6 (bc = 10). Get this ordering wrong and everything that follows is wrong.

### 9.3 Grouping rules

1. Groups must be rectangles of 1, 2, 4, 8, or 16 cells (powers of two).
2. Groups may wrap around edges (left to right, top to bottom, and even all four corners).
3. Every 1 must be in at least one group.
4. Make each group as large as possible (a bigger group has fewer literals).
5. Use as few groups as possible (each group is one product term).
6. A 1 may be in more than one group if that helps make groups larger.

A group of 2^k cells eliminates k variables. The term for a group is the AND of the variables that are constant across the group.

### 9.4 Worked example: 3 variables

f = SUM m(1, 3, 6, 7), the same function from section 7.4.

Fill the map:

```
             bc
             00    01    11    10
           +-----+-----+-----+-----+
     a  0  |  0  |  1  |  1  |  0  |
           +-----+-----+-----+-----+
        1  |  0  |  0  |  1  |  1  |
           +-----+-----+-----+-----+
```

Groups:
- **Group A**: top row, columns 01 and 11 (m1, m3). Across this group a = 0 (constant), c = 1 (constant), b changes (0 then 1). Term: a'c.
- **Group B**: bottom row, columns 11 and 10 (m7, m6). a = 1 constant, b = 1 constant, c changes. Term: ab.

f = a'c + ab. Same as the algebra in section 7.5, found in seconds.

### 9.5 Worked example: 3 variables with wrap-around

f = SUM m(0, 2, 4, 5, 6).

```
             bc
             00    01    11    10
           +-----+-----+-----+-----+
     a  0  |  1  |  0  |  0  |  1  |
           +-----+-----+-----+-----+
        1  |  1  |  1  |  0  |  1  |
           +-----+-----+-----+-----+
```

Groups:
- **Group A**: the four corner cells m0, m2, m4, m6 (columns 00 and 10 wrap, both rows). Across these, a changes, b changes, c = 0 constant. Term: c'. A group of 4 eliminates 2 variables.
- **Group B**: m4 and m5 (bottom row, columns 00 and 01). a = 1, b = 0 constant, c changes. Term: ab'.

f = c' + ab'. Verify on row 5 (a=1, b=0, c=1): c' = 0, ab' = 1, f = 1. Correct, m5 is in the function. Row 3 (0,1,1): c' = 0, ab' = 0, f = 0. Correct, m3 is absent.

Without wrap-around you would have written c' as two terms (a'c' + ac') and missed the simplification.

### 9.6 The 4-variable map

Rows are ab (Gray ordered), columns are cd (Gray ordered). Both dimensions wrap.

```
                cd
                00    01    11    10
              +-----+-----+-----+-----+
      ab  00  | m0  | m1  | m3  | m2  |
              +-----+-----+-----+-----+
          01  | m4  | m5  | m7  | m6  |
              +-----+-----+-----+-----+
          11  | m12 | m13 | m15 | m14 |
              +-----+-----+-----+-----+
          10  | m8  | m9  | m11 | m10 |
              +-----+-----+-----+-----+
```

Learn the cell numbering. Row order is 00, 01, 11, 10 (so the third row is ab = 11 with minterms 12 to 15, and the fourth row is ab = 10 with minterms 8 to 11).

### 9.7 Worked example: 4 variables

f = SUM m(0, 1, 2, 5, 8, 9, 10).

```
                cd
                00    01    11    10
              +-----+-----+-----+-----+
      ab  00  |  1  |  1  |  0  |  1  |
              +-----+-----+-----+-----+
          01  |  0  |  1  |  0  |  0  |
              +-----+-----+-----+-----+
          11  |  0  |  0  |  0  |  0  |
              +-----+-----+-----+-----+
          10  |  1  |  1  |  0  |  1  |
              +-----+-----+-----+-----+
```

Look for the largest groups first.

- **Group A**: the four corners m0, m2, m8, m10. Rows 00 and 10 (b = 0 constant, a changes), columns 00 and 10 (d = 0 constant, c changes). Term: b'd'.
- **Group B**: m0, m1, m8, m9. Rows 00 and 10 (b = 0), columns 00 and 01 (c = 0). Term: b'c'.
- **Group C**: m5 is still uncovered. Its neighbours: m1 (above), m4 (left, a 0), m7 (right, 0), m13 (below, 0). Pair it with m1: rows 00 and 01 (a = 0 constant, b changes), column 01 (c = 0, d = 1). Term: a'c'd.

f = b'd' + b'c' + a'c'd.

Could group B be avoided? m1 is covered by C, m0 and m8 by... no: m0 is in A, m8 is in A, but m9 is only in B. So B is needed. Three terms, 7 literals total, from a function that started with 7 minterms of 4 literals each (28 literals). Verify m9 (a=1,b=0,c=0,d=1): b'c' = 1. Correct. Verify m3 (0,0,1,1) should be 0: b'd' = 0, b'c' = 0, a'c'd = 0. Correct.

### 9.8 Worked example: 4 variables, a harder one

f = SUM m(1, 3, 4, 5, 7, 9, 11, 12, 13, 15).

```
                cd
                00    01    11    10
              +-----+-----+-----+-----+
      ab  00  |  0  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          01  |  1  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          11  |  1  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          10  |  0  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
```

- **Group A**: columns 01 and 11, all four rows (m1, m3, m5, m7, m13, m15, m9, m11). That is 8 cells. a and b change, c changes, d = 1 constant. Term: d.
- **Group B**: m4, m5, m12, m13. Rows 01 and 11 (b = 1, a changes), columns 00 and 01 (c = 0, d changes). Term: bc'.

f = d + bc'. Two terms, three literals, from ten minterms. Notice group B overlaps A at m5 and m13. That is fine and necessary: without the overlap, B would have to be just m4 and m12 (term bc'd'), which is larger.

### 9.9 Product-of-sums from a K-map

Group the **0s** instead of the 1s, write each group as a sum term with every literal **complemented** relative to the SOP rule, and AND the groups. Equivalently: find the SOP for f' by grouping the 0s, then apply De Morgan.

From the map in 9.8, the 0s are m0, m2, m6, m14, m8, m10.
- Group of 0s: columns 00 and 10, rows 00 and 10, that is m0, m2, m8, m10: b = 0, d = 0. As an SOP term of f' this is b'd'. As a POS factor of f: (b + d).
- Group of 0s: m2, m6, m14, m10: column 10, all rows: c = 1, d = 0. f' term cd'. POS factor: (c' + d).

f = (b + d)(c' + d). Check: expanding, bc' + bd + dc' + d = bc' + d (absorption). Matches the SOP. Either form is correct; the POS may be smaller for some functions, and synthesis tries both.

---

## 10. Don't-cares

Often some input combinations never happen, or the output does not matter when they do. Mark those cells with **X** (or d). When grouping, treat each X as a 1 if it helps make a group bigger, and as a 0 otherwise. You never need to cover an X.

### Worked example: BCD "is the digit 5 or more"

BCD (binary coded decimal) uses 4 bits for a digit 0 to 9. Combinations 10 to 15 never occur. Output f = 1 for digits 5 to 9.

f = SUM m(5, 6, 7, 8, 9) + d(10, 11, 12, 13, 14, 15).

```
                cd
                00    01    11    10
              +-----+-----+-----+-----+
      ab  00  |  0  |  0  |  0  |  0  |
              +-----+-----+-----+-----+
          01  |  0  |  1  |  1  |  1  |
              +-----+-----+-----+-----+
          11  |  X  |  X  |  X  |  X  |
              +-----+-----+-----+-----+
          10  |  1  |  1  |  X  |  X  |
              +-----+-----+-----+-----+
```

Without don't-cares you would need something like a'bd + a'bc + ab'c'. With them:

- **Group A**: rows 11 and 10, all columns (m8, m9 as 1s plus six Xs). a = 1 constant. Term: **a**.
- **Group B**: rows 01 and 11, columns 01 and 11 (m5, m7 as 1s, m13, m15 as Xs). b = 1, d = 1. Term: **bd**.
- **Group C**: rows 01 and 11, columns 11 and 10 (m7, m6, m15, m14). b = 1, c = 1. Term: **bc**.

f = a + bd + bc. Three small terms instead of three larger ones. The Xs let the groups grow. Note: we did not cover m12 with any group specifically; it happens to be in A, but we do not care either way.

In Verilog, `casez` and `casex` and the `default` branch are how you tell the tool about don't-cares. A `default: y = 1'bx;` in a case statement is a legitimate way to say "I do not care", and synthesis will exploit it. Be careful: simulation will show X for those inputs, which is what you want, so the mismatch is visible.

---

## 11. Prime implicants and the systematic method

### 11.1 Definitions

- An **implicant** of f is any product term that is 1 only where f is 1 (any valid group on the map).
- A **prime implicant** is an implicant that cannot be made any larger (no variable can be removed while staying inside the 1s and Xs). On the map: a group that cannot be extended.
- An **essential prime implicant** is a prime implicant that covers at least one 1 that no other prime implicant covers. It must be in the final answer.

### 11.2 The method

1. Find **all** prime implicants (every maximal group).
2. Select the essential ones.
3. If uncovered 1s remain, choose the smallest set of remaining prime implicants that covers them.

### Worked example

f = SUM m(0, 1, 2, 5, 6, 7).

```
             bc
             00    01    11    10
           +-----+-----+-----+-----+
     a  0  |  1  |  1  |  0  |  1  |
           +-----+-----+-----+-----+
        1  |  0  |  1  |  1  |  1  |
           +-----+-----+-----+-----+
```

All prime implicants (maximal groups):
- P1: m0, m1 (a'b')
- P2: m0, m2 (a'c') using wrap
- P3: m1, m5 (b'c)
- P4: m5, m7 (ac)
- P5: m6, m7 (ab)
- P6: m2, m6 (bc')

Which are essential?
- m0 is covered by P1, P2. Not essential yet.
- m1: P1, P3.
- m2: P2, P6.
- m5: P3, P4.
- m6: P5, P6.
- m7: P4, P5.

Every 1 is covered by exactly two prime implicants. **No prime implicant is essential.** This is a cyclic map. We must choose. Picking P1 (covers m0, m1) then forces us to cover m2, m5, m6, m7: P6 (m2, m6) and P4 (m5, m7). f = a'b' + bc' + ac. Three terms. The alternative, P2, P3, P5: f = a'c' + b'c + ab. Also three terms. Both minimal. Tools pick one; both are correct.

This shows why K-maps are not an algorithm: you need judgement for cyclic cases. The **Quine-McCluskey** method makes step 1 systematic (a tabular merging of minterms) and step 3 into a set-cover problem. It is what you would program if you wrote your own minimiser, and it is exponential in the worst case, which is why real tools (section 14) do not use it for large functions.

---

## 12. Hazards and glitches

### 12.1 What a glitch is

Boolean algebra treats gates as instantaneous. Real gates have delay. When an input changes, different paths through the circuit take different times, and the output can momentarily take a wrong value before settling. That brief wrong value is a **glitch**. The circuit structure that allows it is a **hazard**.

### 12.2 Static-1 hazard, worked example

f = ab + a'c. Consider b = 1, c = 1, and a changing from 1 to 0. Before: ab = 1, so f = 1. After: a'c = 1, so f = 1. The output should stay at 1 throughout. But:

```
   a  ----|>o---- a' ----|AND|---- a'c ----+
                   c ----|   |             |---|OR|--- f
   a --------------------|AND|---- ab -----+
                   b ----|   |
```

The inverter adds delay. When a falls, ab falls immediately (well, one AND delay later). But a' rises only after the inverter delay, and a'c rises one AND delay after that. For the duration of one inverter delay, both AND outputs are 0 and f drops to 0.

```
   a     ‾‾‾‾‾‾\_____________
   a'    _______/‾‾‾‾‾‾‾‾‾‾‾‾      (delayed by inverter)
   ab    ‾‾‾‾‾‾‾\____________
   a'c   ________/‾‾‾‾‾‾‾‾‾‾‾
   f     ‾‾‾‾‾‾‾\/‾‾‾‾‾‾‾‾‾‾‾      <- glitch: brief 0 when it should stay 1
```

On the K-map, this is two groups (ab and a'c) that are adjacent but do not overlap: the transition from m7 (111) to m3 (011) crosses between them with no group covering both cells.

### 12.3 The fix: add the consensus term

Add the redundant term bc (the consensus of ab and a'c, from T8). f = ab + a'c + bc. Logically identical. But now during the transition, with b = c = 1, the term bc holds f at 1 regardless of what a and a' are doing.

On the map, the added group bc bridges the two original groups, so every single-variable transition between 1-cells stays inside some group. **Rule: to make a two-level SOP circuit hazard-free for single-input changes, every pair of adjacent 1-cells must share a group.**

### 12.4 Types of hazard

| Type       | Symptom                                    | Where         |
|------------|--------------------------------------------|---------------|
| Static-1   | Output should stay 1, briefly goes 0       | SOP circuits  |
| Static-0   | Output should stay 0, briefly goes 1       | POS circuits  |
| Dynamic    | Output should change once, changes 3 times | Multi-level circuits |
| Function   | Caused by two inputs changing at once      | Any; cannot be fixed by adding terms |

### 12.5 When you care and when you do not

In a synchronous design (everything registered on a clock, see `05-sequential-logic.md`), glitches on combinational signals between flip-flops do not matter as long as the signal settles before the next clock edge. The flip-flop only samples at the edge. So synthesis tools do **not** add consensus terms; they remove them, since the redundant gate costs area.

You care about glitches when a combinational signal drives something that reacts to every edge: a clock input, an asynchronous reset, a latch enable, or an output pin to the outside world. Never generate such signals directly from combinational logic. Register them first.

---

## 13. Verilog: writing functions and letting the tool minimise

Three ways to write the same function f = SUM m(1, 3, 6, 7).

```verilog
// bool_forms.v : the same function three ways, plus a self-check
module f_canonical (input wire a, b, c, output wire f);
    // straight from the truth table: canonical SOP
    assign f = (~a & ~b & c) | (~a & b & c) | (a & b & ~c) | (a & b & c);
endmodule

module f_minimal (input wire a, b, c, output wire f);
    // after K-map
    assign f = (~a & c) | (a & b);
endmodule

module f_truth_table (input wire a, b, c, output reg f);
    // the truth table itself; synthesis does the minimisation
    always @(*) begin
        case ({a, b, c})
            3'b001, 3'b011, 3'b110, 3'b111: f = 1'b1;
            default:                        f = 1'b0;
        endcase
    end
endmodule

module tb_bool_forms;
    reg  a, b, c;
    wire f1, f2, f3;
    integer i, errors;
    f_canonical   u1 (.a(a), .b(b), .c(c), .f(f1));
    f_minimal     u2 (.a(a), .b(b), .c(c), .f(f2));
    f_truth_table u3 (.a(a), .b(b), .c(c), .f(f3));
    initial begin
        errors = 0;
        for (i = 0; i < 8; i = i + 1) begin
            {a, b, c} = i[2:0];
            #1;
            $display("abc=%b%b%b  f1=%b f2=%b f3=%b", a, b, c, f1, f2, f3);
            if (f1 !== f2 || f2 !== f3) errors = errors + 1;
        end
        if (errors == 0) $display("PASS: all three forms agree");
        else             $display("FAIL: %0d mismatches", errors);
        $finish;
    end
endmodule
```

Run: `iverilog -g2012 -o bf bool_forms.v && vvp bf`. You should see PASS. All three modules synthesise to the same two-gate circuit. Writing the truth table (the third form) is often the clearest for readers and is what you should do when the function is defined by a specification table.

---

## 14. What synthesis tools do instead of K-maps

K-maps stop being usable at 5 or 6 variables. Quine-McCluskey is exact but exponential. A real design has functions of hundreds of inputs and millions of gates. So tools use different ideas entirely.

### 14.1 Two-level minimisation: Espresso

**Espresso** (from Berkeley, 1980s) is a heuristic two-level minimiser. It starts with a cover (a set of product terms), then repeatedly **expands** each term to be as large as possible (like growing a K-map group), **removes** terms that became redundant, and **reduces** terms to make room for better expansions. It does not guarantee the minimum but gets very close, very fast, on functions with dozens of inputs. It is still used inside tools for small blocks and for PLA-style logic.

### 14.2 Multi-level logic: factoring and algebraic division

Two-level circuits are fast but can be huge. Multi-level circuits share sub-expressions. For example, f = ac + ad + bc + bd is four AND terms and a 4-input OR in two-level form, but factors to (a + b)(c + d), three 2-input gates. Tools search for common factors ("kernels") across many functions at once, extract them as shared nodes, and rebuild. This is where most of the area savings come from in real designs.

### 14.3 AIGs and ABC

Modern tools, including **Yosys** with its **ABC** engine (both open source, used later in this curriculum), represent all logic as an **And-Inverter Graph** (AIG): a network of 2-input AND nodes with optional inverters on edges. Any function is an AIG (by De Morgan, OR is AND with inverted inputs and output). On this uniform structure ABC runs:

- **Rewriting**: look at small windows (4-input cones) of the graph, look up a precomputed optimal replacement, substitute if smaller.
- **Balancing**: rearrange associative chains into trees to cut depth (T6 in action).
- **Refactoring and resubstitution**: re-express a node using other existing nodes.
- **SAT-based sweeping**: use a satisfiability solver to prove two nodes compute the same function, then merge them.
- **Technology mapping**: cut the optimised AIG into pieces that match cells in the library (NAND2, AOI21, ...), choosing the cut set that minimises area or delay.

The key insight is that instead of one big exact minimisation, ABC applies many cheap local transformations, each provably correct by the identities in section 4, and iterates. The Boolean algebra is the same; the strategy is local, greedy, and fast.

### 14.4 What this means for you

- You do not draw K-maps for production logic. You write clear Verilog (case statements, truth tables, arithmetic operators) and trust the tool.
- You do use K-map thinking to **read** a synthesised netlist, to understand why the tool merged two signals, and to spot when your Verilog accidentally created logic that cannot be simplified (for example by using a non-constant index where a constant would do).
- Don't-cares are your main lever. Tell the tool what you do not care about (default branches, `x` assignments, unreachable states) and it will find smaller logic.
- Hazard removal is your responsibility, not the tool's. Register signals that feed clocks, resets, or outputs.

---

## 15. Pitfalls

1. **Using the wrong column order on a K-map.** It must be 00, 01, 11, 10. With 00, 01, 10, 11 the adjacencies are wrong and every answer is wrong.

2. **Forgetting wrap-around.** The left and right edges are adjacent. The top and bottom edges are adjacent. The four corners form a group.

3. **Groups that are not powers of two.** A group of 3 or 6 is not valid. Split it into overlapping groups of 2 and 4.

4. **Not making groups as large as possible.** Covering m5 and m7 with two single cells instead of one pair gives a correct but non-minimal answer.

5. **Applying ordinary algebra rules that do not hold.** There is no subtraction and no division in Boolean algebra. From a + b = a + c you cannot conclude b = c. (Try a = 1.) From ab = ac you cannot conclude b = c. (Try a = 0.)

6. **Confusing dual and complement.** Dual swaps operators. Complement swaps operators and complements every literal.

7. **Distributing wrongly.** a + bc = (a + b)(a + c) is true. a(b + c) = ab + ac is true. But (a + b)(c + d) is not ac + bd; it is ac + ad + bc + bd.

8. **Trusting a hazard-free two-level design to stay hazard-free after synthesis.** The tool removes redundant terms. If you need hazard-free logic, you must preserve it structurally (keep hierarchy, use `(* keep *)` attributes), and even then it is fragile. Register it instead.

9. **Writing `casex` when you mean `casez`.** `casex` treats x in the selector as a don't-care, which can hide real X-propagation bugs in simulation. Prefer `casez` with `?` for don't-care bits.

10. **Believing minimum gates equals minimum delay.** A factored multi-level form is smaller but deeper. Two-level is faster but bigger. Tools optimise for what you ask; ask for the right thing.

---

## 16. Exercises

Answers in section 17.

### Easy

**E1.** Prove a . 0 = 0 from the axioms (the dual of T1). Show each step and the axiom used.

**E2.** Write the canonical SOP and canonical POS for f(a, b, c) = 1 when exactly two of the inputs are 1.

**E3.** Complement the expression f = ab + c'd using the mechanical De Morgan rule, then verify on the input a=1, b=1, c=0, d=0 that f and f' differ.

**E4.** Draw the 3-variable K-map for f = SUM m(0, 1, 4, 5) and find the minimal SOP.

**E5.** State the dual of the identity a + a'b = a + b, and verify the dual by perfect induction.

### Medium

**M1.** Simplify algebraically, naming each identity used: f = a'b'c + a'bc + ab'c + abc' + abc.

**M2.** Using a 4-variable K-map, find the minimal SOP for f = SUM m(0, 2, 5, 7, 8, 10, 13, 15). Then find the minimal POS by grouping zeros. Show both are equal by expanding the POS.

**M3.** A 4-bit binary input represents a month number 1 to 12 (0, 13, 14, 15 never occur). Output f = 1 for months with 31 days (1, 3, 5, 7, 8, 10, 12). Find the minimal SOP using don't-cares. Show the map.

**M4.** Identify the static-1 hazard in f = a'b + ac when b = c = 1 and a changes. Write the hazard-free version and draw the K-map showing the bridging group.

**M5.** Find all prime implicants of f = SUM m(0, 2, 3, 5, 7, 8, 10, 13, 15) on a 4-variable map. Identify which are essential. Give a minimal cover.

### Hard

**H1.** Prove the consensus theorem's dual, (a + b)(a' + c)(b + c) = (a + b)(a' + c), by algebraic derivation (not by duality and not by perfect induction).

**H2.** Show that XOR is associative, (a XOR b) XOR c = a XOR (b XOR c), using the definition a XOR b = a'b + ab' and algebraic manipulation. Then explain what this means for building an 8-input parity checker as a tree versus a chain, and give the gate depth of each.

**H3.** A 5-variable K-map is drawn as two 4-variable maps side by side (one for e = 0, one for e = 1), where cells in the same position on the two maps are adjacent. Find the minimal SOP for f = SUM m(0, 2, 4, 6, 9, 11, 13, 15, 16, 18, 20, 22, 25, 27, 29, 31).

**H4.** The function f = ab + a'c has a static-1 hazard. Someone proposes fixing it by adding delay to the ab path instead of adding the bc term. Explain why this "fix" is fragile in a real chip, referencing manufacturing variation and temperature from `02-transistors-and-cmos.md`. Then explain why the consensus-term fix does not have this weakness, and why even that fix would be undone by synthesis.

**H5.** Write a Verilog module `majority3` with output 1 when at least two of three inputs are 1, in canonical SOP form. Then write it in minimal SOP form. Then explain how the minimal form is exactly the carry-out of a full adder and why the AIG for this function has a specific small size.

---

## 17. Answers

<details>
<summary>Click to expand answers</summary>

### Easy

**E1.**
```
   a . 0 = a . 0 + 0              A2 (x + 0 = x)
         = a . 0 + a . a'         A5 (0 = a . a')
         = a . (0 + a')           A4 first form, factoring
         = a . a'                 A2
         = 0                      A5
```

**E2.** Exactly two inputs are 1 on rows 3 (011), 5 (101), 6 (110).
Canonical SOP: f = m3 + m5 + m6 = a'bc + ab'c + abc'.
Canonical POS: f = 0 on rows 0, 1, 2, 4, 7. f = M0 M1 M2 M4 M7 = (a + b + c)(a + b + c')(a + b' + c)(a' + b + c)(a' + b' + c').

**E3.** f = ab + c'd. Swap operators, complement literals: f' = (a' + b')(c + d'). Check at a=1, b=1, c=0, d=0: f = 1.1 + 1.0 = 1. f' = (0 + 0)(0 + 1) = 0. They differ. Correct.

**E4.**
```
             bc
             00    01    11    10
           +-----+-----+-----+-----+
     a  0  |  1  |  1  |  0  |  0  |
           +-----+-----+-----+-----+
        1  |  1  |  1  |  0  |  0  |
           +-----+-----+-----+-----+
```
One group of 4: columns 00 and 01, both rows. a changes, c changes, b = 0 constant. f = b'.

**E5.** Dual: a . (a' + b) = a . b. Truth table:
```
   a b | a' | a'+b | a(a'+b) | ab
   0 0 | 1  |  1   |    0    | 0
   0 1 | 1  |  1   |    0    | 0
   1 0 | 0  |  0   |    0    | 0
   1 1 | 0  |  1   |    1    | 1
```
Columns match.

### Medium

**M1.**
```
   f = a'b'c + a'bc + ab'c + abc' + abc
     = a'c(b' + b) + ab'c + ab(c' + c)          A4 factoring, twice
     = a'c + ab'c + ab                          A5, A2
     = c(a' + ab') + ab                         A4
     = c(a' + b') + ab                          T5 simplification: a' + a b' = a' + b'
     = a'c + b'c + ab                           A4
```
Alternative equally minimal: a'c + ab + b'c, or via K-map you could also find c + ab? Check: is f = c + ab? Row 1 (001): c = 1, f = 1. Row 3 (011): 1. Row 5 (101): 1. Row 6 (110): ab = 1. Row 7: 1. Rows 0, 2, 4: c = 0 and ab = 0, f = 0. Yes! f = c + ab. The algebra above missed it; let us finish: a'c + b'c + ab = c(a' + b') + ab = c(ab)' + ab = c + ab by T5 (x + x'y = x + y with x = ab, y = c). Final answer: **f = ab + c**. Lesson: algebra can stop early; always check the map.

**M2.**
```
                cd
                00    01    11    10
              +-----+-----+-----+-----+
      ab  00  |  1  |  0  |  0  |  1  |
              +-----+-----+-----+-----+
          01  |  0  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          11  |  0  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          10  |  1  |  0  |  0  |  1  |
              +-----+-----+-----+-----+
```
SOP: corners (m0, m2, m8, m10): b'd'. Centre block (m5, m7, m13, m15): bd. **f = b'd' + bd** (this is XNOR of b and d).
POS: zeros are m1, m3, m4, m6, m9, m11, m12, m14. Group m1, m3, m9, m11 (rows 00 and 10, columns 01 and 11): b = 0, d = 1, so f' term b'd, POS factor (b + d'). Group m4, m6, m12, m14 (rows 01 and 11, columns 00 and 10): b = 1, d = 0, term bd', factor (b' + d). **f = (b + d')(b' + d)**. Expand: bb' + bd + d'b' + d'd = 0 + bd + b'd' + 0 = bd + b'd'. Equal.

**M3.** f = SUM m(1, 3, 5, 7, 8, 10, 12) + d(0, 13, 14, 15).
```
                cd
                00    01    11    10
              +-----+-----+-----+-----+
      ab  00  |  X  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          01  |  0  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          11  |  1  |  X  |  X  |  X  |
              +-----+-----+-----+-----+
          10  |  1  |  0  |  0  |  1  |
              +-----+-----+-----+-----+
```
Group 1: columns 01 and 11, rows 00 and 01 (m1, m3, m5, m7): a = 0, d = 1. Term a'd.
Group 2: rows 11 and 10, columns 00 and 10 (m12, m8, m14 as X, m10): a = 1, d = 0. Term ad'.
**f = a'd + ad'** (a XOR d). Check month 8 = 1000: a=1, d=0, f=1. Month 9 = 1001: a=1, d=1, f=0. Correct, September has 30 days. Month 12 = 1100: f = 1. Correct.

**M4.** f = a'b + ac. With b = c = 1: before (a = 0), a'b = 1. After (a = 1), ac = 1. During the transition, a' is delayed by the inverter, so a'b may fall before ac rises (or ac rises immediately while a'b falls a moment later, which is fine, that gives a brief overlap not a gap). Specifically: a rises. ac rises after one AND delay. a' falls after the inverter delay, then a'b falls one AND delay later. Here ac rises before a'b falls, so f stays 1. Now consider a falling: ac falls after one AND delay. a' rises after the inverter delay, a'b rises one AND delay after that. Gap of one inverter delay: both terms 0. Glitch. Hazard-free: f = a'b + ac + bc.
```
             bc
             00    01    11    10
           +-----+-----+-----+-----+
     a  0  |  0  |  0  |  1  |  1  |     a'b covers m2, m3
           +-----+-----+-----+-----+
        1  |  0  |  1  |  1  |  0  |     ac covers m5, m7
           +-----+-----+-----+-----+
                          ^ bc covers m3, m7 vertically, bridging the two groups
```

**M5.**
```
                cd
                00    01    11    10
              +-----+-----+-----+-----+
      ab  00  |  1  |  0  |  1  |  1  |
              +-----+-----+-----+-----+
          01  |  0  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          11  |  0  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          10  |  1  |  0  |  0  |  1  |
              +-----+-----+-----+-----+
```
Prime implicants: P1 = corners (m0, m2, m8, m10): b'd'. P2 = m5, m7, m13, m15: bd. P3 = m2, m3: a'b'c. P4 = m3, m7: a'cd.
Essential: m0, m8, m10 are only in P1, so P1 essential. m5, m13, m15 only in P2, so P2 essential. After P1 and P2, only m3 is uncovered. It is covered by P3 or P4, choose either. Minimal cover: **f = b'd' + bd + a'cd** (or with a'b'c instead of a'cd). Three terms.

### Hard

**H1.**
```
   (a + b)(a' + c)(b + c)
   = (a + b)(a' + c)(b + c + aa')                 A5: aa' = 0, A2: x + 0 = x
   = (a + b)(a' + c)(b + c + a)(b + c + a')       A4 second form: x + yz = (x+y)(x+z) with x = b+c
   = [(a + b)(a + b + c)] . [(a' + c)(a' + c + b)]  regroup by A3, T6
   = (a + b) . (a' + c)                           T4 absorption, x(x + y) = x, twice
```

**H2.** Let p = a XOR b = a'b + ab'. Then p XOR c = p'c + pc'. p' = (a'b + ab')' = (a + b')(a' + b) = aa' + ab + a'b' + bb' = ab + a'b'. So (a XOR b) XOR c = (ab + a'b')c + (a'b + ab')c' = abc + a'b'c + a'bc' + ab'c'. This is symmetric in a, b, c (every term has an odd number of uncomplemented variables: 3, 1, 1, 1), so it equals the same expression with the roles rotated, which is a XOR (b XOR c). Associativity (and commutativity) mean an n-input XOR can be evaluated in any grouping. An 8-input parity as a chain has depth 7 XOR gates; as a balanced tree it has depth log2(8) = 3. Same gate count (7), much less delay.

**H3.** Draw two maps, e = 0 (minterms 0 to 15) and e = 1 (minterms 16 to 31, subtract 16 to get the position).
e = 0 map has 1s at 0, 2, 4, 6, 9, 11, 13, 15. e = 1 map has 1s at 16-16=0, 2, 4, 6, 9, 11, 13, 15. Identical patterns. So e does not matter: f is independent of e, and we minimise the 4-variable pattern SUM m(0, 2, 4, 6, 9, 11, 13, 15) over a, b, c, d.
```
                cd
                00    01    11    10
              +-----+-----+-----+-----+
      ab  00  |  1  |  0  |  0  |  1  |
              +-----+-----+-----+-----+
          01  |  1  |  0  |  0  |  1  |
              +-----+-----+-----+-----+
          11  |  0  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
          10  |  0  |  1  |  1  |  0  |
              +-----+-----+-----+-----+
```
Group 1: rows 00, 01, columns 00, 10: a = 0, d = 0: a'd'. Group 2: rows 11, 10, columns 01, 11: a = 1, d = 1: ad. **f = a'd' + ad** (XNOR of a and d), independent of b, c, e.

**H4.** Adding delay to one path makes the circuit's correctness depend on that delay being larger than the inverter delay under all conditions. But gate delays vary with manufacturing (two chips differ by 20 percent or more), with voltage, and with temperature (delay increases with heat). The two paths could vary in different directions on different chips or at different temperatures, and the glitch would reappear on some parts, some of the time, in the field. Delay-based fixes are also invisible to logic tools, which may re-buffer or resize either path during physical design. The consensus term fix is logical, not timing-based: it holds the output at 1 through the transition regardless of any delay, so it is robust to variation. However, a synthesis tool will recognise bc as redundant (by the very consensus theorem) and remove it to save area, unless forced to keep it, and even then place-and-route may restructure. The industrial answer is to never rely on combinational hazard-freedom: register the signal so the flip-flop samples only after everything has settled.

**H5.**
```verilog
module majority3_canonical (input wire a, b, c, output wire y);
    assign y = (~a & b & c) | (a & ~b & c) | (a & b & ~c) | (a & b & c);
endmodule

module majority3_minimal (input wire a, b, c, output wire y);
    assign y = (a & b) | (b & c) | (a & c);
endmodule
```
K-map: m3, m5, m6, m7 give pairs (m3, m7) = bc, (m5, m7) = ac, (m6, m7) = ab. All three are essential (m3 only in bc, m5 only in ac, m6 only in ab). The full adder's carry-out is 1 when at least two of (a, b, carry-in) are 1, which is exactly majority. In an AIG each 2-input AND is one node and ORs become ANDs with inverted edges: ab, bc, ac are 3 AND nodes; OR of three needs 2 more AND nodes (with inversions). Total 5 AND nodes. ABC finds this size quickly because the 3-input majority is one of the small functions in its precomputed rewriting library. Alternatively, ab + c(a + b) uses 3 ANDs (ab, a+b as inverted-input AND, c(a+b)) plus 1 for the final OR, which is 4 nodes, showing why factoring beats two-level for area.

</details>

---

## 18. Where this shows up in a real chip

Boolean algebra is the language in which every synthesis, equivalence checking, and formal verification tool thinks. When you run Yosys on a Verilog file, the front end turns your `case` statements and operators into an AIG, and ABC applies thousands of local rewrites, each justified by one of the identities in section 4, until the graph stops shrinking; then it maps the result onto the cells from the fab's library. When a company runs **logic equivalence checking** (LEC) to prove that the netlist after synthesis and after every later optimisation still matches the RTL, the tool is proving Boolean identities between two enormous expressions using SAT solvers and canonical forms (binary decision diagrams, a compact cousin of the truth table). Don't-cares from `default` branches and unreachable states are harvested and exploited exactly as in section 10, and one of the most common reasons a synthesised design is larger than expected is that the designer failed to tell the tool what it did not need to compute.

Hazards from section 12 are a real source of silicon failures. A team that generates a clock enable or an asynchronous reset from combinational logic will eventually ship a chip that resets itself at random under certain temperature and voltage conditions, and it is exactly the glitch-in-a-two-level-circuit story with variation making it intermittent. Design rules at every serious company forbid it; lint tools flag it. Finally, the "why simplification matters" argument of section 8 is the daily business of the physical design and timing teams: every gate removed is area, power, and delay recovered, and on a chip with billions of transistors the difference between a good and a mediocre logic optimisation is measured in square millimetres and watts.
