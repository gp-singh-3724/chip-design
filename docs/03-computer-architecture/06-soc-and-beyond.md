# Systems on chip and beyond

**What you will learn:** what a System on Chip (SoC) is and what blocks a
phone SoC contains; how IP (intellectual property) blocks are reused and
licensed; how the interconnect, clock tree, reset tree, and power domains
tie everything together; how UART, SPI, I2C, GPIO, timers, and the
interrupt controller work at the register level; what happens from the
reset button to the first line of your program; how JTAG debug works; how
a matrix-multiply accelerator (systolic array) and a GPU are organised;
what chiplets are; and a realistic roadmap for what to build first.

**Prerequisites:** 03-single-cycle-datapath.md and 04-pipelining.md (you
have a CPU), 05-memory-hierarchy.md (memory-mapped I/O, valid/ready
buses), and the UART and FIFO from lessons 06 and 07.

---

## 1. From a processor to a system

A processor by itself does nothing useful. It cannot receive a keystroke,
light an LED, or send a packet. Every processor you have built so far
needs, at minimum, memory to hold a program and some way to talk to the
world. Wrap a processor, memory, a bus, and a set of peripherals onto one
piece of silicon and you have a **System on Chip (SoC)**.

The word "system" is doing real work. In the 1980s a computer's
motherboard carried a CPU chip, separate memory chips, a separate
interrupt controller, a separate UART chip, a separate timer chip, and so
on. Moore's law made transistors cheap enough that all of those moved
onto one die. A modern phone SoC is a complete computer, plus a graphics
card, plus a radio, plus a camera processor, plus an AI accelerator, on
about 100 square millimetres.

```
  +-----------------------------------------------------------------------+
  |                            PHONE SoC                                  |
  |                                                                       |
  |  +-------------------+  +--------+  +--------+  +-------------------+ |
  |  |  CPU CLUSTER      |  |  GPU   |  |  NPU   |  |  ISP (camera)     | |
  |  |  4x big + 4x small|  | 8 cores|  | 40 TOPS|  |  pipeline         | |
  |  |  L2, shared L3    |  |        |  |        |  |                   | |
  |  +---------+---------+  +---+----+  +---+----+  +---------+---------+ |
  |            |                |           |                 |           |
  |  +---------+----------------+-----------+-----------------+---------+ |
  |  |                  INTERCONNECT / NoC (network on chip)             | |
  |  +--+---------+---------+---------+---------+---------+---------+---+ |
  |     |         |         |         |         |         |         |     |
  |  +--+---+ +---+----+ +--+---+ +---+---+ +---+---+ +---+---+ +---+---+ |
  |  |Memory| | Video  | |Display| | Modem | | Wi-Fi | | USB / | |Periph.| |
  |  |Ctrl  | | codec  | | ctrl  | | 5G    | | BT    | | PCIe  | |UART   | |
  |  |LPDDR5| |        | |       | |       | |       | |       | |SPI I2C| |
  |  +--+---+ +--------+ +--+----+ +--+----+ +---+---+ +---+---+ |GPIO   | |
  |     |                   |         |          |         |     |timers | |
  |  +--+-------------------+---------+----------+---------+-----+-------+ |
  |  |   Power management, clock generation (PLLs), reset, security, debug | |
  |  +---------------------------------------------------------------------+ |
  +-----------------------------------------------------------------------+
         |                 |          |          |            |
      DRAM chips        screen    antennas    camera      USB-C
```

### 1.1 The blocks

| Block                  | What it does                                              | Roughly how big |
|------------------------|-----------------------------------------------------------|-----------------|
| CPU cluster            | Runs the operating system and apps. Several cores, usually a mix of big (fast, power-hungry) and small (efficient) ones, sharing an L3. | 10 to 15 percent of die |
| GPU                    | Draws the screen; also runs general parallel compute. Hundreds to thousands of small ALUs. | 20 to 25 percent |
| NPU (neural processing unit) | Runs neural network inference: matrix multiplies at low precision (INT8, FP16). | 5 to 10 percent |
| ISP (image signal processor) | Turns raw camera sensor data into a photo: demosaic, denoise, HDR, autofocus statistics. Fixed-function pipeline. | 5 percent |
| Video codec            | Encodes and decodes H.264/H.265/AV1 in hardware; a CPU could not do 4K60 within the power budget. | 3 percent |
| Display controller     | Reads the framebuffer from DRAM and streams pixels to the screen at 120 Hz. | 2 percent |
| Modem                  | 4G/5G baseband: a DSP (digital signal processor) cluster plus hardware for error-correction coding. Often the single most complex block. | 15 percent |
| Wi-Fi / Bluetooth      | Similar, smaller.                                          | 3 percent |
| Memory controller + PHY| Talks to LPDDR5 DRAM (05-memory-hierarchy.md section 15).  | 5 percent |
| Interconnect / NoC     | Moves data between everything above.                        | 5 to 10 percent |
| Peripherals            | UART, SPI, I2C, GPIO, timers, interrupt controller, USB, PCIe. Individually tiny. | 2 percent total |
| Power management, PLLs, security, debug | Glue that makes the rest work.               | 3 percent |

The CPU, the thing this whole curriculum has been about, is a minority of
the chip. On an application SoC most of the area and most of the design
effort goes into accelerators and I/O. That is a useful thing to know
before you decide what kind of designer to become.

### 1.2 Why one chip?

- **Power.** Moving a bit across a printed circuit board costs about 100x
  the energy of moving it across a die. A phone cannot afford off-chip
  traffic between CPU, GPU, and memory.
- **Cost.** One package, one set of test fixtures, one purchase.
- **Performance.** On-die wires are faster and wider. The CPU and GPU can
  share the same DRAM and the same L3.
- **Size.** Obvious for phones and watches.

The price is complexity: dozens of blocks from different teams (or
different companies) must be integrated, clocked, reset, powered, and
verified together. "SoC integration" is a job title.

---

## 2. IP reuse and licensing

Nobody designs a whole SoC from scratch. Most blocks are **IP cores**
("intellectual property"): pre-designed, pre-verified modules that you
license and drop in.

| Kind         | What you get                                         | Examples                                    |
|--------------|------------------------------------------------------|---------------------------------------------|
| Soft IP      | Synthesisable RTL (Verilog/VHDL source or encrypted). You synthesise it in your process. | Arm Cortex-M cores, most peripherals, RISC-V cores from SiFive/Andes/Codasip |
| Hard IP      | A finished layout (GDSII) for a specific process. You place it as a black box. | DRAM PHY, USB/PCIe PHY, PLLs, SRAM macros, ADCs |
| Verification IP | Testbench components that model a standard bus or protocol. | AXI VIP, PCIe VIP from Synopsys/Cadence |

