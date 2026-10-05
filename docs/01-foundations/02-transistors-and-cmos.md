# Transistors and CMOS: what a logic gate is physically made of

**What you will learn**
- What a semiconductor is, what doping does, and why that lets us build a switch out of silicon.
- How a MOSFET works: its terminals, its threshold voltage, and the simple "switch model" a digital designer uses.
- How the CMOS inverter, NAND, NOR, and more complex gates are built from transistors, and why pMOS goes on top and nMOS on the bottom.
- Where the power a chip burns actually goes (switching, short-circuit, leakage) and what sets a gate's speed.
- What a "7 nm process" really means, what FinFET and gate-all-around transistors are, and what a standard cell library from a fab looks like.

**Prerequisites**
- Sections 1 to 3 of `lessons/00-theory/README.md` (why chips use 0 and 1, the transistor as a switch, basic gates).
- School-level physics: voltage, current, resistance, capacitance. Nothing more.

---

## 1. Why a digital designer needs to know this

You will spend most of your career writing Verilog, and a tool will turn it into transistors for you. So why learn what a transistor is?

Because every number the tools report back to you is a transistor-level fact. "This path is too slow" means transistors are charging a capacitance too slowly. "This block burns 2 watts" means transistors are switching and leaking. "This cell is 20 percent bigger" means more or wider transistors. When a chip fails at high temperature, or works at 0.9 V but not at 0.7 V, the reason lives here. You do not need to be a device physicist. You do need a solid intuition for what the tools are manipulating, or their reports will be noise to you.

This document gives that intuition. It stays at the level of pictures and simple rules; the actual physics has whole textbooks and we will point at them only where necessary.

---

## 2. Semiconductors and doping, at intuition level

### 2.1 Conductors, insulators, semiconductors

- A **conductor** (copper, aluminium) has lots of electrons free to move. Current flows easily.
- An **insulator** (glass, silicon dioxide) has almost no free electrons. Current does not flow.
- A **semiconductor** (silicon, germanium) is in between: on its own it barely conducts, but you can change that by adding impurities. That controllability is the whole game.

Pure silicon is a crystal in which every atom shares its 4 outer electrons with 4 neighbours. All electrons are locked into bonds. There is almost nothing free to carry current.

### 2.2 Doping

**Doping** means deliberately adding a tiny amount (roughly 1 atom in a million) of a different element into the silicon crystal.

- Add **phosphorus** (5 outer electrons). It fits into the crystal using 4 electrons for bonds and has 1 spare electron that is free to move. The silicon now has extra negative carriers. This is **n-type** silicon ("n" for negative).
- Add **boron** (3 outer electrons). It fits into the crystal but is one electron short. That missing electron is a **hole**. A neighbouring electron can hop into the hole, which moves the hole the other way. A hole behaves like a mobile positive charge. This is **p-type** silicon ("p" for positive).

```
   n-type: silicon + phosphorus  -> extra free electrons (negative carriers)
   p-type: silicon + boron       -> extra holes           (positive carriers)
```

Both n-type and p-type conduct better than pure silicon. The magic is what happens where they meet.

### 2.3 The p-n junction

Put p-type next to n-type. Electrons near the boundary diffuse into the p side, holes diffuse into the n side, and they cancel each other out in a thin region called the **depletion region** which has no free carriers and therefore does not conduct. A voltage applied one way shrinks the depletion region (current flows); applied the other way it widens it (current blocked). That is a **diode**.

We will not use diodes directly for logic. But a MOSFET contains two p-n junctions, and understanding that the junctions are normally blocking (they are "reverse biased") explains why no current flows through a transistor that is off.

---

## 3. The MOSFET

MOSFET stands for Metal Oxide Semiconductor Field Effect Transistor. Each word describes a layer: a **metal** (today, actually polysilicon or a metal stack) gate on top of a thin **oxide** insulator on top of the **semiconductor**. The **field effect** is that the electric field from the gate reaches through the oxide and changes the semiconductor beneath it.

### 3.1 Structure of an nMOS transistor

Cross-section, not to scale:

```
              gate (G)
          ______|______
         |   metal     |
         |=============|  <- thin oxide (insulator, a few atoms thick)
   ______|_____________|______
  |  n+  |             |  n+  |        n+ means heavily doped n-type
  |source|   p-type    |drain |
  |______|  substrate  |______|
  |___________________________|
              |
            body (B), usually tied to GND for nMOS
```

- **Source (S)** and **drain (D)**: two islands of n-type silicon.
- **Body / substrate**: p-type silicon between them.
- **Gate (G)**: a conductor sitting above the gap, insulated from the silicon by the oxide.

With nothing on the gate, the path from source to drain goes n -> p -> n. That is two back-to-back diodes. One of them is always blocking. **No current flows. The switch is open.**

### 3.2 Turning it on: the channel

Now put a positive voltage on the gate. The gate is insulated, so no current flows into it. But its electric field reaches into the p-type silicon beneath the oxide and **attracts electrons** there (and pushes holes away). Once the gate voltage is high enough, so many electrons have collected under the oxide that the thin layer beneath the gate effectively becomes n-type. There is now a continuous n-type path from source to drain: the **channel**. **Current can flow. The switch is closed.**

```
   gate at high voltage:

          ______|______
         |   metal     |
         |=============|
   ______|_____________|______
  |  n+  |- - - - - - -|  n+  |    <- "- - -" is the induced channel of electrons
  |source|   p-type    |drain |
  |______|_____________|______|
```

The gate voltage at which the channel forms is called the **threshold voltage, Vt**. Below Vt the transistor is off; above Vt it is on. For modern processes Vt is roughly 0.2 to 0.5 V.

The key facts to remember:

1. The gate draws essentially **no steady current**. It is a capacitor plate. This is why CMOS logic uses so little power when nothing is changing.
2. The gate does need current to **change** its voltage, because it is a capacitor. Charging and discharging gate capacitance is where most of a chip's power goes.
3. The transistor is **symmetric**: source and drain are physically identical. Which one is called "source" depends on the voltages applied. For an nMOS, the source is the terminal at the lower voltage.

### 3.3 The pMOS transistor

