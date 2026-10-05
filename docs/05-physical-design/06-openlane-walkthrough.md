# OpenLane walkthrough: from a Verilog counter to a GDS on your laptop

**What you will learn**
- How to install OpenLane 2 on macOS with Apple Silicon, using Nix or Docker, with the actual commands and the problems you will hit.
- How to install the SKY130 PDK with ciel (formerly volare).
- What every important field in `config.json` means.
- How to run the flow on a counter, what the run directory contains, and how to read the final reports for area, timing, DRC, LVS, and antenna.
- How to view the result in KLayout and iterate on timing.
- The most common failures and their fixes.
- How the same flow works inside the Tiny Tapeout template.

**Prerequisites**
- The five previous chapters in this directory. You should know what synthesis, placement, CTS, routing, STA, DRC, and LVS are before running them.
- A Mac with Apple Silicon (M1 or later), at least 16 GB of RAM, 30 GB of free disk, and a reasonable internet connection (the PDK download is several gigabytes).
- Comfort with the terminal: `cd`, `ls`, editing a text file, running a command and reading its output.

A note on names: OpenLane 2 was developed by Efabless. After Efabless closed in 2025, development continued under the FOSSi Foundation, where the same code is also published as **LibreLane**. The commands and configuration in this chapter apply to both; where the package name differs, both are given.

---

## 1. Why a walkthrough

The previous chapters explained each step in principle. Nothing replaces running the flow yourself, watching it fail, and reading the log to find out why. This chapter is meant to be followed at a terminal, with the reader typing every command. Where a step commonly fails on a Mac, the failure and its fix are given inline, because that is where beginners give up.

The design we will harden is the 8-bit counter from `02-synthesis.md`. It is small enough to run in about five minutes and large enough that every step of the flow does something visible.

---

## 2. Installing OpenLane 2

There are two supported routes. **Nix** gives native Apple Silicon binaries and is the fastest once installed. **Docker** is simpler to understand and easier to remove but runs some tools under emulation and is slower.

### 2.1 Route A: Nix (recommended)

**Step 1. Install Nix.** The OpenLane documentation recommends the official installer, which on macOS creates a separate APFS volume for the Nix store:

```
sh <(curl -L https://nixos.org/nix/install)
```

Follow the prompts. It will ask for your password to create the volume and edit the shell startup files. When it finishes, **open a new terminal window** so the `nix` command is on your PATH. Check:

```
nix --version
```

**Step 2. Enable flakes and the binary cache.** Without the cache, Nix will compile OpenROAD, Yosys, Magic, and KLayout from source, which takes hours on a laptop. Create or edit `~/.config/nix/nix.conf`:

```
mkdir -p ~/.config/nix
cat >> ~/.config/nix/nix.conf <<'EOF'
experimental-features = nix-command flakes
extra-substituters = https://openlane.cachix.org
extra-trusted-public-keys = openlane.cachix.org-1:qqdwh+QMNGmZauuP1H3q/NGpTP8Sv8vv9Gp2m+mH7Gs=
EOF
```

(The exact public key is printed in the OpenLane documentation. If it has rotated, copy it from there.)

On macOS the multi-user Nix daemon may need the cache added to `/etc/nix/nix.conf` instead, and then a restart:

```
sudo launchctl kickstart -k system/org.nixos.nix-daemon
```

**Step 3. Get OpenLane.**

```
git clone https://github.com/efabless/openlane2 ~/openlane2
cd ~/openlane2
nix-shell
```

(For LibreLane: `git clone https://github.com/librelane/librelane ~/librelane`, then `nix-shell` inside it.)

The first `nix-shell` downloads several gigabytes from the cache. Ten to thirty minutes on a good connection. When it finishes, your prompt changes and every tool is available:

```
openlane --version
yosys --version
openroad -version
magic --version
klayout -v
```

**Step 4. Smoke test.**

```
openlane --smoke-test
```

This downloads the PDK (see section 3) and runs a tiny design through the whole flow. If it prints `Smoke test passed`, everything works.

**Known issues on Apple Silicon with Nix:**

| Symptom | Cause | Fix |
|---|---|---|
| `nix: command not found` after install | Shell startup not reloaded | Open a new terminal, or `source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh` |
| `nix-shell` starts compiling OpenROAD | Cache not enabled or key wrong | Check `nix.conf`, restart the daemon, `nix-shell` again |
| `error: experimental Nix feature 'flakes' is disabled` | Missing `experimental-features` line | Add it to `nix.conf` |
| `No space left on device` | Nix store on a small volume | Free space; `nix-collect-garbage -d` removes old versions |
| KLayout GUI does not open | Missing X or Qt permissions | Use `klayout` from the nix-shell, not a Homebrew one; allow it in System Settings, Privacy |
| Very slow first run | Rosetta or cache miss | Confirm `uname -m` prints `arm64` and that binaries are native: `file $(which openroad)` |

### 2.2 Route B: Docker

**Step 1. Install Docker Desktop for Mac (Apple Silicon build)**, or the lighter Colima (`brew install colima docker` then `colima start --cpu 4 --memory 8`). Confirm with `docker run --rm hello-world`.

**Step 2. Install the OpenLane Python package.** Use a virtual environment:

```
python3 -m venv ~/olenv
source ~/olenv/bin/activate
pip install openlane
```

(For LibreLane: `pip install librelane`, and the command becomes `librelane`.)

