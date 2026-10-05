# Static timing analysis

**What you will learn**
- The timing model of a flop-to-flop path and where every nanosecond goes.
- The setup and hold equations, derived from first principles, and what launch and capture edges mean.
- How clock skew, jitter, and uncertainty enter the equations, and why skew helps setup but hurts hold (or the reverse).
- Slack, worst negative slack (WNS), total negative slack (TNS), and the four kinds of timing path.
- Why timing is checked at several process, voltage, and temperature corners, and why setup is checked at the slow corner and hold at the fast one.
- How to read an OpenSTA report line by line.
- How to fix setup violations (pipelining, restructuring, upsizing, retiming) and hold violations (buffering).
- Why hold violations kill a chip and setup violations do not.

**Prerequisites**
- You have read `02-synthesis.md` and know what a `.lib` timing arc is.
- You know what a D flip-flop does: on the clock edge it copies D to Q.
- Comfortable with adding and subtracting numbers with units of nanoseconds. That is all the mathematics needed.

---

## 1. Why timing analysis exists

A flip-flop is a promise: "on the clock edge, I will copy D to Q". The promise has fine print. D must be stable for a short time **before** the edge (the **setup time**) and a short time **after** the edge (the **hold time**). If D changes inside that window, the flop may capture the wrong value, or worse, go **metastable**: its output hovers between 0 and 1 for an unpredictable time before settling to a random value.

So the entire question of "does this chip work at 100 MHz?" reduces to: for every flop, does D always change outside the forbidden window around every clock edge?

You could try to answer this by simulation, but a simulation only checks the input patterns you happened to try. **Static timing analysis (STA)** answers it for all inputs at once by not simulating at all. It treats every gate as a delay, adds up delays along every path from every flop to every other flop, and compares the totals to the clock period. It is called "static" because no signal values are ever computed; only arrival times.

STA is fast (minutes for millions of paths), exhaustive (every path), and pessimistic (it assumes the worst-case delay for every element at the same time). Those three properties are why every chip is signed off with STA rather than simulation.

---

## 2. The flop-to-flop path

```
                 launch flop                       capture flop
                +---------+                        +---------+
     ---------->|D       Q|---->[ logic ]--------->|D       Q|---->
                |         |    (combinational)      |         |
        clk --->|>        |               clk ---->|>        |
                +---------+                        +---------+
                     ^                                   ^
                     |                                   |
                clock arrives                       clock arrives
                at time T_launch                    at time T_capture
```

Every reg-to-reg path has the same anatomy:

1. The clock reaches the **launch flop**'s clock pin at some time. Call the latency from the clock source to this pin **L1** (launch clock latency).
2. After the edge, the launch flop's Q changes. The delay from clock edge to Q is **T_cq** (clock-to-Q), from the `.lib`.
3. The signal propagates through the combinational logic and wires. Total delay **T_logic**.
4. It arrives at the capture flop's D pin. This is the **arrival time**.
5. The clock reaches the **capture flop**'s clock pin with latency **L2** (capture clock latency).
6. The capture flop needs D stable **T_setup** before its edge and **T_hold** after.

**Clock skew** is defined as `skew = L2 - L1`: how much later the clock reaches the capture flop than the launch flop. Positive skew means the capture clock is late.

---

## 3. Deriving the setup equation

Setup is about the **next** clock edge. The launch flop releases data on edge N. The capture flop must catch it on edge N+1. So:

- Launch edge occurs at the launch flop's clock pin at time `0 + L1` (define the source clock edge as time 0).
- Data arrives at capture D at `L1 + T_cq + T_logic`.
- Capture edge occurs at the capture flop's clock pin at `T_clk + L2`, where T_clk is the period.
- Data must arrive at least T_setup before that edge: **required time** is `T_clk + L2 - T_setup`.

The constraint:

```
    L1 + T_cq + T_logic  <=  T_clk + L2 - T_setup
```

Rearranging to solve for how much logic we can afford:

```
    T_logic  <=  T_clk + (L2 - L1) - T_cq - T_setup
    T_logic  <=  T_clk + skew - T_cq - T_setup
```

This is **the setup equation**. Read it out loud: the logic delay must fit inside the period, plus any extra time the capture clock gives us by arriving late (positive skew), minus the flop's own overheads.

**Setup slack** is the margin:

```
    setup_slack = required_time - arrival_time
                = (T_clk + L2 - T_setup) - (L1 + T_cq + T_logic)
```

Positive slack means the path meets timing with room to spare. Negative slack is a **violation**.

### 3.1 Worked example

- T_clk = 10 ns
- L1 = 1.2 ns, L2 = 1.4 ns (so skew = +0.2 ns)
- T_cq = 0.35 ns
- T_logic = 7.9 ns
- T_setup = 0.12 ns

