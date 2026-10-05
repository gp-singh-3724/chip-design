# Tool command reference and workflow

**What you will learn**
- The commands and flags you will actually use for Icarus Verilog, GTKWave, Verilator, Yosys, cocotb and Verible, with a worked example of each.
- How to write a C++ main for Verilator and when to use `--binary` instead.
- A universal Makefile for a lesson directory that supports both Icarus and Verilator, plus a cocotb Makefile.
- A git workflow and `.gitignore` for hardware projects.
- The directory conventions (`rtl/`, `tb/`, `sim/`, `syn/`, `docs/`) used from lesson 02 onward.

**Prerequisites**
- Tools installed per `01-toolchain-setup-macos.md`.
- Lesson 01 completed, so you have run a simulation once and know what a testbench is.
- Read `../02-verilog/05-testbenches-and-simulation.md` for the concepts; this document is about the commands.

---

## 1. The daily loop

Everything you do in lessons 01 to 10 is a cycle of four steps:

```
   edit RTL and testbench  -->  compile  -->  run  -->  look at output
         ^                                                    |
         |                        (waveform, $display, PASS/FAIL)
         +----------------------------------------------------+
```

The tools in this document are the compile and run steps. The goal is to
make the cycle take five seconds, so that you try things freely. A
Makefile does that: `make` runs the whole cycle, `make wave` opens the
result, `make lint` checks the code, `make clean` resets.

---

## 2. Icarus Verilog: `iverilog` and `vvp`

Icarus is two programs. `iverilog` compiles Verilog source into a file of
byte code (conventionally `sim.out` or `sim.vvp`); `vvp` executes it.

### 2.1 `iverilog` flags

| Flag | Meaning | Notes |
|---|---|---|
| `-g2012` | Accept SystemVerilog-2012 syntax | Always use it. Enables `logic`, `always_ff`, `always_comb`, `int`, packed structs, `$clog2` and more. Also `-g2005-sv`, `-g2001` exist. |
| `-o sim.out` | Name the output file | Without it, output is `a.out`. |
| `-Wall` | Turn on all warnings | Includes implicit wire declarations, port width mismatches, timescale inconsistencies. Treat every warning as a bug. |
| `-Wno-timescale` | Silence the timescale warning | Only if you deliberately mix files with and without `` `timescale``. Better: put `` `timescale 1ns/1ps`` at the top of every file. |
| `-I dir` | Add an include search directory | For `` `include "defs.vh" ``. Can repeat. |
| `-D NAME` or `-D NAME=value` | Define a macro | Equivalent to `` `define NAME value`` at the top of every file. Used to select configurations: `-D WIDTH=16`, `-D DUMP_WAVES`. |
| `-s top` | Set the root (top-level) module | Needed when more than one module has no parent, for example when you have two testbenches in the file list. |
| `-y dir` | Library directory | Any module not found is searched for as `dir/<modulename>.v`. Handy for `rtl/`. |
| `-Y .sv` | Library file extension for `-y` | Default is `.v`; add `-Y .sv` for SystemVerilog files. |
| `-c file.f` or `-f file.f` | Read a list of source files from a file | One path per line; comments with `#`. Keeps long file lists out of the Makefile. |
| `-E` | Preprocess only | Debug macro problems: see what the code looks like after `` `define`` expansion. |
| `-P top.PARAM=value` | Override a parameter of the root module | `-P tb.WIDTH=16`. |
| `-t vvp` | Target byte code (the default) | `-t null` compiles without output, as a quick syntax check. |
| `-v` | Verbose | Shows which files are being read. |
| `-pfileline=1` | Add file and line info to some runtime messages | Useful when a `$display` is hard to locate. |

A typical compile line:

```
iverilog -g2012 -Wall -I rtl -D DUMP_WAVES -s fifo_tb -o sim/fifo.out \
    rtl/fifo.sv tb/fifo_tb.sv
```

### 2.2 `vvp` and plusargs

```
vvp sim/fifo.out
vvp sim/fifo.out +seed=42 +verbose +prog=sw/hello.hex
vvp -n sim/fifo.out           # -n: exit at $finish without an interactive prompt (older versions)
vvp sim/fifo.out -fst         # ask the dumper to write FST instead of VCD (smaller, faster)
```

Plusargs are `+name` or `+name=value` arguments after the byte code file
name. The testbench reads them:

```verilog
integer seed;
reg [255:0] prog;
initial begin
    if (!$value$plusargs("seed=%d", seed)) seed = 1;
    if (!$value$plusargs("prog=%s", prog)) prog = "sw/default.hex";
    if ($test$plusargs("verbose")) $display("verbose mode");
    $display("seed=%0d prog=%0s", seed, prog);