**Licensing models:**

- **Arm.** You pay an up-front licence fee (from tens of thousands of
  dollars for a Cortex-M0 via the DesignStart programme to tens of
  millions for a Cortex-X) plus a **royalty** per chip shipped (roughly
  1 to 2 percent of chip price). You get the RTL of a specific core. An
  **architecture licence** (Apple, Qualcomm, and a few others) lets you
  design your own core that implements the Arm ISA; that costs far more.
- **RISC-V.** The ISA is free. Cores are not necessarily: SiFive, Andes,
  and Codasip sell commercial RISC-V cores under Arm-like terms, but you
  can also use open-source cores (Ibex, CVA6, Rocket, VexRiscv, Shakti,
  PicoRV32) for nothing, subject to their open licences (Apache 2, BSD,
  Solderpad). The freedom is that you *can* build your own without asking
  anyone.
- **Third-party IP.** Synopsys (DesignWare), Cadence, Rambus, Arteris
  (interconnect), Imagination (GPU), CEVA (DSP), and hundreds of smaller
  vendors sell everything from a UART to a complete 5G modem. Prices
  range from a few thousand dollars to tens of millions.
- **Open-source IP.** OpenCores, the lowRISC and CHIPS Alliance
  repositories, the OpenTitan project, and the growing SKY130 ecosystem
  provide free peripherals, buses, and cores. Quality varies from
  excellent to abandoned; part of the skill is telling which.

A microcontroller-class SoC built in India today might use: a Shakti or
Vega core (Indian, open), open-source UART/SPI/I2C/GPIO (from OpenTitan
or your own), a Wishbone or AXI-Lite interconnect (own or open), SRAM
macros from the foundry (SCL Chandigarh's 180 nm, or TSMC through a
design house), and a PLL from the foundry. Everything except the SRAM and
PLL could be RTL you can read.

---

## 3. The interconnect

The interconnect is what turns a pile of IP blocks into a system. It
routes every load and store from every master (CPU, DMA engine, GPU) to
the right slave (memory, peripheral) and returns the response.

### 3.1 The simple case: a bus with an address decoder

For a microcontroller SoC with one CPU and a handful of slaves, the
interconnect is a mux:

```
                   CPU (master)
                      | addr, wdata, we, valid
                      v
             +--------+---------+
             | ADDRESS DECODER  |   addr[31:28] == 0 -> SRAM
             |                  |   addr[31:28] == 1 -> peripherals, then addr[15:12] picks which
             +--+----+----+-----+
                |    |    |    |
             SRAM  UART TIMER GPIO       (slaves)
                |    |    |    |
             +--+----+----+----+---+
             |   READ DATA MUX      |   selected by the same decode, one cycle later
             +----------+-----------+
                        |
                       CPU rdata, ready
```

Each slave sees the bus but only responds when its select line is high.
`ready` from the selected slave goes back to the CPU. In Wishbone terms:
the decoder generates `STB` per slave from the address, ORs the `ACK`s,
and muxes `DAT_I`. This is under 100 lines of Verilog and is what you
will build in lesson 08's extension.

### 3.2 The real case: a crossbar or a NoC

With several masters (CPU cluster, GPU, DMA, display, modem) all wanting
memory at once, a single bus serialises them and becomes the bottleneck.
A **crossbar** lets every master reach every slave simultaneously (as long
as they want different slaves), with an **arbiter** per slave to resolve
conflicts. An N x M crossbar costs N x M connection points, fine for 4 x
8, impossible for 40 x 40.

For large SoCs the answer is a **network on chip (NoC)**: routers
connected in a mesh or ring, packets carrying address and data, exactly
like a tiny internet on the die. Each IP block sits behind a network
interface that converts its AXI transactions into packets. NoCs are
scalable, can cross clock and power domains cleanly, and let physical
design place blocks anywhere. Arteris and Arm (CMN) sell them; Intel and
AMD build their own mesh and Infinity Fabric.

```
   +----+    +----+    +----+    +----+
   | R  |----| R  |----| R  |----| R  |     R = router
   +--+-+    +--+-+    +--+-+    +--+-+     each has an IP block attached
   CPU0      CPU1      GPU       NPU
   +--+-+    +--+-+    +--+-+    +--+-+
   | R  |----| R  |----| R  |----| R  |
   +--+-+    +--+-+    +--+-+    +--+-+
   L3s0      L3s1      MemC0     MemC1
```

Whichever form, the interconnect is where **bandwidth** and **quality of
service** live: the display controller must never be starved (or the
screen glitches), the modem has hard deadlines, the CPU wants low
latency, and the GPU wants throughput. Arbitration policies and buffer
sizes are tuned by simulation for months.

---

## 4. Clocks, resets, and power

### 4.1 The clock tree

A SoC does not have one clock. It has dozens: the CPU at 3 GHz, the GPU
at 1 GHz, the memory controller at the DRAM rate, the UART at 1.8432 MHz
(a strange number chosen so it divides evenly to standard baud rates),
USB at 480 MHz, and so on. They are generated by **PLLs (phase-locked
loops)** that multiply a crystal reference (typically 24 or 32.768 kHz
for the real-time clock, and 19.2 or 24 MHz for the main reference) up to
the required frequencies, and by **dividers** and **clock gates** that
derive slower clocks and switch off clocks to idle blocks.

```
   crystal 24 MHz
        |
     +--+--+        +---------+  3 GHz    +----------+
     | PLL |------->| divider |---------->| CPU      |
     +-----+        +---------+           +----------+
        |           +---------+  1 GHz    +----------+
        +---------->| divider |---------->| GPU      |
                    +---------+           +----------+
        |           +---------+  100 MHz  +----------+  +------+
        +---------->| divider |-----+---->| periph   |  | gate |---> UART clk (off when idle)
                    +---------+     |     +----------+  +--+---+
                                    +---------------------+
```

Within each clock domain the clock must reach every flip-flop at (nearly)
the same instant, or setup and hold times fail. The **clock tree
synthesis** step of physical design (05-physical-design/04) builds a
balanced tree of buffers to achieve this. Between domains, every signal
must cross through a **synchroniser** (two flip-flops for a single bit)
or an **asynchronous FIFO** (for data), or the design will suffer from
metastability, which is the subject of the FIFO lesson.

### 4.2 The reset tree