Swap every doping: p-type source and drain in an n-type body. Now the channel is made of **holes**, and it forms when the gate is at a **low** voltage relative to the source (the field pushes electrons away and attracts holes). For pMOS the source is the terminal at the higher voltage, normally VDD.

```
   nMOS: on when gate is HIGH  (V_gate - V_source > Vt)
   pMOS: on when gate is LOW   (V_source - V_gate > |Vt|)
```

### 3.4 Circuit symbols

```
   nMOS                          pMOS
                                 
        D                             S (tied to VDD)
        |                             |
   G ---|                        G --o|      <- the small circle means "active low"
        |                             |
        S (tied to GND)               D
```

The bubble on the pMOS gate is a reminder: it turns on when its gate is 0.

### 3.5 The switch model

For digital design, we replace all the physics with this:

```
   nMOS:   gate=1 -> closed switch (wire) between D and S
           gate=0 -> open switch (nothing)

   pMOS:   gate=0 -> closed switch
           gate=1 -> open switch
```

with one refinement, explained next: an nMOS is a good switch for passing 0 but a poor switch for passing 1, and a pMOS is the reverse.

### 3.6 Strong and weak: why nMOS pulls down and pMOS pulls up

Consider an nMOS whose gate is at VDD, trying to pass a signal from its drain to its source.

- **Passing a 0**: the drain is at 0 V. The source will be pulled toward 0 V. Gate-to-source voltage is VDD - 0 = VDD, well above Vt. The transistor stays fully on all the way down. The output reaches a clean 0 V. We say nMOS passes a **strong 0**.
- **Passing a 1**: the drain is at VDD. The source rises toward VDD. But as the source rises, the gate-to-source voltage VDD - V_source shrinks. When V_source reaches VDD - Vt, the gate-to-source voltage equals Vt and the transistor turns itself off. The output gets stuck at VDD - Vt, never a full VDD. We say nMOS passes a **weak 1** (a "degraded" 1).

The pMOS is the mirror image: it passes a **strong 1** and a **weak 0** (stuck at |Vt| above ground).

```
              passes 0        passes 1
   nMOS       strong          weak (VDD - Vt)
   pMOS       weak (|Vt|)     strong
```

This is the reason for the entire structure of CMOS logic:

> Use pMOS transistors, connected to VDD, to pull an output **up** to 1.
> Use nMOS transistors, connected to GND, to pull an output **down** to 0.

Each type does only the job it does well. Every CMOS gate is a **pull-up network** of pMOS above the output and a **pull-down network** of nMOS below it.

A weak 1 is not just slightly lower. A downstream gate sees VDD - Vt as an input, its pMOS is only barely off, so it leaks current and switches slowly. Chains of weak signals fail completely. Real designs treat a degraded level as a bug.

---

## 4. The CMOS inverter

CMOS means Complementary Metal Oxide Semiconductor. "Complementary" because every gate uses an nMOS network and a pMOS network that are exact complements: whenever one conducts, the other does not.

### 4.1 Transistor diagram

```
                 VDD
                  |
                  S
            +----o| pMOS  (P1)
            |     D
            |     |
   in ------+     +-------- out
            |     |
            |     D
            +-----| nMOS  (N1)
                  S
                  |
                 GND
```

Both gates are tied to the input. The pMOS source is at VDD, the nMOS source is at GND. Both drains join at the output.

### 4.2 Operation table

| in | pMOS P1 (on when in=0) | nMOS N1 (on when in=1) | Path to VDD? | Path to GND? | out |
|----|------------------------|------------------------|--------------|--------------|-----|
| 0  | ON                     | OFF                    | yes          | no           | 1   |
| 1  | OFF                    | ON                     | no           | yes          | 0   |

In each row exactly one transistor conducts. The output is connected either to VDD (strong 1 through pMOS) or to GND (strong 0 through nMOS), never both, never neither.

### 4.3 What happens during a transition

While the input passes through the middle voltages (around VDD/2), both transistors are partially on for a brief moment. A small **short-circuit current** flows straight from VDD to GND. This is a few percent of total power in a well-designed chip and matters only when input edges are slow. We will return to it in section 9.

### 4.4 The voltage transfer curve

If you sweep the input slowly from 0 to VDD and plot the output, you get:

```
   out
  VDD |********
      |        *
      |         *
      |          *          <- steep transition around VDD/2
      |           *
      |            *
    0 |             ********
      +------------------------ in
      0          VDD/2      VDD
```

The steep middle part is what makes logic robust. An input of 0.1 x VDD or 0.3 x VDD both produce an output of essentially VDD. Noise on the input is squashed. Each gate **restores** the signal to a clean level. This is called **noise margin**, and it is why a chain of a billion gates can work: errors do not accumulate.

---

## 5. NAND at the transistor level

A 2-input NAND has output 0 only when both inputs are 1. So:

- **Pull-down (to make 0)**: must conduct only when a=1 AND b=1. Two nMOS **in series**: both must be on for the path to exist.
- **Pull-up (to make 1)**: must conduct when a=0 OR b=0. Two pMOS **in parallel**: either one on is enough.

### 5.1 Diagram

```
                    VDD
                     |
          +----------+----------+
          |                     |
          S                     S
    a --o| P1             b --o| P2         (pMOS in parallel)
          D                     D
          |                     |
          +----------+----------+
                     |
                     +------------ out
                     |
                     D
               a ----| N1                    (nMOS in series)
                     S
                     |
                     D
               b ----| N2
                     S
                     |
                    GND
```

### 5.2 Operation table

| a | b | P1 (on if a=0) | P2 (on if b=0) | N1 (on if a=1) | N2 (on if b=1) | pull-up path | pull-down path | out |
|---|---|----------------|----------------|----------------|----------------|--------------|----------------|-----|
| 0 | 0 | ON             | ON             | OFF            | OFF            | yes          | no             | 1   |
| 0 | 1 | ON             | OFF            | OFF            | ON             | yes (P1)     | no (N1 off)    | 1   |
| 1 | 0 | OFF            | ON             | ON             | OFF            | yes (P2)     | no (N2 off)    | 1   |
| 1 | 1 | OFF            | OFF            | ON             | ON             | no           | yes (N1 and N2)| 0   |