end
```

`$value$plusargs` returns 1 if the argument was present. This is how one
compiled simulation runs many tests without recompiling, which lesson 08
uses to run a directory of programs.

### 2.3 Exit codes

`vvp` exits 0 whether or not your test passed; it only knows about
`$finish`. To make `make` fail on a test failure, end the testbench with
`$fatal` on failure, which exits nonzero in recent Icarus versions:

```verilog
if (errors == 0) begin
    $display("PASS");
    $finish;
end else begin
    $display("FAIL: %0d errors", errors);
    $fatal(1);
end
```

Or grep the log in the Makefile (section 8). Continuous integration in
lesson 10 depends on this.

### 2.4 Waveform dumping

In the testbench:

```verilog
initial begin
    $dumpfile("sim/fifo.vcd");      // path relative to where vvp runs
    $dumpvars(0, fifo_tb);          // 0 = all levels below fifo_tb
end
```

`$dumpvars(1, fifo_tb)` dumps only the top level. `$dumpvars(0, fifo_tb.dut)`
dumps only the design. Memories (arrays) are not dumped by default; to
see one, name it explicitly: `$dumpvars(0, fifo_tb.dut.mem)`, which can
make the file very large. Wrap dumping in `` `ifdef DUMP_WAVES `` so that
regressions run without writing files.

---

## 3. GTKWave

### 3.1 Basic usage

```
gtkwave sim/fifo.vcd &
gtkwave sim/fifo.vcd sim/fifo.gtkw &     # open with a saved view
gtkwave -o sim/fifo.vcd                  # -o: optimise VCD to FST on load (faster for big files)
```

The window has three panes: the signal hierarchy (top left), the signal
list (bottom left), and the waves (right). Workflow:

1. Expand the hierarchy, click a module, and its signals appear in the
   list below.
2. Select signals and press Append (or double-click) to add them to the
   waves.
3. Zoom to fit: the magnifying glass with the box, or Ctrl-Alt-F.
4. Click in the wave pane to place the primary marker; the signal values
   at the marker are shown in the Signals column.
5. Right-click a multi-bit signal, Data Format, choose Hexadecimal,
   Decimal, Signed, ASCII, or Analog.
6. Search: Edit, Find, or type a pattern in the filter box under the
   signal list.

Keyboard: `+` and `-` zoom, `Shift+Left/Right` scroll, `Ctrl+F` find next
edge, `Alt+Left/Right` jump to previous/next edge of the selected signal.

### 3.2 The `.gtkw` save file

Once you have arranged signals, set colours and formats, and grouped them,
save the view with File, Write Save File (Ctrl-S) as `sim/fifo.gtkw`.
Commit this file. Next time, `gtkwave sim/fifo.vcd sim/fifo.gtkw` restores
everything. It is a text file; you can edit it, and the `[dumpfile]` line
at the top can be deleted so the same view works with any VCD.

When you fix a bug, a `.gtkw` that shows the relevant signals is worth
committing next to the test, because the next person (you, in six months)
will want exactly that view.

### 3.3 Useful features

- **Reload** (Ctrl-Shift-R) after re-running the simulation; the view is
  kept.
- **Markers:** drop a named marker with `Alt+M` (or Markers menu), then
  measure the time between two markers in the status bar. Use this to
  measure a UART bit period or a pipeline latency.
- **Grouping:** select several signals, Edit, Combine Down, to make a bus
  from individual bits.
- **Translate filter files** let you display an opcode field as a mnemonic:
  a text file mapping `0110011 R_TYPE`, loaded via Data Format, Translate
  Filter File. Lesson 08 uses this for instruction decode.

---

## 4. Verilator

Verilator converts Verilog into a C++ model ("verilating"), compiles it,
and runs it. It is the fastest free simulator by a wide margin and the
strictest lint. It runs the design with a two-state model (no `x`), which
finds some bugs and hides others; use Icarus for `x`-related debugging.

### 4.1 Lint only

```
verilator --lint-only -Wall rtl/fifo.sv
verilator --lint-only -Wall -Irtl --top-module fifo rtl/*.sv
verilator --lint-only -Wall -Wno-DECLFILENAME rtl/fifo.sv    # silence one warning kind
```

Common warnings and what they mean:

| Warning | Meaning | Usual fix |
|---|---|---|
| `WIDTH` | Assignment between signals of different widths | Make widths match, or slice explicitly `a[7:0]`, or use `'0`. Never silence this globally. |
| `UNUSED` | A signal or bit is never read | Delete it, or if intentional, add `/* verilator lint_off UNUSED */` around it. |
| `UNDRIVEN` | A signal is never assigned | A bug, almost always. |
| `LATCH` | A combinational block does not assign an output on every path | Add a default assignment at the top of the block. See `../02-verilog/06-lint-and-pitfalls.md`. |
| `CASEINCOMPLETE` | A `case` misses values and has no `default` | Add `default:`. |
| `BLKSEQ` | Blocking assignment in a clocked block | Use `<=`. |
| `COMBDLY` | Non-blocking assignment in a combinational block | Use `=`. |
| `MULTIDRIVEN` | A signal is assigned from two `always` blocks | Merge them. |
| `DECLFILENAME` | Module name does not match file name | Rename the file. |
| `PINMISSING` | An instance leaves a port unconnected | Connect it, or `.port()` explicitly. |
| `TIMESCALEMOD` | Some files have `` `timescale`` and others do not | Add it to all, or pass `--timescale 1ns/1ps`. |

Waivers go in a file passed as another source, for example `lint/waivers.vlt`:

```
`verilator_config
lint_off -rule UNUSED -file "*/rtl/uart_rx.sv" -match "*unused_bits*"
```

### 4.2 Building a simulation: `--cc` with a C++ main

Verilator's classic flow produces a C++ class for your top module. You
write a `main()` that drives it.

```
verilator --cc --exe --build -Wall --trace -Irtl \
    --top-module fifo rtl/fifo.sv tb/fifo_main.cpp -o Vfifo
./obj_dir/Vfifo
```

Flags:

| Flag | Meaning |
|---|---|
| `--cc` | Generate C++ (as opposed to `--sc` for SystemC) |
| `--exe` | Also compile the listed `.cpp` into an executable |
| `--build` | Run `make` in `obj_dir` for you |
| `--trace` | Enable VCD tracing support; `--trace-fst` for FST |
| `--top-module name` | Which module is the top |
| `-Irtl` | Include and library search directory |
| `-o Vfifo` | Executable name inside `obj_dir/` |
| `-j 0` | Use all cores for the C++ build |
| `--x-assign unique --x-initial unique` | Randomise initial values, to catch reset bugs |
| `--assert` | Enable SystemVerilog assertions |
| `--timing` | Support `#delays` and event controls in the design (Verilator 5) |
| `-CFLAGS "-O2"` | Pass flags to the C++ compiler |
| `--Mdir dir` | Output directory instead of `obj_dir` |

A minimal `tb/fifo_main.cpp` for a design with `clk` and `rst_n`:

```cpp
#include "Vfifo.h"
#include "verilated.h"
#include "verilated_vcd_c.h"
#include <cstdio>

int main(int argc, char** argv) {
    Verilated::commandArgs(argc, argv);   // makes +plusargs available
    Verilated::traceEverOn(true);

    Vfifo* dut = new Vfifo;
    VerilatedVcdC* tfp = new VerilatedVcdC;
    dut->trace(tfp, 99);                  // 99 = depth of hierarchy to trace
    tfp->open("sim/fifo_verilator.vcd");

    vluint64_t time = 0;
    int errors = 0;

    // Reset for 5 cycles.
    dut->clk = 0; dut->rst_n = 0; dut->wr_en = 0; dut->rd_en = 0; dut->wr_data = 0;
    for (int i = 0; i < 10; i++) {
        dut->clk = !dut->clk;
        dut->eval();
        tfp->dump(time++);
    }
    dut->rst_n = 1;

    // Write 4 words.
    for (int i = 0; i < 4; i++) {
        dut->wr_en = 1; dut->wr_data = 0x10 + i;
        dut->clk = 1; dut->eval(); tfp->dump(time++);
        dut->clk = 0; dut->eval(); tfp->dump(time++);
    }
    dut->wr_en = 0;

    // Read them back and check.
    for (int i = 0; i < 4; i++) {
        dut->rd_en = 1;
        dut->clk = 1; dut->eval(); tfp->dump(time++);
        if (dut->rd_data != (unsigned)(0x10 + i)) {
            printf("FAIL: read %d got 0x%x expected 0x%x\n", i, dut->rd_data, 0x10 + i);
            errors++;
        }
        dut->clk = 0; dut->eval(); tfp->dump(time++);
    }

    tfp->close();
    dut->final();
    delete tfp;
    delete dut;
    printf(errors ? "FAIL (%d errors)\n" : "PASS\n", errors);
    return errors ? 1 : 0;
}
```

Notice the pattern: set inputs, toggle `clk`, call `eval()`, dump. Every
`eval()` settles the combinational logic; a rising edge of `clk` between
two `eval()` calls clocks the flip-flops. The testbench in C++ is fast but
verbose; that is why lesson 10 moves to cocotb, which drives the same
Verilator model from Python.

