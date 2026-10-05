# Project 10: Verification in Python with cocotb

**What you will learn**
- How to drive and check a Verilog design from Python using cocotb, instead
  of writing testbenches in Verilog.
- How to structure a testbench the way industry does: driver, monitor,
  reference model, scoreboard, and coverage.
- How to write randomised tests that are reproducible from a seed.
- How to build a regression that runs every test for every lesson with one
  command, locally and in continuous integration (CI) on GitHub Actions.

**Prerequisites**
- Projects 06 (UART), 07 (FIFO) and 08 or 09 (a CPU) with working Verilog
  testbenches.
- ../04-verification/01-why-verification.md and
  ../04-verification/02-cocotb.md (read both first; this document assumes the
  concepts and only covers the project).
- ../04-verification/05-debugging-and-waveforms.md.
- Comfortable Python: functions, classes, `async`/`await` at a basic level.
- Tools: Python 3.10 or newer, iverilog, verilator 5.x, see
  ../06-tools/01-toolchain-setup-macos.md.

Lesson directory: ../../lessons/10-cocotb-verification/

---

## 1. Goal

Replace the hand-written Verilog testbenches of lessons 06, 07 and 08/09 with
cocotb testbenches that are:

1. **Self-checking.** No human reads waveforms to decide pass or fail. Every
   test ends in `assert`.
2. **Randomised and seeded.** Each run uses random data and random timing, but
   any failure can be reproduced exactly by re-running with the printed seed.
3. **Measured.** A functional coverage report says which interesting cases
   were actually exercised.
4. **Automated.** `make regress` at the repository root runs everything and
   prints a table. A GitHub Actions workflow runs the same thing on every push.

The deliverable is the `lessons/10-cocotb-verification/` directory plus a
`.github/workflows/ci.yml` file at the repository root.

## 2. Background

A Verilog testbench like `gates_tb.v` from lesson 01 is fine for four input
combinations. It does not scale. Generating random packets, keeping a queue of
expected values, comparing them in order, counting which cases were hit: all
of this is painful in Verilog and pleasant in Python. Industry answers this
with SystemVerilog and the Universal Verification Methodology (UVM), which
you will meet in ../04-verification/03-systemverilog-verification.md and
../04-verification/04-uvm-and-formal.md. cocotb gives you the same
architecture using Python and free simulators, so you learn the methodology
now and the UVM syntax later.

cocotb works by loading a Python module into the simulator. The simulator
runs your Verilog; your Python coroutines wait on simulator events (a clock
edge, a signal change, a delay) and read or write signals. A `Makefile`
provided by cocotb builds the simulation for the chosen simulator.

The standard testbench shape, which you will build three times:

```
        +-----------+    stimulus     +-------------+
        | Sequence  |---------------->|   Driver    |---> DUT input pins
        | (random,  |                 +-------------+
        |  seeded)  |                       |
        +-----------+                       | (also sends what it drove)
                                            v
                                     +-------------+
                                     |  Reference  |
                                     |   model     |---> expected queue
                                     +-------------+           |
                                                               v
   DUT output pins --->+-----------+  observed  +--------------+
                       |  Monitor  |----------->|  Scoreboard  |--> pass/fail
                       +-----------+            +--------------+
                             |
                             +-----> Coverage collector --> report
```

## 3. Specification

### 3.1 Directory layout

```
lessons/10-cocotb-verification/
  Makefile                 top-level: runs all sub-regressions
  regress.py               runs every test, prints a table, exit code 0/1
  requirements.txt         cocotb, cocotb-test, pytest, pyyaml
  common/
    __init__.py
    coverage.py            tiny functional coverage helper
    scoreboard.py          in-order scoreboard
  uart/
    Makefile               cocotb Makefile, points at ../../06-uart/rtl
    test_uart.py
    uart_model.py          Python bit-level UART reference
  fifo/
    Makefile
    test_fifo.py
  cpu/
    Makefile
    test_cpu.py
    programs/*.hex
    expected/*.txt
```

### 3.2 Environment

```bash
cd lessons/10-cocotb-verification
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

`requirements.txt`:

```
cocotb>=1.9,<2.0
cocotb-test>=0.2.5
pytest>=8
pyyaml
```

Check it works:

```bash
python -c "import cocotb; print(cocotb.__version__)"
cocotb-config --makefiles
```

The second command prints the directory containing `Makefile.sim`, which your
Makefiles include.

### 3.3 The cocotb Makefile

Every sub-directory has the same shape. This is the UART one.

```makefile
# uart/Makefile
SIM ?= icarus
TOPLEVEL_LANG = verilog