Arrival time = L1 + T_cq + T_logic = 1.2 + 0.35 + 7.9 = 9.45 ns.
Required time = T_clk + L2 - T_setup = 10 + 1.4 - 0.12 = 11.28 ns.
Slack = 11.28 - 9.45 = +1.83 ns. Met.

Now increase T_logic to 10.0 ns:

Arrival = 1.2 + 0.35 + 10.0 = 11.55 ns. Required = 11.28. Slack = -0.27 ns. **Violation.** The signal arrives 0.27 ns after the capture flop needed it.

### 3.2 Adding uncertainty

The clock is not perfect. **Jitter** is the cycle-to-cycle wobble of the clock source: one period is 10.02 ns, the next 9.97 ns. If the capture edge comes early by the jitter amount, the path has less time. STA models this (and any other unmodelled clock error) as **clock uncertainty**, subtracted from the required time for setup:

```
    required_setup = T_clk + L2 - T_setup - T_uncertainty
```

With `set_clock_uncertainty 0.25`, the example's required time becomes 11.03 ns, and the first case's slack drops to 1.58 ns.

Before CTS, the clock tree does not exist, so L1 = L2 = 0 and skew is unknown. Designers set a larger uncertainty (say 0.5 ns) pre-CTS to reserve room for the skew that CTS will introduce, and then reduce it to the jitter-only value post-CTS when real skew is available.

---

## 4. Deriving the hold equation

Hold is about the **same** clock edge. When edge N launches new data, the capture flop is at that very moment capturing the *previous* data on its own edge N. If the new data races through fast logic and reaches the capture flop's D before the capture flop has finished capturing (within T_hold after its edge), the old value is corrupted.

- Launch edge at launch pin: `L1`.
- New data arrives at capture D: `L1 + T_cq_min + T_logic_min` (use the **fastest** delays, since a fast path is the danger).
- Capture edge at capture pin: `L2` (same source edge, time 0).
- D must not change until `L2 + T_hold`.

The constraint:

```
    L1 + T_cq_min + T_logic_min  >=  L2 + T_hold
    T_logic_min  >=  T_hold + (L2 - L1) - T_cq_min
    T_logic_min  >=  T_hold + skew - T_cq_min
```

This is **the hold equation**. Note the direction: logic must be at least this slow. Note also that **T_clk does not appear**. Hold has nothing to do with clock frequency.

**Hold slack**:

```
    hold_slack = arrival_time - required_time
               = (L1 + T_cq_min + T_logic_min) - (L2 + T_hold + T_uncertainty_hold)
```

Positive means the data changed late enough. Negative is a violation.

### 4.1 Worked example

- L1 = 1.2 ns, L2 = 1.4 ns (skew +0.2 ns)
- T_cq_min = 0.25 ns
- T_logic_min = 0.10 ns (a single small gate, or a direct wire)
- T_hold = 0.05 ns

Arrival = 1.2 + 0.25 + 0.10 = 1.55 ns. Required = 1.4 + 0.05 = 1.45 ns. Slack = +0.10 ns. Met, but barely.

Now increase skew: L2 = 1.6 ns. Required = 1.65. Slack = 1.55 - 1.65 = -0.10 ns. **Hold violation.** The capture flop's clock is so late that the new data from the launch flop arrives before the capture flop has finished with the old data.

---

## 5. Skew: the double-edged sword

Put the two equations side by side:

```
    Setup:  T_logic_max  <=  T_clk + skew - T_cq_max - T_setup
    Hold:   T_logic_min  >=  T_hold + skew - T_cq_min
```

Positive skew (capture clock late):
- Setup gets easier (more time on the right side).
- Hold gets harder (need more minimum delay).

Negative skew (capture clock early):
- Setup gets harder.
- Hold gets easier.

```
   Source edge   Launch pin   Capture pin
   at 0          at L1        at L2

   |             |            |
   0            1.2          1.4       positive skew 0.2
                 <--- setup gains 0.2 ---->
                 <--- hold needs 0.2 more ->

   |             |      |
   0            1.4    1.2             negative skew -0.2
                 setup loses 0.2, hold gains 0.2
```

CTS tries to make skew close to zero everywhere, which is the safe middle. Advanced flows deliberately add positive skew on paths that fail setup (**useful skew**), stealing time from the hold margin, which is almost always plentiful.

---

## 6. Slack, WNS, TNS, and the four path types

### 6.1 Slack

Every path has a setup slack and a hold slack. The **critical path** is the path with the smallest setup slack. If it is negative, that path sets the highest frequency the design can actually run at:

```
    f_max = 1 / (T_clk - WNS)      (for negative WNS)
```