**Step 3. Smoke test in Docker.**

```
openlane --dockerized --smoke-test
```

`--dockerized` pulls the OpenLane image (which contains all the tools) and runs the flow inside it, mounting your current directory and the PDK directory. The Python package on the host only orchestrates.

**Known issues with Docker on Apple Silicon:**

| Symptom | Cause | Fix |
|---|---|---|
| `no matching manifest for linux/arm64` | Image not multi-arch for that version | Add `--docker-platform linux/amd64` or upgrade to a version with arm64 images |
| Runs but 5 to 10 times slower than expected | amd64 image under Rosetta emulation | Use an arm64 image or switch to Nix |
| `PDK_ROOT` not found inside the container | PDK on a path not mounted | Keep the PDK in your home directory (`~/.ciel` or `~/.volare`) or pass `--docker-mount` |
| Permission denied writing `runs/` | Container user mismatch | Run from a directory you own; newer versions map the user automatically |
| KLayout or OpenROAD GUI does not open from Docker | No display forwarding | Install KLayout natively (`brew install --cask klayout`) and open the GDS from the host |

### 2.3 Which route

If you will run the flow more than a handful of times, use Nix. Docker is fine for a one-off.

---

## 3. Installing the SKY130 PDK

OpenLane needs a specific PDK version matching the tool versions. **ciel** (the renamed **volare**) is the tool that fetches pre-built PDK snapshots. Inside the Nix shell, or in the virtual environment for Docker:

```
pip install ciel          # not needed inside nix-shell
ciel ls-remote --pdk-family sky130
```

This lists available versions by commit hash. OpenLane knows which one it wants; the simplest way to get it is to let OpenLane do it:

```
openlane --smoke-test        # downloads the right version to ~/.ciel
```

Or explicitly:

```
ciel enable --pdk-family sky130 <hash from openlane's requirements>
```

The PDK lands in `~/.ciel/sky130/versions/<hash>/` with a symlink from `~/.ciel/sky130A`. Set the environment variable so every tool finds it:

```
export PDK_ROOT=~/.ciel
export PDK=sky130A
```

Put those in your shell startup file. What you get:

```
$PDK_ROOT/sky130A/
  libs.ref/
    sky130_fd_sc_hd/
      lib/      sky130_fd_sc_hd__tt_025C_1v80.lib, ss_100C_1v60, ff_n40C_1v95 ...
      lef/      sky130_fd_sc_hd.lef, sky130_fd_sc_hd__nom.tlef
      gds/      sky130_fd_sc_hd.gds
      verilog/  sky130_fd_sc_hd.v, primitives.v
      spice/    sky130_fd_sc_hd.spice
      cdl/      ...
    sky130_fd_sc_hs/, sky130_fd_io/, sky130_fd_pr/, sky130_sram_macros/ ...
  libs.tech/
    openlane/   default config for OpenLane per cell library
    magic/      sky130A.magicrc, tech file, DRC deck
    klayout/    layer properties, DRC and LVS scripts
    netgen/     setup for LVS
    openroad/   RC extraction tables
    ngspice/    transistor models
```

Older flows use `volare` with identical arguments (`volare enable --pdk sky130 <hash>`, PDK in `~/.volare`). The `gf180mcu` family works the same way.

---

## 4. The design

Make a project directory:

```
mkdir -p ~/ol-counter/src
cd ~/ol-counter
```

`src/counter.v`:

```verilog
// 8-bit counter with synchronous active-low reset and enable
module counter (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       en,
    output reg  [7:0] count
);
    always @(posedge clk) begin
        if (!rst_n)
            count <= 8'd0;
        else if (en)
            count <= count + 8'd1;
    end
endmodule
```

Plain Verilog-2001 is used here because OpenLane's default synthesis reads Verilog; SystemVerilog needs the `VERILOG_FILES` to be preprocessed or `USE_SYNLIG: true` in newer versions. Keep it simple for the first run.

A quick simulation before hardening is always worth it:

```verilog
// src/tb_counter.v (not part of the flow)
`timescale 1ns/1ps
module tb;
    reg clk = 0, rst_n = 0, en = 0;
    wire [7:0] count;
    counter dut (.clk(clk), .rst_n(rst_n), .en(en), .count(count));
    always #5 clk = ~clk;
    initial begin
        #12 rst_n = 1;
        #10 en = 1;
        #100;
        if (count == 8'd10) $display("PASS count=%0d", count);
        else                $display("FAIL count=%0d", count);
        $finish;
    end
endmodule
```

```
iverilog -g2012 -o sim src/counter.v src/tb_counter.v && vvp sim
```

Expect `PASS count=10`.

---

## 5. config.json

`~/ol-counter/config.json`:

```json
{
    "DESIGN_NAME": "counter",
    "VERILOG_FILES": ["dir::src/counter.v"],
    "CLOCK_PORT": "clk",
    "CLOCK_PERIOD": 10.0,
    "FP_SIZING": "absolute",
    "DIE_AREA": [0, 0, 100, 100],
    "FP_CORE_UTIL": 40,
    "PL_TARGET_DENSITY_PCT": 50,
    "meta": {"version": 2}
}
```

### 5.1 The fields

| Field | Meaning | Notes |
|---|---|---|
| `DESIGN_NAME` | The top module name | Must match the Verilog `module` exactly. |
| `VERILOG_FILES` | List of RTL files | `dir::` means relative to the config file's directory. Globs like `dir::src/*.v` work. |
| `CLOCK_PORT` | The top-level clock input | Used to generate the SDC's `create_clock` and to drive CTS. If wrong, there is no clock tree and timing is garbage. |
| `CLOCK_PERIOD` | Period in nanoseconds | 10.0 is 100 MHz. Sets the setup budget for every path. |
| `FP_SIZING` | `absolute` or `relative` | `absolute` uses `DIE_AREA`; `relative` computes the die from `FP_CORE_UTIL`. |
| `DIE_AREA` | `[x0, y0, x1, y1]` in micrometres | Only with `absolute`. 100 x 100 is generous for a counter (26 cells); it will be mostly fill. |
| `FP_CORE_UTIL` | Target utilisation in percent | With `relative` sizing this sets the die size. With `absolute` it is advisory but still used by some steps. |
| `PL_TARGET_DENSITY_PCT` | Global placement density in percent | Must be above `FP_CORE_UTIL` by 5 to 10. |
| `meta.version` | Config format version | 2 for OpenLane 2. |

Other fields you will meet soon:

| Field | Meaning |
|---|---|
| `FP_PDN_VPITCH`, `FP_PDN_HPITCH` | Power strap pitch in micrometres. For a 100 x 100 die, the default of about 150 places no straps; set to 30. |
| `FP_PDN_CORE_RING` | `true` to add a power ring around the core. |
| `FP_PIN_ORDER_CFG` | Path to a file placing pins on specific sides. |
| `SYNTH_STRATEGY` | `AREA 0` through `AREA 3`, `DELAY 0` through `DELAY 4`. Trades area against speed in ABC. |
| `MAX_FANOUT_CONSTRAINT` | Fanout limit, default 10. |
| `RUN_HEURISTIC_DIODE_INSERTION`, `GRT_REPAIR_ANTENNAS` | Antenna handling. |
| `RUN_KLAYOUT_DRC`, `RUN_MAGIC_DRC` | Enable the two DRC tools (both default on). |
| `VDD_NETS`, `GND_NETS` | Power net names, default `VPWR` and `VGND`. |
| `EXTRA_LEFS`, `EXTRA_GDS_FILES`, `EXTRA_LIBS` | For including macros. |
| `MACROS` | Newer structured way to include macros with their positions. |
| `pdk::sky130A` | A section that applies only for that PDK. |

For the 100 x 100 die, add straps that actually land on the core:

```json
    "FP_PDN_VPITCH": 30,
    "FP_PDN_HPITCH": 30,
```

The full documentation of every variable is in the OpenLane repository under `docs/source/reference/`, and `openlane --help` and `openlane config --help` show the flow options.

---

## 6. Running the flow

```
cd ~/ol-counter
openlane config.json            # in nix-shell
# or
openlane --dockerized config.json
```

The output scrolls for a few minutes. Each step announces itself:

```
[INFO] Starting a new run of the 'Classic' flow with the tag 'RUN_2026-09-22_10-15-33'.
[1/78] Verilator.Lint ... done
[2/78] Checker.LintTimingConstructs ... done
[3/78] Checker.LintErrors ... done
[4/78] Yosys.JsonHeader ... done
[5/78] Yosys.Synthesis ... done
[6/78] Checker.YosysUnmappedCells ... done
[7/78] Checker.YosysSynthChecks ... done
[8/78] OpenROAD.CheckSDCFiles ... done
[9/78] OpenROAD.STAPrePNR ... done
[10/78] OpenROAD.Floorplan ... done
...
[35/78] OpenROAD.CTS ... done
...
[46/78] OpenROAD.DetailedRouting ... done
...
[63/78] Magic.DRC ... done
[64/78] Checker.MagicDRC ... done
[65/78] KLayout.DRC ... done
[66/78] Checker.KLayoutDRC ... done
[67/78] Magic.SpiceExtraction ... done
[68/78] Checker.IllegalOverlap ... done
[69/78] Netgen.LVS ... done
[70/78] Checker.LVS ... done
...
[78/78] Misc.ReportManufacturability ... done
[INFO] Flow complete.
```

The step numbers and count change between versions. If the run stops, the last line names the failing step and the log file to read.

---

## 7. The run directory

```
runs/RUN_2026-09-22_10-15-33/
  01-verilator-lint/
  05-yosys-synthesis/
      counter.nl.v              netlist
      reports/stat.rpt          cell counts and area
      yosys-synthesis.log
  09-openroad-staprepnr/
      nom_tt_025C_1v80/ ... max.rpt, min.rpt
      summary.rpt
  10-openroad-floorplan/
      counter.def, counter.odb
  ...
  35-openroad-cts/
      reports/                  skew, insertion delay
  46-openroad-detailedrouting/
      counter.def
      openroad-detailedrouting.log     DRT violations count
  55-openroad-rcx/
      counter.nom.spef, counter.min.spef, counter.max.spef
  56-openroad-stapostpnr/
      summary.rpt               <- the timing table you want
      nom_tt_025C_1v80/max.rpt, min.rpt ...
      max_ss_100C_1v60/ ...
      min_ff_n40C_1v95/ ...
  63-magic-drc/
      reports/drc.rpt, drc_violations.magic.rpt
  65-klayout-drc/
      reports/drc.klayout.xml
  69-netgen-lvs/
      lvs.rpt, netgen-lvs.log
  final/
      gds/counter.gds
      def/counter.def
      lef/counter.lef
      nl/counter.nl.v           netlist without power pins
      pnl/counter.pnl.v         powered netlist (for LVS and GLS)
      spef/nom/, min/, max/
      sdc/counter.sdc
      lib/                      a .lib for this block, for use as a macro
      metrics.json              every number from every step
      metrics.csv
  error.log, warning.log, flow.log
  resolved.json                 the config with every default filled in
```

The `.odb` files are OpenROAD's binary database; `.def` is the text equivalent. `resolved.json` is worth reading once: it shows every variable the flow used, including the hundreds you did not set.

---

## 8. Reading the reports

### 8.1 Synthesis area

`05-yosys-synthesis/reports/stat.rpt`:

```
   Number of cells:                 26
     sky130_fd_sc_hd__a21oi_1        3
     sky130_fd_sc_hd__and3_1         2
     sky130_fd_sc_hd__and4_1         1
     sky130_fd_sc_hd__dfxtp_1        8
     ...
   Chip area for module '\counter': 246.4128
```

246 square micrometres. The die is 10,000, so utilisation is 2.5 percent; the rest will be fill and decap. That is fine for a tutorial and would be wasteful for a real chip.

### 8.2 Timing

`56-openroad-stapostpnr/summary.rpt`:

```
┏━━━━━━━━━━━━━━━━━━━┳━━━━━━━━━━━━━┳━━━━━━━━━━━━┳━━━━━━━━━━━━┳━━━━━━━━━━━┳━━━━━━━━━━━━┳━━━━━━━━━━━━━┓
┃ Corner/Group      ┃ Hold WNS    ┃ Reg to Reg ┃ Hold TNS   ┃ Setup WNS ┃ Reg to Reg ┃ Setup TNS   ┃
┡━━━━━━━━━━━━━━━━━━━╇━━━━━━━━━━━━━╇━━━━━━━━━━━━╇━━━━━━━━━━━━╇━━━━━━━━━━━╇━━━━━━━━━━━━╇━━━━━━━━━━━━━┩
│ Overall           │ 0.2891      │ 0.3204     │ 0.0000     │ 6.9812    │ 8.1103     │ 0.0000      │
│ nom_tt_025C_1v80  │ 0.3550      │ 0.3812     │ 0.0000     │ 8.0421    │ 8.6650     │ 0.0000      │
│ nom_ss_100C_1v60  │ 0.4210      │ 0.4633     │ 0.0000     │ 6.9812    │ 8.1103     │ 0.0000      │
│ nom_ff_n40C_1v95  │ 0.2891      │ 0.3204     │ 0.0000     │ 8.5500    │ 8.9012     │ 0.0000      │
│ min_tt_025C_1v80  │ ...
│ max_ss_100C_1v60  │ ...
└───────────────────┴─────────────┴────────────┴────────────┴───────────┴────────────┴─────────────┘
```

Reading it: the worst setup slack across all corners is 6.98 ns (at the slow corner, as expected from chapter 3) and the worst hold slack is 0.29 ns (at the fast corner, also as expected). Both positive, TNS zero: timing is met everywhere. The reg-to-reg columns exclude IO paths; the overall includes them, which is why overall is slightly worse (the IO paths have the default input/output delays eating into the budget).

To see the actual critical path, open `56-openroad-stapostpnr/max_ss_100C_1v60/max.rpt` and read it with chapter 3.

### 8.3 DRC

`63-magic-drc/reports/drc.rpt` should end with:

```
[INFO]: COUNT: 0
[INFO]: No DRC violations found.
```

and `65-klayout-drc/reports/drc.klayout.xml` should contain no `<item>` elements. `metrics.json` has `magic__drc_error__count: 0` and `klayout__drc_error__count: 0`.

### 8.4 LVS

`69-netgen-lvs/lvs.rpt` should end with:

```
Final result: Circuits match uniquely.
```

and `metrics.json` has `design__lvs_error__count: 0`.

### 8.5 Antenna

`metrics.json`: `route__antenna_violation__count: 0`. If not zero, `50-openroad-checkantennas/reports/antenna.rpt` lists the nets.

### 8.6 The manufacturability summary

The last step prints:

```
Design Name: counter
Run Directory: runs/RUN_2026-09-22_10-15-33
----------------------------------------
Magic DRC Summary:
  Violations: 0
KLayout DRC Summary:
  Violations: 0
LVS Summary:
  Errors: 0
Antenna Summary:
  Violations: 0
Timing Summary:
  Setup WNS: 6.98 ns   Hold WNS: 0.29 ns
```

If all of these are zero and slacks are positive, the design is signoff-clean for a shuttle precheck.

### 8.7 metrics.json

Every step writes metrics. Useful ones:

```
design__instance__count: 245              (including fill, tap, decap)
design__instance__count__stdcell: 38      (real logic + clock + hold buffers)
design__instance__area: 1230.5
design__instance__utilization: 0.12
design__die__area: 10000
synthesis__check_error__count: 0
timing__setup__ws: 6.98
timing__hold__ws: 0.29
timing__setup__tns: 0
timing__hold__tns: 0
route__wirelength: 1834
route__drc_errors: 0
power__total: 0.000121   (W, from a default activity guess)
ir__drop__worst: 0.0031
```

Note `design__instance__count__stdcell` of 38 versus 26 from synthesis: CTS added clock buffers, and hold repair or resizing added a few more.

---

## 9. Viewing the layout

### 9.1 KLayout

From inside the run:

```
openlane --last-run --flow OpenInKLayout config.json
```

This opens KLayout with the SKY130 layer properties loaded so that met1 is blue, met2 is red, and so on. Alternatively open the GDS directly:

```
klayout -l $PDK_ROOT/sky130A/libs.tech/klayout/tech/sky130A.lyp \
        runs/RUN_*/final/gds/counter.gds
```

In the layer panel on the right, double-click a layer to toggle it. Turn off `met4` and `met5` to see past the power straps. Zoom in (scroll wheel) to a row. Press `F2` to fit. Use the ruler (`Ctrl+R` or the toolbar) to measure a cell width: you should get multiples of 0.46 micrometres.

Things to find:

- The power ring (if enabled) and straps on met4 and met5.
- The rows of standard cells, mostly fill and decap.
- The 8 flops, larger than the logic cells.
- The clock buffer(s) near the clock pin.
- The routing on met1 (horizontal) and met2 (vertical).
- The pins on the die edge, labelled.

### 9.2 OpenROAD GUI

```
openlane --last-run --flow OpenInOpenROAD config.json
```

This loads the final `.odb` into OpenROAD's own viewer, which knows about nets, instances, and timing. In the GUI, `Tools > Timing Report` shows paths; clicking one highlights it in the layout. `Heatmaps > Placement Density` and `Routing Congestion` are the fastest way to see why a bigger design failed.

---

## 10. Iterating on timing

The counter meets timing by a mile. To see the flow struggle, make it harder: change `CLOCK_PERIOD` to 1.5 (667 MHz):

```json
    "CLOCK_PERIOD": 1.5,
```

Rerun. Now `summary.rpt` shows negative setup slack at the ss corner. Open `max_ss_100C_1v60/max.rpt`:

```
Startpoint: count[0] ...
Endpoint: count[7] ...
...
  0.68   clock network delay (propagated)
  0.52   _24_/Q (dfxtp_1)   clk-to-q
  0.31   and4 ...
  0.29   and4 ...
  0.24   xor2 ...
  ...
  2.31   data arrival time
  1.50   clock period
  0.68   clock network delay
 -0.10   uncertainty
 -0.12   setup
  1.96   data required time
 -0.35   slack (VIOLATED)
```

The carry chain of the incrementer is the critical path. Options, in the order you would try them:

1. **Synthesis strategy.** `"SYNTH_STRATEGY": "DELAY 1"` makes ABC optimise for speed. Rerun. Slack improves by perhaps 0.1 to 0.2 ns because ABC restructures the carry chain and uses bigger cells.
2. **Let the resizer work harder.** The defaults are conservative. `"PL_RESIZER_SETUP_MAX_BUFFER_PCT"` and `"GRT_RESIZER_SETUP_MAX_BUFFER_PCT"` raise the budget for inserted buffers. Rarely decisive on a small design.
3. **Change the RTL.** For a counter, use a carry-lookahead structure, or pipeline the increment. For a real design this is the step that actually fixes big violations.
4. **Relax the clock.** If 667 MHz was unrealistic (on SKY130 it is), back off. A counter on SKY130 tops out around 200 to 300 MHz post-layout at the slow corner.

After each change, compare `summary.rpt` and `metrics.json` between runs. A one-line habit:

```
grep -h '"timing__setup__ws"' runs/*/final/metrics.json
```

Set `CLOCK_PERIOD` back to 10.0 before continuing.

---

## 11. The most common failures and their fixes

### 11.1 Synthesis fails: unmapped cells or latches

```
[ERROR] Checker.YosysUnmappedCells: 3 unmapped cells found
```

or

```
[ERROR] Checker.YosysSynthChecks: latches inferred
```

Cause: RTL that the flow cannot map. Latches from incomplete `case` or `if`. `$_TBUF_` tristate cells from `assign y = oe ? d : 1'bz` inside the core. Fix the RTL: add defaults, remove internal tristates.

### 11.2 Lint fails

```
[ERROR] Checker.LintErrors: Verilator reported 2 errors
```

Read `01-verilator-lint/verilator.log`. Usually a width mismatch or an undeclared signal. Fix the RTL. Warnings are allowed; errors stop the flow.

### 11.3 Floorplan or placement fails: cannot fit

```
[ERROR] OpenROAD.GlobalPlacement: Placement density target is too low ...
```

or

```
[ERROR] Utilization exceeds 100%
```

Cause: `DIE_AREA` too small for the synthesised area, or `PL_TARGET_DENSITY_PCT` below what is needed. Fix: bigger die, or higher density target (up to about 70 to 80 percent), or `FP_CORE_UTIL` lower with relative sizing.

The reverse problem: a huge die with a tiny design and default PDN pitch produces no straps inside the core, and the power rails float. Symptom: LVS fails with `VPWR` unconnected, or OpenROAD warns about unconnected power. Fix: lower `FP_PDN_VPITCH`/`FP_PDN_HPITCH` so at least a few straps cross the core, or turn on `FP_PDN_CORE_RING`.

### 11.4 Routing fails: DRC violations after detailed routing

```
[ERROR] Checker.TrDRC: 14 DRC violations after detailed routing
```

Cause: congestion. Look at `46-openroad-detailedrouting/openroad-detailedrouting.log` for the coordinates, or the OpenROAD GUI's congestion heatmap. Fix: lower `PL_TARGET_DENSITY_PCT` or `FP_CORE_UTIL`, increase `DIE_AREA`, or if the violations are all around a macro, increase its halo (`FP_MACRO_HORIZONTAL_HALO`, `FP_MACRO_VERTICAL_HALO`). A handful of violations sometimes clear with `"DRT_OPT_ITERS": 96` (more rip-up iterations).

### 11.5 DRC violations on macros

Your own design is clean but Magic DRC reports hundreds of violations inside an included macro (an SRAM, or a block hardened earlier). Cause: the macro's own GDS was never DRC clean, or it was hardened with a different PDK version whose rules differ. Fix: harden the macro cleanly first; check that both the macro and the top use the same PDK hash (`ciel ls` shows what is enabled); as a last resort, some flows exclude the macro's internals from top-level DRC with `MAGIC_DRC_USE_GDS: false` and check it separately, which is only acceptable if the macro is known clean.

### 11.6 LVS mismatch due to power pins

```
Unmatched pins in circuit 1: VPWR VGND
Netlists do not match.
```

The most common failure with macros. Causes and fixes:

- The macro's Verilog model has no power pins but its LEF/GDS does. Wrap the ports in the standard guard:

```verilog
module my_macro (
`ifdef USE_POWER_PINS
    inout VPWR,
    inout VGND,
`endif
    input clk, ...
);
```

  OpenLane defines `USE_POWER_PINS` when it writes the powered netlist.

- The macro uses different power net names (say `vdd`/`vss`). Set `VDD_NETS` and `GND_NETS` or rename in the macro.
- The top-level design has no power pins and the flow expects them for a macro-style block. For a Tiny Tapeout tile this is handled by the template; for a standalone design, OpenLane adds them automatically.

### 11.7 LVS mismatch, other

- Device count off by a small number: a filler or decap cell that Magic extracts as a device but Netgen expected to ignore. Check the Netgen setup file version matches the PDK.
- Many unmatched nets: a routing short. Look at `69-netgen-lvs/lvs.rpt` for the first mismatched net, find it in KLayout, and look for two wires touching.
- Everything mismatched: the GDS and netlist are from different runs. Check you are comparing `final/pnl/` with `final/gds/` from the same run.

### 11.8 Timing fails due to unrealistic clock

`Setup WNS` deeply negative at every corner, TNS in the hundreds. The clock period is not achievable on this process with this RTL. See section 10. For reference, on SKY130 HD cells post-layout at the slow corner: a simple pipeline stage of 8 to 10 gate levels runs at roughly 100 to 150 MHz; a 32-bit ripple adder alone takes 4 to 6 ns.

### 11.9 Hold violations that will not go away

`Hold WNS` slightly negative after all repair. Cause: a direct flop-to-flop path with large skew, and the resizer's hold buffer budget exhausted. Fix: `"PL_RESIZER_HOLD_MAX_BUFFER_PCT": 80` and `"GRT_RESIZER_HOLD_MAX_BUFFER_PCT": 80` to allow more buffers, or `"CTS_CLK_MAX_WIRE_LENGTH"` smaller for a more balanced tree. Never tape out with negative hold.

### 11.10 Antenna violations remain

A few nets over the ratio after repair. Fix: `"GRT_REPAIR_ANTENNAS": true` (default), `"RUN_HEURISTIC_DIODE_INSERTION": true` (inserts diodes on long nets before routing), `"DIODE_ON_PORTS": "in"` (diodes on every input port, which is what Tiny Tapeout does). If a specific net remains, reduce its length by placing its driver and receiver closer, or accept it if the ratio is barely over (the shuttle precheck may not).

### 11.11 The run just stops with a Python traceback

Usually a config error: a typo in a variable name (`CLOCK_PERIOD` misspelt is silently ignored in some versions and errors in others), a path that does not exist, or a type mismatch (`"CLOCK_PERIOD": "10"` as a string). Check `resolved.json` for what the flow actually saw.

---

## 12. The same flow in the Tiny Tapeout template

The Tiny Tapeout template is a thin wrapper around exactly this flow.

### 12.1 Layout of the repository

```
tt-my-project/
  src/
    project.v            your module, named tt_um_<user>_<name>
    config.json          OpenLane config: VERILOG_FILES, CLOCK_PERIOD, and little else
  test/
    test.py              cocotb testbench
    tb.v                 Verilog wrapper for cocotb
    Makefile
  docs/info.md           datasheet page
  info.yaml              metadata: title, author, pins, clock, tiles
  tt/                    submodule with tt_tool.py and the shuttle's fixed settings
  .github/workflows/
    gds.yaml             harden + precheck + render, on every push
    test.yaml            run the cocotb tests
    docs.yaml            build the datasheet page
```

### 12.2 Your files

`src/project.v` for the counter, adapted to the TT interface:

```verilog
`default_nettype none

module tt_um_yourname_counter (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    reg [7:0] count;
    always @(posedge clk) begin
        if (!rst_n)
            count <= 8'd0;
        else if (ui_in[0])
            count <= count + 8'd1;
    end

    assign uo_out  = count;
    assign uio_out = 8'd0;
    assign uio_oe  = 8'd0;

    // silence unused-signal lint warnings
    wire _unused = &{ena, ui_in[7:1], uio_in, 1'b0};
endmodule
```

Every output must be driven (`uio_out` and `uio_oe` to zero if unused) or lint and the precheck complain. The `_unused` trick is the template's convention for unused inputs.

`src/config.json`:

```json
{
    "DESIGN_NAME": "tt_um_yourname_counter",
    "VERILOG_FILES": ["dir::project.v"],
    "CLOCK_PERIOD": 20,
    "CLOCK_PORT": "clk"
}
```

Everything else (die area for the tile, PDN, pin order, fill, diode insertion on ports, the SKY130 variant) is merged in from `tt/` by `tt_tool.py --create-user-config`, which writes `src/user_config.json`. Do not edit that file by hand; it is regenerated.

`info.yaml` (abridged):

```yaml
project:
  title: "8-bit counter"
  author: "Your Name"
  description: "Counts up when ui_in[0] is high"
  language: "Verilog"
  clock_hz: 50000000
  tiles: "1x1"
  top_module: "tt_um_yourname_counter"
  source_files:
    - "project.v"
pinout:
  ui[0]: "enable"
  ui[1]: ""
  # ...
  uo[0]: "count[0]"
  # ...
```

### 12.3 Running locally

```
git clone --recursive https://github.com/<you>/tt-my-project
cd tt-my-project
python3 -m venv .venv && source .venv/bin/activate
pip install -r tt/requirements.txt
./tt/tt_tool.py --create-user-config
./tt/tt_tool.py --harden           # runs openlane on src/, several minutes
./tt/tt_tool.py --print-stats      # utilisation, cell count
./tt/tt_tool.py --print-warnings   # anything the precheck will complain about
./tt/tt_tool.py --create-svg       # render of the layout
```

`--harden` needs OpenLane on the PATH, so run it inside the nix-shell, or check `tt_tool.py --help` for the Docker option; the flag names change between shuttles. The run directory appears at `runs/wokwi/` and has the same structure as section 7.

### 12.4 Running in GitHub Actions

Push to GitHub. The `gds` workflow:

1. Installs OpenLane and the PDK in the runner (cached, so a few minutes).
2. Runs `tt_tool.py --harden`.
3. Runs the precheck.
4. Uploads the GDS, the run directory's reports, and a PNG and SVG render as artifacts.
5. Publishes the render to the repository's GitHub Pages if enabled.

Open the Actions tab, click the run, and download the artifacts. The `summary` job prints a table with utilisation, cell count, DRC, LVS, and timing: the same numbers as section 8.

### 12.5 What differs from the standalone flow

| Aspect | Standalone | Tiny Tapeout |
|---|---|---|
| Die area | You choose | Fixed per tile size |
| Pins | You place | Fixed positions on the tile edge |
| PDN | You configure | Fixed to line up with the chip's grid |
| Clock | Any | From the board, max 66 MHz |
| Power pins on top module | Added by the flow | Added by the flow, with the template's names |
| Antenna | Your setting | Diodes on all input ports |
| Precheck | None | Mandatory before submission |

### 12.6 Common Tiny Tapeout failures

- **Module name mismatch** between `project.v`, `config.json`, and `info.yaml`. All three must say the same `tt_um_...` name.
- **Utilisation over the tile.** `--print-stats` shows it. Under 50 to 60 percent is safe; over 70 will fail routing.
- **Undriven output.** Precheck error `uio_oe not driven`. Assign it.
- **Latch or tristate in the core.** Same as 11.1.
- **`ena` misuse.** Some designs gate everything on `ena`; it is not necessary and adds logic.
- **Timing at 50 MHz fails.** A counter will not; a big multiplier might. Lower `clock_hz` in `info.yaml` and `CLOCK_PERIOD` in `config.json` together.

---

## 13. Pitfalls

1. **Mixing PDK versions.** A run with one `ciel` version and a macro from another produces DRC and LVS noise that looks like real problems. Pin the PDK hash in your project notes.
2. **Running from a directory with spaces in the path.** Several tools break. Keep the project under `~/dev/` or similar.
3. **Editing files inside `runs/`.** They are regenerated. Edit `src/` and `config.json` and rerun.
4. **Ignoring warnings.** `warning.log` is worth a skim after every run. "Unconstrained endpoint" or "no clock found" warnings mean the timing numbers are meaningless.
5. **Huge die for a tiny design.** The default PDN pitch leaves the rails unconnected. Either shrink the die or tighten the pitch.
6. **Reading pre-PnR timing as final.** Only `stapostpnr` counts.
7. **Not re-running the simulation on the netlist.** `final/pnl/` with the PDK's Verilog models and your testbench takes a minute and catches synthesis-simulation mismatches.
8. **Forgetting `--recursive` when cloning the TT template.** The `tt/` submodule is empty and nothing works.

---

## 14. Exercises

### Easy

**E1.** Run the counter through the flow. Report: cell count after synthesis, standard cell count after PnR, setup WNS at ss, hold WNS at ff, and DRC/LVS status.

*Answer:* Numbers vary by version, but expect about 26 cells from synthesis, 35 to 45 standard cells after PnR (clock buffers and hold repair), setup WNS around 7 ns at ss for a 10 ns clock, hold WNS around 0.2 to 0.4 ns at ff, zero DRC, LVS match.

**E2.** Which config field controls the setup budget, and which controls whether the clock gets a tree?

*Answer:* `CLOCK_PERIOD` sets the setup budget; `CLOCK_PORT` tells the flow which port is the clock, without which CTS builds nothing.

**E3.** Where in the run directory are (a) the final GDS, (b) the powered netlist, (c) the per-corner timing summary?

*Answer:* (a) `final/gds/<design>.gds`, (b) `final/pnl/<design>.pnl.v`, (c) `<nn>-openroad-stapostpnr/summary.rpt`.

### Medium

**M1.** Change the counter to 32 bits and rerun. How do the cell count, the critical path, and the setup slack change? Explain the critical path change.

*Answer:* Cells roughly quadruple (32 flops and a longer incrementer). The critical path becomes the carry chain from bit 0 to bit 31: an incrementer's carry into bit n is the AND of all lower bits, and ABC builds this as a tree of and4 cells about 3 to 4 levels deep for 32 bits, plus the xor. Setup slack drops by roughly 0.5 to 1 ns at ss. Still met at 10 ns.

**M2.** Set `CLOCK_PERIOD` to 2.0 on the 8-bit counter and try to close timing using only config changes (no RTL edits). Report what worked.

*Answer:* `SYNTH_STRATEGY: DELAY 1` or higher helps most. Raising the resizer buffer budgets helps a little. Reducing `PL_TARGET_DENSITY_PCT` so the cells spread out does not help (the path is gate-limited, not wire-limited). On SKY130 at ss, 2.0 ns for an 8-bit incrementer plus flop overhead is borderline; you may get to about 2.5 ns.

**M3.** Deliberately introduce an LVS failure: add a second module with a `vdd` power pin to the design, include it as a macro with only its LEF and GDS, and observe the LVS report. Then fix it.

*Answer:* Netgen reports unmatched nets `vdd` vs `VPWR`. Fix by either renaming the macro's pin to `VPWR` in its LEF/GDS/Verilog, or setting `VDD_NETS` to include both names (not always supported), or wrapping the macro's power ports in `ifdef USE_POWER_PINS` with the standard names.

### Hard

**H1.** Write a Python script that, given a `runs/` directory, prints a table of every run's tag, setup WNS, hold WNS, DRC count, LVS status, and standard cell count, read from each run's `final/metrics.json`. Use it to compare three runs at different `CLOCK_PERIOD` values.

*Answer:* The script walks `runs/*/final/metrics.json`, loads each with `json`, and prints the keys `timing__setup__ws`, `timing__hold__ws`, `magic__drc_error__count`, `design__lvs_error__count`, `design__instance__count__stdcell`. Runs without `final/` (failed runs) should be listed as failed with the highest-numbered step directory as the failure point. Expected observation: as the period shrinks, standard cell count rises (more and bigger cells), hold WNS stays roughly constant, and setup WNS falls until it goes negative.

**H2.** Harden the counter as a macro (using `final/lef/` and `final/gds/` and `final/lib/`), then create a second design that instantiates it twice, and harden that. What config fields are needed, and what new failure modes appear?

*Answer:* Fields: `EXTRA_LEFS`, `EXTRA_GDS_FILES`, `EXTRA_LIBS` (or the structured `MACROS` field with instance names and locations), and `FP_MACRO_HORIZONTAL_HALO`/`VERTICAL_HALO`. The macro's Verilog must be a blackbox stub with the power pins under `USE_POWER_PINS`. New failure modes: macro placement overlaps or sits off the site grid (use `MACRO_PLACEMENT_CFG` or the `MACROS` location); PDN straps collide with the macro's power pins (adjust pitch or use `FP_PDN_MACRO_HOOKS`); DRC violations at the macro boundary (halo); LVS power pin mismatch (section 11.6); and timing through the macro is opaque unless the `.lib` was generated correctly.

**H3.** Take the Tiny Tapeout template, put the counter in it, and run the full local flow and precheck. Then modify the design until `--print-stats` shows over 70 percent utilisation of the tile (add a 32-bit multiplier, for example) and observe what breaks and in which step. Document the failure and the config change that resolves it, if any.

*Answer:* A 32-bit multiplier alone is about 3,000 cells, which in a 1x1 tile (about 160 x 100 micrometres, roughly 12,000 square micrometres of core) is well over 100 percent. Expect global placement to fail with a density error, or, at 70 to 80 percent, detailed routing to end with DRC violations near the centre of the tile. The only config resolution is `tiles: "2x1"` or larger in `info.yaml` (which changes the die area via `user_config.json`), since the tile size is fixed; otherwise reduce the design.

---

## 15. Where this shows up in a real chip

Everything in this chapter is a scaled-down copy of a commercial physical design environment. A PD engineer at a large company has a `config` (a set of Tcl scripts rather than JSON) with the same variables: utilisation, density, clock period, PDN pitch, macro placement, resizer budgets. They run the flow with `make` or a job scheduler on a server farm instead of `openlane` on a laptop, and a full-chip run takes days instead of minutes. The run directory has the same shape: a directory per step, a DEF or database per step, reports per step, and a final signoff directory. The reports they read are PrimeTime and Calibre formats, but the numbers are WNS, TNS, DRC count, LVS status, utilisation, and the reflexes are identical: check the summary, find the worst path, decide between a constraint change, a floorplan change, and an RTL change. The failures are also the same, only larger: congestion around macros, power pin mismatches on IP from a vendor, hold violations on scan chains, antenna violations on long buses. Someone who has run OpenLane fifty times on their own designs, read every report, and fixed every failure in section 11 will recognise the commercial environment on the first day and be productive within weeks. That is the point of doing it on a laptop first.

This concludes the physical design section. The next place to go is the lessons directory, to write a design worth taping out.
