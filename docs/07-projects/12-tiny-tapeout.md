# Project 12: Your first real silicon with Tiny Tapeout

**What you will learn**
- What a shared shuttle is, why it makes a real chip affordable, and what the
  Tiny Tapeout rules are.
- How to wrap a design in the exact `tt_um_` interface, fill in `info.yaml`
  and `docs/info.md`, and make the three GitHub Actions workflows go green.
- How to choose a design that fits in one tile and one pin budget.
- What happens between clicking "submit" and holding a chip that runs your
  Verilog.

**Prerequisites**
- Project 11 (you have hardened something with OpenLane and read every
  report).
- Project 10 (a cocotb test you can adapt to the Tiny Tapeout test template).
- ../05-physical-design/05-signoff-and-tapeout.md and
  ../05-physical-design/06-openlane-walkthrough.md.
- A GitHub account. Git basics from ../06-tools/02-tool-reference.md.
- Roughly USD 150 to 400 in total for a tile and a demo board with your chip.
  Prices change every shuttle; check the current price before you plan.

Lesson directory: ../../lessons/12-tiny-tapeout/

---

## 1. Goal

Submit a working design to a Tiny Tapeout shuttle, have it manufactured, and
run it on the demo board. Concretely:

1. A public GitHub repository created from the Tiny Tapeout template with
   your design in `src/`, tests in `test/`, and documentation in `docs/`.
2. All three workflows (`gds`, `test`, `docs`) green on the `main` branch.
3. The design registered on the Tiny Tapeout website for the current shuttle,
   with the GDS render visible on your project page.
4. Some months later: the chip on your desk, a video of it working, and a
   README with the bring-up log.

## 2. Background

Why can a student afford a chip? A mask set for 130 nm costs on the order of
USD 100,000 and the minimum manufacturing run is a whole wafer. No individual
can pay that. A **multi-project wafer** (MPW) shuttle splits one mask set
among many customers. Tiny Tapeout goes one step further: it takes a single
MPW slot and splits it again into a grid of hundreds of tiles, each about
160 x 100 micrometres, and sells the tiles for a few hundred dollars. Your
design shares a die with everyone else's; a multiplexer on the chip selects
which tile is connected to the package pins at any moment.

Tiny Tapeout (TT) started in 2022 by Matt Venn, using the SkyWater SKY130
process through Efabless (which ran the early shuttles until it closed in
2025) and now runs shuttles on SKY130 and on the IHP SG13G2 130 nm process
from Germany. Shuttles run several times a year. Read the rules on the
Tiny Tapeout site for the shuttle you are targeting; the numbers below were
current when this was written and do change.

The chip:

```
   +------------------------------------------------------------+
   |  Tiny Tapeout die                                          |
   |  +----+----+----+----+----+----+----+----+----+----+       |
   |  | t0 | t1 | t2 | t3 | t4 | t5 | t6 | t7 | t8 | t9 | ...   |
   |  +----+----+----+----+----+----+----+----+----+----+       |
   |  | t  | t  | YOURS   | t  | t  | t  | t  | t  | t  | ...   |
   |  +----+----+---------+----+----+----+----+----+----+       |
   |  ...                                                       |
   |                                                            |
   |  [ scan / mux controller: routes ONE tile to the pins ]    |
   +------------------------------------------------------------+
        |  ui_in[7:0]   uo_out[7:0]   uio[7:0]   clk  rst_n  |
        v              v             v           v     v
   +------------------------------------------------------------+
   |  Demo board (RP2040 microcontroller, switches, LEDs, PMODs) |
   +------------------------------------------------------------+
```

You get: 8 dedicated inputs, 8 dedicated outputs, 8 bidirectional pins, a
clock and a reset. That is the whole interface. Everything you build must
talk through those 26 wires.

## 3. Specification

### 3.1 The module template

Your top module must be named `tt_um_<something unique>`, conventionally
`tt_um_<githubuser>_<project>`, with exactly these ports:

```verilog
`default_nettype none