Reset is similarly a tree. A **power-on reset (POR)** circuit holds the
whole chip in reset until the supply is stable. Then resets are released
in order: PLLs first (they need time to lock), then the always-on domain,
then the CPU, then peripherals. Software can later reset individual
blocks by writing a register. The rule for a designer: reset must be
**asserted asynchronously** (so it works even when clocks are not
running) but **deasserted synchronously** (so every flop leaves reset on
the same clock edge). A "reset synchroniser" is two flops in series
clocked by the domain's clock with the async reset on both.

```verilog
// reset_sync.sv : async assert, sync deassert
module reset_sync (
    input  logic clk,
    input  logic rst_n_async,     // active low, from POR or system controller
    output logic rst_n_sync
);
    logic ff1;
    always_ff @(posedge clk or negedge rst_n_async)
        if (!rst_n_async) begin
            ff1 <= 1'b0; rst_n_sync <= 1'b0;
        end else begin
            ff1 <= 1'b1; rst_n_sync <= ff1;
        end
endmodule
```

### 4.3 Power domains and DVFS

Power is proportional to C x V^2 x f (switching) plus leakage. Two levers:

**Power gating.** Divide the chip into **power domains**, each with its
own supply switch. When the GPU is idle, cut its power entirely (leakage
goes to zero). The cost: **isolation cells** on every signal leaving the
domain (so a powered-down block does not drive X into a live one),
**retention registers** if state must survive, and a **power controller**
state machine that sequences the switch, the isolation, and the reset. A
phone SoC has 20 to 50 power domains. The specification is written in
**UPF (Unified Power Format)**, a separate file alongside the RTL.

**DVFS (dynamic voltage and frequency scaling).** Because power goes as
V^2 x f, and the voltage needed goes down with frequency, running at half
speed and 0.7x voltage cuts power to about 0.25x. The OS monitors load and
picks an operating point (frequency, voltage) from a table. The hardware
must switch PLL frequency and regulator voltage without glitches, which
means a carefully ordered sequence: raise voltage, then raise frequency;
or lower frequency, then lower voltage. The "big.LITTLE" idea (Arm) and
its successors (performance/efficiency cores in Apple and Intel chips)
extend this by having whole cores of different sizes.

---

## 5. Peripherals at the register level

Every peripheral is: a few memory-mapped registers, a small state
machine, and some pins. Here is how the standard set works, with the
registers a driver would touch.

### 5.1 UART

**UART (universal asynchronous receiver/transmitter)** sends bytes one bit
at a time on a single wire, with no clock wire; both ends agree on a baud
rate (bits per second, typically 115200) in advance. Each byte is framed:
1 start bit (0), 8 data bits (least significant first), optional parity,
1 stop bit (1).

```
idle  start  d0  d1  d2  d3  d4  d5  d6  d7  stop  idle
~~~~~\_____/~~~~\____/~~~~~~~~\____/~~~~~~~~~~~~~~~~~~~~~
        0    1   0    1   1    0    1   1    1     'k' = 0x6B = 0110 1011 sent LSB first
      <--- one bit time = 1/115200 s = 8.68 us --->
```

Registers (a minimal design, base 0x1000_0000):

| Offset | Name   | Bits                                                        |
|--------|--------|-------------------------------------------------------------|
| 0x00   | TXDATA | [7:0] write a byte to transmit (write starts the shift)     |
| 0x04   | RXDATA | [7:0] last received byte (reading clears "rx ready")        |
| 0x08   | STATUS | [0] tx busy, [1] rx ready, [2] rx overrun, [3] frame error  |
| 0x0C   | CTRL   | [0] tx enable, [1] rx enable, [2] rx interrupt enable       |
| 0x10   | BAUD   | [15:0] clock divider: clk_freq / baud (e.g. 50e6/115200 = 434) |

Transmitter internals: a 10-bit shift register loaded with {stop, data,
start}, a baud counter that ticks every `BAUD` clocks, shifting one bit
out per tick. Receiver: watch the line for the falling edge of the start
bit, wait half a bit time (to sample in the middle), then sample 8 bits
one bit time apart, check the stop bit. Lesson 06 builds exactly this.

### 5.2 SPI

**SPI (serial peripheral interface)** is synchronous: a clock wire (SCLK),
data out (MOSI, master out slave in), data in (MISO), and a chip select
(CS) per slave. The master drives SCLK; one bit moves each direction per
clock edge. Fast (tens of MHz), simple, used for flash memory, displays,
sensors, SD cards.

```
CS    ~~\____________________________________/~~~
SCLK  ____/~\_/~\_/~\_/~\_/~\_/~\_/~\_/~\______
MOSI  ----< b7 X b6 X b5 X b4 X b3 X b2 X b1 X b0 >--
MISO  ----< b7 X b6 X b5 X b4 X b3 X b2 X b1 X b0 >--
```

Registers: TXDATA (write starts 8 clocks), RXDATA (what came back on
MISO), STATUS (busy), CTRL (clock polarity CPOL, clock phase CPHA, which
CS, clock divider). Internals: an 8-bit shift register and a bit counter.
The polarity and phase modes (0 to 3) define which edge shifts and which
samples; getting them wrong is the classic SPI bug.

### 5.3 I2C

**I2C (inter-integrated circuit)** uses two wires shared by many devices:
SCL (clock) and SDA (data), both **open-drain** with pull-up resistors, so
any device can pull a line low but none drives it high. That allows
multi-master arbitration and lets a slow slave hold SCL low to stall the
master ("clock stretching"). Each slave has a 7-bit address. A
transaction: START (SDA falls while SCL high), address + R/W bit, ACK from
slave (pulls SDA low during the 9th clock), data bytes each with ACK,
STOP (SDA rises while SCL high). Slow (100 or 400 kHz) but needs only two
pins for dozens of sensors.

Registers: ADDR, DATA, CMD (start, stop, read, write, ack), STATUS (busy,
arbitration lost, no-ack). Internals: a state machine that generates the
START/STOP conditions and bit-bangs SDA relative to SCL edges, with an
open-drain output driver (`assign sda = sda_oe ? 1'b0 : 1'bz;`).

### 5.4 GPIO

**GPIO (general purpose input/output)** is the simplest: each pin can be
an input or an output under software control.

