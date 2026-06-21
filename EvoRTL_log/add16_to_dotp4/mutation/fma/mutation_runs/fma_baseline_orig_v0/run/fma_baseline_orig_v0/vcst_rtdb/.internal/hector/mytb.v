module testbench(_scv_clk, _scv_reset, impl_go_in, impl_multiplier_in, impl_multiplicand_in, impl_addend_in, impl_rounding_mode_in, impl_op_i_in, impl_op_mod_i_in, impl_resetN_in, spec_rounding_mode_in, spec_multiplier_in, spec_multiplicand_in, spec_addend_in );

input _scv_clk;
input _scv_reset;

//  Implementation inputs
//
input [0:0] impl_go_in;
input [15:0] impl_multiplier_in;
input [15:0] impl_multiplicand_in;
input [15:0] impl_addend_in;
input [2:0] impl_rounding_mode_in;
input [3:0] impl_op_i_in;
input [0:0] impl_op_mod_i_in;
wire  [0:0] impl_clock_in;
input [0:0] impl_resetN_in;

//  Implementation outputs
//
wire [15:0] impl_result_out;
wire [4:0] impl_exceptions_out;
wire [0:0] impl_valid_out;

fma_hector_wrap_fp16 impl(.go_in(impl_go_in), .multiplier_in(impl_multiplier_in), .multiplicand_in(impl_multiplicand_in), .addend_in(impl_addend_in), .rounding_mode_in(impl_rounding_mode_in), .op_i_in(impl_op_i_in), .op_mod_i_in(impl_op_mod_i_in), .clock_in(impl_clock_in), .resetN_in(impl_resetN_in), .result_out(impl_result_out), .exceptions_out(impl_exceptions_out), .valid_out(impl_valid_out));


//  Specification  inputs
//
input [7:0] spec_rounding_mode_in;
input [15:0] spec_multiplier_in;
input [15:0] spec_multiplicand_in;
input [15:0] spec_addend_in;
wire  [0:0] spec__clk_in;

//  Specification  outputs
//
wire [15:0] spec_result_out;
wire [7:0] spec_exceptions_out;

specmodule spec(.rounding_mode_in(spec_rounding_mode_in), .multiplier_in(spec_multiplier_in), .multiplicand_in(spec_multiplicand_in), .addend_in(spec_addend_in), ._clk_in(spec__clk_in), .result_out(spec_result_out), .exceptions_out(spec_exceptions_out));


assign impl_clock_in = _scv_clk;
assign spec__clk_in = _scv_clk;

endmodule

module extmod();
wire dummy = 1'b0;
endmodule
