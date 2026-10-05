# cocotb: writing testbenches in Python

**What you will learn**
- What cocotb is and why a Python testbench is often better than a Verilog
  one.
- How to install cocotb and connect it to Icarus Verilog or Verilator.
- How to write a first test for a counter, line by line.
- Coroutines, `await`, triggers, clocks, reading and writing signals.
- The driver, monitor, and scoreboard pattern for a valid/ready FIFO, with
  random stimulus and a Python reference model.
- How to debug a failing cocotb test with waveforms and logs.

**Prerequisites**
- `01-why-verification.md` (the testbench architecture and vocabulary).
- Python basics: functions, classes, lists, dictionaries, `random`.
- A counter and a FIFO in Verilog, and the meaning of `posedge clk`.
- A working `iverilog` installation.

---

## 1. What cocotb is

cocotb stands for "coroutine based cosimulation testbench". It is a Python
library that lets you write the testbench in Python while the design under
test (DUT) stays in Verilog (or VHDL) and runs in a normal RTL simulator.

```
   +--------------------+        VPI / VHPI         +--------------------+
   |   Python process   |<------------------------->|   RTL simulator    |
   |                    |   read signal, write      |   (Icarus,         |
   |  your test file    |   signal, wait for edge   |    Verilator, ...)|
   |  cocotb library    |                           |   counter.v        |
   +--------------------+                           +--------------------+
```

VPI is the "Verilog Procedural Interface", a standard C API that every
simulator implements. cocotb uses it to peek at signals, poke values into
them, and to be woken up when a clock edge or a time delay happens. Your
Python code never sees VPI; it sees `dut.clk`, `dut.count.value`, and
`await RisingEdge(dut.clk)`.

The important consequence: **the simulator still does all the simulation**.
cocotb does not simulate Verilog in Python. It only decides what to drive
and what to check. The RTL you test is the same RTL you will synthesise.

### 1.1 Why Python for testbenches

| Need in a testbench                       | Verilog                      | Python with cocotb                     |
|-------------------------------------------|------------------------------|----------------------------------------|
| Reference model of a CPU, a codec, a hash | Painful; no libraries        | Import an existing library or write it in 20 lines |
| Random stimulus with constraints          | `$urandom`, awkward          | `random`, list comprehensions, any distribution |
| Data structures (queues, dicts, sets)     | Limited (SystemVerilog helps)| Native                                 |
| String formatting and logging             | `$display`                   | `logging`, f-strings                   |
| Running tests, collecting results         | Custom scripts               | `pytest`                               |
| Reading a file of expected values         | `$readmemh` only             | `open()`, `json`, `csv`, `numpy`       |
| Available tools                           | Commercial SystemVerilog     | Free with Icarus or Verilator          |

The last row matters for a self-learner. SystemVerilog classes, constrained
random, and functional coverage (see `03-systemverilog-verification.md`)
are mostly not supported by free simulators. cocotb gives you the same
methodology with free tools.

The cost is speed. Every signal access crosses the Python to simulator
boundary. For tests that drive a few signals per clock cycle this is fine.
For tests that need to poke thousands of signals per cycle, it becomes
slow, and teams either move the hot loop into Verilog or accept the
slowdown.

---

## 2. Installation

cocotb is a Python package. The simulator is separate.

```
# 1. The simulator (pick one or both)
#    macOS:            brew install icarus-verilog
#    Debian / Ubuntu:  sudo apt install iverilog
#    Verilator:        brew install verilator   /  sudo apt install verilator
#                      (cocotb wants Verilator 5.036 or newer)

# 2. cocotb itself, in a virtual environment
python3 -m venv venv
source venv/bin/activate
pip install cocotb pytest

# 3. Check
cocotb-config --version
iverilog -V | head -1
```

How it hooks in: `cocotb-config` knows where the cocotb shared libraries
live. The Makefile that cocotb ships adds `-M <libdir> -m libcocotbvpi_icarus`
to the `vvp` command line, so that when the simulator starts, it loads
cocotb's VPI library, which starts a Python interpreter, imports your test
module, and hands control back and forth. For Verilator, cocotb generates
a small C++ `main` that links Verilator's compiled model with the cocotb
library.

You never need to run `iverilog` or `vvp` yourself. `make` does it.

---

## 3. The Makefile

Every cocotb test directory has a short Makefile. This one is complete:

```make
# Makefile
SIM ?= icarus
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(PWD)/counter.v

# name of the top-level Verilog module (not the file)
TOPLEVEL = counter

# name of the Python file, without .py
MODULE = test_counter

include $(shell cocotb-config --makefiles)/Makefile.sim
```

Line by line:

- `SIM ?= icarus` chooses the simulator. `?=` means "unless already set", so
  `make SIM=verilator` overrides it from the command line.
- `TOPLEVEL_LANG` is `verilog` or `vhdl`.
- `VERILOG_SOURCES` is the list of RTL files. Use `$(PWD)/` so paths are
  absolute; the simulator is run from a `sim_build` subdirectory.
- `TOPLEVEL` is the **module name** that cocotb will hand to you as `dut`.
- `MODULE` is the Python module containing the tests. Several can be listed
  separated by commas.
- The last line pulls in cocotb's own Makefile, which knows how to call
  each simulator.

Newer cocotb versions (2.0 and later) prefer the names `COCOTB_TOPLEVEL`
and `COCOTB_TEST_MODULES` and print a deprecation warning for the old ones.
Both work at the time of writing; the examples here use the short names
because they are what you will see in most tutorials, and the fix if you
see the warning is just to rename.

Useful command lines:

```
make                       # run all tests
make WAVES=1               # also dump a waveform file into sim_build/
make SIM=verilator         # use Verilator instead
make clean                 # remove sim_build and results
make TESTCASE=test_reset   # run only one test (COCOTB_TESTCASE in 2.0)
make RANDOM_SEED=12345     # reproduce a random failure
```

---

## 4. The first test: a counter

