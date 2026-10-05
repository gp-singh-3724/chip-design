# Project 06: UART, your first real peripheral

**What you will learn**
- How a byte travels over a single wire with no clock, using start and stop bits
- How to generate a baud rate from a fast system clock and how much error is acceptable
- How a receiver finds the middle of each bit using 16x oversampling
- How to build a transmitter and receiver as two small state machines and test them in a loopback

**Prerequisites**
- Lesson 04 (finite state machines): [../01-foundations/06-finite-state-machines.md](../01-foundations/06-finite-state-machines.md)
- Counters and shift registers: [../02-verilog/04-design-patterns.md](../02-verilog/04-design-patterns.md)
- Testbenches with tasks: [../02-verilog/05-testbenches-and-simulation.md](../02-verilog/05-testbenches-and-simulation.md)
- Working directory for this lesson: `../../lessons/06-uart/`

## 1. Goal

Build a UART (Universal Asynchronous Receiver Transmitter) in Verilog: a transmitter
module `uart_tx`, a receiver module `uart_rx`, and a loopback testbench that wires the
transmitter output straight into the receiver input and checks that every byte sent
arrives intact. The design must run at 115200 baud from a 50 MHz clock, report framing
errors, and tolerate a few percent of baud rate mismatch.

This is the first project whose output you can see on a real screen. Put it on an FPGA
board, plug in a USB to serial adapter, open a terminal program, and the board will type
characters to your laptop. Every microcontroller, every debug port on every SoC (System
on Chip), and every "console" in an embedded Linux system uses exactly this circuit.

## 2. Background

Everything you have built so far talks to the outside world through parallel wires: an
8-bit adder has 8 input pins per operand. Pins are expensive. A chip package pin costs
money, board area, and power. A UART sends a byte over **one** wire by sending the bits
one after the other in time instead of side by side in space. That is called serial
communication.

The hard part is that the two ends do not share a clock. "Asynchronous" in the name means
exactly that. The sender and receiver each have their own oscillator, agree in advance on a
speed (the baud rate, in bits per second), and the receiver has to work out from the
signal itself where each bit begins. The start bit gives it a reference edge, and the
receiver counts from there.

Read these before starting:
- FSM design and the idle/busy pattern: [../01-foundations/06-finite-state-machines.md](../01-foundations/06-finite-state-machines.md)
- Shift registers and tick generators: [../02-verilog/04-design-patterns.md](../02-verilog/04-design-patterns.md)
- Where a UART sits in a system with a bus: [../03-computer-architecture/06-soc-and-beyond.md](../03-computer-architecture/06-soc-and-beyond.md)
- Synchronisers, why an input from another clock domain needs two flip-flops: [../02-verilog/06-lint-and-pitfalls.md](../02-verilog/06-lint-and-pitfalls.md)

## 3. Specification

### 3.1 The frame: 8N1

The most common UART setting is written "8N1": 8 data bits, No parity bit, 1 stop bit.
The line idles at 1 (high). A frame is 10 bits long:

```
        idle   start  d0   d1   d2   d3   d4   d5   d6   d7   stop  idle
  tx  ‾‾‾‾‾‾‾‾\____/‾‾‾‾\____/‾‾‾‾‾‾‾‾‾\____/‾‾‾‾\____/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾
                 0     1    0    1    1    0    1    0    1     1
                                                                  
  time  |<-1 bit->|  each bit lasts 1/baud seconds = 8.68 us at 115200 baud
```

The example above sends the byte `0x5A` = `0101_1010`. Notice the order on the wire:
**least significant bit first**. d0 = 0, d1 = 1, d2 = 0, d3 = 1, d4 = 1, d5 = 0, d6 = 1,
d7 = 0. Reading the wire left to right gives `0,1,0,1,1,0,1,0`, which is the bits of
`0x5A` from bit 0 upward. New designers get this backwards constantly. Always check with a
known byte such as `0x55` (`01010101`, alternating) and `0x0F` (four 1s then four 0s on
the wire, because the low nibble goes first).

### 3.2 Baud rate generator, worked example

