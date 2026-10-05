# UVM and formal verification

**What you will learn**
- What the Universal Verification Methodology (UVM) is, why it exists, and
  how its class hierarchy, phases, configuration database, factory, and
  TLM ports fit together.
- A complete minimal UVM testbench for an adder, file by file.
- How a real industry UVM environment is organised.
- What formal verification is, how bounded model checking and k-induction
  work, and how to prove a property about a counter with SymbiYosys.
- Where formal is used in industry and where it breaks down.

**Prerequisites**
- `03-systemverilog-verification.md` (classes, virtual interfaces,
  mailboxes, assertions). UVM is built entirely from those parts.
- `01-why-verification.md` for the testbench architecture and the idea of
  a reference model.
- For the formal section: SystemVerilog immediate assertions and `$past`.

---

## Part A: UVM

## 1. Why UVM exists

By 2010 every company had its own SystemVerilog testbench framework with
its own names for the driver, the monitor, the environment. Engineers
moving between companies had to relearn everything, and verification IP
(a ready-made testbench for a standard bus, sold by a vendor) could not
plug into anyone's environment.

UVM is a class library, standardised as IEEE 1800.2, that fixes the
**names**, the **plumbing**, and the **lifecycle** of testbench
components. It does not add any new capability to SystemVerilog. What it
adds is agreement. A UVM driver from company A works in company B's
environment because both use `uvm_driver`, `uvm_sequencer`, and the same
phases.

If you understood the hand-written testbench in
`03-systemverilog-verification.md` section 6, you already understand UVM.
The table maps one to the other:

| Hand-written (03 doc)        | UVM class                | What changed                          |
|------------------------------|--------------------------|---------------------------------------|
| `bus_txn` class              | `uvm_sequence_item`      | Gets `print`, `copy`, `compare` for free |
| `generator`                  | `uvm_sequence`           | Runs on a sequencer; can be layered   |
| mailbox gen to driver        | `uvm_sequencer`          | Arbitrates between several sequences  |
| `driver`                     | `uvm_driver`             | Pulls items with `seq_item_port`      |
| `monitor`                    | `uvm_monitor`            | Publishes with an analysis port       |
| driver + monitor for one bus | `uvm_agent`              | Standard container with active/passive mode |
| `scoreboard`                 | `uvm_scoreboard`         | Subscribes to analysis ports          |
| `env`                        | `uvm_env`                | Builds agents and scoreboard          |
| `tb_top` initial block       | `uvm_test`               | Chooses the env and sequences; selected by `+UVM_TESTNAME` |
| `new(...)` arguments         | `uvm_config_db`          | Configuration by name, not by constructor |
| `drv = new(...)`             | factory `::type_id::create` | Allows type override from the test |

---

## 2. The class hierarchy

```
   uvm_void
     +-- uvm_object                (data: transient things)
     |     +-- uvm_transaction
     |     |     +-- uvm_sequence_item      <-- your transaction
     |     +-- uvm_sequence_base
     |     |     +-- uvm_sequence           <-- your stimulus generator
     |     +-- uvm_report_object
     |           +-- uvm_component     (structure: things that exist for the whole sim)
     |                 +-- uvm_driver             <-- your driver
     |                 +-- uvm_monitor            <-- your monitor
     |                 +-- uvm_sequencer          <-- usually used as-is
     |                 +-- uvm_agent              <-- container: sequencer+driver+monitor
     |                 +-- uvm_scoreboard         <-- your checker
     |                 +-- uvm_subscriber         <-- coverage collector
     |                 +-- uvm_env                <-- container: agents+scoreboard
     |                 +-- uvm_test               <-- top of the class tree
```

Two big families:

- **`uvm_object`** is for data. A transaction is created, sent, checked,
  and discarded. Thousands per test.
- **`uvm_component`** is for structure. A driver is built once at the
  start, has a place in the hierarchy (a parent, a name such as
  `uvm_test_top.env.agent.driver`), and lives until the end. Components
  participate in phases; objects do not.

The structural tree for the adder testbench in section 6 looks like:

```
   uvm_test_top            (adder_test)
     +-- env                (adder_env)
           +-- agent        (adder_agent)
           |     +-- sequencer
           |     +-- driver
           |     +-- monitor
           +-- scoreboard   (adder_scoreboard)
```

---

## 3. Phases

Every component goes through the same phases in the same order. UVM calls
the phase methods on every component in the tree; you override the ones
you need.

```
   build_phase        top-down: create children, read config
        |
   connect_phase      bottom-up: connect TLM ports, assign virtual interfaces
        |
   end_of_elaboration_phase
        |
   start_of_simulation_phase
        |
   run_phase          (task, consumes time) all components run in parallel
        |               sub-phases: reset, configure, main, shutdown
   extract_phase
        |
   check_phase        scoreboards report leftover expected items
        |
   report_phase       print pass/fail summary
        |
   final_phase
```

- `build_phase` is where you `create` your children. It runs **top-down**
  so that a parent can set configuration before the child reads it.
- `connect_phase` runs **bottom-up** so children exist before parents wire
  them together.
- `run_phase` is the only phase that takes simulation time. It is a task.
  The test raises an **objection** at the start of its run phase and drops
  it when done; the simulation ends when no objections are left. This is
  how UVM knows the test is over without a `$finish` in any component.

```systemverilog
task run_phase(uvm_phase phase);
    phase.raise_objection(this);
    ... start sequences, wait ...
    phase.drop_objection(this);
endtask
```

---

## 4. The configuration database

Components need things they did not create: the virtual interface, the
number of transactions, a flag saying whether an agent is active.
`uvm_config_db` is a global name-value store.