### 4.1 The DUT

```verilog
// counter.v
module counter #(
    parameter WIDTH = 8
) (
    input  wire             clk,
    input  wire             rst_n,    // active low, synchronous
    input  wire             en,
    output reg  [WIDTH-1:0] count
);
    always @(posedge clk) begin
        if (!rst_n)
            count <= {WIDTH{1'b0}};
        else if (en)
            count <= count + 1'b1;
    end
endmodule
```

### 4.2 The test, complete

```python
# test_counter.py
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, ClockCycles, Timer


async def reset_dut(dut, cycles=2):
    """Hold rst_n low for a few clock cycles, then release it."""
    dut.rst_n.value = 0
    dut.en.value = 0
    await ClockCycles(dut.clk, cycles)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


@cocotb.test()
async def test_reset(dut):
    """After reset, count must be zero."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)
    assert dut.count.value == 0, f"count after reset is {dut.count.value}"


@cocotb.test()
async def test_counts_when_enabled(dut):
    """With en high, count increments by one per clock."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.en.value = 1
    for expected in range(1, 20):
        await RisingEdge(dut.clk)
        await Timer(1, unit="ns")          # let the flop output settle
        got = int(dut.count.value)
        assert got == expected, f"cycle {expected}: got {got}"


@cocotb.test()
async def test_holds_when_disabled(dut):
    """With en low, count must not change."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)

    dut.en.value = 1
    await ClockCycles(dut.clk, 5)
    dut.en.value = 0
    await Timer(1, unit="ns")
    frozen = int(dut.count.value)

    await ClockCycles(dut.clk, 10)
    await Timer(1, unit="ns")
    assert int(dut.count.value) == frozen


@cocotb.test()
async def test_wraps(dut):
    """An 8-bit counter goes 255 -> 0."""
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset_dut(dut)
    dut.en.value = 1
    await ClockCycles(dut.clk, 255)
    await Timer(1, unit="ns")
    assert int(dut.count.value) == 255
    await RisingEdge(dut.clk)
    await Timer(1, unit="ns")
    assert int(dut.count.value) == 0
```

Run it:

```
$ make
...
     0.00ns INFO     cocotb   Running on Icarus Verilog version 12.0
     0.00ns INFO     cocotb   Running tests with cocotb v2.0.0 from ...
     0.00ns INFO     cocotb.regression  Found test test_counter.test_reset
     ...
    30.00ns INFO     cocotb.regression  test_reset passed
   250.00ns INFO     cocotb.regression  test_counts_when_enabled passed
   ...
   ***********************************************************************
   ** TEST                         STATUS  SIM TIME (ns)  REAL TIME (s) **
   ***********************************************************************
   ** test_counter.test_reset       PASS          30.00           0.00  **
   ** test_counter.test_counts...   PASS         250.00           0.01  **
   ** test_counter.test_holds...    PASS         190.00           0.01  **
   ** test_counter.test_wraps       PASS        2600.00           0.05  **
   ***********************************************************************
```

### 4.3 Line by line

`import cocotb` gives you the decorator `@cocotb.test()` and the function
`cocotb.start_soon`.

`from cocotb.clock import Clock` is a helper that toggles a signal forever
with a given period.

`from cocotb.triggers import RisingEdge, ClockCycles, Timer` imports the
three things you most often `await`.

`async def reset_dut(dut, cycles=2):` is a **coroutine**: a function that
can pause in the middle (`await`) and be resumed later. Every cocotb test
and every helper that touches simulation time is a coroutine. Notice it is
not decorated; it is a plain helper that tests call.

`dut.rst_n.value = 0` writes to the DUT signal named `rst_n`. `dut` is a
handle to the top-level module; every port and internal signal is an
attribute. The write does not happen instantly; it is scheduled and applied
when the coroutine next yields control to the simulator (at the next
`await`). This matches how a Verilog testbench would behave if it used
non-blocking assignments.

`await ClockCycles(dut.clk, cycles)` pauses until `cycles` rising edges of
`clk` have occurred. While paused, the simulator runs.

`@cocotb.test()` marks a coroutine as a test. cocotb discovers every such
function in the module and runs them one after another, in file order,
resetting simulation time between them? No, and this is important: **the
simulator is not restarted between tests.** Simulation time continues, and
any signal values you left behind are still there. That is why every test
starts by launching a clock and resetting.

`cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())` creates a
clock with a 10 ns period (5 ns high, 5 ns low) and launches it as a
background task. `start_soon` returns immediately; the clock keeps toggling
until the test ends. In cocotb 1.x the argument was spelled `units="ns"`;
2.0 accepts `unit=` and warns on the old spelling.

`assert dut.count.value == 0` is how a test fails. A failed `assert` raises
`AssertionError`, cocotb catches it, marks the test FAIL, prints the
message, and moves on to the next test. The whole run then exits with a
non-zero status.

`await Timer(1, unit="ns")` after `await RisingEdge(dut.clk)`: why? When
`RisingEdge` returns, you are at the exact instant of the edge. The flop
in the DUT is updating in that same time step. Whether you see the old or
the new value of `count` depends on scheduling order inside the simulator.
Waiting one more nanosecond removes the ambiguity. Alternatives are to
sample on `FallingEdge` or to use `ReadOnly()` (section 6.4). Pick one
convention and use it everywhere.

`int(dut.count.value)` converts the signal value to a Python integer. The
raw `.value` is a special object (section 7); converting makes comparisons
and formatting predictable.

---

## 5. Coroutines and `await`

A normal Python function runs from start to end. A coroutine (`async def`)
can stop at an `await` and hand control to a scheduler, which in cocotb is
tied to the simulator.

```
   Python coroutine                        Simulator
   ----------------                        ---------
   dut.en.value = 1
   await RisingEdge(dut.clk)  ---------->  runs until clk rises
                              <----------  wakes the coroutine
   x = dut.count.value
   await Timer(5, unit="ns")  ---------->  runs for 5 ns
                              <----------
   ...
```

