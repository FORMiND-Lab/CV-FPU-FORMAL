module testbench(_scv_clk, _scv_reset, impl_go_in, impl_a0_in, impl_b0_in, impl_a1_in, impl_b1_in, impl_a2_in, impl_b2_in, impl_a3_in, impl_b3_in, impl_rounding_mode_in, impl_resetN_in, spec_rounding_mode_in, spec_a0_in, spec_b0_in, spec_a1_in, spec_b1_in, spec_a2_in, spec_b2_in, spec_a3_in, spec_b3_in );

input _scv_clk;
input _scv_reset;

//  Implementation inputs
//
input [0:0] impl_go_in;
input [47:0] impl_a0_in;
input [47:0] impl_b0_in;
input [47:0] impl_a1_in;
input [47:0] impl_b1_in;
input [47:0] impl_a2_in;
input [47:0] impl_b2_in;
input [47:0] impl_a3_in;
input [47:0] impl_b3_in;
input [2:0] impl_rounding_mode_in;
wire  [0:0] impl_clock_in;
input [0:0] impl_resetN_in;

//  Implementation outputs
//
wire [63:0] impl_result_out;
wire [4:0] impl_exceptions_out;
wire [0:0] impl_valid_out;

dotp4_hector_wrap_fp48 impl(.go_in(impl_go_in), .a0_in(impl_a0_in), .b0_in(impl_b0_in), .a1_in(impl_a1_in), .b1_in(impl_b1_in), .a2_in(impl_a2_in), .b2_in(impl_b2_in), .a3_in(impl_a3_in), .b3_in(impl_b3_in), .rounding_mode_in(impl_rounding_mode_in), .clock_in(impl_clock_in), .resetN_in(impl_resetN_in), .result_out(impl_result_out), .exceptions_out(impl_exceptions_out), .valid_out(impl_valid_out));


//  Specification  inputs
//
input [7:0] spec_rounding_mode_in;
input [47:0] spec_a0_in;
input [47:0] spec_b0_in;
input [47:0] spec_a1_in;
input [47:0] spec_b1_in;
input [47:0] spec_a2_in;
input [47:0] spec_b2_in;
input [47:0] spec_a3_in;
input [47:0] spec_b3_in;
wire  [0:0] spec__clk_in;

//  Specification  outputs
//
wire [63:0] spec_result_out;
wire [7:0] spec_exceptions_out;

specmodule spec(.rounding_mode_in(spec_rounding_mode_in), .a0_in(spec_a0_in), .b0_in(spec_b0_in), .a1_in(spec_a1_in), .b1_in(spec_b1_in), .a2_in(spec_a2_in), .b2_in(spec_b2_in), .a3_in(spec_a3_in), .b3_in(spec_b3_in), ._clk_in(spec__clk_in), .result_out(spec_result_out), .exceptions_out(spec_exceptions_out));


assign impl_clock_in = _scv_clk;
assign spec__clk_in = _scv_clk;

endmodule

module extmod();
wire dummy = 1'b0;
endmodule