| Offset | Name   | Meaning                                                  |
|--------|--------|----------------------------------------------------------|
| 0x00   | OUT    | value driven on each pin configured as output            |
| 0x04   | IN     | current level of each pin (synchronised through 2 flops) |
| 0x08   | DIR    | 1 = output, 0 = input, per pin                           |
| 0x0C   | SET    | write 1 to set OUT bits (atomic, no read-modify-write)   |
| 0x10   | CLR    | write 1 to clear OUT bits                                |
| 0x14   | IRQ_EN | interrupt on rising/falling edge per pin                 |

```verilog
// gpio.sv : 8-pin GPIO with tristate pads, Wishbone-style register interface
module gpio (
    input  logic       clk, rst_n,
    input  logic       stb, we,
    input  logic [4:0] addr,          // byte offset within the block
    input  logic [7:0] wdata,
    output logic [7:0] rdata,
    output logic       ack,
    inout  wire  [7:0] pins
);
    logic [7:0] out_r, dir_r, in_sync1, in_sync2;

    // tristate pad: drive only when dir = 1
    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : pad
            assign pins[i] = dir_r[i] ? out_r[i] : 1'bz;
        end
    endgenerate

    // synchronise inputs (two flops against metastability)
    always_ff @(posedge clk) begin
        in_sync1 <= pins;
        in_sync2 <= in_sync1;
    end

    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            out_r <= 8'h00; dir_r <= 8'h00; ack <= 1'b0;
        end else begin
            ack <= stb;                                 // one-cycle response
            if (stb && we)
                case (addr)
                    5'h00: out_r <= wdata;
                    5'h08: dir_r <= wdata;
                    5'h0C: out_r <= out_r | wdata;      // SET
                    5'h10: out_r <= out_r & ~wdata;     // CLR
                    default: ;
                endcase
        end

    always_comb
        case (addr)
            5'h00:   rdata = out_r;
            5'h04:   rdata = in_sync2;
            5'h08:   rdata = dir_r;
            default: rdata = 8'h00;
        endcase
endmodule
```

This is a complete peripheral. Every other one has the same shape: a
register write decoder, a register read mux, a state machine, and pins.

### 5.5 Timers

A timer is a counter with a compare register. Registers: COUNT (free
running, increments every clock or every prescaled tick), COMPARE (when
COUNT == COMPARE, raise an interrupt and optionally reset COUNT), CTRL
(enable, prescaler, auto-reload, interrupt enable). Uses: operating
system tick (every 1 or 10 ms), timeouts, PWM (pulse width modulation) for
motor and LED control, and measuring time. RISC-V defines a standard
64-bit `mtime` counter and `mtimecmp` register (memory-mapped, in the
"CLINT" block) that generate the machine timer interrupt.

### 5.6 The interrupt controller

Peripherals need to get the CPU's attention: a byte arrived, a timer
expired, a pin changed. Polling (spinning in a loop reading STATUS) wastes
the CPU. An **interrupt** is a hardware signal that makes the CPU stop
what it is doing, save its place, and jump to a handler.

The RISC-V way:
- Each peripheral has an interrupt request line.
- The **PLIC (platform-level interrupt controller)** collects them, gives
  each a priority, lets software enable/disable each one, and presents the
  highest-priority pending one to the core as the "external interrupt".
- The core, if `mstatus.MIE` and `mie.MEIE` are set, takes a trap: saves
  PC to `mepc`, sets `mcause` to "external interrupt", jumps to `mtvec`.
- The handler reads the PLIC's CLAIM register to learn which source it
  was, services it (reads the UART byte, for instance), writes the source
  number back to COMPLETE, and executes `mret`.

The CLINT handles the timer and software interrupts; the PLIC handles
everything else. In a microcontroller SoC with one core and ten
interrupt sources, the PLIC is about 200 lines of Verilog.

---

## 6. Boot: from reset to your program

What happens between power-on and `main()`? The sequence on a small
RISC-V SoC:

1. **Power-on reset.** The POR circuit holds `rst_n` low until VDD is
   stable and the PLL has locked. Every flop is in its reset state. PC =
   the **reset vector**, a fixed address baked into the core (often
   0x0000_0000 or 0x8000_0000, or 0x0001_0000 as on SiFive parts).

2. **Boot ROM.** The reset vector points into a small mask ROM (a few KiB
   of code fixed at manufacture; it cannot be changed, which is a
   security feature). This code: sets up the stack pointer, initialises
   the essential clocks, maybe checks a strap pin to decide where to boot
   from, and then copies the next stage from external flash (over SPI)
   into SRAM, possibly checking a cryptographic signature first.

3. **Second-stage bootloader.** Now running from SRAM. Initialises the
   DRAM controller (training the PHY takes milliseconds and thousands of
   register writes), sets up the interconnect and power domains, and
   loads the operating system or application from flash or SD card into
   DRAM.

4. **Firmware / OS.** On a Linux system this is OpenSBI (the RISC-V
   supervisor binary interface layer, which runs in M-mode and provides
   services to the S-mode kernel), then U-Boot, then the Linux kernel.
   On a microcontroller, step 3 *is* the application.

5. **Your `main()`.** The C runtime's startup code (`crt0.S`) has zeroed
   the `.bss` section, copied initialised data from flash to RAM, set
   `gp` and `sp`, and called `main`.

For your own core in simulation, all of this collapses to "load the hex
file into instruction memory, PC = 0". On an FPGA, you add step 2: a tiny
boot ROM in block RAM that reads the program over UART from your laptop.
On silicon, you need the whole chain, and getting the reset vector, the
ROM contents, and the strap pins right *before tapeout* is the item that
keeps SoC leads awake at night, because a mistake there means the chip
can never run any code at all.

---

## 7. Debug: JTAG

When the chip is on a board and something is wrong, you need to look
inside. **JTAG (Joint Test Action Group, IEEE 1149.1)** is a 4-wire
serial interface (TCK clock, TMS mode select, TDI data in, TDO data out)
originally for testing board connections, now the universal debug port.

```
    debug probe (USB on laptop side)
         |  TCK  TMS  TDI  TDO
         v    v    v    v    ^
    +----+----+----+----+----+-----+
    |  TAP controller (16-state FSM)|
    |     |                         |
    |  +--+---------+               |
    |  | instruction |              |
    |  | register    |              |
    |  +--+---------+               |
    |     |  selects one of:        |
    |  +--+---+  +--------+  +-----+|
    |  |BYPASS|  |IDCODE  |  |DTM  ||   DTM = RISC-V debug transport module
    |  +------+  +--------+  +--+--+|
    +--------------------------|----+
                               v
                     +---------+---------+
                     |  Debug Module     |  memory-mapped inside the SoC
                     |  - halt/resume    |
                     |  - read/write regs|
                     |  - read/write mem |
                     |  - breakpoints    |
                     +---------+---------+
                               |
                          CPU core(s)
```