VERILOG_SOURCES += $(PWD)/../../06-uart/rtl/uart_tx.v
VERILOG_SOURCES += $(PWD)/../../06-uart/rtl/uart_rx.v
VERILOG_SOURCES += $(PWD)/../../06-uart/rtl/uart_top.v

TOPLEVEL = uart_top          # the Verilog module under test
MODULE   = test_uart         # the Python file (without .py)

# iverilog needs -g2012 for SystemVerilog constructs
COMPILE_ARGS += -g2012
# Verilator flags (only used when SIM=verilator)
EXTRA_ARGS += --trace --trace-structs -Wno-fatal

# Dump a waveform with iverilog
ifeq ($(SIM),icarus)
  WAVES ?= 1
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
```

Run with `make` (Icarus) or `make SIM=verilator`. Pass a seed with
`make RANDOM_SEED=12345`. Run one test with `make TESTCASE=test_loopback`.

## 4. Step-by-step build plan

### Step 1: FIFO (the simplest DUT)

The FIFO from project 07 has ports `clk, rst_n, wr_en, wr_data[7:0], full,
rd_en, rd_data[7:0], empty`. The reference model is a Python list.

```python
# fifo/test_fifo.py
import random
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly, Timer
from cocotb.result import TestFailure

DEPTH = 16

async def reset(dut):
    dut.rst_n.value = 0
    dut.wr_en.value = 0
    dut.rd_en.value = 0
    dut.wr_data.value = 0
    for _ in range(3):
        await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)