The system clock is 50 MHz. The baud rate is 115200 bits per second. The transmitter must
hold each bit for one **bit period**:

```
  bit period     = 1 / 115200 s        = 8.6806 us
  clocks per bit = 50,000,000 / 115200 = 434.03
```

We cannot count 434.03 cycles, so we round to 434. The actual baud rate we produce is:

```
  actual baud = 50,000,000 / 434 = 115207.4 baud
  error       = (115207.4 - 115200) / 115200 = 0.0064 %
```

That is tiny. How much error is tolerable? The receiver samples each bit in the middle.
Over a 10-bit frame the error accumulates, and by the last bit (the stop bit, 9.5 bit
periods after the start edge) the sample point must still be inside the bit. The sample
point can drift at most half a bit, so the total budget is roughly:

```
  max error ~= 0.5 bit / 9.5 bits ~= 5 %  (shared between both ends, so aim for < 2 % each)
```

The receiver in this project uses 16 samples per bit, so it needs a tick at 16 times the
baud rate:

```
  clocks per oversample tick = 50,000,000 / (16 * 115200) = 27.13  -> 27
  actual baud seen by rx     = 50,000,000 / (27 * 16)     = 115740.7
  error                      = 0.47 %
```

Still comfortably under 2 %. If you ever choose a clock and baud rate that give a large
error (for example a 12 MHz clock at 115200 with 16x oversampling gives 6.5, rounding to
6 or 7 is 8 % error, which will not work), change the clock, the baud rate, or the
oversampling factor, or use a fractional divider (stretch goal).

### 3.3 Module `uart_tx`

| Port       | Dir | Width | Meaning                                                    |
|------------|-----|-------|------------------------------------------------------------|
| `clk`      | in  | 1     | System clock, 50 MHz by default                            |
| `rst_n`    | in  | 1     | Active-low asynchronous reset                              |
| `tx_start` | in  | 1     | Pulse high for one cycle to send `tx_data`                 |
| `tx_data`  | in  | 8     | Byte to send, sampled on the cycle `tx_start` is high      |
| `tx`       | out | 1     | The serial line. Idles high.                               |
| `tx_busy`  | out | 1     | High while a frame is being sent. `tx_start` is ignored.   |

Parameters: `CLK_HZ` (default 50_000_000), `BAUD` (default 115_200).

Handshake timing. The user must not assert `tx_start` while `tx_busy` is high; if they do,
the byte is dropped. This is the simplest possible protocol and is what most small UARTs
do. A FIFO in front of it (Project 07) fixes the dropping.

```
  clk       _|‾|_|‾|_|‾|_|‾|_|‾|_|‾|_ ...          ..._|‾|_|‾|_|‾|_
  tx_start  ____/‾‾‾\_______________________________________________
  tx_data   ----<0x5A>-------------------------------------------------
  tx_busy   ________/‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾‾\________
  tx        ‾‾‾‾‾‾‾‾‾‾‾‾\_____ start ... 8 data bits ... stop ‾‾‾‾‾‾‾‾
                                  4340 clocks total (10 bits x 434)
```

### 3.4 Module `uart_rx`

| Port           | Dir | Width | Meaning                                                    |
|----------------|-----|-------|------------------------------------------------------------|
| `clk`          | in  | 1     | System clock                                               |
| `rst_n`        | in  | 1     | Active-low asynchronous reset                              |
| `rx`           | in  | 1     | The serial line from the other device                      |
| `rx_data`      | out | 8     | Received byte, valid when `rx_valid` is high               |
| `rx_valid`     | out | 1     | One-cycle pulse when a byte has been received              |
| `rx_frame_err` | out | 1     | One-cycle pulse, same cycle as `rx_valid`, if stop bit was 0 |

Behaviour:
1. Pass `rx` through a two flip-flop synchroniser. The line comes from another chip with
   its own clock; sampling it directly into a state machine risks metastability.
2. Wait in IDLE for the synchronised line to go low (start bit).
3. Wait 8 oversample ticks (half a bit) and check the line is still low. If not, it was a
   glitch; go back to IDLE.