Port types in C++: 1 to 8 bits become `CData` (unsigned char), up to 16
`SData`, up to 32 `IData`, up to 64 `QData`, wider become `VlWide` arrays.

### 4.3 The `--binary` flow with a SystemVerilog testbench

Verilator 5 can run a SystemVerilog testbench directly, including
`initial` blocks with `#delays`, `$display`, and `$finish`, when given
`--binary` (which implies `--cc --exe --build --timing --main`, that is,
Verilator writes the `main()` for you).

```
verilator --binary -Wall --trace -Irtl --top-module fifo_tb \
    rtl/fifo.sv tb/fifo_tb.sv -o Vfifo_tb
./obj_dir/Vfifo_tb +seed=7
```

Requirements for the testbench to work under `--binary`:

- Use `` `timescale`` in every file, or pass `--timescale 1ns/1ps`.
- Clock generation with `always #5 clk = ~clk;` works (needs `--timing`,
  which `--binary` enables).
- `$dumpfile` and `$dumpvars` work when `--trace` is given.
- Avoid `x` and `z` checks (`=== 1'bx`); Verilator is two-state.
- Avoid `fork`/`join` with delays in older versions; Verilator 5.020 and
  later support most of it.
- `$fatal` and `$finish` set the exit code correctly.

Warnings from `-Wall` on the testbench are often noise (unused signals,
width of literals); pass `-Wno-fatal` to keep going, or put testbench
waivers in a `.vlt` file, and keep `-Wall` strict for `rtl/`.

This flow means the same testbench runs under both Icarus and Verilator;
the universal Makefile in section 8 does exactly that. Verilator is 10 to
100 times faster, which matters from lesson 08 when a test runs thousands
of instructions.

---

## 5. Yosys

Yosys reads Verilog, converts it to an internal netlist, applies passes
(each a command), and writes results. You drive it either with `-p
"command; command"` on the command line or with a script file.

### 5.1 The basics

```
yosys -p "read_verilog -sv rtl/alu.sv; synth -top alu; stat"
yosys -q -s syn/alu.ys          # -q: quiet, -s: run a script
yosys -l syn/alu.log -s syn/alu.ys   # also write a log
```

A script, `syn/alu.ys`:

```
# Read the design. -sv enables SystemVerilog syntax.
read_verilog -sv rtl/alu.sv

# Elaborate with the given top and check for problems.
hierarchy -check -top alu

# Generic synthesis: converts always blocks to netlist, optimises, maps
# to Yosys's internal gate cells ($_AND_, $_DFF_P_, ...).
synth -top alu

# Report the cell counts.
stat

# Write the gate-level netlist (for gate-level simulation or OpenSTA).
write_verilog -noattr syn/alu_netlist.v

# Write JSON (for the netlistsvg schematic viewer or nextpnr).
write_json syn/alu.json
```

Commands you will use:

| Command | Purpose |
|---|---|
| `read_verilog -sv files` | Parse. Add `-D NAME` for defines, `-I dir` for includes. |
| `hierarchy -check -top name` | Resolve module instantiations, set the top, error on missing modules. |
| `proc` | Convert `always` blocks to multiplexers and flip-flops. Part of `synth`. |
| `opt`, `opt_clean` | Optimise, remove dead logic. |
| `fsm` | Detect and re-encode state machines. Part of `synth`. |
| `memory` | Map memories to `$mem` cells or flip-flops. |
| `techmap` | Map to internal gate cells. |
| `abc` | Logic optimisation with the ABC tool; also used for mapping to a real cell library. |
| `synth -top name` | The whole generic flow above. Options: `-flatten` to remove hierarchy, `-noabc`. |
| `stat` | Cell counts. Add `-liberty lib.lib` to report area. |
| `show` | Draw the netlist as a diagram (needs graphviz: `brew install graphviz`). `show -format svg -prefix syn/alu`. |
| `write_verilog`, `write_json`, `write_blif` | Output formats. |
| `dfflibmap -liberty lib.lib` | Map flip-flops to a real library. |
| `abc -liberty lib.lib` | Map combinational logic to a real library. |
| `check -assert` | Fail on undriven wires, multiple drivers, and other structural problems. |
| `tee -o file cmd` | Send a command's output to a file. |
| `help cmd` | Documentation for any command. |

### 5.2 Mapping to SKY130 cells