@cocotb.test()
async def test_reset_state(dut):
    """After reset the FIFO is empty and not full."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    await reset(dut)
    await ReadOnly()
    assert dut.empty.value == 1, "empty should be 1 after reset"
    assert dut.full.value == 0, "full should be 0 after reset"

@cocotb.test()
async def test_fill_and_drain(dut):
    """Write DEPTH items, check full, read them back in order, check empty."""
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    await reset(dut)
    data = [random.randrange(256) for _ in range(DEPTH)]
    for d in data:
        dut.wr_en.value = 1
        dut.wr_data.value = d
        await RisingEdge(dut.clk)
    dut.wr_en.value = 0
    await ReadOnly()
    assert dut.full.value == 1, "full should be 1 after DEPTH writes"
    await RisingEdge(dut.clk)
    got = []
    for _ in range(DEPTH):
        dut.rd_en.value = 1
        await RisingEdge(dut.clk)
        await ReadOnly()
        got.append(int(dut.rd_data.value))
        await RisingEdge(dut.clk)  # leave ReadOnly phase
        dut.rd_en.value = 0
    assert got == data, f"read back {got}, expected {data}"

@cocotb.test()
async def test_random_traffic(dut):
    """Random writes and reads for 2000 cycles against a list model."""
    seed = int(cocotb.RANDOM_SEED) if hasattr(cocotb, "RANDOM_SEED") else 0
    rng = random.Random(seed)
    dut._log.info(f"seed = {seed}")
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    await reset(dut)
    model = []
    errors = 0
    for cycle in range(2000):
        wr = rng.random() < 0.6 and len(model) < DEPTH
        rd = rng.random() < 0.5 and len(model) > 0
        d = rng.randrange(256)
        dut.wr_en.value = 1 if wr else 0
        dut.wr_data.value = d
        dut.rd_en.value = 1 if rd else 0
        await RisingEdge(dut.clk)
        await ReadOnly()
        if rd:
            exp = model[0]
            got = int(dut.rd_data.value)
            if got != exp:
                errors += 1
                dut._log.error(f"cycle {cycle}: read {got:02x} expected {exp:02x}")
        # Update the model after sampling, in the same order the DUT does
        if rd:
            model.pop(0)
        if wr:
            model.append(d)
        await Timer(1, units="ns")  # leave ReadOnly before next write
    assert errors == 0, f"{errors} mismatches"
```

Important detail: the exact cycle at which `rd_data` is valid depends on your
FIFO (first-word-fall-through or registered read). Read your own project 07
spec and adjust the sampling point. If the test fails on the first read only,
this is the cause.

### Step 2: UART with a bit-level reference model

The UART from project 06 has `tx` and `rx` pins and a byte interface. The
Python model turns a byte into a list of bit times and back.

```python
# uart/uart_model.py
class UartModel:
    """Bit-level 8N1 UART reference: 1 start, 8 data LSB-first, 1 stop."""
    def __init__(self, baud_div):
        self.baud_div = baud_div   # clock cycles per bit

    def frame(self, byte):
        bits = [0] + [(byte >> i) & 1 for i in range(8)] + [1]
        return bits

    def unframe(self, bits):
        assert bits[0] == 0, "start bit must be 0"
        assert bits[9] == 1, "stop bit must be 1"
        return sum(b << i for i, b in enumerate(bits[1:9]))
```

Driver and monitor as coroutines:

```python
# uart/test_uart.py (excerpt)
import random
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles, FallingEdge, First, Timer
from uart_model import UartModel

BAUD_DIV = 16   # must match the DUT parameter

async def drive_rx(dut, byte):
    """Wiggle dut.rx to send one byte into the receiver."""
    model = UartModel(BAUD_DIV)
    for bit in model.frame(byte):
        dut.rx.value = bit
        await ClockCycles(dut.clk, BAUD_DIV)

async def monitor_tx(dut):
    """Wait for a start bit on dut.tx, sample mid-bit, return the byte."""
    model = UartModel(BAUD_DIV)
    await FallingEdge(dut.tx)
    await ClockCycles(dut.clk, BAUD_DIV // 2)    # move to middle of start bit
    bits = []
    for _ in range(10):
        bits.append(int(dut.tx.value))
        await ClockCycles(dut.clk, BAUD_DIV)
    return model.unframe(bits)

@cocotb.test()
async def test_tx_single_byte(dut):
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut.rst_n.value = 0
    dut.tx_valid.value = 0
    dut.rx.value = 1
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)
    mon = cocotb.start_soon(monitor_tx(dut))
    dut.tx_data.value = 0xA5
    dut.tx_valid.value = 1
    await RisingEdge(dut.clk)
    dut.tx_valid.value = 0
    got = await mon
    assert got == 0xA5, f"tx sent {got:02x}"

@cocotb.test()
async def test_loopback_random(dut):
    """Send N random bytes through tx, wire tx to rx externally, check rx."""
    seed = random.randrange(1 << 31)
    rng = random.Random(seed)
    dut._log.info(f"seed = {seed}")
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    # ... reset as above ...
    async def loop_wire():
        while True:
            await First(RisingEdge(dut.tx), FallingEdge(dut.tx))
            dut.rx.value = dut.tx.value
    cocotb.start_soon(loop_wire())
    sent = [rng.randrange(256) for _ in range(50)]
    received = []
    async def collect():
        while len(received) < len(sent):
            await RisingEdge(dut.rx_valid)
            received.append(int(dut.rx_data.value))
    cocotb.start_soon(collect())
    for b in sent:
        while dut.tx_busy.value == 1:
            await RisingEdge(dut.clk)
        dut.tx_data.value = b
        dut.tx_valid.value = 1
        await RisingEdge(dut.clk)
        dut.tx_valid.value = 0
    for _ in range(50 * 12 * BAUD_DIV):
        if len(received) == len(sent):
            break
        await RisingEdge(dut.clk)
    assert received == sent, f"seed {seed}: mismatch at index " \
        f"{next(i for i,(a,b) in enumerate(zip(received,sent)) if a!=b)}"
```

Adjust port names (`tx_valid`, `tx_busy`, `rx_valid`) to whatever project 06
used.

### Step 3: the CPU, with a scoreboard on the retire port

The CPU test loads a hex program, runs to `ecall`, and compares the register
file against the expected file. Then it goes further than project 08 did: it
watches the retire debug port every cycle and compares each retired
instruction against a trace produced by a reference (project 08's CPU, or a
Spike log if you have it).

```python
# cpu/test_cpu.py (excerpt)
import os, cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ReadOnly
from cocotb.binary import BinaryValue

def load_hex(dut, path):
    words = [int(l, 16) for l in open(path) if l.strip()]
    for i, w in enumerate(words):
        dut.imem.mem[i].value = w     # hierarchical access to the memory array

async def run_program(dut, hexfile, timeout=200000):
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    dut.rst_n.value = 0
    await RisingEdge(dut.clk)
    load_hex(dut, hexfile)
    await RisingEdge(dut.clk)
    dut.rst_n.value = 1
    trace = []
    for cycle in range(timeout):
        await RisingEdge(dut.clk)
        await ReadOnly()
        if dut.dbg_wb_valid.value == 1:
            trace.append((int(dut.dbg_wb_pc.value),
                          int(dut.dbg_wb_rd.value),
                          int(dut.dbg_wb_data.value)))
        if dut.halted.value == 1:
            return trace, cycle
    raise AssertionError(f"timeout after {timeout} cycles")

def regs(dut):
    return [int(dut.rf.mem[i].value) for i in range(1, 32)]

@cocotb.test()
async def test_program(dut):
    name = os.environ.get("PROG", "add_sub")
    trace, cycles = await run_program(dut, f"programs/{name}.hex")
    expected = [int(l, 16) for l in open(f"expected/{name}.txt")]
    got = regs(dut)
    for i, (g, e) in enumerate(zip(got, expected), start=1):
        assert g == e, f"{name}: x{i} = {g:08x}, expected {e:08x}"
    dut._log.info(f"{name}: {len(trace)} instr in {cycles} cycles, "
                  f"CPI = {cycles/len(trace):.2f}")
```

Run one program: `make PROG=fibonacci`. Run them all through `regress.py`
(section 6).

### Step 4: shared scoreboard and coverage helpers

```python
# common/scoreboard.py
class Scoreboard:
    """In-order scoreboard. Expected values are pushed by the model,
    observed values by the monitor. Mismatches are counted, not fatal,
    so one bad packet does not hide the next ten."""
    def __init__(self, log, name="sb"):
        self.log = log; self.name = name
        self.expected = []; self.errors = 0; self.matched = 0
    def expect(self, item):
        self.expected.append(item)
    def observe(self, item):
        if not self.expected:
            self.errors += 1
            self.log.error(f"{self.name}: unexpected {item!r}")
            return
        exp = self.expected.pop(0)
        if item != exp:
            self.errors += 1
            self.log.error(f"{self.name}: got {item!r} expected {exp!r}")
        else:
            self.matched += 1
    def check(self):
        assert self.errors == 0, f"{self.name}: {self.errors} mismatches"
        assert not self.expected, f"{self.name}: {len(self.expected)} items never observed"
```

```python
# common/coverage.py
from collections import Counter

class CoverGroup:
    """Counts how many times each named bin was hit. Not a replacement for
    SystemVerilog covergroups, but enough to know what was NOT tested."""
    def __init__(self, name):
        self.name = name
        self.bins = {}          # bin name -> predicate
        self.hits = Counter()
    def add_bin(self, name, predicate):
        self.bins[name] = predicate
    def sample(self, **kw):
        for name, pred in self.bins.items():
            if pred(**kw):
                self.hits[name] += 1
    def report(self, log):
        total = len(self.bins); hit = sum(1 for b in self.bins if self.hits[b])
        log.info(f"coverage {self.name}: {hit}/{total} bins hit")
        for b in self.bins:
            log.info(f"  {b:30s} {self.hits[b]:6d}")
        return hit / total if total else 1.0
```

Example bins for the FIFO:

```python
cg = CoverGroup("fifo")
cg.add_bin("write_when_empty",     lambda wr, rd, n: wr and n == 0)
cg.add_bin("write_when_full",      lambda wr, rd, n: wr and n == DEPTH)
cg.add_bin("read_when_empty",      lambda wr, rd, n: rd and n == 0)
cg.add_bin("read_and_write_full",  lambda wr, rd, n: wr and rd and n == DEPTH)
cg.add_bin("read_and_write_mid",   lambda wr, rd, n: wr and rd and 0 < n < DEPTH)
# in the loop:  cg.sample(wr=wr, rd=rd, n=len(model))
# at the end:   assert cg.report(dut._log) >= 0.8
```

The bins `write_when_full` and `read_when_empty` are the ones your random
test will not hit unless you force them, because the test avoids illegal
operations. That is exactly the point of coverage: it tells you to write a
directed test for the overflow and underflow behaviour.

### Step 5: pytest and parametrisation

`cocotb-test` lets pytest launch the simulator, so one Python function can
run the CPU test for every program and both simulators:

```python
# cpu/test_runner.py
import os, glob, pytest
from cocotb_test.simulator import run

RTL = os.path.abspath("../../09-pipelined-riscv/rtl")
SOURCES = glob.glob(f"{RTL}/*.v")
PROGRAMS = [os.path.basename(p)[:-4] for p in glob.glob("programs/*.hex")]

@pytest.mark.parametrize("prog", PROGRAMS)
@pytest.mark.parametrize("sim", ["icarus", "verilator"])
def test_cpu(prog, sim):
    run(simulator=sim,
        verilog_sources=SOURCES,
        toplevel="cpu_pipe",
        module="test_cpu",
        compile_args=["-g2012"] if sim == "icarus" else ["-Wno-fatal"],
        extra_env={"PROG": prog},
        sim_build=f"sim_build/{sim}_{prog}")
```

`pytest -n 8 cpu/test_runner.py` (with `pytest-xdist`) runs 26 simulations in
parallel on an 8-core laptop.

## 5. Timing diagram: what a cocotb cycle looks like

Understanding when your Python code runs relative to the clock edge prevents
almost every "off by one cycle" bug.

```
clk        ____/‾‾‾‾‾‾\______/‾‾‾‾‾‾\______/‾‾‾‾
                ^                ^
                |                |
   await RisingEdge(dut.clk) returns here
                |
                +-- your writes (dut.x.value = 1) are applied in this
                |   delta cycle, BEFORE the DUT's always @(posedge clk)
                |   blocks have necessarily seen them (simulator dependent)
                |
   await ReadOnly() --> now all DUT updates for this edge are done;
                        signals are stable; you may READ but not WRITE
                |
   await Timer(1,"ns") or next RisingEdge --> writing allowed again
```

Rule of thumb: write inputs right after `RisingEdge`, read outputs after
`ReadOnly`, and never write inside `ReadOnly` (cocotb raises an error).

## 6. The regression script

```python
#!/usr/bin/env python3
# regress.py: run every cocotb sub-regression, parse results.xml, print table.
import subprocess, sys, os, xml.etree.ElementTree as ET, time

SUITES = {
    "fifo": {"dir": "fifo", "env": {}},
    "uart": {"dir": "uart", "env": {}},
}
for hexfile in sorted(os.listdir("cpu/programs")):
    name = hexfile[:-4]
    SUITES[f"cpu/{name}"] = {"dir": "cpu", "env": {"PROG": name}}

sim = sys.argv[1] if len(sys.argv) > 1 else "icarus"
rows = []; failed = 0
for name, s in SUITES.items():
    env = dict(os.environ, SIM=sim, **s["env"])
    t0 = time.time()
    subprocess.run(["make", "-s"], cwd=s["dir"], env=env,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    xml = os.path.join(s["dir"], "results.xml")
    passed = total = 0
    if os.path.exists(xml):
        for tc in ET.parse(xml).getroot().iter("testcase"):
            total += 1
            if tc.find("failure") is None:
                passed += 1
    ok = total > 0 and passed == total
    failed += 0 if ok else 1
    rows.append((name, f"{passed}/{total}", "PASS" if ok else "FAIL",
                 f"{time.time()-t0:5.1f}s"))

print(f"\n{'suite':<24}{'tests':<10}{'result':<8}time")
print("-" * 50)
for r in rows:
    print(f"{r[0]:<24}{r[1]:<10}{r[2]:<8}{r[3]}")
print("-" * 50)
print(f"{len(rows)-failed}/{len(rows)} suites passed ({sim})")
sys.exit(1 if failed else 0)
```

Expected output:

```
suite                   tests     result  time
--------------------------------------------------
fifo                    4/4       PASS      3.1s
uart                    3/3       PASS     11.4s
cpu/add_sub             1/1       PASS      2.0s
cpu/bubble_sort         1/1       PASS     18.7s
...
--------------------------------------------------
17/17 suites passed (icarus)
```

## 7. Continuous integration with GitHub Actions

Create `.github/workflows/ci.yml` at the repository root:

```yaml
name: regression
on:
  push:
  pull_request:

jobs:
  sim:
    runs-on: ubuntu-latest
    strategy:
      fail-fast: false
      matrix:
        sim: [icarus, verilator]
    steps:
      - uses: actions/checkout@v4

      - name: Install simulators
        run: |
          sudo apt-get update
          sudo apt-get install -y iverilog verilator make gcc g++
          iverilog -V | head -1
          verilator --version

      - uses: actions/setup-python@v5
        with:
          python-version: "3.11"

      - name: Install Python deps
        run: |
          python -m pip install --upgrade pip
          pip install -r lessons/10-cocotb-verification/requirements.txt

      - name: Run regression
        working-directory: lessons/10-cocotb-verification
        run: python regress.py ${{ matrix.sim }}

      - name: Upload results
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: results-${{ matrix.sim }}
          path: lessons/10-cocotb-verification/**/results.xml
```

Notes:

- Ubuntu's packaged Verilator may be older than 5.0. If cocotb complains, use
  the `verilator/verilator` Docker image instead, or install from source in a
  cached step.
- Add a status badge to the README:
  `![regression](https://github.com/<user>/<repo>/actions/workflows/ci.yml/badge.svg)`.
- Keep total CI time under 10 minutes or you will stop paying attention to it.
  Use fewer random cycles in CI (`CI=1` environment variable read by the tests)
  and long soak runs locally.

## 8. Verification plan (test case list)

| Suite | Test | Type | Checks |
|---|---|---|---|
| fifo | `test_reset_state` | directed | flags after reset |
| fifo | `test_fill_and_drain` | directed | order preserved, full/empty edges |
| fifo | `test_overflow_ignored` | directed | write when full does not corrupt |
| fifo | `test_underflow_ignored` | directed | read when empty holds data |
| fifo | `test_random_traffic` | random, seeded | 2000 cycles vs list model, coverage >= 80% |
| uart | `test_tx_single_byte` | directed | frame format, LSB first |
| uart | `test_rx_single_byte` | directed | receiver samples mid-bit |
| uart | `test_rx_framing_error` | directed | bad stop bit sets error flag |
| uart | `test_loopback_random` | random, seeded | 50 bytes back-to-back |
| uart | `test_rx_baud_tolerance` | directed | rx still works with bit time +/- 3% |
| cpu | `test_program[<name>]` | directed | register file equals expected, for all programs |
| cpu | `test_hazard_[name]` | directed | project 09 hazard programs |
| cpu | `test_random_alu` | random, seeded | 500 random R/I-type instrs vs Python ISA model |

The last one is the most valuable and the most work: a Python model of the
RV32I ALU instructions (about 60 lines) plus a generator that emits random
`add/sub/xor/...` with random registers, assembles them to hex in Python (no
toolchain needed for R and I types), and compares the final register file.
This is a miniature version of what industry calls an ISG (instruction stream
generator) and it will find bugs the hand-written programs missed, typically
in `sra` with negative numbers and `sltu` with large values.

## 9. Acceptance criteria

- [ ] `make regress` in `lessons/10-cocotb-verification/` exits 0 with Icarus.
- [ ] `make regress SIM=verilator` exits 0.
- [ ] Every test prints its seed, and `make RANDOM_SEED=<seed>` reproduces a
  failure you deliberately inject (for example, flip a bit in the FIFO read
  pointer) exactly.
- [ ] FIFO coverage report shows all 5 bins hit across the suite.
- [ ] UART loopback test sends at least 50 random bytes with zero mismatches.
- [ ] CPU suite runs all project 08 and 09 programs and reports CPI.
- [ ] `test_random_alu` passes with 500 instructions for 5 different seeds.
- [ ] GitHub Actions is green on both simulators, badge in README.
- [ ] No test relies on a human reading a waveform. Every test has `assert`.
- [ ] A deliberately introduced bug (document which one) is caught by the
  regression, and the README says which test caught it.

## 10. Stretch goals

1. **cocotb 2.0 runner.** Replace the Makefiles with `cocotb.runner` calls in
   pure Python; no `make` at all.
2. **Waveform on failure only.** Run without dumping; if a test fails, re-run
   it with the same seed and `WAVES=1`, automatically, from `regress.py`.
3. **Constrained random for the CPU** with an ISA model that covers loads,
   stores and branches (needs a Python memory model and a PC).
4. **Coverage merge.** Write hits to a JSON file per test and merge across the
   regression so you can see which bins only one test hits.
5. **Compare with a SystemVerilog testbench.** Rewrite the FIFO test in
   SystemVerilog with a class-based driver and `covergroup` (Verilator 5 can
   run it with `--timing`). Note in the README what was easier in each.
6. **Gate-level simulation.** After project 11, run the same cocotb FIFO test
   on the post-synthesis netlist with the SKY130 cell library models.

## 11. Common mistakes

1. **Writing a signal during `ReadOnly`.** Error message
   `Write to object was scheduled during a read-only sync phase`. Await a
   `Timer` or the next edge before writing.
2. **Reading `dut.x.value` and getting `x` or `z`.** `int()` will raise
   `ValueError`. Either the signal is uninitialised (reset bug in the DUT) or
   you read before reset released. Use `dut.x.value.is_resolvable`.
3. **Forgetting to start the clock.** Every `await RisingEdge` hangs forever
   and the test times out silently. Put the clock in a fixture-like helper.
4. **Not seeding the RNG, or seeding from `time`.** Failures become
   unreproducible. Use `cocotb.RANDOM_SEED` or `random.Random(seed)` and log
   the seed at INFO level.
5. **Unbounded waits.** `await RisingEdge(dut.rx_valid)` when `rx_valid`
   never rises hangs until the global timeout. Wrap with
   `with_timeout(trigger, 1000, "us")`.
6. **Model updated at the wrong time.** In the FIFO random test, popping the
   model before sampling `rd_data` makes every comparison off by one.
7. **Hierarchical paths differ between simulators.** Icarus exposes
   `dut.rf.mem[3]`; Verilator needs `--public-flat-rw` or the `/* verilator
   public */` comment on the array. Test both early.
8. **Assuming `results.xml` is deleted between runs.** A stale file from the
   last passing run makes a failing compile look like a pass. `regress.py`
   should delete it before `make`.
9. **CI installs a different simulator version.** Pin versions and print
   them in the log.
10. **Coverage bins that can never be hit.** If a bin is impossible by
    design, delete it. A coverage report that is permanently at 90% teaches
    people to ignore it.

## 12. What to write in the README for the portfolio

1. One paragraph: "Python/cocotb verification environment for three designs
   (FIFO, UART, RV32I CPU): constrained-random stimulus with seed
   reproduction, reference models, in-order scoreboard, functional coverage,
   and a 17-suite regression running in GitHub Actions on Icarus and
   Verilator."
2. The testbench architecture diagram from section 2.
3. The test table from section 8 with pass counts.
4. The coverage report output pasted in.
5. A "bugs found" section: at least one real bug from your earlier projects
   that the random tests exposed, with the seed, the symptom and the fix. This
   is the single most convincing thing in a verification portfolio.
6. CI badge and a link to a recent green run.
7. How to run: three commands.

## 13. Exercises

**Easy**
1. Add a bin to the FIFO covergroup for "write and read on the same cycle
   when the FIFO holds exactly one item". Does the random test hit it?
2. Change the UART `BAUD_DIV` in the test only (not the DUT) to 15. Which
   test fails first and why?

**Medium**
3. Write `test_rx_baud_tolerance`: drive bits at `BAUD_DIV * 1.03` and
   `BAUD_DIV * 0.97` cycles. At what error does the receiver break? Compare
   with the theoretical limit for 10-bit frames sampled mid-bit (about 5%).
4. Make `regress.py` re-run any failing suite with `WAVES=1` and print the
   path to the `.vcd` or `.fst` file.

**Hard**
5. Write the Python RV32I ALU model and random instruction generator for
   `test_random_alu`. Encode the instructions in Python (R-type and I-type
   encodings are in ../03-computer-architecture/02-risc-v-isa.md).
6. Port the FIFO test to SystemVerilog with a class-based driver and a
   covergroup, run it under Verilator with `--timing --binary`, and compare
   lines of code and simulation speed.

## 14. Where this shows up in a real chip

A modern SoC verification team is larger than the design team, often by two
to one, and everything they do is the structure you built here at small scale.
The driver, monitor, reference model, scoreboard and coverage collector are
the components of a UVM agent; the regression script is a job submitted to a
compute farm running thousands of seeds overnight; the coverage report is
merged across all of them and reviewed weekly against a verification plan
that lists every feature in the specification. Tapeout is gated on that
report reaching 100% of planned bins with all tests passing. cocotb itself is
used in production at several companies for IP-level testing, and Python-based
flows are common for RISC-V core verification (the RISCV-DV generator from
lowRISC and Google is a large version of `test_random_alu`). When you
interview for a design verification role, the questions will be about
scoreboards, seeds, coverage closure and the bugs you found: exactly the
contents of the README you just wrote.