4. Every 16 ticks after that, sample the line and shift it into a register, 8 times.
5. 16 ticks later, sample the stop bit. If it is 1, pulse `rx_valid`. If it is 0, pulse
   both `rx_valid` and `rx_frame_err` (the data is delivered but flagged).

```
  rx     ‾‾‾‾‾\_________/‾‾‾‾‾‾‾‾‾\_________/‾‾‾‾‾‾‾‾‾ ...
              ^         ^         ^         ^
              |  start  |   d0    |   d1    |
  ticks       0.......8.......16.......16.......16
              ^        ^         ^         ^
           detect   sample    sample    sample
           edge     start     d0        d1
                    (middle)  (middle)  (middle)
```

## 4. Step by step build plan

**Step 1. Baud tick.** Write a counter that wraps at `DIV - 1` and a wire `baud_tick`
that is high for one cycle at the wrap. Simulate it and measure the period with the
waveform viewer: two ticks should be 434 clocks apart.

**Step 2. Transmitter.** Four states: IDLE, START, DATA, STOP. Hold a shift register with
the byte; in DATA, output bit 0 and shift right on every baud tick, eight times. Put the
transmitter in a testbench by itself, send `0x55`, and look at the waveform. Count the
low and high pulses; you should see a start bit then alternating bits.

Here is the complete transmitter.

```verilog
// uart_tx.v : 8N1 transmitter, LSB first, idle high.
module uart_tx #(
    parameter CLK_HZ = 50_000_000,
    parameter BAUD   = 115_200
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tx_start,
    input  wire [7:0] tx_data,
    output reg        tx,
    output wire       tx_busy
);
    localparam integer DIV   = CLK_HZ / BAUD;     // 434 for the defaults
    localparam integer CNT_W = $clog2(DIV);

    localparam [1:0] S_IDLE  = 2'd0,
                     S_START = 2'd1,
                     S_DATA  = 2'd2,
                     S_STOP  = 2'd3;

    reg [1:0]       state;
    reg [CNT_W-1:0] baud_cnt;
    reg [2:0]       bit_idx;
    reg [7:0]       shreg;

    wire baud_tick = (baud_cnt == DIV - 1);

    assign tx_busy = (state != S_IDLE);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            baud_cnt <= {CNT_W{1'b0}};
            bit_idx  <= 3'd0;
            shreg    <= 8'h00;
            tx       <= 1'b1;
        end else begin
            case (state)
                S_IDLE: begin
                    tx       <= 1'b1;
                    baud_cnt <= {CNT_W{1'b0}};
                    bit_idx  <= 3'd0;
                    if (tx_start) begin
                        shreg <= tx_data;
                        state <= S_START;
                    end
                end
                S_START: begin
                    tx <= 1'b0;
                    if (baud_tick) begin
                        baud_cnt <= {CNT_W{1'b0}};
                        state    <= S_DATA;
                    end else
                        baud_cnt <= baud_cnt + 1'b1;
                end
                S_DATA: begin
                    tx <= shreg[0];
                    if (baud_tick) begin
                        baud_cnt <= {CNT_W{1'b0}};
                        shreg    <= {1'b0, shreg[7:1]};   // shift right: next bit into [0]
                        if (bit_idx == 3'd7)
                            state <= S_STOP;
                        else
                            bit_idx <= bit_idx + 1'b1;
                    end else
                        baud_cnt <= baud_cnt + 1'b1;
                end
                S_STOP: begin
                    tx <= 1'b1;
                    if (baud_tick) begin
                        baud_cnt <= {CNT_W{1'b0}};
                        state    <= S_IDLE;
                    end else
                        baud_cnt <= baud_cnt + 1'b1;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
```

Note that `tx` is a register updated one clock after `state` changes. Every bit is delayed
by the same 20 ns, so the timing between bits is untouched and the receiver never notices.

**Step 3. Oversample tick and synchroniser.** Write a second counter that wraps at 27 and
the two flip-flops for `rx`. Simulate: 16 ticks should span 432 clocks, close to 434.

**Step 4. Receiver.** Same four states. The trick is counting ticks: 8 in START (to reach
the middle), then 16 per data bit.