Rules:

1. Only coroutines can `await`. If you need to wait inside a helper, make
   the helper `async def` and `await` it from the test.
2. Forgetting `await` is the most common bug. `RisingEdge(dut.clk)` on its
   own creates a trigger object and throws it away; nothing waits. Python
   prints `RuntimeWarning: coroutine ... was never awaited` if you forget
   to await a coroutine, but it prints nothing if you forget to await a
   trigger. Look for it.
3. Between two `await`s, no simulation time passes. You can read and write
   many signals in a row; they all happen at the same instant.

### 5.1 Triggers

| Trigger                          | Resumes when                                        |
|----------------------------------|-----------------------------------------------------|
| `Timer(n, unit="ns")`            | `n` time units have passed                          |
| `RisingEdge(sig)`                | `sig` goes 0 to 1                                   |
| `FallingEdge(sig)`               | `sig` goes 1 to 0                                   |
| `Edge(sig)`                      | `sig` changes at all                                |
| `ClockCycles(clk, n)`            | `n` rising edges of `clk` (use `rising=False` for falling) |
| `ReadOnly()`                     | End of the current time step, all values settled    |
| `First(t1, t2, ...)`             | Whichever trigger fires first                       |
| `Combine(t1, t2, ...)`           | All of the triggers have fired                      |
| `with_timeout(coro, n, "ns")`    | The coroutine finishes, or raises if `n` ns pass    |

Example of `First`, waiting for either an acknowledge or a timeout:

```python
from cocotb.triggers import First, RisingEdge, Timer

result = await First(RisingEdge(dut.ack), Timer(1000, unit="ns"))
if isinstance(result, Timer):
    raise AssertionError("ack never arrived")
```

### 5.2 The Clock helper

```python
clock = Clock(dut.clk, 10, unit="ns")   # period 10 ns
cocotb.start_soon(clock.start())
```

The `start()` coroutine toggles forever. Options: `start(start_high=False)`
begins with the low phase. If you need two clocks at different frequencies
for a clock domain crossing test, start two `Clock` objects. In cocotb 2.0,
`clock.start()` can also be called without `start_soon` and it schedules
itself; both spellings work.

You can also write your own clock, which is instructive:

```python
async def my_clock(sig, half_period_ns):
    while True:
        sig.value = 0
        await Timer(half_period_ns, unit="ns")
        sig.value = 1
        await Timer(half_period_ns, unit="ns")
```

---

## 6. Reading and writing signals

### 6.1 Writing

```python
dut.data_in.value = 0x5A          # integer
dut.data_in.value = 0b01011010    # same thing
dut.flag.value = 1
dut.wide_bus.value = (1 << 63) | 5   # any size integer
```

Writes are applied at the next `await`. If you write the same signal twice
without an `await` in between, the second write wins.

To force an X or Z, or to set individual bits, build a `LogicArray`
(cocotb 2.0) or `BinaryValue` (1.x):

```python
# cocotb 2.0
from cocotb.types import LogicArray
dut.data_in.value = LogicArray("0101XXZZ")

# cocotb 1.x
from cocotb.binary import BinaryValue
dut.data_in.value = BinaryValue("0101XXZZ")
```

You may only write to signals that are inputs of the top level or internal
`reg`/`logic` variables. Writing to an output of the DUT or to a wire
driven by continuous assignment works in some simulators as a "deposit"
that is overwritten on the next evaluation, and fails in others. Do not
rely on it. If you need to inject a value into the middle of a design, use
`sig.value = Force(1)` and later `sig.value = Release()` (available in
cocotb 1.8 and later).

### 6.2 Reading

```python
v = dut.count.value        # a LogicArray (2.0) or BinaryValue (1.x)
n = int(v)                 # Python int, unsigned by default
s = str(v)                 # "00001010"
b = v.is_resolvable        # False if any bit is X or Z
```

The raw value object supports `==` against integers, so
`dut.count.value == 5` works. But `int()` raises `ValueError` if the value
contains X or Z bits. This is a feature: a test that converts an X to an
integer is a test that should fail, because X on a data path is almost
always a bug (see `05-debugging-and-waveforms.md`).

Signed values: hardware has no signedness; a bus is just bits. To read an
8-bit two's complement value:

```python
def to_signed(value, width):
    n = int(value)
    return n - (1 << width) if n >= (1 << (width - 1)) else n

x = to_signed(dut.result.value, 8)
```

In cocotb 2.0 you can also do `dut.result.value.to_signed()`.

### 6.3 Internal signals and hierarchy

```python
dut.count              # top-level port
dut.u_fifo.wr_ptr      # signal inside instance u_fifo
dut.u_fifo.mem[3]      # element 3 of an unpacked array (Icarus: works for reg arrays)
dut.some_param.value   # a parameter, read only
```