The **TAP (test access port) controller** is a standard 16-state FSM
driven by TMS on each TCK edge; it shifts bits into an instruction
register (which selects a data register) and then into that data
register. The RISC-V Debug Specification defines a **debug module**
reachable through JTAG that can halt a core, read and write its registers
and memory (by making the core execute instructions from a tiny "program
buffer"), set hardware breakpoints, and single-step. On top of that sits
OpenOCD (open-source) and GDB on your laptop, so you can type `break
main`, `run`, `print x` against real silicon exactly as you would against
a program on your laptop.

Building a JTAG TAP plus a minimal debug module is about 500 lines of
Verilog and is one of the most valuable things to add to a first SoC,
because without it a chip that boots wrong is a black box.

---

## 8. Accelerators: the systolic array

A CPU spends most of its transistors on control (fetch, decode, branch
prediction, out-of-order machinery) and very few on arithmetic. For a
workload that is pure arithmetic with a regular pattern, that is a
terrible ratio. Neural network inference is 90 percent matrix
multiplication, so an NPU is built around a hardware matrix multiplier
with almost no control.

### 8.1 Matrix multiply

C = A x B, where each element `C[i][j] = sum over k of A[i][k] x B[k][j]`.
For N x N matrices that is N^3 multiply-accumulate (MAC) operations. On a
CPU, each MAC needs two loads, a multiply, an add, and loop overhead:
maybe 5 instructions and 2 cache accesses. The data is loaded N times
more often than necessary.

### 8.2 The systolic array

A **systolic array** (Kung and Leiserson, 1978; the design of Google's
TPU) is a 2D grid of MAC units where data flows through the grid in
lockstep like blood through a heart (hence "systolic"). Each unit holds
one weight, receives an input from the left and a partial sum from above,
multiplies, adds, and passes the input right and the sum down.

```
                  B[0][0]  B[0][1]  B[0][2]     (weights preloaded, one per cell)
                     |        |        |
   A[0][k] --->  +---v---+ +--v----+ +--v----+
   (stream)      | MAC   |-| MAC   |-| MAC   |---> A passes right
                 | w=B00 | | w=B01 | | w=B02 |
                 +---+---+ +---+---+ +---+---+
                     |         |         |        partial sums pass down
   A[1][k] --->  +---v---+ +---v---+ +---v---+
   (1 cycle      | MAC   |-| MAC   |-| MAC   |
    later)       | w=B10 | | w=B11 | | w=B12 |
                 +---+---+ +---+---+ +---+---+
                     |         |         |
   A[2][k] --->  +---v---+ +---v---+ +---v---+
   (2 cycles     | MAC   |-| MAC   |-| MAC   |
    later)       | w=B20 | | w=B21 | | w=B22 |
                 +---+---+ +---+---+ +---+---+
                     |         |         |
                     v         v         v
                  C[.][0]   C[.][1]   C[.][2]    results emerge from the bottom
```

Each cell per cycle:

```verilog
// One systolic cell: holds a weight; a flows right, partial sum flows down.
module mac_cell #(parameter W = 8, ACC = 32) (
    input  logic             clk, rst_n,
    input  logic             load_w,
    input  logic [W-1:0]     w_in,
    input  logic [W-1:0]     a_in,
    input  logic [ACC-1:0]   sum_in,
    output logic [W-1:0]     a_out,
    output logic [ACC-1:0]   sum_out
);
    logic [W-1:0]   w;
    logic [2*W-1:0] prod;

    // Compute the product on a full-width wire first. Writing `a_in * w`
    // directly inside a concatenation would make it self-determined and
    // truncate the 16-bit product to 8 bits.
    assign prod = a_in * w;

    always_ff @(posedge clk or negedge rst_n)
        if (!rst_n) begin
            w <= '0; a_out <= '0; sum_out <= '0;
        end else begin
            if (load_w) w <= w_in;
            a_out   <= a_in;                                          // pass right
            sum_out <= sum_in + {{(ACC-2*W){1'b0}}, prod};            // accumulate, pass down
        end
endmodule
```

Why it is efficient:
- Every weight is loaded **once** and used N times. Every input is loaded
  once and used N times (it passes through N cells). Memory traffic drops
  from O(N^3) to O(N^2).
- No instruction fetch, no decode, no cache, no register file. Every
  transistor is a multiplier, an adder, or a pipeline register. The
  energy per MAC is 10 to 100x lower than a CPU.
- The wiring is entirely nearest-neighbour, so it places and routes
  beautifully and runs at high clock rates.

The costs: it only does matrix multiply (and convolution, which can be
rearranged into one). Everything else (activation functions, softmax,
data reshuffling) needs separate small units or falls back to the CPU.
And it must be fed: an NPU's real design challenge is the DMA engines and
SRAM buffers that keep the array busy, not the array itself. Google's
TPU v1 was a 256 x 256 array (65,536 MACs) at 700 MHz: 92 TOPS (tera
operations per second) at INT8. A phone NPU is typically several 32 x 32
or 64 x 64 arrays.

---

## 9. GPU architecture in one section

A GPU also targets massive parallelism, but for a different kind of
workload: millions of *independent* threads (one per pixel, one per
vertex, one per array element) running the *same* program on different
data.

**SIMT (single instruction, multiple threads).** Threads are grouped into
**warps** (Nvidia's term; Arm and AMD say "wavefront" or "quad") of 32.
One instruction fetch and decode drives 32 ALUs, each running that
instruction for its own thread with its own registers. The control
overhead is amortised 32 ways. When threads in a warp take different
branch directions, the hardware runs both paths with masking, and
efficiency drops ("divergence"). Programmers avoid branches in GPU code
for this reason.

```
   +------------------------------------------------------------+
   |  STREAMING MULTIPROCESSOR (one of many)                    |
   |                                                            |
   |  warp scheduler: picks a ready warp each cycle             |
   |        |                                                   |
   |  +-----v------+  one instruction ---> 32 lanes             |
   |  | instr fetch|      +----+----+----+----+   ...  +----+   |
   |  | and decode |----->|ALU |ALU |ALU |ALU |        |ALU |   |
   |  +------------+      +----+----+----+----+        +----+   |
   |                        |    |    |    |             |      |
   |  huge register file: 64K x 32-bit (each thread has its own)|
   |  shared memory / L1: 128 KiB, software managed             |
   +------------------------------------------------------------+
        x 100 or more of these on a die, sharing an L2 and DRAM
```

**Latency hiding by switching, not caching.** A CPU hides DRAM latency
with caches and out-of-order execution. A GPU hides it by having 64 warps
resident per multiprocessor; when one warp waits on memory, the scheduler
issues from another. That requires an enormous register file (every
resident thread's state lives in hardware) and gives up on per-thread
latency entirely. It is the right trade when you have millions of threads
and the wrong one when you have one.

**Memory.** GPUs use GDDR or HBM (high bandwidth memory, stacked DRAM
dies on the same package) for bandwidth of 1 to 5 TB/s, 10 to 50x a CPU's.
The programming model exposes a per-multiprocessor scratchpad ("shared
memory") that the programmer manages explicitly, because a hardware cache
would not know the access pattern.

A GPU core is architecturally *simpler* than a CPU core (in-order, no
prediction, no renaming); the difficulty is in the scale, the memory
system, the scheduler, and the graphics-specific fixed-function blocks
(rasteriser, texture units, ray-tracing units).

---

## 10. Chiplets and advanced packaging

Making one huge die is expensive because defect probability grows with
area: a 600 mm^2 die on a leading process might yield 30 percent while
four 150 mm^2 dies yield 70 percent each. Also, not everything benefits
from the newest process: I/O PHYs and analog blocks do not shrink well and
are cheaper on an older node.

**Chiplets** split the SoC into several dies (compute on 3 nm, I/O and
memory controllers on 6 nm, cache on a stacked die) and reconnect them in
one package. The connections use:

- **2.5D:** dies side by side on a silicon **interposer** (a passive
  silicon slab with fine wires) or an organic substrate with **bridges**
  (Intel EMIB). Thousands of wires at 10 to 50 micron pitch.
- **3D:** dies stacked vertically with **through-silicon vias (TSVs)** or
  **hybrid bonding** (copper pads bonded directly, at under 10 micron
  pitch). AMD's V-Cache stacks 64 MB of SRAM on top of the CPU die.

The die-to-die links use standard interfaces (**UCIe, Universal Chiplet
Interconnect Express**, or proprietary ones like AMD's Infinity Fabric
and Apple's UltraFusion) that look like a very wide, short-reach bus. The
architecture challenge is that the NoC now spans dies, latency across the
boundary is higher, and coherence traffic must be minimised.

For an Indian designer the relevance is twofold: the India Semiconductor
Mission has funded OSAT (outsourced assembly and test) facilities, where
packaging is the core skill; and chiplet-based design lets a small team
build a competitive product by combining its own compute die with
purchased I/O chiplets.

---

## 11. A roadmap: what to build first

Here is an honest picture of what "building an SoC" means at increasing
levels, and where an individual or a small Indian team can realistically
operate.

### Level 1: Microcontroller-class SoC (achievable alone, 6 to 12 months)

```
  +------------------------------------------------+
  |  RV32IMC core (your pipelined core + M + C)    |
  |  8 to 64 KiB SRAM (foundry macro or FPGA BRAM) |
  |  Boot ROM (256 bytes: jump to SRAM)            |
  |  Wishbone or AXI-Lite bus, address decoder     |
  |  UART, SPI, I2C, GPIO, 2 timers, PLIC, CLINT   |
  |  JTAG debug (TAP + debug module)               |
  |  One clock domain, one power domain            |
  +------------------------------------------------+
  ~30k to 60k gates. Fits in a Tiny Tapeout slot (with a small core)
  or an iCE40/Artix FPGA. Runs C code compiled with riscv-gcc.
```

This is the Shakti E-class / Vega ET1035 / SiFive E21 / Arm Cortex-M0
class of design. It is a *real* chip: it can control a motor, read
sensors, run a small RTOS (real-time operating system). The entire
lessons sequence (08 core, 06 UART, 07 FIFO, 11 OpenLane, 12 Tiny Tapeout)
builds toward exactly this. Companies like Mindgrove (Chennai) ship
commercial chips in this class.

### Level 2: Application-class SoC (a team of 20 to 50, 2 to 3 years)

Add: a 64-bit core with an MMU (memory management unit) and caches
(RV64GC), multi-core with coherence, a DRAM controller and PHY (licensed),
a NoC, multiple clock and power domains, USB and Ethernet, a display
controller, a simple GPU (licensed), security (secure boot, crypto
accelerators, a root of trust). Runs Linux. This is the Shakti C-class
board, Vega AS1061, SiFive U74, Arm Cortex-A55 class. The hard parts are
not the core but the DRAM interface, the coherent interconnect, the power
management, and the verification of all of it together. C-DAC and IIT
Madras have done this; several Indian startups are doing it.

### Level 3: AI accelerator (a team of 20 to 200)

A systolic array (or many), a large on-chip SRAM (tens of MB), DMA
engines, a RISC-V control core, a compiler that maps neural networks onto
it, and HBM or LPDDR. The architecture is simpler than a CPU but the
software stack is the product; a hardware team without a compiler team
ships a chip nobody can program. Indian startups in this space exist and
are hiring. The systolic array of section 8 is a good weekend project
that puts you ahead of most applicants.

### Level 4: High-performance CPU (a team of 100 to 500, 4 to 5 years)

Out-of-order, superscalar, deep branch prediction, large caches, at
frequencies of 3 GHz and up. This is Arm Cortex-X, Apple's cores, Intel
and AMD cores, and the RISC-V entrants (Ventana, Tenstorrent, SiFive P
series). It requires world-class physical design and enormous
verification investment. Arm, Intel, AMD, Qualcomm, and Nvidia all have
such teams in Bengaluru and Hyderabad. An individual joins one; nobody
builds one alone.

### The honest advice

Build Level 1 completely, including the boring parts: the reset
synchroniser, the address decoder, the interrupt controller, the boot
ROM, the UART driver in C. Tape it out on Tiny Tapeout or an FPGA. Then
you have done something 99 percent of "chip design" learners have not,
and every block in Levels 2 to 4 is a bigger version of something you
have already built.

---

## 12. Pitfalls

1. **Treating the CPU as the whole chip.** On any real SoC the CPU is
   10 to 15 percent of the work. Integration, clocks, resets, power, and
   verification are the rest.

2. **Combinational paths across clock domains.** Any signal going from
   one clock to another must go through a synchroniser or async FIFO.
   Forgetting one produces failures that happen once an hour and cannot
   be reproduced in simulation.

3. **Synchronous reset assertion.** If reset is only sampled on a clock
   edge, and the clock is not running (PLL not locked), the chip never
   resets. Assert asynchronously, deassert synchronously.

4. **Read-modify-write on GPIO.** `OUT = OUT | bit` from software is three
   instructions; an interrupt between them that also changes OUT loses
   an update. Provide SET and CLR registers.

5. **Unsynchronised pin inputs.** A button press arrives at a random time
   relative to the clock. Without two flops of synchronisation the
   sampled value can be metastable and propagate as X.

6. **Baud rate divider off by one.** Counting 0 to N gives N+1 clocks per
   bit. At 115200 baud with a 50 MHz clock (divider 434), a 1 percent
   error accumulates over 10 bits to 10 percent, half a bit, and the
   receiver samples the wrong bit. Test the UART against a real terminal
   program, not just against its own receiver.

7. **The reset vector pointing at nothing.** If PC resets to 0x0000_0000
   and the boot ROM is at 0x0001_0000, the core executes whatever garbage
   is at 0 (or traps forever). Fixed in RTL, but only before tapeout.

8. **Interrupts with no way to clear them.** A peripheral that raises its
   interrupt line and never lowers it causes the handler to be re-entered
   forever. Every interrupt source needs a status bit that the handler
   can clear.

9. **Believing the IP vendor's integration guide completely.** Licensed
   IP comes with hundreds of configuration parameters and timing
   constraints. Integration bugs at the boundary between two vendors' IP
   are the most common cause of a respin.

10. **Skipping the debug port to save area.** A chip without JTAG that
    fails to boot cannot be diagnosed. The 500 gates are the best
    investment on the die.

---

## 13. Exercises

### Easy

**E1.** Name the peripheral you would use for each: (a) reading a
temperature sensor that has a 7-bit address and shares two wires with
five other sensors, (b) streaming a 320 x 240 image to a display at 20
MHz, (c) printing debug messages to a laptop, (d) turning a relay on and
off.

*Answer:* (a) I2C. (b) SPI. (c) UART. (d) GPIO.

**E2.** A UART is clocked at 25 MHz and must run at 9600 baud. What
divider value goes in the BAUD register, and what is the resulting bit
time?

*Answer:* 25,000,000 / 9600 = 2604.17, so 2604. Bit time = 2604 / 25e6 =
104.16 us (versus the ideal 104.17 us; 0.006 percent error, fine).

**E3.** Why does the reset synchroniser have two flip-flops rather than
one?

*Answer:* When the asynchronous reset is released close to a clock edge,
the first flop may go metastable. The second flop gives it a full clock
period to settle before its output is used by the rest of the design.
With one flop, the metastable value would propagate directly into every
reset input in the domain.

**E4.** A 3 x 3 systolic array multiplies 3 x 3 matrices. Starting from
the first input entering the top-left cell, how many cycles until the
last result C[2][2] emerges?

*Answer:* Inputs for row i are delayed i cycles, so A[2][*] starts at
cycle 2 and takes 3 cycles to feed its 3 elements (through cycle 4). The
last element A[2][2] enters the leftmost cell of row 2 at cycle 4,
reaches column 2 at cycle 6, and the partial sum for C[2][2] then exits
the bottom of column 2 one cycle later: about 7 cycles for 27 MACs.
Generally 3N - 2 cycles for N x N, versus N^3 on a scalar machine.

### Medium

**M1.** Draw the register map for a timer with a 32-bit counter, a
compare register, a prescaler, and an interrupt. Then write the C code
(as pseudo-assembly if you prefer) to configure it to interrupt every 1
ms on a 50 MHz clock.

*Answer:* Register map (base 0x1000_1000):

| Offset | Name     | Bits                                           |
|--------|----------|------------------------------------------------|
| 0x00   | COUNT    | [31:0] current count (read; write to reset)    |
| 0x04   | COMPARE  | [31:0] interrupt when COUNT reaches this       |
| 0x08   | PRESCALE | [15:0] COUNT increments every PRESCALE+1 clocks|
| 0x0C   | CTRL     | [0] enable, [1] auto-reload to 0 on match, [2] irq enable |
| 0x10   | STATUS   | [0] match occurred (write 1 to clear)          |

1 ms at 50 MHz = 50,000 clocks. With PRESCALE = 0: COMPARE = 49,999
(count 0 to 49,999 is 50,000 ticks). Code:

```c
volatile unsigned int *timer = (unsigned int *)0x10001000;
timer[2] = 0;           // PRESCALE = 0
timer[1] = 49999;       // COMPARE
timer[0] = 0;           // reset COUNT
timer[3] = 0x7;         // enable | auto-reload | irq enable
// handler: timer[4] = 1; to clear STATUS, then mret
```

**M2.** Explain why I2C uses open-drain drivers while SPI uses push-pull,
and what would go wrong if two SPI slaves' MISO lines were connected with
push-pull drivers and both were selected.

*Answer:* I2C is multi-drop and multi-master on the same wires; with
open-drain, any device can pull low and no device ever drives high, so
two devices driving simultaneously produce a "low" (wired-AND) rather
than a short circuit, which is what makes arbitration and clock
stretching possible. SPI has a dedicated CS per slave, so exactly one
slave drives MISO at a time and push-pull (faster, no pull-up needed)
is safe. If two slaves were selected at once and one drove MISO high
while the other drove it low, the two output transistors would form a
low-resistance path from VDD to GND: a short, high current, possibly
permanent damage, and in any case garbage data. (Real SPI slaves
tristate MISO when CS is high, so the failure requires a firmware bug
that selects two at once.)

**M3.** A phone SoC has a display controller that reads a 2560 x 1440
framebuffer at 120 Hz, 4 bytes per pixel, from DRAM. What bandwidth does
it need? If total DRAM bandwidth is 50 GB/s, what fraction is that, and
why does this block need guaranteed priority on the interconnect?

*Answer:* 2560 x 1440 x 4 x 120 = 1,769,472,000 bytes/s, about 1.77
GB/s, or 3.5 percent of 50 GB/s. Small, but it is a *hard real-time*
stream: if a line of pixels arrives late the screen visibly tears or
flickers. The CPU or GPU can tolerate a burst of latency; the display
cannot. The NoC therefore gives it a high fixed priority or a reserved
bandwidth slot, and a large FIFO in the display controller smooths short
stalls.

**M4.** The GPIO module above uses `inout wire [7:0] pins` and a
generate loop of tristate assigns. Explain why tristate is needed, why it
must be at the pin and nowhere inside the chip, and what a synthesis tool
turns it into.

*Answer:* A pin configured as input must not be driven by the chip, or it
would fight with the external device driving it. Tristate (high-Z) lets
the pad release the wire. Internal tristate buses are not supported by
standard cell libraries and cause X-propagation and contention in
simulation, so tristate is only used at the pad ring. Synthesis maps the
`? : 1'bz` into an I/O pad cell with an output-enable input (the pad has
a real tristate driver, sized to drive off-chip loads), and the rest of
the logic becomes ordinary gates.

### Hard

**H1.** Design the address decoder for a Level 1 SoC with: 64 KiB SRAM
at 0x0001_0000, boot ROM (1 KiB) at 0x0000_0000, and peripherals at
0x1000_0000 with 4 KiB per peripheral (UART, SPI, I2C, GPIO, TIMER0,
TIMER1, PLIC, CLINT in that order). Write the Verilog that generates one
select line per slave and give the address ranges.

*Answer:* Ranges: ROM 0x0000_0000 to 0x0000_03FF; SRAM 0x0001_0000 to
0x0001_FFFF; UART 0x1000_0000 to 0x1000_0FFF; SPI 0x1000_1000; I2C
0x1000_2000; GPIO 0x1000_3000; TIMER0 0x1000_4000; TIMER1 0x1000_5000;
PLIC 0x1000_6000; CLINT 0x1000_7000 (each +0xFFF).

```verilog
module addr_decode (
    input  logic [31:0] addr,
    output logic sel_rom, sel_sram, sel_uart, sel_spi, sel_i2c, sel_gpio,
    output logic sel_tim0, sel_tim1, sel_plic, sel_clint, sel_none
);
    logic periph;
    assign sel_rom  = (addr[31:10] == 22'd0);                 // 0x0000_0000..03FF
    assign sel_sram = (addr[31:16] == 16'h0001);              // 0x0001_xxxx
    assign periph   = (addr[31:16] == 16'h1000) && (addr[15] == 1'b0);
    assign sel_uart = periph && (addr[14:12] == 3'd0);
    assign sel_spi  = periph && (addr[14:12] == 3'd1);
    assign sel_i2c  = periph && (addr[14:12] == 3'd2);
    assign sel_gpio = periph && (addr[14:12] == 3'd3);
    assign sel_tim0 = periph && (addr[14:12] == 3'd4);
    assign sel_tim1 = periph && (addr[14:12] == 3'd5);
    assign sel_plic = periph && (addr[14:12] == 3'd6);
    assign sel_clint= periph && (addr[14:12] == 3'd7);
    assign sel_none = !(sel_rom | sel_sram | periph);
endmodule
```

`sel_none` should generate a bus error (or at least return 0 with ack) so
that an access to unmapped space does not hang the CPU forever waiting
for ready.

**H2.** In the systolic array, weights are stationary and inputs stream
through. An alternative ("output stationary") keeps the partial sum in
the cell and streams both A and B through. Sketch the dataflow, and
explain which is better when the weight matrix is much larger than the
array (as it always is in real networks).

*Answer:* Output stationary: cell (i, j) accumulates C[i][j] in a local
register; A[i][k] streams in from the left and B[k][j] from the top, both
advancing one cell per cycle with the same skew; after N cycles each cell
holds its final C[i][j], which must then be read out (an extra N cycles
of drain, or a separate readout network). Weight stationary requires
loading the array with a new N x N block of weights for every tile, which
takes N cycles during which the array is idle unless the load is double-
buffered (a shadow weight register per cell, doubling cell area). Output
stationary needs no weight loads but must stream B, and B is read once
per output tile, so for a weight matrix of size K x M tiled into N x N
blocks, both schemes read each weight the same number of times in total
(once per row-tile of A that uses it). The practical difference is where
the buffering goes: weight stationary needs double-buffered weights and a
result drain path; output stationary needs a result readout path and
skewed feeds for both inputs. Google's TPU chose weight stationary with
double-buffering because inputs (activations) in inference are the
smaller operand and stream naturally, and because accumulating partial
sums down a column with a wide adder chain gives better precision
control. Either is correct; the choice is about which operand is reused
more, which depends on the layer shapes the accelerator targets.

**H3.** Describe, step by step, what the debug module must do to let GDB
read the value of register x10 from a halted core, using only the
ability to inject instructions into the core's pipeline and to read a
memory-mapped "data" register. (Hint: the core can be made to execute a
store.)

*Answer:* (1) GDB sends "read x10" to OpenOCD, which shifts a command into
the debug transport module over JTAG. (2) The debug module asserts halt
request; the core finishes the current instruction, saves PC into the
debug PC CSR (`dpc`), and enters debug mode, where it fetches from a
special program buffer address inside the debug module. (3) The debug
module writes into the program buffer the instruction `sw x10, 0(x0)`
with an address that maps to the debug module's DATA0 register (or
`csrw dscratch, x10` followed by a read of dscratch, depending on the
implementation), followed by `ebreak`. (4) It signals the core to execute
the buffer. The core executes the store; the value of x10 lands in
DATA0; `ebreak` returns control to the debug module. (5) The debug module
reads DATA0 and shifts it out over JTAG. (6) OpenOCD returns the value to
GDB. On resume, the debug module executes `dret`, which restores PC from
`dpc`. Using the core's own pipeline to do the work is what keeps the
debug module small: it needs no separate path into the register file.

---

## 14. Where this shows up in a real chip

Everything in this document is a job description somewhere. "SoC
integration engineer" builds section 3's interconnect and section 4's
clock and reset trees and spends most of their time on the boundaries
between other people's blocks. "Peripheral IP designer" builds section
5's UART, SPI, I2C, GPIO, and timers, over and over, for each new chip,
with a slightly different bus interface each time. "Power architect"
owns section 4.3 and the UPF file. "Firmware engineer" writes section
6's boot ROM and lives with its mistakes for the life of the chip.
"Design for test / debug engineer" owns section 7's JTAG and the scan
chains that share its pins. "Accelerator architect" and "GPU architect"
are sections 8 and 9. "Packaging engineer" is section 10, and the India
Semiconductor Mission's OSAT investments are creating those jobs in
Gujarat and Assam right now. At Mindgrove, InCore, C-DAC, or the Shakti
group, a new hire's first task is usually a Level 1 block: a timer, a
GPIO, an SPI controller, complete with a Wishbone or AXI-Lite interface,
a C driver, and a cocotb testbench. That is precisely what you can build
this month with what you now know, and it is the most direct path from
this curriculum to a desk in a chip company.