```verilog
// uart_rx.v : 8N1 receiver, 16x oversampling, mid-bit sampling.
module uart_rx #(
    parameter CLK_HZ = 50_000_000,
    parameter BAUD   = 115_200
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,
    output reg  [7:0] rx_data,
    output reg        rx_valid,
    output reg        rx_frame_err
);
    localparam integer OS    = 16;
    localparam integer DIV   = CLK_HZ / (BAUD * OS);  // 27 for the defaults
    localparam integer CNT_W = $clog2(DIV);

    // Two flip-flop synchroniser. rx comes from another clock domain.
    reg rx_meta, rx_sync;
    always @(posedge clk or negedge rst_n)
        if (!rst_n) {rx_sync, rx_meta} <= 2'b11;
        else        {rx_sync, rx_meta} <= {rx_meta, rx};

    // Oversample tick at 16 x baud.
    reg  [CNT_W-1:0] div_cnt;
    wire os_tick = (div_cnt == DIV - 1);
    always @(posedge clk or negedge rst_n)
        if (!rst_n)       div_cnt <= {CNT_W{1'b0}};
        else if (os_tick) div_cnt <= {CNT_W{1'b0}};
        else              div_cnt <= div_cnt + 1'b1;

    localparam [1:0] S_IDLE  = 2'd0,
                     S_START = 2'd1,
                     S_DATA  = 2'd2,
                     S_STOP  = 2'd3;

    reg [1:0] state;
    reg [3:0] os_cnt;      // counts oversample ticks within a bit
    reg [2:0] bit_idx;
    reg [7:0] shreg;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= S_IDLE;
            os_cnt       <= 4'd0;
            bit_idx      <= 3'd0;
            shreg        <= 8'h00;
            rx_data      <= 8'h00;
            rx_valid     <= 1'b0;
            rx_frame_err <= 1'b0;
        end else begin
            rx_valid     <= 1'b0;   // default: pulses last one cycle
            rx_frame_err <= 1'b0;
            if (os_tick) begin
                case (state)
                    S_IDLE: begin
                        os_cnt  <= 4'd0;
                        bit_idx <= 3'd0;
                        if (rx_sync == 1'b0)          // falling edge = start bit
                            state <= S_START;
                    end
                    S_START: begin
                        if (os_cnt == 4'd7) begin     // 8 ticks in: middle of start bit
                            os_cnt <= 4'd0;
                            if (rx_sync == 1'b0)
                                state <= S_DATA;      // real start bit
                            else
                                state <= S_IDLE;      // glitch, ignore
                        end else
                            os_cnt <= os_cnt + 1'b1;
                    end
                    S_DATA: begin
                        if (os_cnt == 4'd15) begin    // 16 ticks later: middle of data bit
                            os_cnt <= 4'd0;
                            shreg  <= {rx_sync, shreg[7:1]};   // LSB arrives first
                            if (bit_idx == 3'd7)
                                state <= S_STOP;
                            else
                                bit_idx <= bit_idx + 1'b1;
                        end else
                            os_cnt <= os_cnt + 1'b1;
                    end
                    S_STOP: begin
                        if (os_cnt == 4'd15) begin    // middle of stop bit
                            os_cnt       <= 4'd0;
                            rx_data      <= shreg;
                            rx_valid     <= 1'b1;
                            rx_frame_err <= (rx_sync == 1'b0);
                            state        <= S_IDLE;
                        end else
                            os_cnt <= os_cnt + 1'b1;
                    end
                    default: state <= S_IDLE;
                endcase
            end
        end
    end
endmodule
```

Why shift right with the new bit entering at the top? After 8 shifts the first bit
received (d0) has moved from bit 7 down to bit 0, and the last bit received (d7) is at bit
7. The byte comes out the right way round without any reversal.

**Step 5. Loopback.** Instantiate both, wire `tx` to `rx`, and send bytes. See section 5.

**Step 6. Try it on hardware.** See section 4.1.

### 4.1 Testing on an FPGA with a USB to serial adapter

You need an FPGA board and a USB to serial adapter (a small board with an FT232, CP2102,
or CH340 chip, costing a few hundred rupees) if your board does not already have one (many
boards, such as the iCEBreaker, Tang Nano, and Basys 3, have one built in on the USB port).

