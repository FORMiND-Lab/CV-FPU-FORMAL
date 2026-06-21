`timescale 1ns/1ns

module tb_replay;
    reg        go;
    reg [15:0] multiplier;
    reg [15:0] multiplicand;
    reg [15:0] addend;
    reg [2:0]  rounding_mode;
    reg [3:0]  op_i;
    reg        op_mod_i;
    reg        clock;
    reg        resetN;

    wire [15:0] result;
    wire [4:0]  exceptions;
    wire        valid;

    initial begin
        $dumpfile("replay.vcd");
        $dumpvars(0, tb_replay);
        clock = 0;
        resetN = 1'b0;
        go = 1'b0;
        multiplier    = 16'hfe05;
        multiplicand  = 16'h28f3;
        addend        = 16'h9ee5;
        rounding_mode = 3'h4;
        op_i          = 4'h0;
        op_mod_i      = 1'h0;

        repeat(3) @(posedge clock);
        #1 resetN = 1'b1;

        go = 1'b1;
        @(posedge clock);
        go = 1'b0;

        repeat(3) @(posedge clock);
        $display("result=%h exceptions=%b valid=%b", result, exceptions, valid);
        repeat(2) @(posedge clock);
        $finish;
    end

    always #5 clock = ~clock;

    fma_hector_wrap_fp16 #(.NUM_PIPE_REGS(0)) u_dut (
        .result        (result),
        .exceptions    (exceptions),
        .valid         (valid),
        .go            (go),
        .multiplier    (multiplier),
        .multiplicand  (multiplicand),
        .addend        (addend),
        .rounding_mode (rounding_mode),
        .op_i          (op_i),
        .op_mod_i      (op_mod_i),
        .clock         (clock),
        .resetN        (resetN)
    );
endmodule