From lesson 09 you will want real area numbers and a netlist for OpenSTA.
With the PDK installed (`01-toolchain-setup-macos.md` section 13), the
liberty file is under the PDK directory at a path like
`sky130A/libs.ref/sky130_fd_sc_hd/lib/sky130_fd_sc_hd__tt_025C_1v80.lib`:

```
read_verilog -sv rtl/cpu.sv rtl/alu.sv rtl/regfile.sv
hierarchy -check -top cpu
synth -top cpu -flatten
dfflibmap -liberty $::env(LIB)
abc -liberty $::env(LIB)
opt_clean
stat -liberty $::env(LIB)
write_verilog -noattr syn/cpu_sky130.v
```

Run with `LIB=/path/to/the.lib yosys -s syn/cpu.ys`. The `stat` output now
reports area in square micrometres, and `syn/cpu_sky130.v` is what OpenSTA
reads. `../05-physical-design/02-synthesis.md` explains what each pass is
doing.

### 5.3 Reading the `stat` output

```
   Number of cells:                 312
     $_ANDNOT_                       58
     $_DFF_P_                        40
     $_MUX_                          71
     $_NAND_                         21
     $_NOR_                          12
     $_OR_                           19
     $_XOR_                          44
     $_NOT_                          47
```

`$_DFF_P_` is the flip-flop count: it should equal the number of state
bits you intended. If it is much larger, a memory became flip-flops; if
smaller, logic was optimised away because an output is unused or a signal
is constant. Either way, the number tells you something.

---

## 6. cocotb Makefile variables

cocotb provides a Makefile system; your Makefile sets variables and
includes cocotb's. Full details in `../04-verification/02-cocotb.md`; the
variables:

| Variable | Meaning | Example |
|---|---|---|
| `SIM` | Simulator | `icarus`, `verilator`, `questa`, `xcelium` |
| `TOPLEVEL_LANG` | `verilog` or `vhdl` | `verilog` |
| `VERILOG_SOURCES` | Space-separated RTL files | `$(PWD)/rtl/fifo.sv` (absolute paths) |
| `TOPLEVEL` | Name of the top module (the DUT) | `fifo` |
| `MODULE` (cocotb 1.x) or `COCOTB_TEST_MODULES` (2.x) | Python module with the tests | `test_fifo` |
| `COCOTB_TESTCASE` / `TESTCASE` | Run only these tests | `test_fill_drain` |
| `COMPILE_ARGS` | Extra arguments to the compiler | `-g2012 -I$(PWD)/rtl` for Icarus; `-Wall --trace` for Verilator |
| `EXTRA_ARGS` | Extra arguments to both compile and run | |
| `SIM_ARGS` / `PLUSARGS` | Runtime arguments | `+seed=3` |
| `WAVES` | Enable waveform dump (Icarus: `1` adds a dump module; Verilator: `1` adds `--trace`) | `1` |
| `COCOTB_RANDOM_SEED` / `RANDOM_SEED` | Seed for cocotb's random | `1234` |
| `COCOTB_LOG_LEVEL` | `DEBUG`, `INFO`, `WARNING` | `INFO` |
| `COCOTB_RESOLVE_X` | What `x` becomes when read as an integer | `ZEROS`, `ONES`, `RANDOM`, `VALUE_ERROR` |
| `SIM_BUILD` | Build directory | `sim_build` |
| `COCOTB_RESULTS_FILE` | JUnit XML output | `results.xml` |
| `PYTHONPATH` | Where Python looks for test modules | `$(PWD)/tb` |

A minimal cocotb Makefile at `tb/Makefile`:

```make
SIM ?= icarus
TOPLEVEL_LANG ?= verilog
WAVES ?= 0

VERILOG_SOURCES += $(PWD)/../rtl/fifo.sv
TOPLEVEL = fifo
COCOTB_TEST_MODULES = test_fifo      # MODULE = test_fifo for cocotb 1.x
PYTHONPATH := $(PWD):$(PYTHONPATH)

ifeq ($(SIM),icarus)
  COMPILE_ARGS += -g2012 -I$(PWD)/../rtl
else ifeq ($(SIM),verilator)
  EXTRA_ARGS += -Wall -Wno-fatal
  ifeq ($(WAVES),1)
    EXTRA_ARGS += --trace --trace-structs
  endif
endif

include $(shell cocotb-config --makefiles)/Makefile.sim
```

Run with `make`, `make SIM=verilator`, `make WAVES=1`,
`make COCOTB_TESTCASE=test_fill_drain`. The results land in
`results.xml`, which the regression script in lesson 10 parses.

---

## 7. Verible: lint and format

Verible provides a formatter and a linter that understand SystemVerilog
fully. Use them from lesson 02 onward so your code has one consistent
style.

### 7.1 Format