Four transistors. This matches the truth table for NAND. And, as `lessons/00-theory/README.md` section 5 explains, NAND is universal, so these four transistors are in principle enough to build any digital system.

### 5.3 Why NAND is cheaper than AND

An AND gate is a NAND followed by an inverter: 4 + 2 = 6 transistors. There is no way to build a single-stage CMOS AND, because a single CMOS stage is always **inverting** (the pull-up is pMOS, which turns on for 0 inputs and produces 1). This is why synthesis tools prefer NAND and NOR, and why cell libraries have a NAND2 that is smaller and faster than their AND2.

---

## 6. NOR at the transistor level

A 2-input NOR has output 1 only when both inputs are 0. So:

- **Pull-up**: conduct only when a=0 AND b=0. Two pMOS **in series**.
- **Pull-down**: conduct when a=1 OR b=1. Two nMOS **in parallel**.

### 6.1 Diagram

```
                    VDD
                     |
                     S
               a --o| P1                     (pMOS in series)
                     D
                     |
                     S
               b --o| P2
                     D
                     |
                     +------------ out
                     |
          +----------+----------+
          |                     |
          D                     D
    a ----| N1             b ----| N2        (nMOS in parallel)
          S                     S
          |                     |
          +----------+----------+
                     |
                    GND
```

### 6.2 Operation table

| a | b | P1 | P2 | N1 | N2 | pull-up | pull-down | out |
|---|---|----|----|----|----|---------|-----------|-----|
| 0 | 0 | ON | ON | OFF| OFF| yes     | no        | 1   |
| 0 | 1 | ON | OFF| OFF| ON | no      | yes (N2)  | 0   |
| 1 | 0 | OFF| ON | ON | OFF| no      | yes (N1)  | 0   |
| 1 | 1 | OFF| OFF| ON | ON | no      | yes       | 0   |

### 6.3 The duality rule

Look at NAND and NOR side by side:

```
   NAND:  pMOS parallel, nMOS series
   NOR:   pMOS series,   nMOS parallel
```

The pull-up network is always the **dual** of the pull-down network: series becomes parallel and parallel becomes series. This is guaranteed by De Morgan's law. If the pull-down conducts for function F (making out = 0 when F is true), the pull-up must conduct for NOT F, and De Morgan turns AND (series) into OR (parallel) and vice versa. `03-boolean-algebra.md` proves De Morgan; this is where you see it in silicon.

### 6.4 Why NAND is preferred over NOR

Holes move more slowly through silicon than electrons, roughly 2 to 3 times slower. So a pMOS of the same size conducts less current than an nMOS, and to make a gate switch equally fast in both directions, pMOS transistors are made wider.

- In a NAND, the two pMOS are in parallel (fine) and the two nMOS are in series. Series nMOS are fast anyway.
- In a NOR, the two pMOS are in series. Two slow transistors in series is slower still, and to compensate they must be made very wide, which costs area and adds capacitance.

So NAND gates are smaller and faster than NOR gates of the same drive. Synthesis tools know this, and a typical synthesised netlist is dominated by NAND, inverters, and AOI cells.

---

## 7. Complex gates: AOI and OAI

Because a single CMOS stage can implement any function of the form NOT(some combination of AND and OR), cell libraries include single-stage gates that are more complex than NAND and NOR. These save transistors and delay compared to building the same function from separate gates.

### 7.1 AOI21: AND-OR-Invert

Function: out = NOT((a AND b) OR c).

Build the pull-down first. It must conduct when (a AND b) OR c is true: a and b in series, that pair in parallel with c.

Then take the dual for the pull-up: a and b in parallel, that pair in series with c.

```
                    VDD
                     |
          +----------+----------+
          |                     |
    a --o| Pa             b --o| Pb          a, b parallel
          |                     |
          +----------+----------+
                     |
               c --o| Pc                    ...in series with c
                     |
                     +------------ out
                     |
          +----------+----------+
          |                     |
    a ----| Na                  |
          |               c ----| Nc         c alone, in parallel with...
    b ----| Nb                  |
          |                     |
          +----------+----------+
                     |
                    GND
```

Six transistors. Built from separate gates it would be AND2 (6) + OR2 (6) + NOT (2) = 14, or NAND2 + NAND2 with inverters, still more. The "21" in AOI21 means "one 2-input AND term and one 1-input term".

### 7.2 OAI22: OR-AND-Invert

Function: out = NOT((a OR b) AND (c OR d)).

Pull-down: (a parallel b) in series with (c parallel d). Pull-up: (a series b) in parallel with (c series d). Eight transistors.

### 7.3 The general recipe

To build any inverting function in one CMOS stage:

1. Write the function as out = NOT(F), where F uses only AND and OR of uncomplemented inputs.
2. Draw the nMOS pull-down network: AND becomes series, OR becomes parallel.
3. Draw the pMOS pull-up network as the dual: swap series and parallel.
4. If you need a non-inverting output, add an inverter.

Limits: more than about 3 or 4 transistors in series makes a gate slow (the series resistances add up), so real libraries stop at AOI222 or so.

---

## 8. Transmission gates and pass logic

### 8.1 The problem with a single pass transistor

Sometimes you just want a switch that connects two wires when a control signal is high. A single nMOS does that, but from section 3.6 it passes a weak 1. A single pMOS passes a weak 0.

### 8.2 The transmission gate

Put an nMOS and a pMOS in parallel and drive their gates with opposite signals.

```
                  en
                   |
                   D
              +----|----+         nMOS: on when en = 1
              |    S    |
     a -------+         +------- b
              |    S    |
              +---o|----+         pMOS: on when en_n = 0 (i.e. en = 1)
                   D
                   |
                  en_n  (= NOT en)
```

When en = 1, both are on. A 0 passes strongly through the nMOS, a 1 passes strongly through the pMOS. The result is a good bidirectional switch with no degraded level. When en = 0, both are off and a and b are isolated.

Cost: 2 transistors plus the inverter to make en_n (shared across many gates).

