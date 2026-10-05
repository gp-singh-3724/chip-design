# SystemVerilog for verification

**What you will learn**
- The parts of SystemVerilog that exist only for testbenches: classes,
  constrained randomisation, mailboxes, interfaces, clocking blocks.
- How to build a layered transaction-level testbench by hand, without UVM,
  for a small register bus, complete and explained.
- Functional coverage with `covergroup`, `coverpoint`, bins, and `cross`.
- Assertions: immediate and concurrent, SystemVerilog Assertions (SVA)
  sequences and properties, with ten worked examples for a FIFO and a
  handshake.
- What Icarus Verilog and Verilator do and do not support, and what the
  commercial simulators add.

**Prerequisites**
- `01-why-verification.md` (testbench architecture) and `02-cocotb.md`
  (the same architecture in Python; this document shows it in SV).
- Verilog modules, `always @(posedge clk)`, non-blocking assignment, tasks
  and functions.
- Some object-oriented programming (a Python class with methods is enough).

---

## 1. Why SystemVerilog grew a second half

Verilog-2001 was designed to describe hardware. Its testbench features
(`initial`, `#delay`, `$display`, `$random`) were an afterthought. When
chips got large enough that verification became the dominant cost (see
`01-why-verification.md`), the industry needed:

- **Data structures** to hold transactions, queues of expected results,
  lookup tables of addresses.
- **Object-oriented code** so that a driver written for one project can be
  extended, not rewritten, for the next.
- **Random stimulus with constraints**, built into the language, so that
  the solver handles "address must be aligned and in range and not
  reserved" instead of a rejection loop.
- **Functional coverage** as a language feature, so the simulator collects
  and merges it.