```
verible-verilog-format --inplace rtl/*.sv tb/*.sv
verible-verilog-format --indentation_spaces=4 --column_limit=100 rtl/fifo.sv   # to stdout
verible-verilog-format --verify rtl/fifo.sv    # exit nonzero if it would change anything (for CI)
```

The formatter reads its options from a file passed with
`--flagfile=<file>`, so the whole repository can share one style. Create
`.verible-format` at the repository root:

```
--indentation_spaces=4
--column_limit=100
--assignment_statement_alignment=align
--case_items_alignment=align
--port_declarations_alignment=align
--named_parameter_alignment=align
--named_port_alignment=align
```

and run `verible-verilog-format --flagfile=.verible-format --inplace file`.

### 7.2 Lint

```
verible-verilog-lint rtl/*.sv
verible-verilog-lint --rules_config=.rules.verible_lint rtl/*.sv
verible-verilog-lint --help_rules=all | less     # list every rule
```

Verible's lint is about style (naming, `begin`/`end` usage, line length,
`always_ff` over `always`), while Verilator's is about correctness
(widths, latches, undriven). Use both. A `.rules.verible_lint` at the
root, one rule per line, adjusts the defaults:

```
-line-length
+explicit-parameter-storage-type
-no-trailing-spaces
+always-comb
```

`+rule` enables, `-rule` disables. Waive a single instance in code with a
comment: `// verilog_lint: waive rule-name`.

### 7.3 Other Verible tools

`verible-verilog-syntax --printtree file.sv` shows the parse tree.
`verible-verilog-diff` compares two files ignoring formatting.
`verible-verilog-ls` is the language server VS Code uses.

---

## 8. A universal Makefile for a lesson directory

This Makefile lives in a lesson directory laid out per section 10. It
supports both simulators with the same testbench, lint, synthesis, waves
and clean. Copy it, set the four variables at the top, and use it for
every lesson from 02 onward.

```make
# ---------------------------------------------------------------------------
# Universal lesson Makefile.  Usage:
#   make            simulate with Icarus (default)
#   make SIM=verilator
#   make lint       Verilator + Verible lint on rtl/
#   make format     Verible format rtl/ and tb/ in place
#   make synth      Yosys generic synthesis, prints cell counts
#   make wave       open the last VCD in the viewer
#   make clean
#   make run ARGS="+seed=5 +verbose"
# ---------------------------------------------------------------------------

TOP      ?= fifo                 # the design's top module
TB       ?= fifo_tb              # the testbench module
RTL      := $(wildcard rtl/*.sv rtl/*.v)
TBSRC    := $(wildcard tb/*.sv tb/*.v)
SIM      ?= icarus               # icarus | verilator
ARGS     ?=
WAVE     ?= 1                    # 1 = define DUMP_WAVES
VIEWER   ?= gtkwave              # gtkwave | surfer

SIMDIR   := sim
SYNDIR   := syn
VCD      := $(SIMDIR)/$(TB).vcd
GTKW     := $(SIMDIR)/$(TB).gtkw

IVFLAGS  := -g2012 -Wall -I rtl -s $(TB)
VLFLAGS  := -Wall -Wno-fatal -Irtl --top-module $(TB) --timescale 1ns/1ps
ifeq ($(WAVE),1)
  IVFLAGS += -D DUMP_WAVES
  VLFLAGS += -D DUMP_WAVES --trace
endif

.PHONY: all run lint format synth wave clean dirs

all: run

dirs:
	@mkdir -p $(SIMDIR) $(SYNDIR)

# ------------------------------------------------------------- simulation --
ifeq ($(SIM),icarus)
$(SIMDIR)/$(TB).out: $(RTL) $(TBSRC) | dirs
	iverilog $(IVFLAGS) -o $@ $(RTL) $(TBSRC)

run: $(SIMDIR)/$(TB).out
	vvp $< $(ARGS) | tee $(SIMDIR)/$(TB).log
	@grep -q "^PASS" $(SIMDIR)/$(TB).log
else ifeq ($(SIM),verilator)
$(SIMDIR)/V$(TB): $(RTL) $(TBSRC) | dirs
	verilator --binary $(VLFLAGS) -j 0 --Mdir $(SIMDIR)/obj_$(TB) \
	    -o ../V$(TB) $(RTL) $(TBSRC)

run: $(SIMDIR)/V$(TB)
	$< $(ARGS) | tee $(SIMDIR)/$(TB).log
	@grep -q "^PASS" $(SIMDIR)/$(TB).log
else
run:
	$(error SIM must be icarus or verilator)
endif

# ------------------------------------------------------------------- lint --
lint:
	verilator --lint-only -Wall -Irtl --top-module $(TOP) $(RTL)
	verible-verilog-lint $(RTL)

format:
	verible-verilog-format --flagfile=../../.verible-format --inplace $(RTL) $(TBSRC)

# -------------------------------------------------------------- synthesis --
synth: | dirs
	yosys -q -l $(SYNDIR)/$(TOP).log -p \
	  "read_verilog -sv $(RTL); hierarchy -check -top $(TOP); synth -top $(TOP); \
	   stat; write_verilog -noattr $(SYNDIR)/$(TOP)_netlist.v; write_json $(SYNDIR)/$(TOP).json"
	@grep -A 40 "Number of cells" $(SYNDIR)/$(TOP).log | head -40

# ------------------------------------------------------------------ waves --
wave:
	@test -f $(VCD) || (echo "no $(VCD); run 'make WAVE=1' first" && exit 1)
	@if [ -f $(GTKW) ] && [ "$(VIEWER)" = gtkwave ]; then $(VIEWER) $(VCD) $(GTKW) & \
	 else $(VIEWER) $(VCD) & fi

# ------------------------------------------------------------------ clean --
clean:
	rm -rf $(SIMDIR)/*.out $(SIMDIR)/*.log $(SIMDIR)/*.vcd $(SIMDIR)/*.fst \
	       $(SIMDIR)/obj_* $(SIMDIR)/V* $(SYNDIR)/*.log $(SYNDIR)/*_netlist.v $(SYNDIR)/*.json
```