### 8.3 Where transmission gates are used

- **Multiplexers**: a 2:1 mux is two transmission gates with opposite selects. Compare with 12 transistors for a gate-based mux.
- **Latches and flip-flops**: the master and slave stages in `05-sequential-logic.md` are built around transmission gates that alternately connect and isolate.
- **XOR**: a compact 6-transistor XOR uses transmission gates.

A transmission gate does not restore signal levels (it has no connection to VDD or GND of its own). After a few of them in a row, you must add an inverter to clean up the signal. Tools track this.

---

## 9. Power: where the energy goes

A chip's power has three parts. Know all three and their formulas.

### 9.1 Dynamic (switching) power

Every node in the chip has some capacitance C: gate capacitance of the transistors it drives, plus the wire's own capacitance. When the node goes from 0 to 1, the pull-up network moves charge Q = C x VDD from the supply onto the capacitor. The energy drawn from the supply is Q x VDD = C x VDD^2. Half of that is stored on the capacitor and half is dissipated as heat in the pMOS. When the node goes back to 0, the stored half is dissipated in the nMOS. So one full 0-1-0 cycle costs energy C x VDD^2.

If the node switches at frequency f, power is:

```
   P_dynamic = alpha x C x VDD^2 x f
```

- **alpha** is the activity factor: the fraction of clock cycles on which the node actually toggles. A clock net has alpha = 1. A typical data node might have alpha around 0.1.
- **C** is the total switched capacitance.
- **VDD** appears **squared**. Cutting the supply from 1.0 V to 0.8 V cuts dynamic power by 36 percent. This is the single most powerful lever a chip designer has, and why so much effort goes into running at the lowest voltage that still works.
- **f** is the clock frequency.

**Worked example**: a block has 10 million nodes, average capacitance 2 fF (femtofarads, 10^-15 F) per node, average activity 0.1, VDD = 0.9 V, f = 2 GHz.

```
   P = 0.1 x (10^7 x 2 x 10^-15 F) x (0.9)^2 x 2 x 10^9
     = 0.1 x 2 x 10^-8 x 0.81 x 2 x 10^9
     = 0.1 x 2 x 0.81 x 20
     = 3.24 W
```

Halving the frequency halves this. Halving the activity (for example by clock gating, which stops the clock to idle flip-flops) halves it. Dropping VDD to 0.7 V gives (0.7/0.9)^2 = 0.60 of the power, about 1.96 W.

### 9.2 Short-circuit power

During each transition both transistors of an inverter conduct briefly (section 4.3). The energy per transition depends on how long the input spends in the middle region, so it grows with slow input edges. In well-designed logic it is roughly 5 to 10 percent of dynamic power and is usually folded into the dynamic number. Keeping edges sharp (adequate drive strength, not too many loads per gate) keeps it small.

### 9.3 Static (leakage) power

An "off" transistor is not perfectly off. A small **subthreshold current** flows through the channel even below Vt, and some current tunnels through the very thin gate oxide. Multiply a tiny per-transistor leakage by billions of transistors and it becomes watts.

```
   P_static = VDD x I_leak_total
```

Leakage depends exponentially on Vt: lower threshold means faster transistors but far more leakage. It also roughly doubles for every 10 degrees Celsius of temperature rise, so a hot chip leaks more, which makes it hotter, a loop that must be designed against.

Below about 90 nm, leakage went from a footnote to a major fraction of total power, sometimes 30 to 50 percent. Responses include:

- **Multiple Vt cells**: the library offers each gate in high-Vt (slow, low leakage) and low-Vt (fast, leaky) flavours. Tools use low-Vt only on critical paths.
- **Power gating**: a large "sleep" transistor cuts the supply to an entire idle block, so its leakage drops to nearly zero.
- **FinFET and GAA transistors** (section 12), which control the channel from more sides and switch off more completely.

### 9.4 The whole budget

```
   P_total = P_dynamic + P_short_circuit + P_static
```

For a phone chip running a game, dynamic dominates. For the same chip in standby, leakage dominates, and every microamp matters for battery life. You design for both regimes.

---

## 10. Speed: propagation delay and fanout

### 10.1 A gate is a resistor charging a capacitor

When an inverter's output switches, the on transistor acts approximately like a resistor R connecting the output to VDD or GND, and the output node is a capacitor C. The voltage moves along an exponential curve with time constant R x C.

```
   out voltage
   VDD |            _________-----------
       |       ___--
       |    _--
       |  _-
       | -
     0 |-________________________________ time
       ^
       input switches here
```

The **propagation delay, tpd**, is measured from the input crossing VDD/2 to the output crossing VDD/2, and is roughly 0.7 x R x C.

- **R** is set by the transistor: wider transistors have lower R (more channel in parallel) but larger gate capacitance.
- **C** is the load: the gate capacitance of every transistor the output drives, plus wire capacitance.

### 10.2 Fanout

**Fanout** is the number of gate inputs a single output drives. Every extra load adds its gate capacitance to C, so delay grows roughly linearly with fanout.

**Worked example**: an inverter has intrinsic delay 10 ps and adds 5 ps for each identical inverter it drives.

```
   fanout 1:  10 + 5 x 1 = 15 ps
   fanout 4:  10 + 5 x 4 = 30 ps
   fanout 16: 10 + 5 x 16 = 90 ps
```

To drive a big load quickly, do not use one huge gate (its own input would then be a huge load on whatever drives it). Use a **chain of progressively larger buffers**. The theory says each stage should be about 3 to 4 times larger than the previous one for minimum total delay. This is why clock trees and reset trees are built as trees of buffers.

### 10.3 Rise and fall times, and why they matter

Because pMOS is weaker than nMOS at the same size, a gate whose pMOS is not upsized will rise slower than it falls. Cell libraries size transistors so rise and fall are similar, and characterise both separately. A timing report will show separate rise and fall delays for every arc. Slow edges also increase short-circuit power in the next gate and make it more sensitive to noise.

### 10.4 Wires are not free

