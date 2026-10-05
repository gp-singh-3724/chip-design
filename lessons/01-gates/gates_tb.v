// A "testbench" is NOT hardware. It is a program that pokes the
// hardware with inputs and prints what comes out.
// Real chips are tested exactly this way before fabrication.

`timescale 1ns/1ps

module gates_tb;
    reg  a, b;                          // 'reg' = a value the testbench can set
    wire y_and, y_or, y_xor, y_not_a;   // 'wire' = driven by the circuit

    // Instantiate the circuit under test, and connect the pins by name.
    gates dut (
        .a(a), .b(b),
        .y_and(y_and), .y_or(y_or), .y_xor(y_xor), .y_not_a(y_not_a)
    );

    initial begin
        $dumpfile("gates.vcd");   // record every signal for the waveform viewer
        $dumpvars(0, gates_tb);

        $display(" a b | AND OR XOR NOT(a)");
        $display("-----+------------------");

        // Try all 4 input combinations, waiting 10ns between each.
        {a, b} = 2'b00; #10 $display(" %b %b |  %b   %b   %b    %b", a, b, y_and, y_or, y_xor, y_not_a);
        {a, b} = 2'b01; #10 $display(" %b %b |  %b   %b   %b    %b", a, b, y_and, y_or, y_xor, y_not_a);
        {a, b} = 2'b10; #10 $display(" %b %b |  %b   %b   %b    %b", a, b, y_and, y_or, y_xor, y_not_a);
        {a, b} = 2'b11; #10 $display(" %b %b |  %b   %b   %b    %b", a, b, y_and, y_or, y_xor, y_not_a);

        $finish;
    end
endmodule