1. Wire adapter `RXD` to your board pin driven by `tx`, adapter `TXD` to your `rx` pin,
   and connect ground to ground. TX goes to RX at each end; this crossover trips everyone
   once.
2. Both sides must use the same voltage level, 3.3 V for almost every FPGA. Never connect
   a 5 V adapter to a 3.3 V board.
3. Make a top level that sends "Hello\r\n" repeatedly, one byte per `tx_busy` falling
   edge, and echoes every received byte back out.
4. Open a terminal program at 115200 8N1: `screen /dev/tty.usbserial-XXXX 115200` on
   macOS, `picocom -b 115200 /dev/ttyUSB0` on Linux, or PuTTY on Windows.
5. If you see garbage, the baud rate is wrong (check `CLK_HZ` matches your board's real
   oscillator) or the bit order is reversed.

## 5. Testbench plan

The testbench has three parts: a bit-banging task that drives `rx` directly with a chosen
bit period (so the receiver can be tested independently of the transmitter, including with
a deliberately wrong baud rate), a task that sends through the transmitter, and the loopback
wiring.

```verilog
// uart_tb.v : loopback and direct-drive tests. Run: iverilog -g2012 -o sim uart_tx.v uart_rx.v uart_tb.v && vvp sim
`timescale 1ns/1ps
module uart_tb;
    localparam CLK_HZ = 50_000_000;
    localparam BAUD   = 115_200;
    localparam real   BIT_NS = 1.0e9 / BAUD;   // 8680.6 ns

    reg        clk = 0;
    reg        rst_n = 0;
    reg        tx_start = 0;
    reg  [7:0] tx_data = 0;
    wire       tx, tx_busy;
    wire [7:0] rx_data;
    wire       rx_valid, rx_frame_err;

    reg        rx_drive = 1;      // used by the bit-bang task
    reg        use_loopback = 1;
    wire       rx_line = use_loopback ? tx : rx_drive;

    always #10 clk = ~clk;        // 50 MHz

    uart_tx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_tx (
        .clk(clk), .rst_n(rst_n), .tx_start(tx_start), .tx_data(tx_data),
        .tx(tx), .tx_busy(tx_busy));
    uart_rx #(.CLK_HZ(CLK_HZ), .BAUD(BAUD)) u_rx (
        .clk(clk), .rst_n(rst_n), .rx(rx_line),
        .rx_data(rx_data), .rx_valid(rx_valid), .rx_frame_err(rx_frame_err));

    integer errors = 0;
    integer valid_count = 0, valid_before = 0;
    always @(posedge clk) if (rx_valid) valid_count = valid_count + 1;

    // Wait for rx_valid and compare.
    task expect_byte(input [7:0] exp);
        begin
            @(posedge rx_valid);
            #1;
            if (rx_data !== exp) begin
                $display("FAIL: expected %02x got %02x", exp, rx_data);
                errors = errors + 1;
            end else
                $display("ok   : %02x", rx_data);
        end
    endtask

    // Send one byte through the transmitter.
    task send_via_tx(input [7:0] b);
        begin
            @(posedge clk); #1;
            tx_data  = b;
            tx_start = 1;
            @(posedge clk); #1;
            tx_start = 0;
        end
    endtask

    // Drive rx directly, LSB first, with a bit period scaled by 'scale' (1.0 = exact).
    task bitbang(input [7:0] b, input real scale, input stop_bit);
        integer i;
        begin
            rx_drive = 0;                 #(BIT_NS * scale);   // start
            for (i = 0; i < 8; i = i + 1) begin
                rx_drive = b[i];          #(BIT_NS * scale);   // data, LSB first
            end
            rx_drive = stop_bit;          #(BIT_NS * scale);   // stop
            rx_drive = 1;                 #(BIT_NS * scale);   // idle gap
        end
    endtask

    initial begin
        $dumpfile("uart.vcd");
        $dumpvars(0, uart_tb);
        #100 rst_n = 1;
        #100;

        // T1 loopback single byte
        send_via_tx(8'h5A); expect_byte(8'h5A);
        // T2 bit order check
        send_via_tx(8'h0F); expect_byte(8'h0F);
        // T3 corner values
        send_via_tx(8'h00); expect_byte(8'h00);
        send_via_tx(8'hFF); expect_byte(8'hFF);
        // T4 back to back: wait for busy to drop, then immediately send again.
        // The receiver reports 0x11 at the middle of its stop bit, before tx_busy
        // falls, so sending and checking must run in parallel.
        fork
            begin send_via_tx(8'h11); @(negedge tx_busy); send_via_tx(8'h22); end
            begin expect_byte(8'h11); expect_byte(8'h22); end
        join

        // T5 direct drive at exact baud
        use_loopback = 0; #(BIT_NS);
        fork bitbang(8'hA5, 1.00, 1); expect_byte(8'hA5); join
        // T6 direct drive 3 % fast and 3 % slow: must still decode
        fork bitbang(8'h3C, 0.97, 1); expect_byte(8'h3C); join
        fork bitbang(8'h3C, 1.03, 1); expect_byte(8'h3C); join
        // T7 framing error: stop bit driven low
        fork
            bitbang(8'h77, 1.00, 0);
            begin
                @(posedge rx_valid); #1;
                if (!rx_frame_err) begin $display("FAIL: no framing error"); errors = errors + 1; end
                else $display("ok   : framing error flagged");
            end
        join
        // T8 glitch: a 1 us low pulse must not produce a byte
        valid_before = valid_count;
        rx_drive = 0; #1000; rx_drive = 1; #(BIT_NS * 12);
        if (valid_count != valid_before) begin
            $display("FAIL: glitch produced a byte"); errors = errors + 1;
        end else
            $display("ok   : glitch rejected");

        if (errors == 0) $display("ALL TESTS PASSED");
        else             $display("%0d FAILURES", errors);
        $finish;
    end

    // Safety: stop a hung simulation.
    initial begin #5_000_000; $display("TIMEOUT"); $finish; end
endmodule
```

| Test | What it checks                                                                 |
|------|--------------------------------------------------------------------------------|
| T1   | Basic loopback of one byte                                                     |
| T2   | Bit order (0x0F on the wire is four 1s then four 0s)                           |
| T3   | All zeros and all ones, catches a stuck shift register                         |
| T4   | Back to back frames with no idle gap between stop bit and next start bit       |
| T5   | Receiver alone, exact baud                                                     |
| T6   | Receiver tolerates +/- 3 % baud error                                          |
| T7   | Stop bit low produces `rx_frame_err`                                           |
| T8   | Short glitch on the line is rejected by the mid-start-bit check                |

## 6. Acceptance criteria

- [ ] `iverilog -g2012 -Wall` compiles all three files with no warnings.
- [ ] The loopback testbench prints `ALL TESTS PASSED`.
- [ ] In the waveform, one frame from `tx` is 4340 clocks (86.8 us) long.
- [ ] `tx` idles high after reset, before any `tx_start`.
- [ ] `tx_busy` rises the cycle after `tx_start` and falls after the stop bit.
- [ ] `rx_valid` is a single-cycle pulse (check with a counter in the testbench if unsure).
- [ ] The receiver decodes at +3 % and -3 % baud error.
- [ ] A framing error is reported and the byte is still delivered.
- [ ] `verilator --lint-only -Wall` is clean.
- [ ] Optional but strongly recommended: characters appear in a terminal from an FPGA board.

## 7. Stretch goals

1. **Parity.** Add a `PARITY` parameter (none, even, odd). Transmit the parity bit after
   d7 and check it in the receiver, adding `rx_parity_err`.
2. **Fractional baud generator.** Instead of a fixed divisor, use an accumulator: add
   `BAUD * 16` to a 32-bit register every clock and tick when it overflows past `CLK_HZ`.
   This gives an average rate that is exact and works for awkward clock and baud pairs.
3. **Majority vote sampling.** Sample at ticks 7, 8, and 9 and take the majority. This
   rejects a single noisy sample.
4. **Transmit FIFO.** After Project 07, put a 16-entry FIFO in front of `uart_tx` so
   software can write several bytes without waiting.
5. **Bus interface.** Give the UART a simple register interface (data register, status
   register with `tx_busy` and `rx_valid` bits) so the CPU of Project 08 can talk to it.
   This is the moment your CPU can print "Hello".

## 8. Common mistakes

- **Bit order reversed.** Sending MSB first. The wire order is bit 0 first. Use `0x0F` to
  catch it.
- **Sampling at the edge instead of the middle.** If the receiver samples 16 ticks after
  detecting the start edge it samples right at the transition between the start bit and
  d0, where the line is changing. Wait 8 ticks first, then 16.
- **Not synchronising `rx`.** Works in simulation, fails randomly on hardware. Two flops,
  always.
- **Off by one in the divisor.** Counting to `DIV` instead of `DIV - 1` gives 435 clocks
  per bit. Still works here (0.2 % error) which is exactly why it goes unnoticed and then
  bites you at a higher baud rate. Measure it in the waveform.
- **`tx_start` held high.** If the user holds it high, the transmitter sends the same
  byte forever. Document that it is a pulse, or add edge detection.
- **Testing only in loopback.** Loopback proves tx and rx agree with each other. It does
  not prove either agrees with the standard. Both could be MSB first and loopback would
  pass. The bit-bang task exists for this reason.
- **Reset value of `tx` is 0.** The receiver at the other end sees a start bit at reset
  and receives a garbage byte. `tx` must reset to 1.

## 9. What to write in the README for the portfolio

A recruiter reading your repository will spend two minutes on it. Give them:

- One paragraph: what it is, the parameters, the clock and baud rate, the measured error.
- The frame diagram from section 3.1 (copy the ASCII, it renders everywhere).
- The port tables.
- A block diagram: tick generator, tx FSM, rx FSM with synchroniser.
- How to run the tests (`make`), and the exact output line `ALL TESTS PASSED`.
- A screenshot of the waveform showing one frame with the bit boundaries annotated.
- If you tested on hardware, a photo of the terminal and the board name.
- A "design decisions" section: why 16x oversampling, why mid-bit sampling, why the
  glitch check, what the baud error budget is. This is the part that shows you understand
  the design rather than copied it.
- A "known limitations" section: no parity, single byte buffer, no flow control. Honesty
  about limits reads as competence.

## 10. Exercises

**Easy**
1. Change the default baud rate to 9600 and compute the divisor and error by hand. Confirm
   the frame length in the waveform is 10 x 5208 clocks.
2. Send the string "Hi" from the testbench and print the received bytes as characters
   using `$display("%c", rx_data)`.

**Medium**
3. Add a `rx_busy` output to the receiver that is high from start bit detection until the
   stop bit sample. Write a test that checks it.
4. Change the transmitter to use a single 10-bit shift register loaded with
   `{1'b1, tx_data, 1'b0}` and no separate START and STOP states. Is it smaller? Check
   with `yosys -p "synth; stat"`.

**Hard**
5. Implement the fractional baud generator from stretch goal 2 and verify with a clock of
   12 MHz at 115200 baud that the receiver still decodes with the transmitter's frames.
6. Make the receiver measure the baud rate automatically: wait for a `0x55` byte, measure
   the width of one bit in clocks, and set the divisor from that (autobaud).

## 11. Where this shows up in a real chip

Every SoC has at least one UART, usually several. It is the very first peripheral brought
up on new silicon, because it needs only two pins and no software stack: the bring-up
engineer writes a few bytes to the UART data register from a debugger and watches for
characters on a terminal. If they appear, the clock tree, reset, bus, and register file
all work. In production the UART is the Linux console, the Bluetooth module link, and
the GPS receiver link. Commercial UART IP (Intellectual Property block, a reusable
design) such as the 16550 adds 16-byte FIFOs on both sides, programmable parity and stop
bits, hardware flow control (RTS/CTS lines), and interrupts, but the two state machines
you built here are the core of all of them. The oversampling and mid-bit sampling
technique is also how much faster serial links (SPI slaves, some 1-wire protocols, and the
clock recovery in early USB) find their bit centres.