```systemverilog
// in tb_top, before run_test():
uvm_config_db #(virtual adder_if)::set(null, "*", "vif", aif);

// in any component's build_phase:
if (!uvm_config_db #(virtual adder_if)::get(this, "", "vif", vif))
    `uvm_fatal("NOVIF", "virtual interface not found in config db")
```

Arguments of `set`: context (`null` = global), instance path pattern
(`"*"` = everyone; `"env.agent*"` = only the agent subtree), field name,
value. Arguments of `get`: context (`this`), instance path relative to
context, field name, destination.

The path pattern is why `build_phase` is top-down: a test can `set` a value
for `"env.agent"` and, because `env` and `agent` are built later, they
will `get` it.

---

## 5. The factory and overrides

Instead of `drv = new("driver", this)`, UVM code writes:

```systemverilog
drv = adder_driver::type_id::create("driver", this);
```

The `type_id::create` goes through the **factory**, a registry of class
types. The reason: a test can say

```systemverilog
adder_driver::type_id::set_type_override(adder_driver_with_errors::get_type());
```

and every `create` of `adder_driver` anywhere in the environment now
produces an `adder_driver_with_errors` instead, **without editing the
environment**. This is how one environment serves hundreds of tests: the
base test builds the normal env; the error injection test overrides the
driver; the coverage test overrides the monitor to add a subscriber.

To register a class with the factory you add one macro:

```systemverilog
class adder_driver extends uvm_driver #(adder_item);
    `uvm_component_utils(adder_driver)      // for components
    ...
endclass

class adder_item extends uvm_sequence_item;
    `uvm_object_utils(adder_item)           // for objects
    ...
endclass
```

---

## 6. TLM ports

Transaction Level Modelling (TLM) ports are typed, named connections
between components that carry transactions, not signals.

```
   +----------+   seq_item_port      seq_item_export   +-----------+
   |  driver  |<-------------------------------------->| sequencer |
   +----------+       (pull: get_next_item / item_done) +-----------+

   +----------+   analysis_port (broadcast)     analysis_export
   | monitor  |------------------------------------->  +------------+
   +----------+                        \               | scoreboard |
                                        \              +------------+
                                         \--------->   +------------+
                                                       | coverage   |
                                                       +------------+
```

- The driver **pulls** items from the sequencer:
  `seq_item_port.get_next_item(req)` blocks until a sequence provides one;
  `seq_item_port.item_done()` tells the sequence it was consumed.
- The monitor **broadcasts** with `ap.write(txn)`. Any number of
  subscribers can connect. The monitor does not know or care who listens.
- A subscriber implements `function void write(T t)` and gets called for
  each broadcast.

Connections are made in `connect_phase`:

```systemverilog
drv.seq_item_port.connect(sqr.seq_item_export);
mon.ap.connect(sb.analysis_export);
```

---

## 7. A complete minimal UVM testbench for an adder

The DUT is a registered 8-bit adder. Each file is shown in full and then
explained. Compile order matters: interface, DUT, package (containing the
classes in the order listed), then top.

### 7.1 adder.sv (DUT)

```systemverilog
module adder (
    input  logic       clk,
    input  logic       rst_n,
    input  logic       valid_in,
    input  logic [7:0] a,
    input  logic [7:0] b,
    output logic       valid_out,
    output logic [8:0] sum
);
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            valid_out <= 0;
            sum       <= 0;
        end else begin
            valid_out <= valid_in;
            sum       <= a + b;
        end
    end
endmodule
```

### 7.2 adder_if.sv

```systemverilog
interface adder_if (input logic clk, input logic rst_n);
    logic       valid_in;
    logic [7:0] a, b;
    logic       valid_out;
    logic [8:0] sum;
endinterface
```

### 7.3 adder_item.sv (the transaction)

```systemverilog
class adder_item extends uvm_sequence_item;
    rand bit [7:0] a;
    rand bit [7:0] b;
    bit [8:0]      sum;         // filled by the monitor

    `uvm_object_utils_begin(adder_item)
        `uvm_field_int(a,   UVM_ALL_ON)
        `uvm_field_int(b,   UVM_ALL_ON)
        `uvm_field_int(sum, UVM_ALL_ON)
    `uvm_object_utils_end

    function new(string name = "adder_item");
        super.new(name);
    endfunction

    constraint c_corners { a dist { 0 := 1, 255 := 1, [1:254] :/ 8 };
                           b dist { 0 := 1, 255 := 1, [1:254] :/ 8 }; }
endclass
```

The `uvm_field_int` macros give `print()`, `copy()`, `compare()`, and
`sprint()` automatically. Many teams avoid the field macros for speed and
write those methods by hand; for learning, the macros are fine.

### 7.4 adder_sequence.sv

```systemverilog
class adder_sequence extends uvm_sequence #(adder_item);
    `uvm_object_utils(adder_sequence)
    int n = 50;

    function new(string name = "adder_sequence");
        super.new(name);
    endfunction

    task body();
        repeat (n) begin
            adder_item item = adder_item::type_id::create("item");
            start_item(item);                       // wait for the driver to be ready
            if (!item.randomize()) `uvm_fatal("RAND", "randomize failed")
            finish_item(item);                      // hand it over, wait for item_done
        end
    endtask
endclass
```

`start_item` / `finish_item` is the handshake with the sequencer. The
randomisation happens **between** them, "late randomisation", so that an
item is generated only when the driver is ready to take it. This matters
when several sequences share a sequencer.

### 7.5 adder_driver.sv

