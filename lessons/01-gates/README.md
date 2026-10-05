# Lesson 1: Logic gates

Everything in a chip, from a calculator to a GPU with 80 billion transistors,
is built from a handful of gates. This lesson builds the four basic ones.

## Files
- `gates.v`     the circuit (the "design")
- `gates_tb.v`  the testbench that exercises it
- `Makefile`    shortcuts to build, run, view waves

## Run it
    make          # prints a truth table
    make wave     # opens GTKWave so you can see signals over time

## Exercises (do these before moving on)
1. Add a NAND output (`~(a & b)`). NAND is special: every other gate can be
   built from NAND alone, and it is the cheapest gate to make in CMOS.
2. Add a NOR output.
3. Make the testbench print the results for the new outputs.
4. Change `#10` to `#5` and re-run `make wave`. What changed in the waveform?

## Concepts introduced
- module, input, output, assign
- the four gate operators: & | ^ ~
- reg vs wire
- a testbench with $display, $dumpfile, #delay, $finish
- .vcd waveform files
