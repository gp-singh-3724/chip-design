// Lesson 1: the simplest possible digital circuits.
//
// A "module" is a block of hardware with inputs and outputs.
// Think of it as a physical chip package with pins.
//
// `input`  = a pin that receives a signal (0 or 1)
// `output` = a pin that drives a signal out
// `assign` = "permanently wire this output to this expression"
//            (there is no 'execution order' - it is a wire, always live)

module gates (
    input  a,
    input  b,
    output y_and,
    output y_or,
    output y_xor,
    output y_not_a
);
    assign y_and   = a & b;   // 1 only when BOTH are 1
    assign y_or    = a | b;   // 1 when EITHER is 1
    assign y_xor   = a ^ b;   // 1 when they DIFFER
    assign y_not_a = ~a;      // inverts a
endmodule
