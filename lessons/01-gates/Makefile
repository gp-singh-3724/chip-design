# Usage:  make        -> compile and run the simulation
#         make wave   -> open the waveform in GTKWave
#         make clean
SRC = gates.v gates_tb.v

run: sim.out
	vvp sim.out

sim.out: $(SRC)
	iverilog -o sim.out $(SRC)

wave: run
	gtkwave gates.vcd &

clean:
	rm -f sim.out gates.vcd