Example: T_clk = 10 ns, WNS = -0.5 ns. The critical path needs 10.5 ns, so f_max = 1 / 10.5 ns = 95.2 MHz instead of 100.

### 6.2 WNS and TNS

- **WNS** (worst negative slack): the single worst slack in the design. Zero if nothing fails.
- **TNS** (total negative slack): the sum of all negative slacks. Zero if nothing fails.

Two designs with the same WNS of -0.3 ns can be very different:

| WNS | TNS | Number of failing endpoints | Interpretation |
|---|---|---|---|
| -0.3 | -0.6 | 2 | Two bad paths. Fix them individually. |
| -0.3 | -300 | 1000 | The whole design is 3 percent too slow. Rethink the clock or the architecture. |

### 6.3 Path types

```
      +--------------------------------------------------------+
      |                        chip                            |
      |                                                        |
  in ---->[logic]---->|FF|---->[logic]---->|FF|---->[logic]------> out
      |    in2reg              reg2reg              reg2out     |
      |                                                        |
  in ---->[logic]----------------------------------------------> out
      |                        in2out                          |
      +--------------------------------------------------------+
```

| Type | From | To | Budget |
|---|---|---|---|
| reg2reg | flop clock pin | flop D pin | One clock period (minus overheads) |
| in2reg | input port | flop D pin | Period minus `set_input_delay` |
| reg2out | flop clock pin | output port | Period minus `set_output_delay` |
| in2out | input port | output port | Pure combinational; needs a virtual clock and both delays |

Reg2reg paths are the ones you control completely. In2reg and reg2out depend on your SDC input/output delays, which come from the board or the neighbouring block. In2out paths are usually forbidden in good designs (register all inputs and outputs) because they create timing dependencies between chips that nobody can analyse.

---

## 7. Corners: process, voltage, temperature

The `.lib` tables were measured (by SPICE simulation) under specific conditions. Real chips vary:

- **Process (P):** transistors come out slightly faster or slower depending on where on the wafer, and which wafer. Foundries characterise `ss` (slow NMOS, slow PMOS), `tt` (typical), `ff` (fast, fast), and sometimes `sf`, `fs`.
- **Voltage (V):** the supply can sag under load. A 1.8 V chip is characterised at 1.6, 1.8, 1.95 V.
- **Temperature (T):** hot transistors are slower (in most cases; some modern nodes show temperature inversion at low voltage). Characterised at -40, 25, 85, 100, or 125 C.

A **corner** is one combination. SKY130 ships:

| Corner | P | V | T | Use |
|---|---|---|---|---|
| `ss_100C_1v60` | slow | 1.60 | 100 C | Setup (slowest gates) |
| `tt_025C_1v80` | typ | 1.80 | 25 C | Reference, power |
| `ff_n40C_1v95` | fast | 1.95 | -40 C | Hold (fastest gates) |

### 7.1 Why setup at the slow corner

Setup fails when the logic is **too slow** for the period. The worst case is the slowest possible chip: slow process, low voltage, high temperature. If the design meets setup there, every faster chip also meets it (the required time does not change, only the arrival time gets earlier).

### 7.2 Why hold at the fast corner

Hold fails when the logic is **too fast**, so new data overtakes the old. The worst case is the fastest chip: fast process, high voltage, cold. A chip that meets hold there meets it at every slower corner.

Is that enough? Not quite. Hold is also checked at the slow corner, because clock skew is larger when everything is slow (a 1 ns clock tree becomes 1.5 ns, and its imbalance grows with it). Modern flows check hold at all corners.

### 7.3 Multi-corner multi-mode (MCMM)

**Mode** is a functional configuration: normal operation, scan test (where every flop is chained into a shift register with a different clock), low power sleep. Each mode has its own SDC. Each mode must be checked at each corner. A phone SoC might have 4 modes and 12 corners, so 48 timing runs, and the PnR tool must optimise for all at once. This is MCMM. For a Tiny Tapeout design there is one mode and three corners.

### 7.4 On-chip variation (OCV)

Even within one chip at one corner, two identical gates are not identical. One is 3 percent faster because of local transistor mismatch. STA handles this by **derating**: on a setup check, the launch path (data) is multiplied by 1.05 and the capture path (clock) by 0.95, so the data is pessimistically slow and the capture clock pessimistically early. On a hold check the reverse. Commands:

```tcl
set_timing_derate -early 0.95
set_timing_derate -late  1.05
```

More advanced forms (AOCV, POCV) reduce the pessimism by noting that variation averages out over long paths. For SKY130 designs, a flat 5 percent is typical.

---

## 8. An OpenSTA report, line by line

Here is a real-format OpenSTA report for a setup path in a small design after routing. Numbers are illustrative.