In old processes gates dominated delay. In modern processes, long wires do. A wire has resistance and capacitance distributed along its length, and its delay grows with the **square** of its length (double the length, double the R and double the C, quadruple RC). Long wires get **repeaters** (inverters or buffers inserted along the way) to break them into shorter segments. Physical design tools do this automatically, but a designer who places two communicating blocks at opposite corners of a chip will pay for it.

---

## 11. What a "process node" means and does not mean

### 11.1 What it used to mean

Historically the node name was the **minimum feature size** the fab could print, usually the gate length of a transistor. A "90 nm process" had transistors whose gate was about 90 nm long. Each new node shrank dimensions by about 0.7, which halved the area of a transistor (0.7 x 0.7 = 0.49), so the same chip got twice as many transistors. This regular doubling is **Moore's Law**, an observation, not a law of physics.

### 11.2 What it means now

From around the 22 nm generation onward, the name stopped corresponding to any physical dimension. A "7 nm" transistor has no feature that is 7 nm. The gate length is more like 15 to 20 nm, and the metal pitch (spacing between adjacent wires) is around 40 nm. The names are marketing labels chosen to sound like they continue the old sequence. Different fabs' "7 nm" processes have different densities; one company's "10 nm" was denser than another's "7 nm".

What the name does reliably indicate is **relative generation**: 5 nm is newer, denser, faster, and lower power than 7 nm from the same fab. To compare across fabs, engineers look at actual metrics:

- **Transistor density**: millions of transistors per square millimetre (MTr/mm^2). Roughly 100 for "7 nm", 170 or so for "5 nm", 200 to 300 for "3 nm".
- **Contacted gate pitch** and **metal pitch**: the real spacing between transistors and between wires.
- **Performance and power** at a given voltage, measured on a standard ring oscillator.

### 11.3 What the node does not tell you

- It does not tell you the chip's clock frequency. That depends on the design.
- It does not tell you the chip's power. A 3 nm chip can burn more than a 28 nm chip if it has far more transistors and runs faster.
- It does not tell you the cost per transistor, which stopped falling reliably after about 28 nm because each new node needs more expensive lithography and more processing steps.

For the learner: the node decides what cell library you get, what the delays and leakage numbers look like, and how much a mask set costs (millions of dollars at advanced nodes, which is why students and startups use older nodes like 130 nm or 180 nm where a shared shuttle run costs thousands). The design method is the same at every node.

---

## 12. Transistor structures: planar, FinFET, GAA

**Planar** transistors are the flat structure drawn in section 3. The gate sits on top of a flat channel and controls it from one side. As the channel got shorter, the gate lost control: the drain voltage could pull carriers through even with the gate off, a set of problems called **short-channel effects**, and leakage became unacceptable.

**FinFET** (used from about 22 nm to 5 nm) stands the channel up as a thin vertical fin of silicon rising out of the substrate, and wraps the gate over the top and both sides. The gate now controls the channel from three sides, so it can turn it off much more completely, cutting leakage and allowing lower VDD. Drive strength is set by how many fins a transistor has (1, 2, 3 fins), so transistor width becomes quantised rather than continuous. That quantisation constrains how cell libraries are built, but the logical design method is unchanged.

**GAA** (gate-all-around, also called nanosheet or nanoribbon, used from about 3 nm and 2 nm onward) goes one step further: the channel is a stack of thin horizontal sheets of silicon, each fully surrounded by gate material on all four sides. Control is even better than FinFET, and drive strength can be tuned by changing the sheet width, restoring some flexibility. It is harder to manufacture, which is part of why each new node costs more. Beyond GAA, fabs are working on stacking an nMOS directly on top of a pMOS (CFET, complementary FET) to halve cell area again.

For a digital designer, all three look identical in Verilog and identical in a gate-level netlist. The differences show up as different delay, power, and area numbers in the library, and as different layout rules the physical design tools enforce.

---

## 13. Standard cells: how a fab's library looks

### 13.1 What a standard cell is

A **standard cell** is a small, pre-designed, pre-verified layout of one logic function (an inverter, a NAND2, a D flip-flop) with a fixed height and a width that is a multiple of a fixed grid. Power (VDD) runs along the top edge and ground (GND) along the bottom, so cells placed side by side in a row automatically share power rails.

```
   VDD rail ===========================================================
            |  INV  | NAND2 |     DFF      | AOI21 |  BUF  | NOR2  |
            |  x1   |  x2   |              |  x1   |  x4   |  x1   |
   GND rail ===========================================================
   VDD rail ===========================================================
            | NAND3 |  INV  |  INV  |     DFF      | XOR2  |       |
            |  x1   |  x1   |  x4   |              |  x1   |       |
   GND rail ===========================================================
```

Rows of cells, all the same height, with routing in metal layers above. Synthesis maps your Verilog onto instances of these cells; placement puts them in rows; routing connects them.

### 13.2 What is in a typical library

A library from a fab or a library vendor for one process node typically contains several hundred to a couple of thousand cells:

| Category           | Examples                                         | Notes                                   |
|--------------------|--------------------------------------------------|-----------------------------------------|
| Inverters, buffers | INV, BUF, in many sizes                          | The most used cells                     |
| Simple gates       | NAND2, NAND3, NAND4, NOR2, NOR3, AND2, OR2, XOR2 | Inverting forms are smaller and faster  |
| Complex gates      | AOI21, AOI22, OAI21, OAI211, MAJ3                | One-stage implementations               |
| Muxes              | MUX2, MUX4                                       | Often transmission-gate based           |
| Adders             | HA (half adder), FA (full adder)                 | Compact, used by synthesis for arithmetic |
| Sequential         | DFF, DFF with reset, with set, with enable, scan flip-flops, latches | The scan versions support test |
| Clock cells        | Clock buffers, clock inverters, integrated clock gates (ICG) | Balanced rise/fall               |
| Special            | Tie-high, tie-low, fillers, decap cells, antenna diodes, level shifters | Physical necessities |

### 13.3 Drive strengths

Each logical cell comes in several **drive strengths**, written as a suffix: `NAND2_X1`, `NAND2_X2`, `NAND2_X4` (or `_1`, `_2`, `_4`, or `D1`, `D2` depending on the vendor). X2 has transistors twice as wide as X1: it drives a load twice as fast, but presents twice the input capacitance to its driver and takes more area. Synthesis picks the smallest cell that meets timing.