```systemverilog
class adder_driver extends uvm_driver #(adder_item);
    `uvm_component_utils(adder_driver)
    virtual adder_if vif;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db #(virtual adder_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "no virtual interface for driver")
    endfunction

    task run_phase(uvm_phase phase);
        vif.valid_in <= 0;
        vif.a <= 0; vif.b <= 0;
        forever begin
            seq_item_port.get_next_item(req);
            @(posedge vif.clk);
            vif.valid_in <= 1;
            vif.a        <= req.a;
            vif.b        <= req.b;
            @(posedge vif.clk);
            vif.valid_in <= 0;
            seq_item_port.item_done();
        end
    endtask
endclass
```

`req` is a member inherited from `uvm_driver #(adder_item)`. The driver
presents the item for exactly one cycle. It knows nothing about what the
right answer is.

### 7.6 adder_monitor.sv

```systemverilog
class adder_monitor extends uvm_monitor;
    `uvm_component_utils(adder_monitor)
    virtual adder_if vif;
    uvm_analysis_port #(adder_item) ap;

    // remember inputs so we can pair them with the output one cycle later
    bit [7:0] a_q[$], b_q[$];

    function new(string name, uvm_component parent);
        super.new(name, parent);
        ap = new("ap", this);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db #(virtual adder_if)::get(this, "", "vif", vif))
            `uvm_fatal("NOVIF", "no virtual interface for monitor")
    endfunction

    task run_phase(uvm_phase phase);
        forever begin
            @(posedge vif.clk);
            if (vif.rst_n && vif.valid_in) begin
                a_q.push_back(vif.a);
                b_q.push_back(vif.b);
            end
            if (vif.rst_n && vif.valid_out) begin
                adder_item t = adder_item::type_id::create("t");
                t.a   = a_q.pop_front();
                t.b   = b_q.pop_front();
                t.sum = vif.sum;
                ap.write(t);
            end
        end
    endtask
endclass
```

The monitor sees an input on one edge and the corresponding output on the
next, so it queues inputs and pairs them. The completed item goes out on
the analysis port.

### 7.7 adder_agent.sv

```systemverilog
class adder_agent extends uvm_agent;
    `uvm_component_utils(adder_agent)
    uvm_sequencer #(adder_item) sqr;
    adder_driver                drv;
    adder_monitor               mon;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        mon = adder_monitor::type_id::create("mon", this);
        if (get_is_active() == UVM_ACTIVE) begin
            sqr = uvm_sequencer #(adder_item)::type_id::create("sqr", this);
            drv = adder_driver::type_id::create("drv", this);
        end
    endfunction

    function void connect_phase(uvm_phase phase);
        if (get_is_active() == UVM_ACTIVE)
            drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
endclass
```

An agent in **passive** mode has only a monitor. That is how the same
agent is reused at full-chip level, where the block's inputs are driven
by other blocks and you only want to watch.

### 7.8 adder_scoreboard.sv

```systemverilog
class adder_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(adder_scoreboard)
    uvm_analysis_imp #(adder_item, adder_scoreboard) analysis_export;
    int n_ok, n_err;

    function new(string name, uvm_component parent);
        super.new(name, parent);
        analysis_export = new("analysis_export", this);
    endfunction

    // called by the monitor's ap.write()
    function void write(adder_item t);
        bit [8:0] expected = t.a + t.b;          // the reference model
        if (t.sum !== expected) begin
            n_err++;
            `uvm_error("SB", $sformatf("a=%0d b=%0d dut=%0d exp=%0d",
                                       t.a, t.b, t.sum, expected))
        end else n_ok++;
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("SB", $sformatf("checked %0d ok, %0d errors", n_ok, n_err), UVM_LOW)
    endfunction
endclass
```

`uvm_analysis_imp` is the receiving end of an analysis port; its `write`
method is what gets called. The reference model is one line because the
DUT is an adder; for a real block it is a class of its own.

### 7.9 adder_env.sv