```
Startpoint: count[3]$_DFF_P__Q (rising edge-triggered flip-flop clocked by clk)
Endpoint: count[7]$_DFF_P__Q (rising edge-triggered flip-flop clocked by clk)
Path Group: clk
Path Type: max

Fanout     Cap    Slew   Delay    Time   Description
-----------------------------------------------------------------------------
                  0.00    0.00    0.00   clock clk (rise edge)
                          0.00    0.00   clock source latency
     1    0.02    0.03    0.00    0.00 ^ clk (in)
                                         clk (net)
                  0.03    0.00    0.00 ^ input1/A (sky130_fd_sc_hd__clkbuf_1)
     9    0.05    0.12    0.28    0.28 ^ input1/X (sky130_fd_sc_hd__clkbuf_1)
                                         clknet_0_clk (net)
                  0.12    0.01    0.29 ^ clkbuf_0_clk/A (sky130_fd_sc_hd__clkbuf_16)
    12    0.09    0.09    0.31    0.60 ^ clkbuf_0_clk/X (sky130_fd_sc_hd__clkbuf_16)
                                         clknet_1_0__leaf_clk (net)
                  0.09    0.00    0.60 ^ _87_/CLK (sky130_fd_sc_hd__dfxtp_1)
     3    0.01    0.06    0.42    1.02 ^ _87_/Q (sky130_fd_sc_hd__dfxtp_1)
                                         count[3] (net)
                  0.06    0.00    1.02 ^ _61_/A (sky130_fd_sc_hd__and3_1)
     1    0.00    0.05    0.21    1.23 ^ _61_/X (sky130_fd_sc_hd__and3_1)
                                         _15_ (net)
                  0.05    0.00    1.23 ^ _63_/B (sky130_fd_sc_hd__and4_1)
     2    0.01    0.06    0.24    1.47 ^ _63_/X (sky130_fd_sc_hd__and4_1)
                                         _17_ (net)
                  0.06    0.00    1.47 ^ _71_/A (sky130_fd_sc_hd__xor2_1)
     1    0.00    0.08    0.19    1.66 v _71_/X (sky130_fd_sc_hd__xor2_1)
                                         _25_ (net)
                  0.08    0.00    1.66 v _79_/A1 (sky130_fd_sc_hd__a21oi_1)
     1    0.00    0.07    0.15    1.81 ^ _79_/Y (sky130_fd_sc_hd__a21oi_1)
                                         _33_ (net)
                  0.07    0.00    1.81 ^ _91_/D (sky130_fd_sc_hd__dfxtp_1)
                                  1.81   data arrival time

                  0.00   10.00   10.00   clock clk (rise edge)
                          0.00   10.00   clock source latency
     1    0.02    0.03    0.00   10.00 ^ clk (in)
                                         clk (net)
                  0.03    0.00   10.00 ^ input1/A (sky130_fd_sc_hd__clkbuf_1)
     9    0.05    0.12    0.28   10.28 ^ input1/X (sky130_fd_sc_hd__clkbuf_1)
                  0.12    0.01   10.29 ^ clkbuf_0_clk/A (sky130_fd_sc_hd__clkbuf_16)
    12    0.09    0.09    0.31   10.60 ^ clkbuf_0_clk/X (sky130_fd_sc_hd__clkbuf_16)
                  0.09    0.00   10.60 ^ _91_/CLK (sky130_fd_sc_hd__dfxtp_1)
                                 -0.25   10.35   clock uncertainty
                                 -0.11   10.24   library setup time
                                         10.24   data required time
-----------------------------------------------------------------------------
                                         10.24   data required time
                                         -1.81   data arrival time
-----------------------------------------------------------------------------
                                          8.43   slack (MET)
```

### 8.1 Header

- **Startpoint / Endpoint**: the launch flop's Q and the capture flop's D. The instance names are Yosys-generated.
- **Path Group**: which clock this path belongs to. Paths are grouped by capture clock.
- **Path Type: max**: this is a setup check (maximum delay). Hold reports say `min`.

### 8.2 Columns

- **Fanout**: how many pins this net drives.
- **Cap**: total capacitance on the net in pF.
- **Slew**: transition time at this pin in ns. Large slews (over 1 ns on SKY130) hint at an overloaded driver.
- **Delay**: the incremental delay of this cell or wire.
- **Time**: cumulative arrival time.
- **^ / v**: rising or falling edge at this pin.

### 8.3 Launch clock section

Lines 1 to 8 trace the clock from the source to the launch flop's CLK pin. `clock source latency` is 0 because we have not specified an external latency. The clock passes through an input buffer (0.28 ns) and one clock tree buffer (0.31 ns), arriving at `_87_/CLK` at 0.60 ns. That is L1.

### 8.4 Data section