- **Assertions** that describe temporal behaviour ("if request, then grant
  within 4 cycles") in one line, checked every cycle.

SystemVerilog (IEEE 1800, first in 2005) added all of these on top of
Verilog. The design half of SystemVerilog (`logic`, `always_ff`, packed
structs, interfaces) is synthesisable. The verification half (everything in
this document) is not synthesisable and is not meant to be.

A warning before you start: **most of the verification half is not
supported by Icarus Verilog**, and only partly by Verilator. Section 12
has the table. The examples here are written for a full SystemVerilog
simulator; where an Icarus-compatible alternative exists, it is shown.

---

## 2. Classes

A class bundles data and the methods that act on it. In verification the
central class is the **transaction**: one abstract operation on an
interface.

```systemverilog
class bus_txn;
    bit        we;        // 1 = write, 0 = read
    bit [3:0]  addr;
    bit [7:0]  wdata;
    bit [7:0]  rdata;     // filled in by the monitor for reads

    function new(bit we = 0, bit [3:0] addr = 0, bit [7:0] wdata = 0);
        this.we    = we;
        this.addr  = addr;
        this.wdata = wdata;
    endfunction

    function string to_str();
        return $sformatf("%s addr=%0h wdata=%02h rdata=%02h",
                         we ? "WR" : "RD", addr, wdata, rdata);
    endfunction

    function bus_txn copy();
        bus_txn t = new(we, addr, wdata);
        t.rdata = rdata;
        return t;
    endfunction
endclass
```

Using it:

```systemverilog
bus_txn t;              // a handle; null until you call new
t = new(1, 4'h3, 8'hAB);
$display("%s", t.to_str());
```

Key points, especially if you come from Python:

- `bit` is a 2-state type (0 or 1, never X). Use it in testbench data;
  use `logic` where X matters (DUT signals).
- A class variable is a **handle** (a reference). `t2 = t` makes two
  handles to one object. To duplicate, write a `copy()` method as above.
- `new` is the constructor. Default arguments are allowed.
- Inheritance: `class err_txn extends bus_txn;` and `super.new(...)`.
  Methods declared `virtual` can be overridden and are called by the
  runtime type of the handle, which is what lets a testbench swap in a
  modified driver without editing the environment.

Icarus 12 supports basic classes: `new`, members, methods, `extends`,
`virtual`. It does not support parameterised classes fully, nor the
randomisation features in the next section.

---

## 3. Randomisation

### 3.1 `rand`, `randc`, and `randomize()`

```systemverilog
class bus_txn;
    rand bit        we;
    rand bit [3:0]  addr;
    rand bit [7:0]  wdata;
    randc bit [1:0] tag;       // cyclic: 0,1,2,3 in random order, then repeat
    bit [7:0]       rdata;     // not rand: filled by the monitor
    ...
endclass

bus_txn t = new();
if (!t.randomize()) $fatal(1, "randomize failed");
```

`randomize()` assigns new random values to every `rand` and `randc`
member, subject to the constraints. It returns 1 on success and 0 if the
constraints cannot be satisfied. Always check the return value; a silently
failed randomize leaves the old values and your test proceeds with stale
data.

`randc` ("random cyclic") is for variables where you want every value once
before any repeats, like a permutation. It is ideal for "visit every
address once in random order".

### 3.2 Constraint blocks

```systemverilog
class bus_txn;
    rand bit        we;
    rand bit [3:0]  addr;
    rand bit [7:0]  wdata;

    constraint c_addr_valid { addr inside {[0:5]}; }         // only 6 registers
    constraint c_mostly_writes { we dist { 1 := 7, 0 := 3 }; } // 70% writes
    constraint c_no_reserved { addr != 4'h5 || we == 0; }     // reg 5 is read only
    constraint c_data_corners {
        wdata dist { 8'h00 := 1, 8'hFF := 1, 8'h80 := 1, [8'h01:8'hFE] :/ 7 };
    }
endclass
```

Reading these:

- `inside {[0:5]}` restricts to a range or a list.
- `dist { 1 := 7, 0 := 3 }` gives weights. `:=` assigns the weight to each
  value; `:/` divides the weight across the range. So `[8'h01:8'hFE] :/ 7`
  spreads a total weight of 7 across 254 values.
- Constraints are declarative: the solver finds values satisfying **all**
  of them at once. `addr != 5 || we == 0` is read as "if addr is 5 then it
  must be a read".
- Implication: `we -> (addr != 5);` means the same.
- `solve a before b;` guides the solver's ordering when one variable's
  distribution depends on another.

Constraints can be turned off: `t.c_mostly_writes.constraint_mode(0);`.
Variables can be frozen: `t.addr.rand_mode(0);`.

### 3.3 Inline constraints

For a directed-ish item inside a random test:

```systemverilog
// force a write to register 2 with any data
if (!t.randomize() with { we == 1; addr == 2; }) $fatal(1, "no solution");

// a read from the reserved register
if (!t.randomize() with { we == 0; addr == 5; }) $fatal(1, "no solution");
```

Inline constraints are added to the class constraints, not replacing them.
If your inline constraint contradicts a class constraint, `randomize`
returns 0.

### 3.4 Without a constraint solver (Icarus)

Icarus has no solver. The manual equivalent is a rejection loop:

```systemverilog
function void randomize_txn(bus_txn t);
    do begin
        t.we    = $urandom_range(9) < 7;          // 70% writes
        t.addr  = $urandom_range(5);
        t.wdata = $urandom;
    end while (t.we && t.addr == 5);              // reject writes to reg 5
endfunction
```

Verilator 5 supports `rand`, `randc`, class constraints, `inside`, `dist`,
and inline constraints, with a growing subset of the full language.

### 3.5 Seeds

Every simulator takes a seed on the command line (`+ntb_random_seed=`,
`-svseed`, `+verilator+seed+`). `$urandom` and `randomize()` derive from
it. Print it at time zero:

```systemverilog
initial $display("seed = %0d", $get_initial_random_seed()); // VCS/Xcelium
```

For portability, pass your own with `+seed=` and `$value$plusargs`, and
call `void'($urandom(seed))` once.

---

## 4. Mailboxes and semaphores

Testbench components run as parallel processes (`fork ... join`, or one
`initial` per component). They need to pass data to each other safely.

### 4.1 Mailbox

A mailbox is a FIFO between processes with blocking `get`.

```systemverilog
mailbox #(bus_txn) gen2drv = new();     // unbounded; new(4) limits to 4 items

// producer
gen2drv.put(t);                          // blocks only if bounded and full

// consumer
gen2drv.get(t);                          // blocks until an item exists
if (gen2drv.try_get(t)) ...              // non-blocking variant
gen2drv.peek(t);                         // look without removing
n = gen2drv.num();
```

The `#(bus_txn)` makes it type-safe. Without it, a mailbox holds anything
and a type error becomes a run-time surprise.

The mailbox is the SV equivalent of `cocotb.queue.Queue` in
`02-cocotb.md`.

### 4.2 Semaphore

A semaphore is a counter of keys. `get(n)` blocks until `n` keys are
available and takes them; `put(n)` returns them. With one key it is a
mutex, used when two drivers share a bus:

```systemverilog
semaphore bus_lock = new(1);

task drive(bus_txn t);
    bus_lock.get(1);
    ... wiggle pins ...
    bus_lock.put(1);
endtask
```

### 4.3 Events

`event done;` with `-> done;` to trigger and `@done;` or
`wait(done.triggered);` to wait. Events are the lightest-weight
synchronisation and are supported everywhere including Icarus.

### 4.4 Queues (data structure, not synchronisation)

```systemverilog
bus_txn expected_q[$];          // dynamic queue
expected_q.push_back(t);
t = expected_q.pop_front();
n = expected_q.size();
```

Queues are the scoreboard's memory. Icarus supports them.

---

## 5. Interfaces, modports, clocking blocks, virtual interfaces, program blocks

### 5.1 Interfaces

An interface bundles the wires of a bus into one named thing so that
modules and the testbench connect to it by name instead of by 8 separate
ports.

```systemverilog
interface bus_if (input logic clk, input logic rst_n);
    logic       req;
    logic       we;
    logic [3:0] addr;
    logic [7:0] wdata;
    logic       ack;
    logic [7:0] rdata;

    // modports: which side drives what
    modport slave  (input  clk, rst_n, req, we, addr, wdata, output ack, rdata);
    modport master (output req, we, addr, wdata, input  clk, rst_n, ack, rdata);
endinterface
```

A DUT using it:

```systemverilog
module regfile (bus_if.slave bus);
    ...
    always_ff @(posedge bus.clk) ...
endmodule
```

And the top:

```systemverilog
module top;
    logic clk = 0, rst_n = 0;
    always #5 clk = ~clk;
    bus_if bus (.clk(clk), .rst_n(rst_n));
    regfile dut (.bus(bus));
    ...
endmodule
```

A **modport** is a view: `slave` says the DUT may drive `ack` and `rdata`
and only reads the rest. Connecting the wrong way is a compile error, which
is the point.

Icarus supports interfaces and modports (with `-g2012`) well enough for
this use.

### 5.2 Clocking blocks

A clocking block says *when* the testbench samples and drives signals
relative to a clock, solving the read-after-edge problem from
`02-cocotb.md` section 6.4 at the language level.

```systemverilog
interface bus_if (input logic clk, input logic rst_n);
    ...
    clocking cb @(posedge clk);
        default input #1step output #1ns;   // sample just before edge, drive 1ns after
        output req, we, addr, wdata;
        input  ack, rdata;
    endclocking
    modport tb (clocking cb, input clk, rst_n);
endinterface
```

In the testbench:

```systemverilog
@(bus.cb);                  // wait one clock
bus.cb.req   <= 1;          // driven 1 ns after the edge
bus.cb.addr  <= 4'h2;
@(bus.cb);
if (bus.cb.ack) ...         // value sampled just before this edge
```

`#1step` means "the last value before the edge", which is exactly the
value the DUT's flops used. This eliminates an entire class of race
conditions. Clocking blocks are not supported by Icarus and only partly
by Verilator.

### 5.3 Virtual interfaces

A class cannot contain a physical interface (interfaces are structural,
classes are dynamic). A **virtual interface** is a handle to one:

```systemverilog
class bus_driver;
    virtual bus_if vif;
    function new(virtual bus_if vif);
        this.vif = vif;
    endfunction
    task drive(bus_txn t);
        @(posedge vif.clk);
        vif.req   <= 1;
        vif.we    <= t.we;
        vif.addr  <= t.addr;
        vif.wdata <= t.wdata;
        @(posedge vif.clk);
        while (!vif.ack) @(posedge vif.clk);
        t.rdata = vif.rdata;
        vif.req <= 0;
    endtask
endclass
```

The driver class is now independent of where the interface lives; the top
passes `bus` in as `new(bus)`. This is how one driver class serves many
instances. Virtual interfaces are unsupported in Icarus; Verilator
supports them.

### 5.4 Program blocks

`program` is like `module` but its code runs in a later scheduling region
("reactive"), after all the design's `always` blocks in each time step.
The intent was to remove testbench-to-DUT races. In practice, clocking
blocks solve the same problem better, and most modern testbenches use
`module` for the top with classes inside; UVM does not use `program`
blocks. You will see them in older code. Icarus accepts the keyword.

---

## 6. A complete hand-written layered testbench

The DUT is a small register file behind a request/acknowledge bus. The
testbench has every component from `01-why-verification.md` section 6, in
plain SystemVerilog with no library.

### 6.1 The DUT

```systemverilog
// regfile.sv
module regfile (bus_if.slave bus);
    logic [7:0] regs [0:4];      // five read/write registers
    localparam  STATUS = 4'h5;   // register 5: read-only, returns write count
    logic [7:0] wr_count;

    always_ff @(posedge bus.clk) begin
        if (!bus.rst_n) begin
            bus.ack  <= 0;
            bus.rdata <= 0;
            wr_count <= 0;
            for (int i = 0; i < 5; i++) regs[i] <= 8'h00;
        end else begin
            bus.ack <= 0;
            if (bus.req && !bus.ack) begin       // one-cycle ack per request
                bus.ack <= 1;
                if (bus.we) begin
                    if (bus.addr <= 4) begin
                        regs[bus.addr] <= bus.wdata;
                        wr_count <= wr_count + 1;
                    end
                end else begin
                    if (bus.addr <= 4)           bus.rdata <= regs[bus.addr];
                    else if (bus.addr == STATUS) bus.rdata <= wr_count;
                    else                         bus.rdata <= 8'hEE;  // unmapped
                end
            end
        end
    end
endmodule
```

Protocol: master raises `req` with `we/addr/wdata` stable; slave responds
with `ack` for exactly one cycle, and `rdata` is valid in that cycle for a
read. Master must drop `req` after seeing `ack` (or hold it to issue the
next transaction; here we drop it).

### 6.2 The transaction

```systemverilog
// bus_txn.sv
class bus_txn;
    rand bit       we;
    rand bit [3:0] addr;
    rand bit [7:0] wdata;
    bit [7:0]      rdata;

    constraint c_addr  { addr inside {[0:6]}; }        // 0..4 valid, 5 status, 6 unmapped
    constraint c_mix   { we dist { 1 := 6, 0 := 4 }; }

    function string to_str();
        return $sformatf("%s a=%0h wd=%02h rd=%02h", we ? "WR" : "RD", addr, wdata, rdata);
    endfunction
endclass
```

### 6.3 The generator

```systemverilog
// generator.sv
class generator;
    mailbox #(bus_txn) out;
    int n;
    function new(mailbox #(bus_txn) out, int n);
        this.out = out; this.n = n;
    endfunction
    task run();
        for (int i = 0; i < n; i++) begin
            bus_txn t = new();
            if (!t.randomize()) $fatal(1, "randomize failed");
            out.put(t);
        end
    endtask
endclass
```

The generator knows nothing about pins. It produces `n` random
transactions into a mailbox.

### 6.4 The driver

```systemverilog
// driver.sv
class driver;
    virtual bus_if vif;
    mailbox #(bus_txn) in;
    function new(virtual bus_if vif, mailbox #(bus_txn) in);
        this.vif = vif; this.in = in;
    endfunction
    task run();
        vif.req <= 0;
        forever begin
            bus_txn t;
            in.get(t);
            @(posedge vif.clk);
            vif.req   <= 1;
            vif.we    <= t.we;
            vif.addr  <= t.addr;
            vif.wdata <= t.wdata;
            do @(posedge vif.clk); while (!vif.ack);
            vif.req <= 0;
            // random idle gap so back-to-back and gapped cases both occur
            repeat ($urandom_range(2)) @(posedge vif.clk);
        end
    endtask
endclass
```

### 6.5 The monitor

```systemverilog
// monitor.sv
class monitor;
    virtual bus_if vif;
    mailbox #(bus_txn) out;
    function new(virtual bus_if vif, mailbox #(bus_txn) out);
        this.vif = vif; this.out = out;
    endfunction
    task run();
        forever begin
            @(posedge vif.clk);
            if (vif.rst_n && vif.req && vif.ack) begin
                bus_txn t = new();
                t.we    = vif.we;
                t.addr  = vif.addr;
                t.wdata = vif.wdata;
                t.rdata = vif.rdata;
                out.put(t);
            end
        end
    endtask
endclass
```

The monitor samples at the clock edge where `ack` is high, which is when
the transaction completes. It reconstructs a `bus_txn` from pins. It is
entirely passive.

### 6.6 The scoreboard with reference model

```systemverilog
// scoreboard.sv
class scoreboard;
    mailbox #(bus_txn) in;
    bit [7:0] model_regs [0:4];
    bit [7:0] model_wr_count;
    int n_checked, n_errors;

    function new(mailbox #(bus_txn) in);
        this.in = in;
        foreach (model_regs[i]) model_regs[i] = 0;
        model_wr_count = 0;
    endfunction

    function bit [7:0] expected_read(bit [3:0] addr);
        if (addr <= 4)      return model_regs[addr];
        else if (addr == 5) return model_wr_count;
        else                return 8'hEE;
    endfunction

    task run();
        forever begin
            bus_txn t;
            in.get(t);
            n_checked++;
            if (t.we) begin
                if (t.addr <= 4) begin
                    model_regs[t.addr] = t.wdata;
                    model_wr_count++;
                end
            end else begin
                bit [7:0] exp = expected_read(t.addr);
                if (t.rdata !== exp) begin
                    n_errors++;
                    $error("[%0t] MISMATCH %s expected rd=%02h", $time, t.to_str(), exp);
                end
            end
        end
    endtask
endclass
```

The model is a plain array plus a counter, written from the specification
in section 6.1's prose, not from the RTL.

### 6.7 The environment and the top

```systemverilog
// env.sv
class env;
    generator  gen;
    driver     drv;
    monitor    mon;
    scoreboard sb;
    mailbox #(bus_txn) g2d = new();
    mailbox #(bus_txn) m2s = new();

    function new(virtual bus_if vif, int n);
        gen = new(g2d, n);
        drv = new(vif, g2d);
        mon = new(vif, m2s);
        sb  = new(m2s);
    endfunction

    task run();
        fork
            drv.run();
            mon.run();
            sb.run();
        join_none
        gen.run();                              // returns when all items are queued
        wait (g2d.num() == 0);                  // driver has taken everything
        repeat (20) @(posedge drv.vif.clk);     // let the last ack land
        $display("checked=%0d errors=%0d", sb.n_checked, sb.n_errors);
        if (sb.n_errors == 0) $display("PASS"); else $display("FAIL");
    endtask
endclass
```

```systemverilog
// tb_top.sv
`timescale 1ns/1ps
module tb_top;
    logic clk = 0, rst_n = 0;
    always #5 clk = ~clk;

    bus_if  bus (.clk(clk), .rst_n(rst_n));
    regfile dut (.bus(bus));

    env e;
    initial begin
        e = new(bus, 500);
        repeat (3) @(posedge clk);
        rst_n = 1;
        e.run();
        $finish;
    end
endmodule
```

`fork ... join_none` starts the three forever-running components and
continues immediately. The generator then runs in the foreground until it
has queued 500 items. The test ends when the driver has drained the
mailbox and a few cycles have passed.

### 6.8 Compile order and running

```
vcs -sverilog bus_if.sv bus_txn.sv generator.sv driver.sv monitor.sv \
    scoreboard.sv env.sv regfile.sv tb_top.sv
./simv +ntb_random_seed=42
```

Classes must be compiled before the files that use them, or put them in a
`package` and `import` it. Icarus cannot run this as written because of
`rand`/`randomize`, `mailbox`, and `virtual bus_if`. The Icarus port
replaces the mailbox with a queue plus an event, the virtual interface
with direct hierarchical references from tasks in `tb_top`, and
`randomize()` with the rejection loop from section 3.4. That port is
exercise M3.

---

## 7. Functional coverage

### 7.1 Covergroups

```systemverilog
class bus_cov;
    bus_txn t;
    covergroup cg;
        cp_we:   coverpoint t.we;
        cp_addr: coverpoint t.addr {
            bins regs[]  = {[0:4]};      // one bin per register
            bins status  = {5};
            bins unmapped = {6};
            illegal_bins bad = {[7:15]}; // constraint should never produce these
        }
        cp_data: coverpoint t.wdata {
            bins zero = {0};
            bins max  = {8'hFF};
            bins msb  = {[8'h80:8'hFE]};
            bins rest = {[8'h01:8'h7F]};
        }
        x_op_addr: cross cp_we, cp_addr {
            ignore_bins wr_status = binsof(cp_we) intersect {1} &&
                                    binsof(cp_addr) intersect {5};
        }
    endgroup

    function new();
        cg = new();
    endfunction

    function void sample(bus_txn t);
        this.t = t;
        cg.sample();
    endfunction
endclass
```

- A `coverpoint` records which values of an expression were seen.
- `bins` groups values. `regs[]` with brackets makes one bin per value.
- `illegal_bins` fails the test if hit. `ignore_bins` excludes from the
  percentage.
- `cross` records combinations. Here: was every register both written and
  read? Writing the status register is ignored because it is read-only and
  the vplan says so.

Hook it up in the monitor (or scoreboard): `cov.sample(t)` after each
transaction. At the end: `$display("coverage = %0.1f%%", cov.cg.get_coverage());`.

The simulator writes a coverage database; commercial tools merge databases
from many seeds and show a per-bin report. Icarus does not support
covergroups. Verilator parses them but does not implement functional
coverage; its `--coverage` gives line and toggle coverage.

### 7.2 Coverage without covergroups

For Icarus, functional coverage is a hand-maintained array of counters,
exactly as in the cocotb examples:

```systemverilog
int cov_op_addr [0:1][0:6];
...
cov_op_addr[t.we][t.addr]++;
...
foreach (cov_op_addr[w, a])
    if (cov_op_addr[w][a] == 0 && !(w == 1 && a == 5))
        $display("COVERAGE HOLE: we=%0d addr=%0d never seen", w, a);
```

---

## 8. Assertions

### 8.1 Immediate assertions

An immediate assertion is an `if` that fails the test:

```systemverilog
always @(posedge clk) begin
    assert (!(full && empty)) else $error("full and empty both set at %0t", $time);
end
```

It is evaluated where it sits, like procedural code. Icarus supports it
(`-g2012`). Verilator needs `--assert`.

### 8.2 Concurrent assertions and SVA

A concurrent assertion describes behaviour across clock cycles and is
evaluated every clock:

```systemverilog
property p_req_gets_ack;
    @(posedge clk) disable iff (!rst_n)
    req |-> ##[1:4] ack;
endproperty
assert property (p_req_gets_ack) else $error("no ack within 4 cycles");
```

Read: "at every rising edge (unless in reset), if `req` is high, then
somewhere 1 to 4 cycles later `ack` must be high."

Building blocks:

| Syntax            | Meaning                                                     |
|-------------------|-------------------------------------------------------------|
| `a |-> b`         | Overlapping implication: if `a` now, then `b` **now**       |
| `a |=> b`         | Non-overlapping: if `a` now, then `b` **next cycle** (same as `a |-> ##1 b`) |
| `##n`             | Delay of exactly `n` cycles                                 |
| `##[m:n]`         | Delay of between `m` and `n` cycles                         |
| `##[1:$]`         | Eventually (unbounded)                                      |
| `a[*n]`           | `a` true for `n` consecutive cycles                         |
| `a[*1:$]`         | `a` true for one or more cycles                             |
| `a throughout s`  | `a` stays true for the whole of sequence `s`                |
| `s1 ##1 s2`       | `s2` starts the cycle after `s1` ends                       |
| `$rose(a)`        | `a` was 0 last cycle and is 1 now                           |
| `$fell(a)`        | `a` was 1 last cycle and is 0 now                           |
| `$stable(a)`      | `a` has the same value as last cycle                        |
| `$past(a, n)`     | value of `a` `n` cycles ago (default 1)                     |
| `$onehot(v)`      | exactly one bit set                                         |
| `$onehot0(v)`     | at most one bit set                                         |
| `$countones(v)`   | number of set bits                                          |
| `disable iff (c)` | do not check while `c` is true (reset)                      |

A **sequence** is a named pattern; a **property** is a sequence or an
implication between sequences; `assert property` checks it.

```systemverilog
sequence s_handshake;
    req ##[1:4] ack;
endsequence

property p_no_double_ack;
    @(posedge clk) disable iff (!rst_n)
    ack |=> !ack;
endproperty
```

**Implication semantics.** If the antecedent (left side) is false, the
property is "vacuously true" and passes. That means an assertion whose
antecedent never occurs passes forever without checking anything, which is
why assertion coverage (did the antecedent ever fire?) is reported
separately.

### 8.3 Ten worked assertions

For a FIFO with `wr_en`, `rd_en`, `full`, `empty`, `count` (occupancy, width
`AW+1`), parameter `DEPTH`; and a valid/ready handshake with `valid`,
`ready`, `data`. All are inside a module or a checker with access to those
signals, clocked by `clk`, disabled in reset.

```systemverilog
`define CLK_RST @(posedge clk) disable iff (!rst_n)

// 1. Full and empty are mutually exclusive.
a1_not_both: assert property (`CLK_RST !(full && empty));

// 2. Empty exactly when count is zero.
a2_empty_def: assert property (`CLK_RST empty == (count == 0));

// 3. Full exactly when count is DEPTH.
a3_full_def: assert property (`CLK_RST full == (count == DEPTH));

// 4. A write without a read increments count by one on the next cycle.
a4_wr_inc: assert property (`CLK_RST
    (wr_en && !full && !(rd_en && !empty)) |=> count == $past(count) + 1);

// 5. A read without a write decrements count by one.
a5_rd_dec: assert property (`CLK_RST
    (rd_en && !empty && !(wr_en && !full)) |=> count == $past(count) - 1);

// 6. Simultaneous legal read and write leave count unchanged.
a6_both_same: assert property (`CLK_RST
    (wr_en && !full && rd_en && !empty) |=> $stable(count));

// 7. Count never exceeds DEPTH (an invariant, no implication needed).
a7_bound: assert property (`CLK_RST count <= DEPTH);

// 8. Handshake: once valid is raised it stays raised until ready.
a8_valid_hold: assert property (`CLK_RST
    (valid && !ready) |=> valid);

// 9. Handshake: data must not change while valid is waiting for ready.
a9_data_stable: assert property (`CLK_RST
    (valid && !ready) |=> $stable(data));

// 10. Liveness with a bound: a valid must be accepted within 16 cycles.
a10_accepted: assert property (`CLK_RST
    $rose(valid) |-> ##[0:15] (valid && ready));
```

Walking through a4: at a cycle where a write is enabled and the FIFO is
not full, and there is no simultaneous legal read, the property demands
that in the **next** cycle (`|=>`) `count` equals what it was in the
cycle of the write (`$past(count)`) plus one. `$past` is evaluated at the
time the consequent is checked, so `$past(count)` refers to the antecedent
cycle. This is the standard way to say "the register updated correctly".

Walking through a10: `$rose(valid)` is true in the first cycle `valid` is
high. From that cycle (`##0`) up to 15 cycles later, we require one cycle
where both are high. If 16 cycles pass without it, the assertion fails.
This catches a deadlocked consumer. The bound is the vplan's choice.

### 8.4 assume, assert, cover

```systemverilog
assume property (`CLK_RST !(wr_en && full));   // the environment promises this
assert property (`CLK_RST count <= DEPTH);     // the design must ensure this
cover  property (`CLK_RST full ##1 !full);     // we want to see this happen
```

- `assert`: a check on the DUT. Fails the test.
- `assume`: a constraint on the inputs. In simulation it is checked like an
  assert (if your testbench violates it, the test fails, blaming the
  testbench). In formal verification (`04-uvm-and-formal.md`) it restricts
  the inputs the tool explores. Both senses are the same statement: "the
  world outside promises this."
- `cover`: not a check. It records whether the sequence ever happened, and
  contributes to assertion coverage. "Did we ever go from full to not
  full?" A `cover` that never hits is a coverage hole.

### 8.5 Binding assertions to a DUT

You do not want assertions inside the RTL that goes to synthesis, and you
often cannot edit a third-party block. `bind` instantiates a checker module
inside another module, connecting to its internal signals, from outside:

```systemverilog
// fifo_sva.sv: a module containing only assertions
module fifo_sva #(parameter DEPTH = 4, parameter CW = 3) (
    input logic clk, rst_n, wr_en, rd_en, full, empty,
    input logic [CW-1:0] count
);
    `define CLK_RST @(posedge clk) disable iff (!rst_n)
    a1: assert property (`CLK_RST !(full && empty));
    a7: assert property (`CLK_RST count <= DEPTH);
    // ... the rest ...
endmodule

// in the testbench top, or a separate bind file:
bind fifo fifo_sva #(.DEPTH(DEPTH), .CW($bits(count))) u_sva (
    .clk(clk), .rst_n(rst_n), .wr_en(wr_en), .rd_en(rd_en),
    .full(full), .empty(empty), .count(count)
);
```

Every instance of `fifo` in the design now has a `u_sva` inside it, seeing
`fifo`'s internal `count` even though it is not a port. The RTL file is
untouched. This is how assertion IP is shipped alongside bus protocols
(AXI, APB, and so on) by the interface vendors.

Icarus does not support `bind`. Verilator supports `bind`.

---

## 9. What Icarus, Verilator, and commercial tools support

At the time of writing (Icarus 12, Verilator 5.03x). "Partial" means the
common cases work and corner cases may not. Check the release notes for
your version; both tools improve every release.

| Feature                                     | Icarus 12          | Verilator 5           | VCS / Xcelium / Questa |
|---------------------------------------------|--------------------|-----------------------|------------------------|
| `logic`, `always_ff`, packed structs, enums | Yes                | Yes                   | Yes                    |
| Interfaces and modports                     | Yes                | Yes                   | Yes                    |
| Queues, dynamic and associative arrays      | Yes                | Yes                   | Yes                    |
| `string`, `$sformatf`                       | Yes                | Yes                   | Yes                    |
| Classes (basic, inheritance, virtual)       | Partial            | Yes                   | Yes                    |
| Parameterised classes                       | No                 | Yes                   | Yes                    |
| `rand`/`randc`, `randomize()`, constraints  | No                 | Partial (growing)     | Yes, full solver       |
| `mailbox`, `semaphore`                      | No                 | Yes (with `--timing`) | Yes                    |
| `fork/join`, `join_any`, `join_none`        | Partial            | Yes (with `--timing`) | Yes                    |
| Virtual interfaces                          | No                 | Yes                   | Yes                    |
| Clocking blocks                             | No                 | Partial               | Yes                    |
| `program` blocks                            | Parsed             | Yes                   | Yes                    |
| Immediate assertions                        | Yes                | Yes (`--assert`)      | Yes                    |
| Concurrent assertions, `|->`, `##n`, `$past`| Very limited       | Partial (`--assert`)  | Yes, full SVA          |
| Sequences with `[*n]`, `throughout`, `intersect` | No            | Limited               | Yes                    |
| `bind`                                      | No                 | Yes                   | Yes                    |
| `covergroup`                                | No                 | Parsed, not collected | Yes, with GUI reports  |
| Code coverage                               | No                 | Yes (`--coverage`)    | Yes                    |
| 4-state (X/Z) simulation                    | Yes                | No (2-state)          | Yes                    |
| UVM                                         | No                 | Partial (in progress) | Yes                    |
| Gate-level with SDF timing                  | Yes                | No                    | Yes                    |

What the commercial tools add beyond the table:

- A **constraint solver** that handles large constraint sets, `solve
  before`, soft constraints, and reports which constraint failed.
- **Coverage databases** with merging across thousands of seeds, ranking of
  tests by coverage contributed, and a link from each vplan item to its
  coverpoints.
- **Full SVA** with a debugger that shows each assertion attempt as a
  waveform thread.
- **Speed** on large designs (though Verilator is often faster for 2-state
  RTL).
- **X-propagation modes** for gate-level and for finding reset bugs.
- **Support**, which is what companies pay for.

Practical advice for a self-learner: write your RTL in the synthesisable
subset that both Icarus and Verilator accept; write your testbenches in
cocotb (free, full featured); learn the SystemVerilog verification
constructs from this document so that you can read and write them at a
company where the commercial tools exist. If you want to run SVA at home,
Verilator with `--assert` covers the ten examples in section 8.3 with
minor rewrites, and SymbiYosys (`04-uvm-and-formal.md`) checks SVA
properties formally with open source tools.

---

## 10. Pitfalls

1. **Handles versus objects.** `t2 = t1` does not copy. Two components
   modifying "their own" transaction are modifying one object. Write a
   `copy()` and use it when a transaction crosses a mailbox that another
   component will mutate.

2. **Unchecked `randomize()`.** Returns 0 on contradiction and leaves old
   values. Wrap it: `if (!t.randomize()) $fatal(...)`.

3. **Vacuous assertions.** `a |-> b` with `a` never true passes forever.
   Add `cover property (a)` next to it, or check assertion coverage.

4. **`|->` versus `|=>`.** Off by one cycle in the consequent is the most
   common SVA mistake. Draw the waveform before writing the property.

5. **`$past` in the first cycle after reset.** `$past(x)` has no defined
   value in the very first cycle. `disable iff (!rst_n)` plus a reset that
   lasts at least one cycle avoids it.

6. **Race between testbench and DUT** when driving with blocking
   assignments at `posedge clk`. Use `<=` in the driver, or a clocking
   block, or drive on the negative edge.

7. **Forgetting `join_none`.** `fork` with plain `join` waits for all
   branches; a `forever` monitor never returns, and neither does your test.

8. **Constraints that contradict each other silently** across a class
   hierarchy. A derived class adding `addr < 4` to a base class with
   `addr inside {[4:7]}` makes every `randomize()` fail.

9. **Assertions in synthesised RTL.** Commercial synthesis tools ignore
   them, but some open source flows choke. Use `bind` or `ifdef` guards.

10. **Assuming Icarus can run it.** Compile early with your target tool.
    Section 9.

---

## 11. Exercises

### Easy

**E1.** Write a constraint block for `bus_txn` such that 50 percent of
reads target the status register (address 5) and writes never do.

*Answer.*

```systemverilog
constraint c_status {
    we -> addr != 5;
    (!we) -> addr dist { 5 := 1, [0:4] :/ 1 };
}
```

The first line forbids writes to 5. The second gives reads a 50/50 split
between address 5 and the five registers as a group.

**E2.** What is the difference between these two properties?

```systemverilog
p1: assert property (@(posedge clk) req |-> ack);
p2: assert property (@(posedge clk) req |=> ack);
```

*Answer.* `p1` requires `ack` in the **same** cycle as `req`. `p2`
requires `ack` in the cycle **after** `req`. For the register file in
section 6, whose ack arrives one cycle after `req` is seen, `p1` would
fail on every transaction and `p2` would pass (as long as the ack is
exactly one cycle later and `req` is held).

**E3.** The monitor in section 6.5 samples on `req && ack`. Why not on
`ack` alone?

*Answer.* The protocol says the slave may only ack in response to a
request, so `ack` without `req` is itself a protocol violation. Sampling
on both means a stray `ack` would not be recorded as a transaction and
would not corrupt the scoreboard; a separate assertion
(`ack |-> req`, or `ack |-> $past(req)` depending on the timing) should
catch the violation explicitly. Checking both is defence in depth.

### Medium

**M1.** Write a concurrent assertion for the register file: if a write to
register `k` (0 to 4) is acked, then a subsequent read of register `k`,
with no intervening write to `k`, must return the written data. Explain
why this is hard to express in SVA and what a scoreboard does better.

*Answer.* A direct SVA version needs a local variable to remember the data
and the address:

```systemverilog
property p_write_then_read;
    bit [3:0] a; bit [7:0] d;
    @(posedge clk) disable iff (!rst_n)
    (req && ack && we && addr <= 4, a = addr, d = wdata) |->
        ( !(req && ack && we && addr == a) throughout
          (##[1:$] (req && ack && !we && addr == a)) )
        |-> rdata == d;
endproperty
```

This is hard to read, and the `throughout` with an unbounded `##[1:$]`
creates an assertion thread per write that lives until the matching read,
which is expensive in simulation. It is also wrong if the same register
is written twice then read (the first thread's `throughout` correctly
dies, so actually it works, but reasoning about that took a paragraph). A
scoreboard holds the model register array and checks every read in two
lines. Rule: SVA for local temporal rules (handshakes, one-cycle
relationships); scoreboards for data integrity over long histories.

**M2.** Add functional coverage to the FIFO of `02-cocotb.md` section 9
in SystemVerilog: a covergroup sampled every clock with a coverpoint on
`count` (every value), a coverpoint on the operation (`idle`, `wr`, `rd`,
`both`), and a cross that ignores impossible combinations.

*Answer.*

```systemverilog
covergroup cg_fifo @(posedge clk);
    cp_count: coverpoint count { bins occ[] = {[0:DEPTH]}; }
    cp_op: coverpoint {wr_en && in_ready, out_ready && out_valid} {
        bins idle = {2'b00};
        bins wr   = {2'b10};
        bins rd   = {2'b01};
        bins both = {2'b11};
    }
    x_op_occ: cross cp_count, cp_op {
        ignore_bins wr_full  = binsof(cp_op.wr)   && binsof(cp_count) intersect {DEPTH};
        ignore_bins both_full= binsof(cp_op.both) && binsof(cp_count) intersect {DEPTH};
        ignore_bins rd_empty = binsof(cp_op.rd)   && binsof(cp_count) intersect {0};
        ignore_bins both_empty=binsof(cp_op.both) && binsof(cp_count) intersect {0};
    }
endgroup
```

The concatenation `{wr, rd}` makes a 2-bit value so that one coverpoint
captures the operation. The ignored bins are the ones the handshake makes
impossible; listing them explicitly documents that reasoning.

**M3.** Port the section 6 testbench to Icarus. List every construct that
must change and give the replacement.

*Answer.* (1) `rand`/`constraint`/`randomize()`: remove the qualifiers,
add the rejection-loop function of section 3.4. (2) `mailbox #(bus_txn)`:
replace with `bus_txn q[$]` in a shared scope plus an `event` to wake the
consumer, or simply have the driver loop `while (q.size() == 0) @(posedge
clk);`. (3) `virtual bus_if`: remove the class members; make `driver` and
`monitor` tasks inside `tb_top` that reference `bus.req` etc. directly, or
pass signals as task arguments. (4) `fork ... join_none`: Icarus supports
`join_none` in recent versions; if not, use three separate `initial`
blocks. (5) `$fatal(1, ...)`: supported. (6) `foreach`, queues,
`$sformatf`: supported. The classes for `bus_txn` and `scoreboard` can
stay as classes.

### Hard

**H1.** Write an SVA property for a round-robin arbiter with 4 request
inputs `req[3:0]` and 4 grant outputs `gnt[3:0]`: at most one grant per
cycle, a grant only to a requester, and no requester waits more than 4
cycles while continuously requesting. Then explain which of these three
you would trust simulation to check and which you would prefer formal.

*Answer.*

```systemverilog
a_onehot: assert property (`CLK_RST $onehot0(gnt));
a_gnt_implies_req: assert property (`CLK_RST (gnt & ~req) == 0);
generate for (genvar i = 0; i < 4; i++) begin : g_fair
    a_fair: assert property (`CLK_RST
        (req[i] && !gnt[i]) |-> ##[1:4] (gnt[i] || !req[i]));
end endgenerate
```

The third says: if requester `i` is requesting and not granted, then
within 1 to 4 cycles either it is granted or it stopped requesting. The
first two are single-cycle invariants; random simulation with a few
thousand cycles will almost certainly exercise them, and they are cheap.
The third is a bounded liveness property whose failure requires a specific
sequence (three other requesters continuously requesting, in an order that
starves `i`). Random stimulus may never produce that pattern; formal
(`04-uvm-and-formal.md`) will find it or prove it absent in seconds, and
arbiters are a textbook formal target for exactly this reason.

**H2.** The driver in section 6.4 and the monitor in section 6.5 both wait
on `@(posedge vif.clk)` and read `vif.ack`. The DUT updates `ack` with a
non-blocking assignment on the same edge. Explain precisely what each
component sees, whether there is a race, and how a clocking block would
change the answer.

*Answer.* At a rising edge, the DUT's `always_ff` schedules `ack <= 1` into
the NBA region. The driver and monitor processes, also woken by the edge,
run in the active region of the same time step, **before** the NBA
updates. So both read the **old** value of `ack` (the value during the
previous cycle). This is deterministic, not a race: the standard guarantees
active-region reads happen before NBA updates for processes triggered by
the same event. The consequence is that the driver sees `ack` one cycle
after the DUT raised it, which is why the loop `do @(posedge) while
(!ack)` works: it exits on the edge after the one where `ack` rose. The
monitor likewise records the transaction on the edge after the DUT set
`ack`, at which point `rdata` (also NBA-updated) is stable and correct. A
race **would** exist if the driver wrote `vif.req = 1` with a blocking
assignment at the edge: the DUT's `always_ff` might or might not see the
new `req` in that same edge depending on process ordering. Using `<=` in
the driver avoids it. A clocking block with `input #1step` makes the
sampled value explicitly "just before the edge", and `output #1ns` makes
drives land after the edge, so the same behaviour is obtained but stated
in the interface rather than relying on the reader knowing the scheduling
regions.

---

## 12. Where this shows up in a real chip

Every commercial digital verification team writes SystemVerilog testbenches
of the shape in section 6, almost always wrapped in UVM (`04-uvm-and-formal.md`)
which standardises the names and the plumbing. The transaction class, the
constraints, the covergroup, and the bound assertion module are the four
artefacts a verification engineer produces for each interface, and they
are reviewed against the vplan. Bus protocol assertion packages
(for AXI, AHB, APB, PCIe) are bought or downloaded and `bind`-ed to every
instance in the chip; when a full-chip simulation fails, the first thing
the on-call engineer looks at is which bound assertion fired first, because
it names the interface and the rule broken. Functional coverage numbers
from thousands of overnight seeds are merged and shown on a dashboard,
and the tapeout signoff meeting walks through the crosses that are below
target. If you interview for a verification role, expect to be asked to
write a constraint, a covergroup, and an SVA property for a handshake on a
whiteboard, which is exactly sections 3, 7, and 8 of this document.