With Verilator, internal signals are only visible if the design was built
with `--public-flat-rw` (cocotb's Makefile adds this by default) and arrays
of memories may need `--trace-structs`. If a signal seems missing, run
`make` with `SIM=icarus` to confirm the testbench itself is right.

### 6.4 The read-after-edge problem, properly

At a rising edge, the simulator does this within the same time step:

1. Wake everything waiting on `posedge clk` (your Python coroutine and all
   the DUT's `always @(posedge clk)` blocks).
2. Run them in some order.
3. Apply non-blocking assignments (`<=`).

If your coroutine reads `count` in step 2, it sees the value from before
the edge. That is often what you want (the value that was stable during the
cycle). If you read after `await ReadOnly()`, you are in a phase after
step 3 and see the new value, but you are **not allowed to write** signals
in the read-only phase; writing raises an error.

Three consistent conventions:

```python
# A: sample on the falling edge (values are stable mid-cycle)
await FallingEdge(dut.clk); x = int(dut.count.value)

# B: sample just after the rising edge
await RisingEdge(dut.clk); await Timer(1, unit="ns"); x = int(dut.count.value)

# C: sample in the read-only phase (cannot write afterwards until next await)
await RisingEdge(dut.clk); await ReadOnly(); x = int(dut.count.value)
```

Convention B is used throughout this document.

---

## 7. Assertions, test failure, and the test decorator

```python
@cocotb.test()
async def test_basic(dut): ...

@cocotb.test(expect_fail=True)
async def test_known_bug(dut): ...

@cocotb.test(expect_error=ValueError)
async def test_x_on_bus(dut): ...

@cocotb.test(skip=True)
async def test_not_ready(dut): ...

@cocotb.test(timeout_time=10, timeout_unit="us")
async def test_must_finish(dut): ...
```

- `expect_fail=True`: the test passes only if an assertion fails. Use this
  to document a known bug that has not been fixed yet, or to check that
  your testbench actually detects a fault (mutation testing by hand).
- `expect_error=SomeException`: the test passes only if that exception is
  raised.
- `skip=True`: not run, listed as skipped.
- `timeout_time`: kills the test if it runs longer than this in simulation
  time. Always set one on tests that wait for a DUT response, otherwise a
  hung DUT hangs the regression.

Failure comes from any uncaught exception. `assert` is the usual one.
`raise AssertionError("message")` is the same thing spelled out. If you
want to record several failures and continue, collect them in a list and
assert at the end:

```python
errors = []
for i in range(100):
    ...
    if got != exp:
        errors.append(f"i={i} got={got} exp={exp}")
assert not errors, "\n".join(errors)
```

---

## 8. Background tasks with `cocotb.start_soon`

A test is one coroutine. A real testbench needs several things running at
once: a clock, a driver feeding inputs, a monitor watching outputs. Each is
a coroutine launched with `cocotb.start_soon`, which returns a `Task`.

```python
clk_task = cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
mon_task = cocotb.start_soon(monitor(dut, received))

... do stuff ...

mon_task.cancel()          # stop it
await some_task            # or wait for it to finish
```

Tasks run **cooperatively**: only one runs at a time, and it runs until its
next `await`. There are no threads and no locks. Two tasks waiting on the
same `RisingEdge` both wake up on that edge, one after the other, in an
order you should not depend on.

If a background task raises an exception, the test fails with that
exception. This is how a monitor that detects a protocol violation fails
the test even though the main test body did not check anything.

`cocotb.fork` was the old name for `start_soon` and was removed in 2.0.

---

## 9. Driver, monitor, scoreboard: a valid/ready FIFO

Now the full pattern from `01-why-verification.md` in cocotb, on a DUT with
real handshakes.

### 9.1 The DUT

A synchronous FIFO with a valid/ready interface on both sides. The rule of
valid/ready: a transfer happens on a clock edge where both `valid` and
`ready` are high. The source may not drop `valid` until the transfer
happens.

```verilog
// fifo.v
module fifo #(
    parameter WIDTH = 8,
    parameter DEPTH = 4       // must be a power of two
) (
    input  wire             clk,
    input  wire             rst_n,
    // write side
    input  wire             in_valid,
    output wire             in_ready,
    input  wire [WIDTH-1:0] in_data,
    // read side
    output wire             out_valid,
    input  wire             out_ready,
    output wire [WIDTH-1:0] out_data
);
    localparam AW = $clog2(DEPTH);

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [AW:0]      wr_ptr;   // one extra bit to tell full from empty
    reg [AW:0]      rd_ptr;

    wire empty = (wr_ptr == rd_ptr);
    wire full  = (wr_ptr[AW] != rd_ptr[AW]) &&
                 (wr_ptr[AW-1:0] == rd_ptr[AW-1:0]);

    assign in_ready  = !full;
    assign out_valid = !empty;
    assign out_data  = mem[rd_ptr[AW-1:0]];

    wire do_write = in_valid  && in_ready;
    wire do_read  = out_valid && out_ready;

    always @(posedge clk) begin
        if (!rst_n) begin
            wr_ptr <= 0;
            rd_ptr <= 0;
        end else begin
            if (do_write) begin
                mem[wr_ptr[AW-1:0]] <= in_data;
                wr_ptr <= wr_ptr + 1'b1;
            end
            if (do_read)
                rd_ptr <= rd_ptr + 1'b1;
        end
    end
endmodule
```

### 9.2 The testbench, complete

```python
# test_fifo.py
import random
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge, ClockCycles, Timer
from cocotb.queue import Queue


# ---------------------------------------------------------------- driver
class InputDriver:
    """Pushes items onto the write side, obeying valid/ready."""

    def __init__(self, dut, gap_prob=0.3):
        self.dut = dut
        self.gap_prob = gap_prob       # chance of an idle cycle between items
        self.queue = Queue()           # items waiting to be sent
        self._last_ready = 0           # in_ready as sampled on the last falling edge
        self.dut.in_valid.value = 0
        self.dut.in_data.value = 0

    async def run(self):
        while True:
            item = await self.queue.get()
            # optional idle cycles to create gaps in the stream
            while random.random() < self.gap_prob:
                await RisingEdge(self.dut.clk)
            self.dut.in_data.value = item
            self.dut.in_valid.value = 1
            # hold until the DUT accepts it
            while True:
                await RisingEdge(self.dut.clk)
                await Timer(1, unit="ns")
                # in_ready sampled *at* the edge decides acceptance; we look
                # at the value that was present during the cycle just ended
                if self.accepted:
                    break
            self.dut.in_valid.value = 0

    @property
    def accepted(self):
        # Because we sample 1 ns after the edge, in_ready may already reflect
        # the new state. So instead we record it on the falling edge before.
        return self._last_ready

    async def track_ready(self):
        while True:
            await FallingEdge(self.dut.clk)
            self._last_ready = int(self.dut.in_ready.value)


# ---------------------------------------------------------------- monitors
async def input_monitor(dut, out_list):
    """Records every accepted write, sampled on the falling edge."""
    while True:
        await FallingEdge(dut.clk)
        if dut.rst_n.value == 1 and dut.in_valid.value == 1 and dut.in_ready.value == 1:
            out_list.append(int(dut.in_data.value))


async def output_monitor(dut, out_list):
    """Records every completed read, sampled on the falling edge."""
    while True:
        await FallingEdge(dut.clk)
        if dut.rst_n.value == 1 and dut.out_valid.value == 1 and dut.out_ready.value == 1:
            out_list.append(int(dut.out_data.value))


# ---------------------------------------------------------------- consumer
async def random_reader(dut, ready_prob=0.5):
    """Toggles out_ready randomly, like a slow downstream block."""
    while True:
        await RisingEdge(dut.clk)
        dut.out_ready.value = 1 if random.random() < ready_prob else 0


# ---------------------------------------------------------------- reference
class FifoModel:
    """Golden model: a Python list. Written from the spec, not the RTL."""

    def __init__(self, depth):
        self.depth = depth
        self.items = []

    def write(self, x):
        assert len(self.items) < self.depth, "model overflow: DUT accepted a write while full"
        self.items.append(x)

    def read(self):
        assert self.items, "model underflow: DUT produced a read while empty"
        return self.items.pop(0)


# ---------------------------------------------------------------- helpers
async def reset(dut):
    dut.rst_n.value = 0
    dut.in_valid.value = 0
    dut.in_data.value = 0
    dut.out_ready.value = 0
    await ClockCycles(dut.clk, 3)
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)


# ---------------------------------------------------------------- the test
@cocotb.test(timeout_time=200, timeout_unit="us")
async def test_random_traffic(dut):
    seed = random.randrange(1 << 30)
    random.seed(seed)
    dut._log.info(f"seed = {seed}")

    depth = int(dut.DEPTH.value)
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    await reset(dut)

    sent, received = [], []
    driver = InputDriver(dut, gap_prob=0.3)
    cocotb.start_soon(driver.track_ready())
    cocotb.start_soon(driver.run())
    cocotb.start_soon(input_monitor(dut, sent))
    cocotb.start_soon(output_monitor(dut, received))
    cocotb.start_soon(random_reader(dut, ready_prob=0.5))

    n_items = 200
    stimulus = [random.randrange(256) for _ in range(n_items)]
    for x in stimulus:
        await driver.queue.put(x)

    # wait until everything has come out the other side
    while len(received) < n_items:
        await RisingEdge(dut.clk)
    await ClockCycles(dut.clk, 5)

    # scoreboard: replay the observed inputs through the model and compare
    model = FifoModel(depth)
    expected = []
    for x in sent:
        model.write(x)
    while model.items:
        expected.append(model.read())

    assert sent == stimulus, "input monitor saw a different stream than was driven"
    assert received == expected, (
        f"order/data mismatch\n  expected {expected[:10]}...\n  received {received[:10]}..."
    )
    dut._log.info(f"PASS: {n_items} items in order")
```

Wait: the scoreboard above replays the whole input list through the model
at the end, which only checks ordering, not the interleaving of reads and
writes against occupancy. The model's `assert` lines would never fire. For
a FIFO whose only observable behaviour is ordering, that is a valid black
box check. To also check that the DUT never accepts a write when it should
be full, a stricter scoreboard runs the model **cycle by cycle**, which is
the version below.

### 9.3 A cycle-accurate scoreboard

Replace the two monitors and the end-of-test comparison with one monitor
that updates the model every cycle and compares on every read:

```python
async def scoreboard(dut, depth, stats):
    model = FifoModel(depth)
    while True:
        await FallingEdge(dut.clk)
        if dut.rst_n.value == 0:
            model.items.clear()
            continue
        wr = dut.in_valid.value == 1 and dut.in_ready.value == 1
        rd = dut.out_valid.value == 1 and dut.out_ready.value == 1

        # checks on flags (white box on the model, black box on the DUT)
        if len(model.items) == depth:
            assert dut.in_ready.value == 0, "in_ready high while model is full"
        if len(model.items) == 0:
            assert dut.out_valid.value == 0, "out_valid high while model is empty"

        if rd:
            exp = model.read()          # asserts if model empty
            got = int(dut.out_data.value)
            assert got == exp, f"read mismatch: got 0x{got:02x} expected 0x{exp:02x}"
            stats["reads"] += 1
        if wr:
            model.write(int(dut.in_data.value))   # asserts if model full
            stats["writes"] += 1
        if wr and rd:
            stats["both"] += 1          # coverage: simultaneous read+write
```

And in the test:

```python
stats = {"reads": 0, "writes": 0, "both": 0}
cocotb.start_soon(scoreboard(dut, depth, stats))
...
while stats["reads"] < n_items:
    await RisingEdge(dut.clk)
dut._log.info(f"coverage: {stats}")
assert stats["both"] > 0, "never saw a simultaneous read and write; strengthen stimulus"
```

Note the order of `read` before `write` inside the same cycle. When both
happen, the read returns the **old** head, and the write appends after it.
If you write first and the FIFO had one entry, the model would still pop
the right item, but if the FIFO were empty and the DUT (wrongly) passed the
written data straight through, the model would agree with the bug. Doing
the read first from the model's point of view makes the model reject that
case, which is what the specification says.

### 9.4 Why the driver samples `in_ready` on the falling edge

The driver must know whether the item it presented was taken at the rising
edge. `in_ready` is a combinational function of the pointers, which change
at that same edge. Reading it 1 ns after the edge gives the *new* value,
which is wrong. Reading it on the preceding falling edge gives the value
that was stable when the edge arrived, which is the value the DUT used.
This is exactly the kind of one-cycle subtlety that makes handshake
verification hard, and it is why the monitors sample on `FallingEdge` too.

---

## 10. Randomised tests

Python's `random` module is the stimulus generator.

```python
random.randrange(256)                  # 0..255
random.choice([0x00, 0xFF, 0x80, 0x7F])  # pick from a corner-case list
random.random() < 0.3                  # a 30 percent event
random.shuffle(lst)
random.getrandbits(32)
```

Constrained random by construction:

```python
def random_address():
    # 70 percent within the first 1 KB, aligned to 4, never in reserved 0xF000..0xFFFF
    while True:
        if random.random() < 0.7:
            a = random.randrange(0, 1024, 4)
        else:
            a = random.randrange(0, 1 << 16, 4)
        if not (0xF000 <= a <= 0xFFFF):
            return a
```

**Seeds.** cocotb sets Python's `random` seed from the `RANDOM_SEED`
environment variable if given, and prints the seed it used at the top of
every log. To reproduce: `make RANDOM_SEED=1234567890`. The test above also
draws and logs its own seed, which is belt and braces; either is fine as
long as the seed is in the log.

**Mixing directed and random.** Start every random stream with the corner
values, then go random:

```python
stimulus = [0x00, 0xFF, 0x80, 0x7F, 0x01] + [random.randrange(256) for _ in range(195)]
```

---

## 11. Verifying an ALU against a Python reference model

A small ALU is the clearest example of the reference model idea, because
the reference is Python's own arithmetic.

```verilog
// alu.v
module alu (
    input  wire [7:0] a,
    input  wire [7:0] b,
    input  wire [2:0] op,
    output reg  [7:0] y,
    output wire       zero
);
    always @(*) begin
        case (op)
            3'd0: y = a + b;
            3'd1: y = a - b;
            3'd2: y = a & b;
            3'd3: y = a | b;
            3'd4: y = a ^ b;
            3'd5: y = a << b[2:0];
            3'd6: y = a >> b[2:0];
            3'd7: y = $signed(a) >>> b[2:0];
            default: y = 8'h00;
        endcase
    end
    assign zero = (y == 8'h00);
endmodule
```

```python
# test_alu.py
import random
import cocotb
from cocotb.triggers import Timer

MASK = 0xFF

def ref_alu(a, b, op):
    """Reference model written from the ALU spec table."""
    sh = b & 7
    if op == 0: return (a + b) & MASK
    if op == 1: return (a - b) & MASK
    if op == 2: return a & b
    if op == 3: return a | b
    if op == 4: return a ^ b
    if op == 5: return (a << sh) & MASK
    if op == 6: return a >> sh
    if op == 7:
        sa = a - 256 if a & 0x80 else a          # interpret as signed
        return (sa >> sh) & MASK                 # Python >> on negatives is arithmetic
    raise ValueError(op)


@cocotb.test()
async def test_alu_random(dut):
    seed = random.randrange(1 << 30)
    random.seed(seed)
    dut._log.info(f"seed {seed}")

    corners = [0x00, 0x01, 0x7F, 0x80, 0xFF]
    vectors = [(a, b, op) for a in corners for b in corners for op in range(8)]
    vectors += [(random.randrange(256), random.randrange(256), random.randrange(8))
                for _ in range(2000)]

    errors = []
    for a, b, op in vectors:
        dut.a.value = a
        dut.b.value = b
        dut.op.value = op
        await Timer(1, unit="ns")          # combinational settle
        got = int(dut.y.value)
        exp = ref_alu(a, b, op)
        if got != exp:
            errors.append(f"op={op} a=0x{a:02x} b=0x{b:02x} got=0x{got:02x} exp=0x{exp:02x}")
        if (int(dut.zero.value) == 1) != (exp == 0):
            errors.append(f"zero flag wrong for op={op} a={a} b={b}")
    assert not errors, f"{len(errors)} mismatches, first:\n" + "\n".join(errors[:5])
```

Notice the ALU has no clock, so the test uses only `Timer`. Also notice
that the trickiest line in the model is op 7, the arithmetic shift, where
Python's `>>` on a negative integer happens to do the right thing but only
if you convert to a signed value first. Writing this line forces you to
read the specification carefully, which is the point.

---

## 12. Reading waveforms after a failure

When an assertion fails, the message tells you *what* went wrong. The
waveform tells you *why*.

**Method 1: `WAVES=1`.** With Icarus, `make WAVES=1` makes cocotb generate
a tiny extra Verilog module that calls `$dumpfile`/`$dumpvars` on the top
level, and writes `sim_build/<toplevel>.fst` (older versions: `.vcd`).
Open it with `gtkwave sim_build/fifo.fst`. With Verilator, `WAVES=1` adds
`--trace` and produces `dump.vcd` (or `.fst`) in the run directory.

**Method 2: dump from the RTL.** More control, works everywhere:

```verilog
`ifdef COCOTB_SIM
initial begin
    $dumpfile("fifo.vcd");
    $dumpvars(0, fifo);      // 0 = all levels below this module
end
`endif
```

cocotb defines `COCOTB_SIM` when it compiles the design, so this block is
invisible to synthesis.

**Method 3: log the simulation time in every failure message.** Then you
know where to put the cursor:

```python
from cocotb.utils import get_sim_time
t = get_sim_time("ns")
assert got == exp, f"@{t}ns mismatch got={got} exp={exp}"
```

See `05-debugging-and-waveforms.md` for how to read the waveform once you
have it.

---

## 13. Logging

Every handle has a logger: `dut._log.info("...")`. There is also the
module-level `cocotb.log` and, in 2.0, `cocotb.logging`. Levels are the
standard Python ones: `debug`, `info`, `warning`, `error`.

```python
dut._log.info(f"wrote 0x{x:02x} at {get_sim_time('ns')} ns")
dut._log.setLevel(logging.DEBUG)
```

The environment variable `COCOTB_LOG_LEVEL=DEBUG` turns on debug output for
everything, including cocotb's own scheduler, which is very noisy but
useful when you suspect your coroutines are not waking when you think.

Do not use `print`. It works, but it has no timestamp and goes to a
different stream than the log, so lines appear out of order.

---

## 14. Running with pytest

The Makefile is fine for one directory. For a project with many blocks,
cocotb provides a Python runner so that `pytest` can discover and run
everything.

```python
# test_runner.py  (cocotb 2.0: cocotb_tools.runner; 1.8/1.9: cocotb.runner)
import os
from pathlib import Path
from cocotb_tools.runner import get_runner

def test_counter_runner():
    sim = os.getenv("SIM", "icarus")
    here = Path(__file__).resolve().parent
    runner = get_runner(sim)
    runner.build(
        sources=[here / "counter.v"],
        hdl_toplevel="counter",
        parameters={"WIDTH": 8},
        waves=True,
    )
    runner.test(hdl_toplevel="counter", test_module="test_counter")
```

Then `pytest -v test_runner.py`. Each block gets one such function; pytest
runs them, reports pass or fail, and can run them in parallel with
`pytest -n 4` if `pytest-xdist` is installed. Inside, cocotb still runs the
`@cocotb.test()` functions the same way as with `make`.

Parameters are passed with `parameters={...}`; this is how you run the
same test with `DEPTH=2`, `DEPTH=16`, and so on, using `pytest.mark.parametrize`.

---

## 15. Common errors and fixes

| Symptom                                                        | Cause and fix |
|----------------------------------------------------------------|---------------|
| `ModuleNotFoundError: No module named 'test_counter'`          | `MODULE` name is wrong or the Python file is not in the directory `make` runs from. Set `PYTHONPATH` or fix `MODULE`. |
| `Failed to find top-level module 'counter'`                    | `TOPLEVEL` must be the module name, not the file name. Check for a typo and that the file is in `VERILOG_SOURCES`. |
| `AttributeError: 'counter' object has no attribute 'cnt'`      | Signal name typo, or the signal was optimised away (Verilator) or is inside a generate block. Print `dir(dut)` or use `dut._discover_all()`. |
| `ValueError: Unresolvable bit in binary string: 'xxxxxxxx'`    | You called `int()` on a signal with X bits. Usually the DUT was not reset, or an input was never driven. Check `str(sig.value)` and see section 6.2. |
| Test finishes instantly with no output                         | A test coroutine without any `await`; or you forgot `@cocotb.test()`. |
| `RuntimeWarning: coroutine 'foo' was never awaited`            | You called `foo()` and did not `await` it or `start_soon` it. |
| Test hangs forever                                             | Waiting for an edge on a signal that never changes (clock not started, or waiting on `ready` that the DUT never asserts). Add `timeout_time`. |
| Values read 1 cycle off from what you expect                   | The read-after-edge problem, section 6.4. Pick one sampling convention. |
| Writing a signal seems to have no effect                       | You wrote a DUT output or an internally driven wire. Only write inputs and `reg`s. Or you wrote it and then overwrote it before an `await`. |
| `Timer` with 0 or negative time                                | `Timer(0)` is not allowed; use `await ReadOnly()` or `await NullTrigger()` if you just want to yield. |
| Different results between Icarus and Verilator                 | Verilator is 2-state (no X). A design relying on X in RTL will differ. Also, delta-cycle ordering at the clock edge differs; use the sampling conventions above. |
| `units` deprecation warning                                    | cocotb 2.0 renamed the keyword to `unit`. |
| Slow simulation                                                | Every `.value` access is a VPI call. Read signals once per cycle into locals; use Verilator for long tests. |
| `make` cannot find `cocotb-config`                             | The virtual environment is not activated, or cocotb was installed for a different Python. |

---

## 16. Pitfalls

1. **Simulation time is shared between tests.** Signals keep their values
   from the previous test. Always reset at the start of each test. Do not
   assume `count` is 0 just because the previous test ended.

2. **Reading at the edge.** Without a consistent sampling convention you
   will see off-by-one-cycle mismatches that come and go between
   simulators. Section 6.4.

3. **A scoreboard that compares at the end only checks order.** To check
   flags and timing, compare every cycle (section 9.3).

4. **Copying the reference model from the RTL.** The ALU model in section
   11 is written from the operation table. If you had translated the Verilog
   `case` line by line, a wrong shift amount width (`b[2:0]` versus `b[3:0]`)
   would be wrong in both.

5. **Forgetting `timeout_time`.** A DUT that never asserts `ready` makes
   the test wait forever, and the regression job waits with it.

6. **Random without a logged seed.** Section 10.

7. **`print` instead of `dut._log`.** Unordered output with no timestamps.

8. **Writing to `.value` without `await` afterwards.** The final writes of
   a test may never be applied if the test returns immediately. Add
   `await RisingEdge(dut.clk)` before returning if it matters.

---

## 17. Exercises

### Easy

**E1.** In `test_counts_when_enabled`, what happens if you delete the line
`await Timer(1, unit="ns")`? Explain using section 6.4.

*Answer.* The read of `count` happens at the same instant as the rising
edge, before the DUT's non-blocking assignment has been applied. You read
the old value, so on the first iteration you get 0 when expecting 1, and
the assertion fails with "cycle 1: got 0". (On Verilator the ordering can
differ and the test might pass, which is worse: it would be
simulator-dependent.)

**E2.** Write a cocotb test for the counter that checks the value after
reset is 0 **even if `en` is high during reset**.

*Answer.*

```python
@cocotb.test()
async def test_reset_with_en_high(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="ns").start())
    dut.en.value = 1
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 3)
    await Timer(1, unit="ns")
    assert int(dut.count.value) == 0
    dut.rst_n.value = 1
```

**E3.** What does `@cocotb.test(expect_fail=True)` mean and give one
legitimate use.

*Answer.* The test is considered passed only if it raises a failure. Use:
introduce a deliberate bug (say, change `a + b` to `a | b` in the ALU) and
mark the random ALU test `expect_fail=True` to confirm that the testbench
actually catches that bug. This is manual mutation testing and is the
fastest way to prove a checker is not a no-op.

### Medium

**M1.** Extend the ALU test with a coverage dictionary that counts how many
times each `op` was tested and how many times `zero` was 1 for each op.
Fail the test if any op was tested fewer than 50 times or if `zero == 1`
was never seen for op 1 (subtract).

*Answer.*

```python
from collections import Counter
op_count = Counter()
zero_count = Counter()
...
    op_count[op] += 1
    if exp == 0:
        zero_count[op] += 1
...
for op in range(8):
    assert op_count[op] >= 50, f"op {op} only tested {op_count[op]} times"
assert zero_count[1] > 0, "never saw a - b == 0; add a == b vectors"
```

With 2000 random vectors, each op gets about 250. `a - b == 0` happens when
`a == b`, which the corner list guarantees (for example 0x7F, 0x7F). If you
remove the corner list, random alone gives `a == b` about 1 in 256 times
per op, so about 1 hit per op, which is fragile; that is what the check is
for.

**M2.** The FIFO testbench in section 9 sets `gap_prob=0.3` and
`ready_prob=0.5`. Which combination of these two would you use to make the
FIFO spend most of its time **full**, and which to keep it mostly
**empty**? Explain why hitting both regimes matters.

*Answer.* Mostly full: `gap_prob=0.0` (writes every cycle) and
`ready_prob=0.1` (reads rarely). Mostly empty: `gap_prob=0.8` and
`ready_prob=1.0`. The full regime exercises `in_ready` deassertion and the
wrap of `wr_ptr` against a nearly stationary `rd_ptr`; the empty regime
exercises `out_valid` deassertion and the case where a write and a read
happen with exactly one entry. Bugs in the full/empty comparison logic
(the extra pointer bit) only show up when the pointers are at those
extremes. A single medium setting can run for thousands of cycles without
ever being full. Parameterise the test and run all three.

**M3.** Modify `InputDriver` so that it violates the protocol on purpose:
drop `in_valid` one cycle after asserting it, before `in_ready` was seen.
Then write a monitor that detects this violation and raises. Why is such a
"bad driver" useful?

*Answer.* Driver change: after setting `in_valid = 1`, `await RisingEdge`,
then set `in_valid = 0` unconditionally. Monitor:

```python
async def valid_stability_monitor(dut):
    prev_valid, prev_ready, prev_data = 0, 1, None
    while True:
        await FallingEdge(dut.clk)
        v, r, d = int(dut.in_valid.value), int(dut.in_ready.value), int(dut.in_data.value)
        if prev_valid and not prev_ready:
            assert v == 1, "in_valid dropped before in_ready"
            assert d == prev_data, "in_data changed while waiting for in_ready"
        prev_valid, prev_ready, prev_data = v, r, d
```

A bad driver is useful because the monitor is also code and can have bugs.
Running the monitor against a driver known to be wrong confirms the monitor
detects it. Later, the same monitor is pointed at the DUT's *output* side
to check that the DUT itself obeys the rule (`out_valid` must not drop
before `out_ready`).

### Hard

**H1.** Write a cocotb test for the FIFO that applies reset in the middle
of traffic (after a random number of cycles between 20 and 100), then
checks that the FIFO is empty, and that traffic after the reset is
delivered correctly. What must the scoreboard do on reset, and what is the
risk if the monitors do not observe `rst_n`?

*Answer.* The test: start the usual tasks, `await ClockCycles(dut.clk,
random.randrange(20, 100))`, call `reset(dut)`, then continue sending a new
stimulus list and check it. The scoreboard must clear the model on reset
(the version in section 9.3 does: `model.items.clear()` when `rst_n == 0`).
It must also discard any item the driver was in the middle of presenting,
since the driver's outstanding item was not accepted; the simplest way is
to cancel the driver task and create a fresh one after reset. If the
monitors do not look at `rst_n`, they may record a "read" during the reset
cycles because `out_valid` may be 1 for a cycle before the pointers clear,
and the scoreboard would then report a false underflow. This is why the
monitors in section 9.2 check `rst_n == 1`.

**H2.** A colleague says: "cocotb is slow, so we should write the driver in
Verilog and only keep the checker in Python." Design the split. Which
component boundary from the testbench architecture would you cut at, what
crosses the boundary, and what do you lose?

*Answer.* Cut between the stimulus generator and the driver: keep stimulus
selection and all checking in Python, move the pin-level driver (the
valid/ready loop) into a Verilog task inside a wrapper module around the
DUT. Python writes an item into a small register interface in the wrapper
(`item_data`, `item_go`) and awaits an `item_done` edge. The driver task
in Verilog performs the handshake at full simulator speed. What crosses the
boundary is one transaction per item instead of several signal accesses per
cycle, so VPI traffic drops by roughly the average handshake length. What
you lose: the driver is now in a language with no test framework, so
driver bugs are harder to unit test; the wrapper must be kept in sync with
the DUT ports; and pytest can no longer parametrise driver behaviour
without recompiling. This is a realistic industry trade-off; teams
typically keep a pure-Python driver for bring-up and switch to the hybrid
only when regression time forces it.

---

## 18. Where this shows up in a real chip

cocotb is used in production at a growing number of companies, especially
for blocks where the reference model already exists in Python or C: image
processing pipelines (the reference is `numpy`), cryptographic cores (the
reference is `hashlib` or `pycryptodome`), digital signal processing (the
reference is `scipy`), and RISC-V cores (the reference is a Python or C
instruction set simulator driven through cocotb). Open source silicon
projects such as those taped out through Tiny Tapeout and many OpenTitan
sub-blocks use cocotb tests as their regression, run in continuous
integration on every pull request with Icarus or Verilator. The pattern in
section 9, a driver task, a monitor task, a cycle-accurate scoreboard
holding a Python model, and a random consumer, is exactly what a
professional cocotb environment looks like, just with more interfaces and
more checks. When you later meet UVM (see `04-uvm-and-formal.md`), you
will recognise every one of these components under a different name.