At 0.60 ns the launch flop sees its edge. Its Q rises 0.42 ns later (T_cq, at 1.02 ns). Then and3 (0.21), and4 (0.24), xor2 (0.19), a21oi (0.15), arriving at `_91_/D` at 1.81 ns. That is the **data arrival time**. T_logic = 0.79 ns.

### 8.5 Capture clock section

The next clock edge is at 10.00. It goes through the same buffers and reaches `_91_/CLK` at 10.60 ns (L2 = 0.60, so skew = 0 here because both flops share a buffer). Subtract 0.25 ns clock uncertainty: 10.35. Subtract 0.11 ns setup time: 10.24. That is the **data required time**.

### 8.6 Slack

10.24 - 1.81 = 8.43 ns. **MET**, by a wide margin. This design could run about 5 times faster.

### 8.7 A hold report

```
Startpoint: _87_ (rising edge-triggered flip-flop clocked by clk)
Endpoint: _91_ (rising edge-triggered flip-flop clocked by clk)
Path Group: clk
Path Type: min

  Delay    Time   Description
---------------------------------------------------------
   0.00    0.00   clock clk (rise edge)
   0.60    0.60 ^ _87_/CLK (sky130_fd_sc_hd__dfxtp_1)
   0.31    0.91 ^ _87_/Q (sky130_fd_sc_hd__dfxtp_1)
   0.12    1.03 ^ _61_/X (sky130_fd_sc_hd__and3_1)
   0.00    1.03 ^ _91_/D (sky130_fd_sc_hd__dfxtp_1)
           1.03   data arrival time

   0.00    0.00   clock clk (rise edge)
   0.60    0.60 ^ _91_/CLK (sky130_fd_sc_hd__dfxtp_1)
   0.00    0.60   clock uncertainty
  -0.03    0.57   library hold time
           0.57   data required time
---------------------------------------------------------
           0.57   data required time
          -1.03   data arrival time
---------------------------------------------------------
           0.46   slack (MET)
```