### 13.4 Threshold flavours

The same cell may exist as `NAND2_X1_HVT`, `NAND2_X1_SVT`, `NAND2_X1_LVT` for high, standard, and low threshold voltage (sometimes also ULVT, ultra-low). LVT is fastest and leakiest. A typical design uses mostly HVT or SVT and sprinkles LVT on the paths that need it.

### 13.5 The files that describe a library

You will meet these file types when you use synthesis and place-and-route tools:

- **Liberty (.lib)**: a text file giving, for every cell, its function, area, leakage power, and lookup tables of delay and output slew as a function of input slew and output load, for each timing arc. This is the file synthesis and static timing analysis tools read. It is often several hundred megabytes for a full library.
- **LEF (Library Exchange Format)**: the physical abstract of each cell: size, pin locations, and which metal areas are blocked. Place-and-route uses this. It does not contain the transistors.
- **GDSII** or **OASIS**: the full layout, every polygon on every layer. Used only at the final step (and kept confidential by the fab).
- **Verilog models**: a behavioural Verilog description of each cell for gate-level simulation.
- **SPICE models and netlists**: the transistor-level description, for analog simulation and for characterising the library.

### 13.6 Where standard cells come from

The fab (for example TSMC, Samsung, Intel Foundry, GlobalFoundries, SkyWater) provides a **PDK** (process design kit) with the transistor models and layout rules. Cell libraries are designed on top of the PDK, either by the fab, by a vendor such as Arm or Synopsys, or by an in-house team at a large chip company. Open-source examples you can actually download and use are the SkyWater 130 nm PDK with its `sky130_fd_sc_hd` library and the GlobalFoundries 180 nm PDK. Later lessons in this curriculum use one of these.

---

## 14. A Verilog view: what you write, what the tools produce

You will never write transistors in Verilog for a digital design. You write behaviour:

```verilog
// nand2.v : behavioural 2-input NAND
module nand2 (
    input  wire a,
    input  wire b,
    output wire y
);
    assign y = ~(a & b);
endmodule
```

Synthesis maps this to the library's NAND2 cell. The gate-level netlist it produces looks like:

```verilog
// what synthesis emits (illustrative cell name)
module nand2 (a, b, y);
    input a, b;
    output y;
    NAND2_X1 u0 (.A1(a), .A2(b), .ZN(y));
endmodule
```

And inside the library, `NAND2_X1` is the four-transistor layout from section 5.

If you want to see the switch model itself in simulation, Verilog does have transistor-level primitives. This is for understanding only, never for real design:

```verilog
// cmos_inv_switch.v : an inverter from switch primitives, simulation only
module cmos_inv_switch (
    input  wire in,
    output wire out
);
    supply1 vdd;
    supply0 gnd;
    pmos p1 (out, vdd, in);   // (drain, source, gate): conducts when gate = 0
    nmos n1 (out, gnd, in);   // conducts when gate = 1
endmodule

module tb_cmos_inv_switch;
    reg  in;
    wire out;
    cmos_inv_switch dut (.in(in), .out(out));
    initial begin
        in = 0; #1 $display("in=%b out=%b", in, out);
        in = 1; #1 $display("in=%b out=%b", in, out);
        $finish;
    end
endmodule
```

Run with `iverilog -g2012 -o inv cmos_inv_switch.v && vvp inv`. Expected output:

```
in=0 out=1
in=1 out=0
```

Icarus models the switches ideally (no weak levels), so this shows the logic, not the strength issue from section 3.6.

---

## 15. Pitfalls

1. **Thinking a transistor is a perfect switch.** It has resistance when on, leakage when off, and passes one logic level weakly. Every timing and power number the tools report comes from these imperfections.

2. **Building a pull-up from nMOS or a pull-down from pMOS.** You get a degraded level (VDD - Vt or |Vt|) and a gate that leaks and switches slowly. Always pMOS up, nMOS down.

3. **Forgetting that a single CMOS stage always inverts.** There is no one-stage AND or OR. If you count transistors for AND2 as 4, you are wrong; it is 6.

4. **Ignoring fanout.** A signal driving 50 gates is slow. Either buffer it (tools do this) or restructure the logic.

5. **Assuming static power is negligible.** At 28 nm and below, leakage can be a third of total power. Idle blocks still burn power unless power-gated.

6. **Treating the node name as a dimension.** "5 nm" contains nothing that is 5 nm. Compare density, pitch, and measured performance.

7. **Too many transistors in series.** A 6-input NAND in one stage is very slow. Libraries stop at 3 or 4 inputs per stage for this reason; synthesis builds wider functions from trees of smaller gates.

8. **Chaining transmission gates without restoration.** After 2 or 3 pass elements the signal must go through a real gate to be cleaned up.

9. **Forgetting temperature.** Delay increases and leakage doubles every 10 degrees. Chips are signed off at multiple "corners" of process, voltage, and temperature for exactly this reason.

10. **Assuming all instances of a cell are identical.** Manufacturing variation means two "identical" transistors on the same chip differ. Timing tools add margins for this; do not eat those margins with sloppy design.

---

## 16. Exercises

Answers in section 17.

### Easy

**E1.** For an nMOS transistor with gate at VDD, which logic level does it pass strongly, and what voltage does the other level get stuck at? Repeat for pMOS with gate at GND.

**E2.** Draw (in ASCII, like the diagrams above) the transistor-level schematic of a 3-input NAND gate and count the transistors.

**E3.** A 2-input NOR gate: for input a=1, b=0, list which of the four transistors are on and state the output.

**E4.** Why can a single CMOS stage not implement a non-inverting AND function?

**E5.** A node with capacitance 4 fF toggles every cycle at 1 GHz with VDD = 1.0 V. What is its dynamic power?

### Medium

**M1.** Derive the transistor-level schematic for out = NOT(a AND (b OR c)). Name the cell (AOI or OAI, with numbers) and count transistors. Draw both networks.

