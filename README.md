# chip-design

Learning to design chips, from gates to a RISC-V processor to real silicon.

## Roadmap
| # | Lesson | Status |
|---|--------|--------|
| 01 | Logic gates, Verilog basics, testbenches | in progress |
| 02 | Multi-bit signals, adders, multiplexers | |
| 03 | Sequential logic: the clock, flip-flops, counters | |
| 04 | Finite state machines | |
| 05 | Memory and register files | |
| 06 | UART (first real peripheral) | |
| 07 | FIFO and handshaking | |
| 08 | Single-cycle RISC-V CPU | |
| 09 | Pipelined RISC-V CPU | |
| 10 | cocotb verification in Python | |
| 11 | OpenLane: Verilog to layout | |
| 12 | Tiny Tapeout submission | |

## Documentation
The full curriculum lives in [docs/](docs/README.md): 46 chapters, about 40,000 lines,
covering foundations, Verilog, computer architecture, verification, physical design,
tools, one guide per project, a glossary, and a resource list.
Start with [docs/00-overview/02-learning-path.md](docs/00-overview/02-learning-path.md).

## Tools
- Icarus Verilog (`iverilog`, `vvp`) for simulation
- GTKWave for viewing waveforms
- Later: Verilator, cocotb, OpenLane, SKY130 PDK

## Reading alongside
- Harris & Harris, "Digital Design and Computer Architecture", RISC-V edition
- HDLBits (hdlbits.01xz.net) for daily practice