module tt_um_yourname_uart_echo (
    input  wire [7:0] ui_in,    // dedicated inputs
    output wire [7:0] uo_out,   // dedicated outputs
    input  wire [7:0] uio_in,   // bidirectional: input path
    output wire [7:0] uio_out,  // bidirectional: output path
    output wire [7:0] uio_oe,   // bidirectional: enable (1 = output, 0 = input)
    input  wire       ena,      // 1 when your tile is selected; can be ignored
    input  wire       clk,      // clock from the demo board
    input  wire       rst_n     // active-low reset
);
    // Example: UART loopback with an 8-bit counter on the LEDs.
    wire       rx = ui_in[0];
    wire       tx;
    wire [7:0] rx_data;
    wire       rx_valid, tx_busy;

    uart_top #(.CLK_HZ(10_000_000), .BAUD(115200)) u_uart (
        .clk(clk), .rst_n(rst_n),
        .rx(rx), .tx(tx),
        .tx_data(rx_data), .tx_valid(rx_valid), .tx_busy(tx_busy),
        .rx_data(rx_data), .rx_valid(rx_valid)
    );

    reg [7:0] count;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)        count <= 8'd0;
        else if (rx_valid) count <= count + 8'd1;
    end

    assign uo_out  = {tx, count[6:0]};
    assign uio_out = 8'd0;   // unused: drive 0
    assign uio_oe  = 8'd0;   // unused: all inputs

    // Silence lint warnings about unused inputs
    wire _unused = &{ena, uio_in, ui_in[7:1], tx_busy, 1'b0};
endmodule
```

Rules that the `gds` workflow enforces:

- All `uio_oe` and `uio_out` bits must be driven, even when unused.
- Only `clk` may be used as a clock. No derived clocks, no `always @(posedge
  ui_in[3])`. If you need a slower rate, use a clock enable.
- No latches (the flow errors on them).
- `rst_n` is asynchronous to `clk` from the board. Use it as an async reset
  as in the example, or synchronise it; do not use it as data.
- Total design must fit in the tiles you paid for (section 3.4).

### 3.2 info.yaml

```yaml
project:
  title:        "UART echo with byte counter"
  author:       "Your Name"
  discord:      "yourhandle"
  description:  "Echoes received UART bytes and counts them on 7 LEDs"
  language:     "Verilog"
  clock_hz:     10000000
  tiles:        "1x1"
  top_module:   "tt_um_yourname_uart_echo"
  source_files:
    - "project.v"
    - "uart_top.v"
    - "uart_tx.v"
    - "uart_rx.v"

pinout:
  ui[0]: "uart_rx"
  ui[1]: ""
  ui[2]: ""
  ui[3]: ""
  ui[4]: ""
  ui[5]: ""
  ui[6]: ""
  ui[7]: ""
  uo[0]: "count[0]"
  uo[1]: "count[1]"
  uo[2]: "count[2]"
  uo[3]: "count[3]"
  uo[4]: "count[4]"
  uo[5]: "count[5]"
  uo[6]: "count[6]"
  uo[7]: "uart_tx"
  uio[0]: ""
  uio[1]: ""
  uio[2]: ""
  uio[3]: ""
  uio[4]: ""
  uio[5]: ""
  uio[6]: ""
  uio[7]: ""

yaml_version: 6
```

Every pin must have an entry, empty string for unused. `clock_hz` is the
frequency you expect the board to supply; it is used to generate the timing
constraint. `source_files` are relative to `src/`.

### 3.3 docs/info.md

The docs workflow fails if these three headings are missing:

```markdown
## How it works

Received UART bytes (8N1, 115200 baud at 10 MHz clock) are re-transmitted
on the tx pin. A 7-bit counter increments on every received byte and drives
the seven LEDs.

## How to test

Connect a USB-serial adapter: TX to ui[0], RX to uo[7], GND to GND. Set the
clock to 10 MHz and the baud to 115200. Type characters; each one is echoed
and the LED count increases.

## External hardware

USB to serial adapter (3.3 V). No other hardware needed.
```

This text is printed in the shuttle's datasheet, which is a real PDF
distributed to everyone who receives the chip. Write it as if a stranger has
to test your project with no other information, because that is exactly what
will happen.

### 3.4 Tile budget

| Tiles | Approximate size | Approximate capacity (SKY130 hd cells) |
|---|---|---|
| 1x1 | 161 x 111 um | about 1,000 to 1,500 cells |
| 1x2 | 161 x 225 um | about 2,500 cells |
| 2x2 | 334 x 225 um | about 5,000 cells |
| 3x2, 4x2, 6x2, 8x2 | larger | for small CPUs |

The UART echo above is roughly 300 cells; it fits with room to spare. The
project 09 CPU with a tiny flip-flop memory is 8,000 to 15,000 cells and
needs 4x2 or bigger. Look at your `stat.rpt` from project 11 before choosing.
A tile that is 90% full will fail routing in the GitHub workflow; aim for
60% utilisation, and check the `gds` workflow summary, which reports it.

### 3.5 Pin budget and choosing a design

You have 8 in, 8 out, 8 bidirectional. Good first designs:

| Design | Pins used | Cells | Why it is a good choice |
|---|---|---|---|
| 8-bit ALU with op select | 8 in (a, b muxed by uio), 8 out | 200 to 400 | Trivially testable with switches and LEDs |
| UART loopback with counter | 2 + 7 | about 300 | Talks to a laptop; visibly "alive" |
| Small FSM game (reaction timer, traffic light, dice) | 2 to 4 in, 7 seg out | 100 to 300 | Demo-friendly; the 7-segment display is on the board |
| PWM LED fader or tone generator | 1 in, 1 out | under 100 | Nearly impossible to get wrong |
| Project 09 CPU with UART bootloader | 3 + 3 | 10,000+ | Impressive, but needs 4x2 tiles and careful verification |

For a first shuttle, pick from the first four rows. The point of the first
tapeout is to go through the whole process and receive a working chip. A
CPU that does not come back working teaches you less than an ALU that does.

### 3.6 Clock speed

The demo board's RP2040 generates the clock; anything from a few hertz to
about 50 MHz is selectable, and the on-chip mux path limits practical
operation to around 50 MHz on SKY130. Set `clock_hz` to what you will
actually use (10 MHz is a safe, common choice) and make sure project 11's
STA passes at that period with margin. If your UART needs a specific baud
rate, derive it from `clock_hz` with a parameter as in the example.

## 4. Step-by-step build plan

1. **Create the repository** from the template: on GitHub, open
   `TinyTapeout/tt10-verilog-template` (or the current shuttle's template),
   press "Use this template", name it `tt_um_yourname_uart_echo`. Public.
2. **Clone it, enable Actions** (Settings > Actions > allow), and enable
   GitHub Pages from the `gh-pages` branch (Settings > Pages) so the docs
   workflow can publish the datasheet preview.
3. **Copy your RTL into `src/`.** Rename the top module. Delete the example
   `project.v` contents and replace with the wrapper from section 3.1.
4. **Fill `info.yaml`** completely. Every pin. Run
   `python3 -c "import yaml; yaml.safe_load(open('info.yaml'))"` to check
   syntax before pushing.
5. **Write `docs/info.md`** with the three headings.
6. **Adapt the test.** The template ships `test/tb.v` (a Verilog wrapper
   that instantiates your module with the standard ports) and `test/test.py`
   (a cocotb test). Replace the body of `test.py` with the UART loopback test
   from project 10, driving `dut.ui_in` and sampling `dut.uo_out`.

```python
# test/test.py
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

BAUD_DIV = 87   # 10 MHz / 115200, rounded

async def send_byte(dut, b):
    bits = [0] + [(b >> i) & 1 for i in range(8)] + [1]
    for bit in bits:
        dut.ui_in.value = bit          # ui_in[0] is rx; other bits 0
        await ClockCycles(dut.clk, BAUD_DIV)

async def recv_byte(dut):
    await FallingEdge(dut.uo_out[7])   # start bit on tx
    await ClockCycles(dut.clk, BAUD_DIV // 2)
    bits = []
    for _ in range(10):
        bits.append(int(dut.uo_out[7].value))
        await ClockCycles(dut.clk, BAUD_DIV)
    assert bits[0] == 0 and bits[9] == 1, "bad frame"
    return sum(b << i for i, b in enumerate(bits[1:9]))

@cocotb.test()
async def test_echo(dut):
    dut._log.info("start")
    cocotb.start_soon(Clock(dut.clk, 100, units="ns").start())  # 10 MHz
    dut.ena.value = 1
    dut.ui_in.value = 1        # rx idle high
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 10)

    for i, b in enumerate([0x55, 0xA5, 0x00, 0xFF, ord('h')]):
        mon = cocotb.start_soon(recv_byte(dut))
        await send_byte(dut, b)
        got = await mon
        assert got == b, f"sent {b:02x} got {got:02x}"
        await ClockCycles(dut.clk, 20)
        count = int(dut.uo_out.value) & 0x7F
        assert count == i + 1, f"count {count} expected {i+1}"
```

7. **Run the test locally** with `cd test && make -B`. Then run the
   gate-level version once the `gds` workflow has produced a netlist:
   `make -B GATES=yes` (it downloads the netlist artefact; follow the
   template README).
8. **Push.** Watch the three workflows. `gds` takes 10 to 40 minutes.
9. **Read the `gds` summary** in the workflow's job summary page: cell
   count, utilisation, timing, DRC, LVS. Fix anything red exactly as in
   project 11.
10. **Look at the render.** The `gds` workflow attaches a PNG of your tile
    and a 3D viewer link. Put the PNG in your README.
11. **Submit** on the Tiny Tapeout website: log in with GitHub, pick the
    shuttle, paste the repository URL, pay for the tile. The site re-runs the
    checks and shows your project on the shuttle index.
12. **Order the demo board** with your chip (usually in the same checkout or
    a follow-up email). Without it you will have a chip and no way to use it.

## 5. What the three workflows do

| Workflow | Trigger | Steps | Must pass for |
|---|---|---|---|
| `gds` | push | Runs OpenLane 2 with a config generated from `info.yaml`; uploads GDS, netlist, reports, render | Submission (the site checks this run) |
| `test` | push | Installs iverilog and cocotb, runs `test/Makefile` at RTL level, and optionally at gate level with the netlist from `gds` | Your own confidence; the site warns but does not block |
| `docs` | push | Checks `info.md` headings and `info.yaml` fields, renders a preview of your datasheet page | Submission |
| `fpga` | manual | Builds a bitstream for the TT FPGA board (ICE40) so you can try the design in hardware before tapeout | Optional, highly recommended |

## 6. Verification plan

You cannot fix a chip after submission. The verification bar is higher than
any previous project.

| Test | Level | Checks |
|---|---|---|
| `test_echo` | RTL, cocotb | Function at 10 MHz |
| `test_echo` with `GATES=yes` | gate-level netlist from the `gds` run | Synthesis and place-and-route did not change behaviour |
| Reset test | RTL and GL | After `rst_n` low for 1 cycle, outputs are the documented reset values, no `x` |
| Idle test | RTL and GL | With `rx` idle high for 10,000 cycles, `tx` stays high and count stays 0 |
| Wrong-baud test | RTL | Sending at +/- 5% baud still echoes (tolerance margin for the board's clock) |
| Pin test | inspection | Every `uo_out` and `uio_oe` bit is driven; `info.yaml` pinout matches the RTL |
| FPGA test | hardware | Bitstream on the TT FPGA board, terminal echo works |
| Timing | `gds` report | Setup and hold positive at `clock_hz` with at least 20% margin |
| Utilisation | `gds` report | Below 70% for the chosen tile count |

Add the reset and idle tests to `test.py` before submission. They catch the
two most common "chip came back dead" causes: a register with no reset, and
an output that floats because `uio_oe` was left undriven.

## 7. After submission

```
  Submission        Shuttle       Wafers out     Packaging       Demo boards
  deadline          closes        of fab         and test        shipped
     |                 |              |               |               |
     +----- days ------+--- 3 to 6 ---+--- 1 to 2 ----+--- 1 to 2 ----+
                           months         months          months
```

Expect six to twelve months from deadline to chip in hand. During that time:

1. The Tiny Tapeout team merges all tiles into one die, runs the full-chip
   flow, and publishes the shuttle datasheet PDF (your `info.md` is in it).
2. They post the final GDS of the whole chip; you can find your tile in it
   with KLayout.
3. When chips arrive, they are tested on a jig, and demo boards are
   assembled and shipped.

Bring-up on the demo board:

1. Plug in USB. The RP2040 runs MicroPython with the `tt` library.
2. Open the Tiny Tapeout Commander web page (or a serial REPL) and select
   your project by name or index. The on-chip mux connects your tile to the
   pins.
3. Set the clock: `tt.clock_project_PLL(10_000_000)` or the equivalent in the
   web UI.
4. Reset the project. Watch the LEDs (they show `uo_out`).
5. For the UART echo: connect a USB-serial adapter to the PMOD header pins
   for `ui[0]` and `uo[7]`, open a terminal at 115200, type.
6. Record a short video. Write the bring-up log in the README: what worked
   first time, what did not, and why.

If it does not work: try the same test on the FPGA board bitstream; try a
slower clock; check the datasheet page for your project to confirm the pin
mapping; ask on the Tiny Tapeout Discord with your project name. Many
"dead" projects are pin mapping or clock configuration mistakes on the
board, not silicon failures.

## 8. Submission day checklist

- [ ] Repository is public, created from the correct shuttle's template.
- [ ] `src/project.v` top module is `tt_um_...` with the exact 8 ports.
- [ ] `info.yaml`: `top_module` matches the module name; `source_files`
  lists every file; every one of the 24 pins has an entry; `tiles` matches
  what you will pay for; `clock_hz` is what you will use.
- [ ] `docs/info.md` has the three headings and describes a test a stranger
  can run.
- [ ] `gds` workflow: green; utilisation under 70%; setup and hold slack
  positive; DRC 0; LVS match; no antenna violations.
- [ ] `test` workflow: green at RTL and gate level.
- [ ] `docs` workflow: green.
- [ ] Reset and idle tests included and passing.
- [ ] No `always @(posedge <not clk>)`, no latches, no `initial` blocks in
  `src/` (they do nothing in silicon).
- [ ] All `uio_oe` bits driven; unused outputs driven to 0.
- [ ] README has the render PNG, the pinout, the cell count and the timing
  numbers.
- [ ] Tile and demo board paid for; confirmation email saved.
- [ ] Tag the commit that was submitted: `git tag tt-submitted-<shuttle>` and
  push the tag. You will need to know exactly what went to fab.

## 9. Stretch goals

1. **Submit two designs** on the same shuttle: the safe one and an ambitious
   one (the project 09 CPU with a UART bootloader that accepts a hex program
   over serial and runs it from a 256-byte flip-flop RAM).
2. **Use the bidirectional pins** for a real bus: an SPI slave that exposes
   your project 07 FIFO as a register, then talk to it from the RP2040.
3. **Add an on-chip test mode**: a built-in self-test (BIST) that, when
   `ui_in[7]` is high, runs a known sequence and drives pass/fail on an LED.
   This is how real chips are screened at the factory.
4. **Try the IHP SG13G2 shuttle** with the same RTL. Compare the cell count
   and the render.
5. **Write the bring-up in Python** on the RP2040 as an automated test
   that runs every case from `test.py` against the real chip and prints a
   pass/fail table. Compare with simulation cycle counts.
6. **Analog tile**: TT offers analog pins on some shuttles. A ring oscillator
   whose frequency you measure on a scope is a classic first analog project.

## 10. Common mistakes

1. **Module or file names not matching `info.yaml`.** The `gds` workflow
   fails at synthesis with "module not found". Case matters.
2. **Deriving a clock.** `always @(posedge slow_clk)` where `slow_clk` is a
   counter bit. It simulates fine and fails in the flow (or worse, passes the
   flow and glitches in silicon). Use enables.
3. **Leaving `uio_oe` unassigned.** The bidirectional pins float, and if the
   board drives them you can get contention. The flow now checks, but check
   yourself.
4. **Using `rst_n` as a synchronous reset without synchronising.** Works most
   of the time. Use the async style in the template unless you know why not.
5. **Assuming the clock is exactly `clock_hz`.** The board's PLL has a few
   percent error at some settings. Baud rate generators must tolerate it.
6. **Relying on `initial` values.** Silicon powers up in a random state.
   Every register that matters needs a reset.
7. **Choosing a design that fills the tile.** Routing fails at 80%+ in the
   GitHub runner and you have a day to fix it before the deadline.
8. **Submitting a design that only passed RTL simulation.** The gate-level
   test exists for a reason; run it.
9. **Writing `info.md` for yourself.** The person testing your chip may be
   at a workshop in another country with your datasheet page and nothing
   else.
10. **Forgetting to buy the demo board.** A bare chip in a QFN package is a
    paperweight without it.
11. **Not tagging the submitted commit.** Six months later you will have
    changed the repository and will not know what was fabricated.

## 11. What to write in the README for the portfolio

This README is different from the others: it will be read by people who
want to know if you can ship.

1. Title line with the shuttle name and status: "Submitted to TT<xx>, SKY130,
   1x1 tile; chips expected <month>" and later "Silicon verified <date>".
2. The render PNG of your tile, and a photo of the chip on the demo board.
3. What it does, in three sentences, and the pinout table.
4. Numbers: cells, utilisation, clock, setup/hold slack, DRC/LVS status.
5. The verification table from section 6 with results at RTL, gate level,
   FPGA, and silicon.
6. Bring-up log: date, what you did, what happened. Include failures.
7. A short video link (LEDs blinking, terminal echoing).
8. What you would change in the next revision. Every real chip has an
   errata list; yours should too.
9. Link to your project page on the Tiny Tapeout shuttle index.

## 12. Exercises

**Easy**
1. Compute `BAUD_DIV` for 9600 baud at 10 MHz and for 115200 baud at 50 MHz.
   What is the percentage error in each case? Which one would you ship?
2. List every register in the UART echo design and confirm each has a reset.

**Medium**
3. Add the reset and idle tests to `test.py`. Deliberately remove the reset
   from `count` and confirm the reset test fails at gate level (it may still
   pass at RTL: explain why).
4. Change `tiles` to `1x2` and re-run the `gds` workflow. How do utilisation
   and timing change?

**Hard**
5. Design a 7-segment reaction-timer game: wait a random time, light an LED,
   measure cycles until `ui_in[0]` is pressed, show the time in milliseconds
   on the display, with a high score kept in a register. Verify it with
   cocotb, run it on the FPGA board, and submit it as a second design.
6. Build the SPI slave from stretch goal 2 and write the RP2040 MicroPython
   driver for it. Document the register map in `info.md`.

## 13. Where this shows up in a real chip

A commercial tapeout is the same day, scaled up by a thousand. The tapeout
engineer runs the final signoff checks, freezes the GDS, computes a checksum,
and uploads it to the foundry's portal; the mask shop makes the reticle; the
fab runs the wafers for two to four months; the chips go to assembly and
test, and a bring-up team sits in a lab with the first samples, a board, and
a test plan exactly like your section 6, discovering that the clock
configuration was wrong before discovering anything about the silicon. Every
chip company keeps a tagged commit of what went to fab, an errata list, and a
bring-up log; you now have all three for your own chip. MPW shuttles from
foundries (TSMC's CyberShuttle, the Europractice shuttles, and the SCL 180 nm
shuttles in Chandigarh that Indian universities use through the Chips to
Startup programme) are the professional version of what you just did, and
someone who has been through Tiny Tapeout end to end can walk into a first
job knowing what a tapeout deadline feels like, which most graduates do not.