Same source edge for launch and capture (both at 0.00). Minimum delays are used (T_cq is 0.31 now, not 0.42, because the fast corner or the min table is used). Hold time is -0.03 ns (negative hold times are common: the flop's internal delay means D can change slightly before the edge). Slack = 1.03 - 0.57 = 0.46 ns. Met.

### 8.8 Useful OpenSTA commands

```tcl
report_checks -path_delay max              ;# worst setup path
report_checks -path_delay min              ;# worst hold path
report_checks -path_delay max -group_count 10   ;# 10 worst setup paths
report_checks -from [get_pins _87_/CLK] -to [get_pins _91_/D]
report_wns
report_tns
report_worst_slack -max
report_worst_slack -min
report_check_types -max_slew -max_capacitance -max_fanout
report_clock_skew
```

---

## 9. Fixing setup violations

Setup fails when T_logic is too long. Options, from cheapest to most invasive:

### 9.1 Upsizing cells

Replace `nand2_1` with `nand2_2` or `nand2_4`. Bigger transistors drive the load faster. Cost: more area, more input capacitance (which slows the previous stage a little), more power. The PnR tool does this automatically during **timing optimisation** (`repair_timing` in OpenROAD). Effective for the last 5 to 10 percent.

### 9.2 Buffering long wires

A long wire has RC delay that grows with the square of length. Splitting it with a buffer in the middle makes the delay roughly linear. Also automatic.

### 9.3 Logic restructuring

A chain `((a & b) & c) & d` is three levels deep. A tree `(a & b) & (c & d)` is two. Synthesis tools do this when timing-driven, but they cannot fix an inherently deep structure like a 32-bit ripple-carry adder. Choosing a carry-lookahead or Kogge-Stone adder is a design decision.

### 9.4 Retiming

Moving a flop from after the slow logic to the middle of it. Discussed in the synthesis chapter. Works only when there is slack on one side to steal.

### 9.5 Pipelining

The big one. If the logic takes 15 ns and the clock is 10 ns, no amount of upsizing will help. Add a flop in the middle: two stages of 7.5 ns each. The result appears one cycle later (**latency** goes up by one) but the clock can be twice as fast (**throughput** goes up).

```verilog
// Before: fails at 10 ns, logic is 15 ns
always_ff @(posedge clk) y <= stage2(stage1(x));

// After: two 7.5 ns stages, y is one cycle later
logic [W-1:0] mid;
always_ff @(posedge clk) begin
    mid <= stage1(x);
    y   <= stage2(mid);
end
```

Everything downstream that was expecting `y` in the same cycle must now be adjusted. This is why pipelining is an architecture decision, not a last-minute fix.

### 9.6 Relaxing the constraint

If the chip is allowed to run slower, increase the period. This is what makes setup violations "recoverable": a chip that fails setup at 100 MHz works at 90 MHz. It is embarrassing, not fatal.

### 9.7 Worked example

Critical path: 10.8 ns of logic, clock 10 ns, T_cq 0.4, T_setup 0.1, uncertainty 0.25, zero skew.

Slack = (10 + 0 - 0.1 - 0.25) - (0.4 + 10.8) = 9.65 - 11.2 = **-1.55 ns**.

Option A, upsize: gains maybe 10 percent on logic delay: 9.7 ns. Slack = 9.65 - 10.1 = -0.45. Still failing.
Option B, upsize plus useful skew of +0.4 ns: required becomes 10.05. Slack = 10.05 - 10.1 = -0.05. Almost.
Option C, pipeline into 5.4 + 5.4: slack per stage = 9.65 - 5.8 = +3.85. Met with a huge margin, could now run at 160 MHz.
Option D, slow the clock to 11.6 ns: slack = 11.25 - 11.2 = +0.05. Met at 86 MHz.

---

## 10. Fixing hold violations

Hold fails when T_logic_min is too short relative to skew. The fix is almost always the same: **insert delay**. Add one or two buffer cells (`sky130_fd_sc_hd__dlygate4sd3_1` is a dedicated delay cell of about 0.5 ns) on the fast path. OpenROAD's `repair_timing -hold` does this automatically after CTS.

Cost: a little area, a little power, and the delay also appears on the setup path, so you must not add so much that setup breaks. If a path fails hold by 0.3 ns and has 8 ns of setup slack, adding 0.5 ns is free. If it has 0.1 ns of setup slack, you have a problem: the only fix is to reduce the skew (rebalance the clock tree) or change the design.

### 10.1 Where hold violations come from

- **Clock skew.** Most hold violations are between flops that are physically far apart or on different clock tree branches, with a large L2 - L1.
- **Shift registers.** Flop A's Q goes directly to flop B's D with no logic. T_logic_min is basically one wire. Any positive skew causes a violation.
- **Scan chains.** Test mode connects every flop into a giant shift register, which is exactly the previous case ten thousand times.
- **Clock gating.** Gated clocks have extra delay on some branches, increasing skew.

---

## 11. Why hold violations are fatal and setup violations are not

Look at the two equations once more:

```
    Setup:  T_logic_max  <=  T_clk + skew - T_cq_max - T_setup
    Hold:   T_logic_min  >=  T_hold + skew - T_cq_min
```

T_clk appears only in the setup equation. If a chip fails setup, you lower the frequency until it passes. Every chip in the box still works, just slower. Marketing is unhappy; engineering is fine.

Hold does not depend on T_clk. If a chip fails hold, it fails hold at every frequency, forever. The flop captures the wrong data on every edge. There is no software fix, no slower clock, no workaround. The silicon is scrap.

Worse, hold violations are checked at the fast corner, which is where the chips that came out well are. So a hold bug preferentially kills your best silicon.

This is why every flow runs hold fixing after CTS and again after routing, and why signoff STA will not proceed with even a single picosecond of negative hold slack, while setup is sometimes signed off with small violations at a corner that the product will never actually see.

---

## 12. Clock domain crossing timing

When a signal goes from a flop on `clk_a` to a flop on `clk_b`, and the two clocks are asynchronous, no setup or hold relationship can be guaranteed; the edges are at random relative positions. STA would report every such path as failing, which is useless, so you tell it not to check them:

```tcl
set_clock_groups -asynchronous -group clk_a -group clk_b
```

That removes the checks. It does **not** make the crossing safe. Safety comes from the design: a two-flop synchroniser for single bits, a handshake or asynchronous FIFO for multi-bit data. The synchroniser gives metastability time to settle: the first flop may go metastable, but by the time the second flop samples one cycle later it has (with very high probability) resolved.

```
   clk_a domain          |         clk_b domain
                         |
   +----+                |   +----+      +----+
   |FF  |----------------+-->|FF  |----->|FF  |-----> safe_b
   +----+                |   +----+      +----+
     ^                   |     ^           ^
   clk_a                 |   clk_b       clk_b
                         |
                    metastable      resolved
                    possible here   by here
```

There is one timing check that does matter for a synchroniser: the path between the two synchroniser flops should have as much setup slack as possible, because that slack is the settling time. Some flows constrain it with `set_max_delay` to force the flops close together. STA can also report **MTBF** (mean time between failures) if given the flop's metastability parameters, but that is beyond SKY130 signoff practice.

If two clocks are derived from the same source (say `clk` and `clk/2`), they are **synchronous**, the edges have a fixed relationship, and STA checks the crossing normally. Do not declare those asynchronous.

---

## 13. Worked examples with numbers

### 13.1 Maximum frequency of a given path

A path has T_cq = 0.45, logic = 3.20, T_setup = 0.15, uncertainty 0.20, skew -0.10 (capture clock early). What is the minimum period?

T_clk >= T_cq + T_logic + T_setup + T_unc - skew = 0.45 + 3.20 + 0.15 + 0.20 - (-0.10) = 4.10 ns. So f_max = 244 MHz.

### 13.2 Hold check with negative skew

Same path, T_cq_min = 0.30, logic_min = 0.20, T_hold = 0.04, skew -0.10.

Hold slack = (T_cq_min + T_logic_min) - (T_hold + skew) = 0.50 - (0.04 - 0.10) = 0.50 + 0.06 = +0.56. Met. Negative skew helped hold.

### 13.3 How much skew can a shift register tolerate?

Flop A's Q goes straight to flop B's D. T_cq_min = 0.30, wire delay 0.02, T_hold = 0.05.

Hold slack = 0.32 - (0.05 + skew) >= 0, so skew <= 0.27 ns. If CTS achieves 0.10 ns skew everywhere, fine. If A and B are on opposite corners of a big chip and skew is 0.40 ns, the path fails hold by 0.13 ns and needs a delay cell.

### 13.4 Input path

`set_input_delay -max 3.0` on port `din`, which goes through 1.5 ns of logic to a flop with T_setup 0.1 and clock latency 0.6, uncertainty 0.25, period 10.

Arrival = 3.0 + 1.5 = 4.5 (input delay is measured from the source clock edge, so no L1). Required = 10 + 0.6 - 0.25 - 0.1 = 10.25. Slack = 5.75. Met.

### 13.5 Multicycle path

Path with 17 ns of logic, period 10, `set_multicycle_path -setup 2`. T_cq 0.4, setup 0.1, unc 0.25, zero skew.

Required = 2 x 10 - 0.25 - 0.1 = 19.65. Arrival = 0.4 + 17 = 17.4. Slack = 2.25. Met. Without the multicycle exception the slack would have been -7.75.

---

## 14. Pitfalls

1. **Ignoring hold until the end.** Pre-CTS hold reports are meaningless (ideal clock, zero skew). Post-CTS hold violations are real and must be fixed before routing, then rechecked after.
2. **Setting uncertainty too small pre-CTS.** The clock tree will introduce skew. If you did not reserve room for it, post-CTS timing will get worse and you will wonder why.
3. **Reading only WNS.** A design with WNS -0.1 and TNS -50 on 500 paths has a systematic problem (clock too fast, wrong library corner, missing pipeline stage). Look at the count of failing endpoints.
4. **Declaring synchronous clocks as asynchronous.** A divided clock and its parent have a fixed phase relationship. Marking them async hides real violations.
5. **False paths that are not false.** Every `set_false_path` is a promise that you know better than the tool. Review each one with a second person.
6. **Fixing setup with hold buffers still in place.** The hold buffers you added last iteration are still there when you re-run setup optimisation. Remove them and let the tool re-insert after re-CTS.
7. **Confusing slew and delay.** A large slew at a pin is not the delay of that pin; it is the transition time of the signal, which becomes the input to the next cell's delay lookup. Big slews compound down a path.
8. **Checking only one corner.** A design that passes at `tt` can fail setup at `ss` and hold at `ff`. Always check all three, minimum.
9. **Trusting post-synthesis timing.** Restated from the synthesis chapter because it bites everyone: no wires, no clock tree, no skew, no OCV.

---

## 15. Exercises

### Easy

**E1.** Compute the setup slack: period 8 ns, L1 = L2 = 0.5, T_cq = 0.4, logic 6.0, setup 0.1, uncertainty 0.2.

*Answer:* Arrival = 0.5 + 0.4 + 6.0 = 6.9. Required = 8 + 0.5 - 0.2 - 0.1 = 8.2. Slack = +1.3 ns.

**E2.** Compute the hold slack: L1 = 0.5, L2 = 0.7, T_cq_min = 0.3, logic_min = 0.05, hold 0.04, hold uncertainty 0.

*Answer:* Arrival = 0.5 + 0.3 + 0.05 = 0.85. Required = 0.7 + 0.04 = 0.74. Slack = +0.11 ns.

**E3.** State in one sentence each why setup is checked at the slow corner and hold at the fast corner.

*Answer:* Setup fails when logic is too slow, and the slow corner is where logic is slowest. Hold fails when logic is too fast, and the fast corner is where logic is fastest.

### Medium

**M1.** A design has WNS = -0.8 ns at a 10 ns clock. At what frequency will it work, and what does that assume?

*Answer:* Needs 10.8 ns per cycle, so 92.6 MHz. This assumes the failing path is a reg2reg path (not an IO path, whose budget depends on external timing) and that hold is clean (a hold failure would not be fixed by slowing down).

**M2.** In the OpenSTA report in section 8, identify: L1, L2, T_cq, T_logic, T_setup, uncertainty. Recompute the slack from those values.

*Answer:* L1 = 0.60, L2 = 0.60, T_cq = 0.42, T_logic = 0.21 + 0.24 + 0.19 + 0.15 = 0.79, T_setup = 0.11, uncertainty = 0.25. Arrival = 0.60 + 0.42 + 0.79 = 1.81. Required = 10 + 0.60 - 0.25 - 0.11 = 10.24. Slack = 8.43. Matches.

**M3.** A path has setup slack +0.15 and hold slack -0.30 after CTS. The tool wants to add a 0.5 ns delay cell. What happens? What are your options?

*Answer:* Adding 0.5 ns fixes hold (slack becomes +0.20) but breaks setup (slack becomes -0.35). Options: (a) add only 0.30 to 0.35 ns of delay, leaving hold barely met and setup barely met, which is fragile at other corners; (b) reduce the skew between these two flops by re-running CTS with a tighter skew target or by placing them closer; (c) upsize the setup path's cells to recover setup slack, then add the hold delay; (d) if the path is reg-to-reg with a lot of logic, pipeline it.

### Hard

**H1.** Derive the setup and hold equations for a path from a rising-edge flop to a **falling-edge** flop (negative-edge triggered capture) with a 50 percent duty cycle clock. What is the setup budget compared to a normal path?

*Answer:* The capture edge is the falling edge, which is at T_clk/2 after the launch rising edge. Setup: `T_logic <= T_clk/2 + skew - T_cq - T_setup`. Only half a period is available. Hold: the previous falling edge was at -T_clk/2, so the hold check is against the falling edge that occurs half a cycle *before* the launch, giving `T_logic_min >= T_hold + skew - T_cq_min - T_clk/2`, which is nearly always met since the right side is very negative. Half-cycle paths are used deliberately in some designs but halve the setup budget.

**H2.** Two flops are on opposite sides of a 3 mm chip. The clock tree gives L1 = 1.2 ns, L2 = 1.9 ns at the slow corner, and L1 = 0.8, L2 = 1.3 at the fast corner. The path between them has T_logic_max = 4.0 (slow), T_logic_min = 2.5 (fast). T_cq = 0.5 / 0.3, T_setup = 0.1, T_hold = 0.05, period 8, uncertainty 0.2 (setup), 0 (hold). Check setup at slow and hold at fast.

*Answer:* Setup at slow: skew = 0.7. Arrival = 1.2 + 0.5 + 4.0 = 5.7. Required = 8 + 1.9 - 0.2 - 0.1 = 9.6. Slack = +3.9. Met. Hold at fast: skew = 0.5. Arrival = 0.8 + 0.3 + 2.5 = 3.6. Required = 1.3 + 0.05 = 1.35. Slack = +2.25. Met. The large logic delay protects hold here; a direct connection (logic_min = 0.05) would have arrival 1.15 and slack -0.20, a violation caused purely by the 0.5 ns skew across the chip.

**H3.** Explain why a chip that passes signoff STA can still fail on the bench. List at least four reasons.

*Answer:* (1) The SDC was wrong: a false path or multicycle exception that was not actually false. (2) The board provides different input/output timing than the SDC assumed. (3) IR drop is worse than modelled, so the real voltage is below the corner's assumption and gates are slower than the `.lib`. (4) A CDC crossing without a synchroniser, which STA was told to ignore. (5) Crosstalk between adjacent wires adding delay not captured without signal-integrity-aware STA. (6) The silicon is outside the characterised process corners. (7) Temperature on the bench exceeds the corner. (8) A clock source with more jitter than the uncertainty assumed. Any four.

---

## 16. Where this shows up in a real chip

Timing closure is the single largest consumer of engineer-hours in physical design. A block that is 5 percent short of its frequency target can occupy a team for weeks: re-floorplan, re-synthesise with tighter constraints, add pipeline stages, negotiate with the architect to lower the target. At signoff, a company like Qualcomm or MediaTek runs PrimeTime across dozens of corners and modes, on a compute farm, over a weekend, and the results are reviewed path by path by the timing team before the tapeout lead will sign. The vocabulary in this chapter (WNS, TNS, skew, OCV, corner, useful skew, hold buffer) is the daily language of that team, and the OpenSTA report format you learned to read is deliberately similar to PrimeTime's so that the skill carries over directly. If you interview for a PD or STA role, expect to be asked to derive the setup and hold equations on a whiteboard and to explain why hold is checked at the fast corner; both are in this chapter.

Next: `04-floorplan-place-route.md`, where the netlist gets a shape.