Points to notice:

- The testbench must print a line starting with `PASS` on success; `grep`
  turns that into an exit code, so `make` fails when the test fails.
- The same `tb/*.sv` runs under both simulators. Keep testbenches to the
  subset both accept (section 4.3).
- `-s $(TB)` and `--top-module $(TB)` make the testbench the root; the
  design is found because the testbench instantiates it.
- Waves are dumped only when `WAVE=1` (the default here; set `WAVE=0` in
  regressions).
- The `.gtkw` file is picked up automatically if present.
- `$(RTL)` is a wildcard: any file in `rtl/` is compiled. Keep only one
  design per lesson directory, or list files explicitly.

Make gotcha: recipe lines must start with a tab, not spaces. If you copy
this from a viewer that converted tabs, `make` reports "missing separator".

---

## 9. Git workflow for hardware projects

### 9.1 `.gitignore`

Simulation and synthesis produce large, regenerable files. Never commit
them. At the repository root:

```
# simulation outputs
*.vcd
*.fst
*.fst.hier
*.out
*.vvp
*.log
sim/
sim_build/
obj_dir/
results.xml
__pycache__/
*.pyc
.pytest_cache/

# synthesis and physical design outputs
syn/*.log
syn/*_netlist.v
syn/*.json
runs/
*.gds
*.gds.gz
*.lef
*.def
*.spef
*.sdf

# toolchain
.venv/
*.o
*.elf
*.bin
!sw/*.hex          # keep small program hex files that tests depend on

# editors and OS
.vscode/settings.json
.DS_Store
*~
*.swp
```

Do commit: RTL, testbenches, Makefiles, `.gtkw` views, small `.hex`
programs, OpenLane `config.json`, and the reports you cite in a README
(copy them into `docs/` with a name like `sta_summary_2026-03-01.txt`).
Do not commit a GDS unless it is a tapeout submission, in which case the
Tiny Tapeout repository handles it.

### 9.2 Branching and commits

- `main` always passes `make regress`. Work on a branch per lesson or
  feature: `git switch -c lesson-07-fifo`.
- Commit at the end of every session. A commit message for hardware
  should say what changed in behaviour, not just what files: "fifo: fix
  full flag when depth is not a power of two" is good; "update fifo.sv"
  is not.
- Tag milestones: `git tag -a v0.3-lesson07 -m "FIFO passes random test"`.
- When you find a bug, commit the failing test first, then the fix, as
  two commits. The history then documents what the bug was.

### 9.3 Reviews, even alone

Before merging a lesson branch, read your own diff on GitHub as if
reviewing a colleague. Check: lint clean, tests pass, README updated,
no debug `$display` left in RTL, no commented-out code. This habit is
what companies mean by "code review culture".

### 9.4 Large files and generated files

If you must keep a large binary (an FPGA bitstream, a GDS), use Git LFS
(`brew install git-lfs`, `git lfs track "*.gds"`), or attach it to a
GitHub release instead of committing it.

---

## 10. Directory conventions

From lesson 02, every lesson directory looks like this:

```
lessons/07-fifo/
  README.md          what, why, how to run, results, bugs found
  Makefile           the universal Makefile from section 8
  rtl/               synthesisable design only, one module per file, file name = module name
    fifo.sv
  tb/                testbenches and test-only helpers
    fifo_tb.sv
    test_fifo.py     (cocotb, from lesson 10)
    Makefile         (cocotb Makefile, from lesson 10)
  sim/               all simulation outputs; git-ignored except .gtkw files
    fifo_tb.gtkw
  syn/               synthesis scripts and constraints (committed) and outputs (ignored)
    fifo.ys
    fifo.sdc
  sw/                programs for the CPU lessons: .S, .c, linker script, .hex
  docs/              diagrams, reports you cite, notes
    fifo_block.png
```

Rules:

- `rtl/` contains nothing that cannot be synthesised: no `initial` (except
  for memory initialisation with `$readmemh`, which synthesis tools and
  FPGAs accept), no `#delay`, no `$display`. If Verilator lint passes on
  `rtl/` alone, the rule is satisfied.
- One module per file, and the file name equals the module name. Yosys
  `-y`, Verilator, and every commercial tool rely on this.
- `.sv` extension for everything new, compiled with `-g2012`. Lesson 01's
  `.v` files are fine as they are.
- Testbench module name is the design name plus `_tb`.
- `sim/` and `syn/` are created by `make dirs`; they exist in git only
  through the committed files inside them.
- Shared modules used by many lessons (a two-flop synchroniser, the UART)
  go in a top-level `common/rtl/` and are referenced with `-I` and `-y`
  paths; do not copy files between lessons.

---

## 11. Pitfalls

- **Forgetting `-g2012`** and then spending an hour on a "syntax error"
  at a `logic` declaration.
- **Relative paths in cocotb `VERILOG_SOURCES`.** cocotb runs the
  simulator from `sim_build/`; use `$(PWD)/...`.
- **Trusting `vvp`'s exit code.** It is 0 even on failure unless you use
  `$fatal`; grep for `PASS` as the Makefile does.
- **Editing generated files.** `obj_dir/` and `syn/*_netlist.v` are
  outputs. If you edit them, the next build overwrites your work.
- **`make` says "Nothing to be done" after you changed a file** that the
  Makefile does not list in the dependencies (an included `.vh`, a `.hex`
  program). Add it to the prerequisites, or `make clean`.
- **Verilator two-state versus Icarus four-state.** A design that "works"
  in Verilator but shows `x` in Icarus has a reset bug. Run both.
- **Wildcards picking up stray files.** A backup `fifo_old.sv` in `rtl/`
  gets compiled and defines a duplicate module. Keep `rtl/` clean.
- **Tabs in Makefiles.** Recipes need a real tab character.

---

## 12. Exercises

**Easy**
1. Convert lesson 01 to the directory layout in section 10 and the
   Makefile in section 8. `make`, `make lint`, `make synth`, `make wave`
   must all work.
2. Add a `+verbose` plusarg to the lesson 01 testbench that prints every
   input change, and run with and without it.

**Medium**
3. Write the `.gtkw` for lesson 01 with the inputs grouped as a 2-bit bus
   in binary and the outputs below. Commit it and confirm `make wave`
   restores the view.
4. Run the lesson 02 ALU testbench under both simulators and time them
   with `time make` and `time make SIM=verilator`. Increase the random
   test count until the difference is obvious.
5. Write a `.verible-format` and `.rules.verible_lint` for the repository,
   format every file, and commit the result as a single "style" commit.

**Hard**
6. Write a top-level `Makefile` that runs `make run WAVE=0` in every
   lesson directory and prints a table of PASS/FAIL. This becomes the
   regression in lesson 10.
7. Write a Verilator C++ main for the lesson 03 counter that reads the
   number of cycles from a plusarg (`Verilated::commandArgs` and
   `Verilated::commandArgsPlusMatch`) and checks the final count.
8. Use Yosys `show` (with graphviz) to draw the lesson 02 full adder, then
   draw it again after `abc`. Explain the difference in gate types.

---

## Where this shows up in a real chip

A company's version of this document is its "flow" or "methodology"
guide, usually hundreds of pages, and the Makefile is replaced by a
framework (in-house Python, or tools like FuseSoC, Bender or Edalize)
that assembles file lists from hundreds of blocks, selects the simulator,
and submits jobs to a compute farm. The commands underneath are the same
shape as the ones here: a compiler with flags, a runner with plusargs, a
waveform viewer with saved views, a synthesis script, a lint step, and a
directory convention everybody follows. An engineer who has built a clean
flow for their own project understands the company flow on the first day
and, more importantly, knows what to do when it breaks.