**M2.** A block dissipates 2.0 W dynamic power at VDD = 1.0 V and 1.5 GHz. Management wants to cut it to 1.0 W. (a) What VDD achieves this at the same frequency? (b) What frequency achieves this at the same VDD? (c) If lowering VDD by 10 percent forces frequency down by 15 percent, what does the combination of both achieve?

**M3.** An inverter has intrinsic delay 8 ps and adds 4 ps per unit of load. It must drive a load of 64 units. Compare (a) driving it directly, (b) a 2-stage chain where the second inverter is 8 times larger (its input is 8 units of load, its per-unit delay is 4/8 = 0.5 ps), (c) a 3-stage chain with sizes 1, 4, 16 (per-unit delays 4, 1, 0.25 ps; input loads 1, 4, 16). Which is fastest?

**M4.** Explain, using the strong/weak argument, why a 2:1 mux built from two nMOS pass transistors (select and its inverse on the gates) is a bad idea, and what you would add to fix it.

**M5.** A library offers NAND2 in HVT, SVT, and LVT. The synthesis tool reports the design meets timing with all SVT cells but has 20 percent leakage headroom to spare. What would you tell the tool to do, and why?

### Hard

**H1.** Show that for any pull-down network built from series and parallel nMOS implementing a function F (conducts when F = 1), the dual pull-up network built from pMOS conducts exactly when F = 0. Use De Morgan's laws and induction on the structure of the network (base case: a single transistor; inductive step: series and parallel composition).

**H2.** A NAND2 and a NOR2 are both built with minimum-size nMOS (resistance R when on) and pMOS sized for equal rise and fall in an inverter (which requires pMOS width of about 2 units, giving resistance R for a 2-unit-wide pMOS). Assume series resistances add and parallel resistances halve. For each gate, compute the worst-case pull-up resistance and worst-case pull-down resistance, and then say how the NOR's pMOS would need to be resized to match the NAND's worst-case delays. State the resulting total transistor width for each gate.

**H3.** Leakage doubles every 10 degrees Celsius. A chip leaks 0.5 W at 25 degrees. Its package can dissipate heat such that junction temperature = 25 + 20 x (total power in watts) degrees. Dynamic power is a constant 2.0 W. Find the steady-state temperature and total power by iteration (start at 25 degrees, compute power, compute temperature, repeat until stable). Then explain what "thermal runaway" means and whether it happens here.

**H4.** Explain why moving from planar to FinFET made transistor width quantised, and describe one concrete consequence for a standard cell library designer.

---

## 17. Answers

<details>
<summary>Click to expand answers</summary>

### Easy

**E1.** nMOS with gate at VDD passes a strong 0 (output reaches 0 V) and a weak 1 (output stuck at VDD - Vt, because when the source rises to that level the gate-to-source voltage drops to Vt and the channel disappears). pMOS with gate at GND passes a strong 1 (output reaches VDD) and a weak 0 (output stuck at |Vt| above ground).

**E2.**
```
                VDD
                 |
       +---------+---------+
       |         |         |
  a -o| P1  b -o| P2  c -o| P3     three pMOS in parallel
       |         |         |
       +---------+---------+
                 |
                 +---------- out
                 |
            a ---| N1
                 |
            b ---| N2               three nMOS in series
                 |
            c ---| N3
                 |
                GND
```
Six transistors.

**E3.** NOR2 with a=1, b=0: P1 (gate a=1) OFF, P2 (gate b=0) ON, N1 (gate a=1) ON, N2 (gate b=0) OFF. Pull-up needs both P1 and P2 (series), so no pull-up path. Pull-down has N1 on, which alone is enough (parallel). Output = 0. Correct for NOR(1,0).

**E4.** The pull-up network is made of pMOS, which conduct when their gate is 0. So the output is pulled to 1 only in response to inputs being 0. Any single stage therefore computes NOT(some function of the inputs using AND/OR of the uncomplemented inputs). A non-inverting AND would require pulling up when inputs are 1, which needs nMOS pulling up (weak 1) or a second inverting stage.

**E5.** P = alpha x C x V^2 x f = 1 x 4 x 10^-15 x 1.0^2 x 10^9 = 4 x 10^-6 W = 4 microwatts. (Multiply by a billion such nodes and you get 4 W; the small number per node is misleading.)

### Medium

**M1.** out = NOT(a AND (b OR c)). This is an OAI-type function written as AND of (OR): out = NOT((b OR c) AND a), so it is **OAI21** (one 2-input OR term, one 1-input term).
Pull-down (conducts when a AND (b OR c)): nMOS a in series with (nMOS b parallel nMOS c).
Pull-up (dual): pMOS a in parallel with (pMOS b series pMOS c).
```
                 VDD
                  |
       +----------+----------+
       |                     |
  a -o| Pa              b -o| Pb
       |                     |
       |                c -o| Pc
       |                     |
       +----------+----------+
                  |
                  +----------- out
                  |
             a ---| Na
                  |
       +----------+----------+
       |                     |
  b ---| Nb             c ---| Nc
       |                     |
       +----------+----------+
                  |
                 GND
```
Six transistors.

**M2.** (a) Power scales with V^2. Need V^2 = 0.5 x 1.0^2, so V = sqrt(0.5) = **0.707 V**. (b) Power scales linearly with f: **0.75 GHz**. (c) VDD 0.9 V gives (0.9)^2 = 0.81 of power; frequency 0.85 x 1.5 = 1.275 GHz gives 0.85 of power. Combined: 0.81 x 0.85 = 0.6885. Power = 2.0 x 0.6885 = **1.38 W**, not enough on its own; you would need a second step of scaling or other techniques.

**M3.** (a) Direct: 8 + 4 x 64 = **264 ps**. (b) Stage 1 (size 1) drives stage 2's input of 8 units: 8 + 4 x 8 = 40 ps. Stage 2 (size 8) drives 64 units at 0.5 ps per unit: 8 + 0.5 x 64 = 40 ps. Total **80 ps**. (c) Stage 1 drives 4 units: 8 + 4 x 4 = 24 ps. Stage 2 (size 4) drives 16 units at 1 ps: 8 + 16 = 24 ps. Stage 3 (size 16) drives 64 units at 0.25 ps: 8 + 16 = 24 ps. Total **72 ps**. The 3-stage chain with a ratio of 4 per stage is fastest, and notice each stage has equal delay, which is the theoretical optimum condition.