```systemverilog
class adder_env extends uvm_env;
    `uvm_component_utils(adder_env)
    adder_agent      agent;
    adder_scoreboard sb;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        agent = adder_agent::type_id::create("agent", this);
        sb    = adder_scoreboard::type_id::create("sb", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        agent.mon.ap.connect(sb.analysis_export);
    endfunction
endclass
```

### 7.10 adder_test.sv

```systemverilog
class adder_test extends uvm_test;
    `uvm_component_utils(adder_test)
    adder_env env;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = adder_env::type_id::create("env", this);
    endfunction

    task run_phase(uvm_phase phase);
        adder_sequence seq = adder_sequence::type_id::create("seq");
        phase.raise_objection(this);
        seq.n = 200;
        seq.start(env.agent.sqr);          // blocks until body() returns
        #50ns;                              // let the last item propagate
        phase.drop_objection(this);
    endtask
endclass
```

### 7.11 adder_pkg.sv and tb_top.sv

```systemverilog
package adder_pkg;
    import uvm_pkg::*;
    `include "uvm_macros.svh"
    `include "adder_item.sv"
    `include "adder_sequence.sv"
    `include "adder_driver.sv"
    `include "adder_monitor.sv"
    `include "adder_agent.sv"
    `include "adder_scoreboard.sv"
    `include "adder_env.sv"
    `include "adder_test.sv"
endpackage
```

```systemverilog
`timescale 1ns/1ps
module tb_top;
    import uvm_pkg::*;
    import adder_pkg::*;

    logic clk = 0, rst_n = 0;
    always #5 clk = ~clk;
    initial begin
        repeat (3) @(posedge clk);
        rst_n = 1;
    end

    adder_if aif (.clk(clk), .rst_n(rst_n));
    adder dut (
        .clk(clk), .rst_n(rst_n),
        .valid_in(aif.valid_in), .a(aif.a), .b(aif.b),
        .valid_out(aif.valid_out), .sum(aif.sum)
    );

    initial begin
        uvm_config_db #(virtual adder_if)::set(null, "*", "vif", aif);
        run_test();                 // test chosen by +UVM_TESTNAME=adder_test
    end
endmodule
```

Run (Questa shown; VCS and Xcelium are similar):

```
vlog -sv adder_if.sv adder.sv adder_pkg.sv tb_top.sv
vsim -c tb_top +UVM_TESTNAME=adder_test -do "run -all"
```

Output ends with the UVM report summary:

```
UVM_INFO ... [SB] checked 200 ok, 0 errors
--- UVM Report Summary ---
UVM_INFO :   12
UVM_WARNING :  0
UVM_ERROR :    0
UVM_FATAL :    0
```

**`UVM_ERROR : 0` is the pass criterion.** A regression script greps for
it. Any `uvm_error` anywhere makes the test fail.

### 7.12 What just happened, in order

1. `run_test()` reads `+UVM_TESTNAME`, asks the factory for `adder_test`,
   and makes it `uvm_test_top`.
2. `build_phase` runs top-down: test creates env, env creates agent and
   scoreboard, agent creates sequencer, driver, monitor. Driver and monitor
   fetch the virtual interface from the config db.
3. `connect_phase` runs bottom-up: agent connects driver to sequencer; env
   connects monitor to scoreboard.
4. `run_phase` starts on every component at once. The driver blocks on
   `get_next_item`. The monitor loops on the clock. The test raises an
   objection and starts the sequence on the sequencer.
5. The sequence's `body` creates, randomises, and sends 200 items. Each
   one goes sequencer, driver, pins, DUT, pins, monitor, analysis port,
   scoreboard.
6. The test drops its objection. UVM ends `run_phase`, runs `report_phase`,
   prints the summary, and calls `$finish`.

---

## 8. How a real industry UVM environment is organised

A real project has dozens of interfaces and hundreds of tests. Its layout:

```
   verif/
     tb/
       top/            tb_top.sv, clocks, resets, DUT instance, bind files
       env/            chip_env.sv, chip_env_cfg.sv, virtual sequencer
       tests/          base_test.sv, test_smoke.sv, test_random.sv, ...
       seqs/           virtual sequences that coordinate several agents
     agents/
       axi_agent/      bought or downloaded verification IP
       uart_agent/     item, sequence lib, driver, monitor, agent, coverage
       spi_agent/
     models/           C++ or SystemC reference models via DPI
     sva/              assertion modules bound into the DUT
     regress/          test lists, seed counts, coverage goals
```

Conventions you will meet:

- **A base test** sets up the env and common config; every real test
  extends it and only changes the sequence or an override.
- **A config object** per agent (`uart_agent_cfg` with `is_active`,
  `baud_rate`, `vif`) placed in the config db once, instead of many
  individual fields.
- **A virtual sequencer** at env level that holds handles to all agent
  sequencers, so a **virtual sequence** can say "send a UART frame, then
  an AXI write, then wait for the interrupt".
- **Register model (UVM RAL)**: a generated description of every
  register in the chip, so sequences write `regmodel.ctrl.enable.write(1)`
  instead of raw addresses, and the scoreboard predicts register contents
  automatically.
- **DPI** (Direct Programming Interface) to call C reference models: the
  ISS for the CPU, the reference decoder for a codec.
- **Objection discipline**: only tests and top-level sequences raise
  objections. A component that raises one and forgets to drop it hangs the
  regression.
- **Verbosity levels**: `UVM_LOW` for the summary, `UVM_MEDIUM` for per
  transaction lines, `UVM_HIGH` for debug. Regressions run at `UVM_LOW`.

UVM is heavy. A minimal testbench is 11 files where the hand-written one
was 7 and the cocotb one was 1. The payoff arrives when there are 30
interfaces and 400 tests, and when the AXI agent is bought rather than
written.

Tool support: UVM needs a full SystemVerilog simulator. Verilator has been
adding UVM support since version 5 and can run some UVM code; Icarus
cannot. The free way to learn UVM is the EDA Playground website, which
provides commercial simulators in a browser for small examples.

---

## Part B: Formal verification

## 9. Proving instead of simulating

Simulation executes the design for a particular input sequence and checks
the result. After a million cycles you know a million things. You do not
know about cycle one million and one, or about the input sequence you did
not try.

**Formal verification** turns the design and a property into a
mathematical problem and asks a solver whether any input sequence,
starting from any reachable state, can violate the property. If the solver
says no, the property holds for **every** possible input. If it says yes,
it gives you a **counterexample**: the exact input sequence that breaks
it, usually the shortest one.

```
   Simulation                          Formal
   ----------                          ------
   one path through state space        all paths at once
   finds bugs                          finds bugs AND proves absence
   scales to huge designs              limited by state space size
   needs stimulus                      needs properties and assumptions
   result: "no bug seen in N cycles"   result: "proven", "counterexample", or "unknown after depth k"
```

Formal does not replace simulation. It is used on the parts where the
state space is small enough and the cost of a bug is high enough:
arbiters, FIFO control, handshake logic, security access control, and
anything with a deadlock risk.

### 9.1 The three main flavours

**Property checking** (also "model checking"): given RTL and assertions,
prove the assertions. This is the rest of this document.

**Equivalence checking**: given two designs, prove they compute the same
outputs for all inputs. Used every day to prove that the netlist after
synthesis matches the RTL, that the netlist after place-and-route matches
the netlist before, and that a hand-optimised block matches its
reference. Because RTL to gate equivalence is proven formally, gate-level
simulation (`05-debugging-and-waveforms.md`) can be limited to a few
tests. Tools: Conformal, Formality; open source: Yosys `equiv_*` commands.

**Bounded model checking (BMC)**: unroll the design for `k` cycles from
reset and ask the solver if any input sequence of length `k` violates the
property. Gives a counterexample if one exists within `k` cycles; says
nothing about longer sequences. BMC is a bug hunter, not a prover.

### 9.2 How BMC works, intuitively

A sequential circuit is a function: `next_state = f(state, input)` and
`output = g(state, input)`. BMC writes out `k` copies of `f` chained
together, starting at the reset state, with `k` free input variables, and
adds the negation of the property at each step:

```
   reset -> [f] -> s1 -> [f] -> s2 -> [f] -> s3 ... -> sk
              in0        in1        in2           in(k-1)

   question to the solver: does there exist in0..in(k-1) such that
                           NOT property(s_i) for some i <= k ?
```

This is a Boolean satisfiability (SAT) or SMT problem. Modern solvers are
extraordinarily good at these. If they find an assignment, that is the
counterexample trace. If they prove none exists, the property holds for
`k` cycles.

### 9.3 k-induction, intuitively

To prove for **all** cycles, not just `k`, the tool uses induction, like
proving a statement for all integers:

- **Base case**: BMC shows the property holds for the first `k` cycles
  from reset.
- **Inductive step**: assume the property held for `k` consecutive cycles
  starting from *any* state (not just reachable ones). Show it then holds
  in cycle `k + 1`.

If both succeed, the property holds forever: every reachable state is at
the end of some path from reset, and the induction covers every window.

The catch is "any state". The inductive step starts from an arbitrary
state, including states the design could never actually reach. If in some
unreachable state the property holds for `k` cycles then fails, induction
fails even though the design is fine. The fix is either a larger `k` (so
the unreachable state cannot sustain the property that long) or
**strengthening**: adding extra assertions that rule out the unreachable
states. This is where formal verification becomes a skill rather than a
button.

---

## 10. Worked example: a counter never skips a value, with SymbiYosys

SymbiYosys (`sby`) is the open source formal front end built on Yosys. It
reads SystemVerilog with assertions, unrolls the design, and drives SMT
solvers (Yices, Boolector, Z3). Install with the OSS CAD Suite (one
download containing yosys, sby, and solvers) or via your package manager.

### 10.1 The design and its properties

```systemverilog
// counter.sv
module counter #(parameter WIDTH = 4) (
    input  logic             clk,
    input  logic             rst_n,
    input  logic             en,
    output logic [WIDTH-1:0] count
);
    always_ff @(posedge clk) begin
        if (!rst_n)   count <= '0;
        else if (en)  count <= count + 1'b1;
    end

`ifdef FORMAL
    // Formal tools treat 'initial' as the starting state; we also need to
    // know when $past is valid, so track whether at least one cycle has run.
    logic past_valid = 1'b0;
    always_ff @(posedge clk) past_valid <= 1'b1;

    // Assume reset is asserted in the very first cycle so the proof starts
    // from a known state. This is an assumption about the environment.
    initial assume (!rst_n);

    always_ff @(posedge clk) begin
        if (past_valid && $past(rst_n)) begin
            // P1: if enabled, count advanced by exactly one (mod 2^WIDTH)
            if ($past(en))
                assert (count == $past(count) + 1'b1);
            // P2: if not enabled, count held
            else
                assert (count == $past(count));
        end
        // P3: reset works
        if (past_valid && !$past(rst_n))
            assert (count == '0);
    end

    // Cover: we want to see the counter wrap. If this is unreachable,
    // something is wrong with our assumptions.
    always_ff @(posedge clk)
        if (past_valid && $past(rst_n) && $past(en))
            cover (count == '0 && $past(count) == {WIDTH{1'b1}});
`endif
endmodule
```

Points to understand:

- `` `ifdef FORMAL `` keeps the properties out of synthesis and simulation.
  `sby` defines `FORMAL` automatically.
- `$past(x)` is the value of `x` one clock ago. In the first cycle there
  is no "one clock ago", so `past_valid` guards every use.
- `assume` restricts the inputs the tool explores. Here we only promise
  that reset is low in the first cycle. `en` and later `rst_n` are
  completely free: the tool will try every pattern of them.
- The assertions say what "never skips a value" means precisely: after an
  enabled cycle the count is exactly old plus one; after a disabled cycle
  it is unchanged. Wrapping from 15 to 0 is allowed because the addition
  is 4 bits wide.
- The `cover` asks the tool to find a trace that reaches a wrap. It is a
  sanity check on the assumptions: if the cover is unreachable, the
  assertions might be passing vacuously.

### 10.2 The .sby file

```ini
# counter.sby
[tasks]
prove
cover

[options]
prove: mode prove
prove: depth 20
cover: mode cover
cover: depth 40

[engines]
smtbmc

[script]
read -formal counter.sv
prep -top counter

[files]
counter.sv
```

- `mode prove` runs BMC as the base case then k-induction.
- `depth 20` is the `k`. For the counter, induction succeeds with a small
  `k` because the property refers only to the previous cycle.
- `mode cover` searches for a trace reaching each `cover`. A 4-bit
  counter needs 16 enabled cycles plus reset to wrap, so depth 40 is
  plenty.
- `smtbmc` is the engine that does BMC and induction with an SMT solver.

### 10.3 Running it

```
$ sby -f counter.sby
SBY [counter_prove] Removing directory 'counter_prove'.
SBY [counter_prove] engine_0: smtbmc
SBY [counter_prove] base: starting process "cd counter_prove; yosys-smtbmc ... -t 20 ..."
SBY [counter_prove] base: ##   0:00:00  Checking assumptions in step 0..
SBY [counter_prove] base: ##   0:00:00  Checking assertions in step 0..
...
SBY [counter_prove] base: ##   0:00:00  Checking assertions in step 19..
SBY [counter_prove] base: ##   0:00:00  Status: passed
SBY [counter_prove] induction: ##   0:00:00  Trying induction in step 20..
SBY [counter_prove] induction: ##   0:00:00  Trying induction in step 19..
...
SBY [counter_prove] induction: ##   0:00:00  Temporal induction successful.
SBY [counter_prove] induction: ##   0:00:00  Status: passed
SBY [counter_prove] summary: Elapsed clock time [H:M:S (secs)]: 0:00:01 (1)
SBY [counter_prove] summary: engine_0 (smtbmc) returned pass for basecase
SBY [counter_prove] summary: engine_0 (smtbmc) returned pass for induction
SBY [counter_prove] DONE (PASS, rc=0)
SBY [counter_cover] ...
SBY [counter_cover] engine_0: ##   0:00:00  Reached cover statement at counter.sv:38 in step 17.
SBY [counter_cover] engine_0: ##   0:00:00  Writing trace to VCD file: engine_0/trace0.vcd
SBY [counter_cover] DONE (PASS, rc=0)
```

"Temporal induction successful" is the proof. The counter, for all
possible sequences of `en` and `rst_n`, never skips a value, never
changes when disabled, and always resets. Not "in the cases we tried".
Always.

The cover task found a wrap in 17 steps and wrote a VCD you can open in
GTKWave to see the exact `en` pattern it chose.

### 10.4 Breaking it on purpose

Change the increment to `count <= count + 2'd2;`. Rerun:

```
SBY [counter_prove] base: ##   0:00:00  Checking assertions in step 2..
SBY [counter_prove] base: ##   0:00:00  BMC failed!
SBY [counter_prove] base: ##   0:00:00  Assert failed in counter: counter.sv:27
SBY [counter_prove] base: ##   0:00:00  Writing trace to VCD file: engine_0/trace.vcd
SBY [counter_prove] summary: engine_0 (smtbmc) returned FAIL for basecase
SBY [counter_prove] DONE (FAIL, rc=2)
```

The trace shows: cycle 0 reset, cycle 1 `en = 1`, cycle 2 `count == 2`
while `$past(count) + 1 == 1`. Three cycles. A random simulation would
also find this one instantly, but note that formal gave the *shortest*
failing trace, which is also the easiest to debug.

### 10.5 A property that needs strengthening

Now a FIFO controller with `wr_ptr`, `rd_ptr`, and a separate `count`
register. Property: `count <= DEPTH`. BMC passes at any depth (from reset
the pointers and count stay consistent). But induction may **fail**: the
solver starts from an arbitrary state where `count == DEPTH` and
`wr_ptr - rd_ptr == 1` (inconsistent, unreachable), applies a write
(allowed because `count < DEPTH` is false... no, wait, full blocks the
write) but a read then leaves `count == DEPTH - 1` with pointers saying 0
entries, then a write makes `count == DEPTH` again, and so on. The trace
the tool prints starts in a state that the design can never reach.

The fix is to tell the tool the invariant that ties the two together:

```systemverilog
always_ff @(posedge clk)
    if (past_valid && $past(rst_n))
        assert (count == (wr_ptr - rd_ptr));   // strengthening invariant
```

With that assertion added, the inductive step can no longer start from an
inconsistent state (the assumption "property held for k cycles" now
includes the invariant), and the proof goes through. Finding the right
strengthening invariants is the craft of formal verification. Each one
you add is also a real check on the design.

---

## 11. Where formal is used in industry

| Area                           | Why formal fits                                                |
|--------------------------------|----------------------------------------------------------------|
| Arbiters and schedulers        | Fairness and mutual exclusion are exactly the properties simulation struggles to hit |
| FIFO and handshake control     | Small state, catastrophic bugs; full proof is cheap            |
| Clock domain crossing (CDC)    | Structural checks that every crossing goes through a synchroniser |
| Cache coherence protocols      | Deadlock and data race freedom across many agents               |
| Security: access control, privilege | "A user-mode access can never read this register" must be proven, not sampled |
| Register access (RAL)          | Automatic property generation from the register map            |
| Connectivity                   | "Pin A of block X is wired to pin B of block Y" for thousands of pairs |
| Equivalence after synthesis    | Universal; every tapeout uses it                               |
| X-propagation and reset        | Every flop reaches a known value within N cycles of reset      |
| Floating point units           | Proven bit-exact against IEEE 754 definitions (this would have caught FDIV) |

Commercial tools: JasperGold (Cadence), VC Formal (Synopsys), Questa
Formal (Siemens). They add: apps for the table above that need no
hand-written properties, abstraction techniques to fight state explosion,
and a debugger that shows counterexamples as waveforms with the property
evaluation overlaid.

## 12. The limits of formal

**State explosion.** A design with `n` flip-flops has up to 2^n states. A
32-bit multiplier has 64 input bits; the solver must reason about 2^64
cases, and for arithmetic, SAT solvers can be very slow. Formal proofs on
datapaths often time out, and engineers reduce widths (prove for 8 bits,
argue by structure for 32) or use dedicated arithmetic equivalence
engines.

**Depth.** A property that needs 10,000 cycles from reset to violate
(a timer overflow, a long protocol) is beyond BMC; induction may or may
not manage it depending on whether the invariants are expressible.

**Unknown results.** The tool may return neither pass nor fail: "no
counterexample up to depth 50, induction failed". This is common and is
where the strengthening work of section 10.5 comes in. A depth-50 BMC
pass is still valuable (it is equivalent to exhaustively simulating every
possible 50-cycle sequence), but it is not a proof.

**Assumptions can be wrong.** If you `assume` something that the real
environment violates, the proof is meaningless. Over-constraining is the
most common formal mistake. The `cover` statements are your defence: if a
scenario you know is legal is unreachable, an assumption is too strong.

**Properties can be wrong.** A proven property that says the wrong thing
is worse than no property. The reference is the specification, and the
same independence rule from `01-why-verification.md` applies.

**Memory and large arrays.** A 64 KB RAM is 512 K flip-flops to the
solver. Tools abstract memories (treat them as uninterpreted functions)
but this is not automatic in open source flows.

---

## 13. Pitfalls

1. **Forgetting `super.build_phase(phase)`.** Field macros and config db
   automation depend on it. Symptoms are subtle (fields not set).

2. **Creating components outside `build_phase`** or with `new` instead of
   `type_id::create`. Factory overrides then silently do not apply.

3. **Config db name mismatch.** `set(..., "vif", ...)` and
   `get(..., "VIF", ...)` never meet. Use `uvm_fatal` on a failed `get` so
   you see it immediately.

4. **Objection never dropped.** The simulation runs until the timeout.
   Only raise objections in tests and top sequences.

5. **Monitor pairing inputs and outputs by cycle count** breaks as soon as
   the DUT has variable latency. Use a tag, or have the scoreboard model
   the latency.

6. **Formal without a `cover`.** An assertion can pass because your
   assumptions made the interesting case unreachable.

7. **`$past` in the first cycle.** Always guard with a `past_valid` flag.

8. **Proving on the wrong reset.** If `initial assume (!rst_n)` is
   missing, the tool starts from an arbitrary state and reports a
   "failure" in cycle 0 that the design cannot actually reach.

9. **Trusting a BMC pass as a proof.** "No counterexample to depth 30" is
   not "proven". Read the summary line.

---

## 14. Exercises

### Easy

**E1.** In the UVM adder testbench, which single file would you change to
make every test send 1000 items instead of 200, without touching the
sequence class? Show the change.

*Answer.* `adder_test.sv`: change `seq.n = 200;` to `seq.n = 1000;`. Or,
without editing any class, from the command line if `n` were read from
the config db: add `uvm_config_db #(int)::set(null, "*", "n_items", 1000)`
in `tb_top` and `get` it in the sequence. The point of UVM is that the
test, not the environment, decides such things.

**E2.** What is the difference between `uvm_object` and `uvm_component`,
and which is a `uvm_sequence`?

*Answer.* `uvm_component` has a fixed place in the hierarchy, a parent,
and takes part in phases; it exists for the whole simulation. `uvm_object`
is transient data with no parent and no phases. A `uvm_sequence` is a
`uvm_object`: it is created by a test, started on a sequencer, runs its
`body`, and is discarded. That is why `type_id::create("seq")` for a
sequence has no parent argument.

**E3.** What does the formal tool report if you delete the `initial
assume (!rst_n)` line from section 10.1, and why?

*Answer.* For this particular counter, nothing changes: the proof still
passes. Without the assumption, the initial value of `count` is
arbitrary (formal tools do not assume flops start at zero unless told),
but P1, P2, and P3 each relate one cycle to the previous one and hold
from **every** state, reachable or not, because the increment, hold, and
reset logic is correct regardless of what `count` happened to be. The
`cover` also still passes. Now try the same experiment on the FIFO of
section 10.5: there, `count <= DEPTH` is only true of *reachable* states,
so with no reset assumption the solver picks an initial state with
`count = DEPTH + 1` and reports a counterexample at step 0, which is a
false alarm caused by a missing assumption, not a design bug. The lesson:
an initial reset assumption is needed exactly when your properties are
invariants of reachable states rather than of all states, and you should
always know which kind you have written.

### Medium

**M1.** Add a `uvm_subscriber` for coverage to the adder testbench: a
covergroup on `a` and `b` corner values (0, 255, other) and their cross.
Show the class and the two lines needed in `adder_env`.

*Answer.*

```systemverilog
class adder_cov extends uvm_subscriber #(adder_item);
    `uvm_component_utils(adder_cov)
    adder_item t;
    covergroup cg;
        cp_a: coverpoint t.a { bins zero = {0}; bins max = {255}; bins mid = {[1:254]}; }
        cp_b: coverpoint t.b { bins zero = {0}; bins max = {255}; bins mid = {[1:254]}; }
        x_ab: cross cp_a, cp_b;
    endgroup
    function new(string name, uvm_component parent);
        super.new(name, parent);
        cg = new();
    endfunction
    function void write(adder_item t);
        this.t = t;
        cg.sample();
    endfunction
    function void report_phase(uvm_phase phase);
        `uvm_info("COV", $sformatf("coverage %.1f%%", cg.get_coverage()), UVM_LOW)
    endfunction
endclass
```

In `adder_env`: `cov = adder_cov::type_id::create("cov", this);` in
`build_phase`, and `agent.mon.ap.connect(cov.analysis_export);` in
`connect_phase`. The monitor's single analysis port now feeds both the
scoreboard and the coverage collector; neither knows about the other.

**M2.** Write the formal properties (in the `` `ifdef FORMAL `` style of
section 10.1) for a valid/ready handshake source: once `valid` is high
and `ready` is low, `valid` must stay high and `data` must not change in
the next cycle. Then say what you must `assume` about `ready`.

*Answer.*

```systemverilog
`ifdef FORMAL
logic past_valid = 0;
always_ff @(posedge clk) past_valid <= 1;
initial assume (!rst_n);
always_ff @(posedge clk) if (past_valid && $past(rst_n)) begin
    if ($past(valid) && !$past(ready)) begin
        assert (valid);
        assert (data == $past(data));
    end
end
`endif
```

`ready` is an input from the consumer, so it is free: the tool will try
holding it low forever, which is the case that exposes a source that
gives up. You do not need to assume anything about `ready` for these
properties. You **would** need `assume` if the source's specification
said something like "ready is never low for more than 8 cycles" and your
liveness property depended on it. Add a `cover (valid && ready)` to be
sure transfers are reachable.

**M3.** The section 10.5 FIFO needs the invariant `count == wr_ptr -
rd_ptr` for induction to succeed. Explain, in terms of the inductive step,
why BMC alone passed and induction failed, and why adding an assertion
(which is a *stronger* requirement) makes the proof *easier*.

*Answer.* BMC starts from reset, where `count`, `wr_ptr`, and `rd_ptr`
are all zero and consistent, and every cycle keeps them consistent, so
`count <= DEPTH` is never violated within the depth. Induction starts from
an arbitrary state in which the property `count <= DEPTH` holds for `k`
cycles, and asks whether it holds in cycle `k + 1`. The solver is free to
pick `count = DEPTH` with pointers that say the FIFO is nearly empty; the
control logic, believing the pointers, may allow a write while `count`
believes it is full... whichever branch exists in the RTL, the solver finds
a `k`-cycle window in that inconsistent region where the bound holds and
then breaks. Adding the invariant as an assertion means the inductive
hypothesis now includes it: the solver may only start from states where
`count == wr_ptr - rd_ptr` held for `k` cycles, which excludes the
inconsistent region. A stronger property is easier to prove by induction
because the hypothesis you get to assume is stronger too. This is the
same trick as strengthening an induction hypothesis in mathematics.

### Hard

**H1.** Design the UVM override for an error-injection test on the adder:
a driver that, with 10 percent probability, drives `valid_in` for two
cycles instead of one (a protocol violation the DUT should tolerate by
producing two identical results). Show the derived driver, the override
line in the test, and what must change in the monitor or scoreboard for
the test to pass.

*Answer.*

```systemverilog
class adder_driver_dbl extends adder_driver;
    `uvm_component_utils(adder_driver_dbl)
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    task run_phase(uvm_phase phase);
        vif.valid_in <= 0;
        forever begin
            seq_item_port.get_next_item(req);
            @(posedge vif.clk);
            vif.valid_in <= 1; vif.a <= req.a; vif.b <= req.b;
            @(posedge vif.clk);
            if ($urandom_range(9) == 0) @(posedge vif.clk);   // hold a second cycle
            vif.valid_in <= 0;
            seq_item_port.item_done();
        end
    endtask
endclass

class adder_test_dbl extends adder_test;
    `uvm_component_utils(adder_test_dbl)
    function new(string name, uvm_component parent); super.new(name, parent); endfunction
    function void build_phase(uvm_phase phase);
        adder_driver::type_id::set_type_override(adder_driver_dbl::get_type());
        super.build_phase(phase);     // env is built AFTER the override is registered
    endfunction
endclass
```

Nothing in the monitor or scoreboard needs to change: the monitor sees
two `valid_in` cycles, queues two input pairs, sees two `valid_out`
cycles, and emits two items with the same `a`, `b`, and `sum`. The
scoreboard checks each independently. That is the sign of a well
factored testbench: an error-injection test changed one component and
zero checkers. The override must be registered **before**
`super.build_phase`, otherwise the env has already created the original
driver.

**H2.** Give a property of a 2-input round-robin arbiter that BMC at depth
10 would fail to find a violation of even though the property is false,
and explain how you would use a `cover` and an assumption to bring the
violation within reach.

*Answer.* Property: "a continuously asserted request is granted within 3
cycles". Suppose the arbiter has a bug where, after exactly 12 consecutive
grants to requester 0, an internal 4-bit counter wraps and the pointer
resets to 0, starving requester 1 for one extra cycle. Reaching this
needs 12 grants plus the request pattern, so more than 10 cycles; BMC at
depth 10 passes. To expose it: (1) increase depth, which is the honest
answer, or (2) add `cover (grant_count == 12)` to confirm the state is
reachable and see how many cycles it takes, then set depth accordingly,
or (3) add an assumption that shortens the path, such as
`assume (req == 2'b01)` for the first 12 cycles, which is legitimate only
if you also run without it. Better still, run `mode prove`: k-induction
does not depend on distance from reset and may find the violation from an
arbitrary state in a few steps, or fail induction with a trace that shows
you the counter interaction, either of which points at the bug.

---

## 15. Where this shows up in a real chip

On a modern SoC (system on chip) project, UVM is the default for every
block-level and subsystem-level simulation environment; job postings for
verification engineers list "UVM" more than any other single skill. A
block owner in verification maintains the agent for their interface, the
sequences that exercise it, and the scoreboard, and contributes them to
the full-chip environment where they run in passive mode alongside
hundreds of others. Formal verification runs in parallel: a smaller team
of formal specialists takes the arbiters, the interconnect, the security
and reset logic, and the register map, and delivers proofs with a list of
assumptions that the architect signs off. Every tapeout also runs
equivalence checking between RTL and netlist as a hard gate. The typical
division of labour is that simulation finds most bugs, formal finds the
deepest ones (the deadlock that needs 5 agents and 300 cycles to set up)
and proves the absence of the catastrophic ones, and the vplan records
for each feature which method covered it.