**M4.** With two nMOS pass transistors, whichever input is selected passes through an nMOS. If that input is 1, the output only reaches VDD - Vt. The following gate sees a marginal 1: its pMOS is partly on, so it leaks static current and switches slowly, and with noise it might even read the value as 0. Fix: replace each nMOS with a full transmission gate (nMOS plus pMOS with complementary gate signals), or follow the mux with a restoring inverter and accept that the mux output is internal only. Real MUX2 cells do the former.

**M5.** Tell the tool to swap as many cells as possible to HVT while still meeting timing (a "leakage recovery" or "Vt swap" step). HVT cells leak far less. Since there is 20 percent leakage headroom and timing is met, some non-critical paths can be slowed down with HVT cells without violating timing, reducing leakage further and giving margin. Keep SVT (or LVT) only on critical paths.

### Hard

**H1.** Claim: if an nMOS network N conducts exactly when F = 1, then its dual pMOS network P conducts exactly when F = 0.
Base case: N is a single nMOS with gate x. It conducts when x = 1, so F = x. The dual is a single pMOS with gate x, which conducts when x = 0, that is when F = 0. True.
Series step: N = N1 in series with N2, conducting when F1 AND F2. The dual of series is parallel: P = P1 parallel P2. By the inductive hypothesis, P1 conducts when NOT F1 and P2 when NOT F2. Parallel conducts when NOT F1 OR NOT F2 = NOT(F1 AND F2) by De Morgan = NOT F. True.
Parallel step: N = N1 parallel N2, conducting when F1 OR F2. Dual is P1 series P2, conducting when NOT F1 AND NOT F2 = NOT(F1 OR F2) = NOT F by De Morgan. True.
By induction, every series-parallel network's dual conducts exactly when the original does not. This guarantees the CMOS output is always driven to exactly one rail.

**H2.** Units: nMOS width 1, resistance R. pMOS width 2, resistance R (compensating for slower holes).
NAND2: pull-down is two nMOS in series: worst case 2R. Pull-up is two pMOS in parallel: worst case is when only one is on, R. Total width: 2 x 1 + 2 x 2 = 6.
NOR2: pull-up is two pMOS in series: worst case 2R. Pull-down is two nMOS in parallel: worst case (one on) R.
To match the NAND's worst-case pull-up of R, the NOR's series pMOS pair must total R, so each pMOS must be R/2, meaning width 4 each. To match the NAND's worst pull-down of 2R, the NOR's nMOS could be halved to width 0.5 but minimum size is 1, so they stay at 1 (and the NOR pulls down faster than needed). Total NOR width: 2 x 1 + 2 x 4 = 10, versus 6 for NAND. The NOR is 67 percent bigger for equal worst-case delay, and its input capacitance (gate width) is higher too, loading the previous stage more. This is the quantitative reason NAND is preferred.

**H3.** Iteration:
- Start T = 25. Leak = 0.5 W. Total = 2.5 W. T = 25 + 20 x 2.5 = 75.
- T = 75: leak = 0.5 x 2^((75-25)/10) = 0.5 x 2^5 = 16 W. Total = 18 W. T = 25 + 360 = 385.
The temperature has jumped far beyond anything silicon survives, and further iteration only increases it. There is no stable solution: this is **thermal runaway**, a positive feedback loop where heat raises leakage, which raises heat. Yes, it happens here; the package (20 degrees per watt) is far too weak for this chip. A realistic package might be 2 degrees per watt: T = 25 + 2 x 2.5 = 30, leak = 0.5 x 2^0.5 = 0.71, total 2.71, T = 30.4, leak = 0.73, total 2.73, T = 30.5, converged at about 30.5 degrees and 2.73 W. The lesson: leakage and thermal design are coupled and must be solved together.

**H4.** In a planar transistor, width is a continuous layout dimension: draw the gate 10 percent wider and you get 10 percent more current. In a FinFET, the channel is a fin of fixed height and thickness set by the process. The only way to get more current is to add another fin in parallel. So width becomes an integer number of fins: 1, 2, 3. A cell designer can no longer size a pMOS to exactly 1.7 times an nMOS for balanced rise and fall; they must choose 2 fins versus 1 fin (a ratio of 2) or 3 versus 2 (a ratio of 1.5), accepting some imbalance or changing the cell's internal structure. It also means drive strengths in the library (X1, X2, X3) map directly to fin counts, and "X1.5" does not exist. Cell heights are chosen as a number of fin pitches, and a "6-track" or "7.5-track" cell height limits how many fins each transistor can have, which directly constrains maximum drive per cell.

</details>

---

## 18. Where this shows up in a real chip

Every gate-level report you will ever read is a transistor report in disguise. When a static timing analysis tool says a path has 340 ps of delay through 12 cells, it looked up each cell's delay in a Liberty table indexed by the input slew and output capacitance, numbers that were produced by SPICE-simulating the transistor layout from section 5 under the RC model of section 10. When a power tool says a design burns 1.8 W dynamic and 0.4 W leakage, it summed alpha x C x V^2 x f over every net and the leakage of every cell at the specified Vt flavour and temperature.

Design decisions made by RTL engineers flow straight down into this level. A team that chooses one-hot encoding for a state machine (see `06-finite-state-machines.md`) is trading more flip-flops for less logic depth, which is a trade of leakage against delay. A team that adds clock gating to an idle block is reducing alpha in the dynamic power equation. A team that lets synthesis use LVT cells everywhere gets a fast chip that drains a phone battery overnight, and the fix is a Vt-swap step that puts HVT cells back on non-critical paths. Physical designers spend their days on exactly the fanout, buffering, and wire-delay problems of section 10, inserting the buffer trees and repeaters that make a 20 mm chip work at 3 GHz. And when the company chooses which fab and node to build on, the questions in sections 11 to 13 (density, leakage, cost, library maturity) are the ones that decide it. The transistor is the atom of this whole industry, and now you know how it works.
