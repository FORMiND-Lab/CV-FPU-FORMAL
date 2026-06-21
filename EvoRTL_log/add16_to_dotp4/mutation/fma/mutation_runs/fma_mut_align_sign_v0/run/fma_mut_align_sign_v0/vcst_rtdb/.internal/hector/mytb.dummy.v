// Note this is a dummy stub for C++ design.
module specmodule(rounding_mode_in , multiplier_in , multiplicand_in , addend_in , _clk_in , result_out , exceptions_out );

input  [7:0] rounding_mode_in ;
input  [15:0] multiplier_in ;
input  [15:0] multiplicand_in ;
input  [15:0] addend_in ;
input  [0:0] _clk_in ;
output [15:0] result_out ;
output [7:0] exceptions_out ;

endmodule

module fma_hector_wrap_fp16(go_in , multiplier_in , multiplicand_in , addend_in , rounding_mode_in , op_i_in , op_mod_i_in , clock_in , resetN_in , result_out , exceptions_out , valid_out );

input  [0:0] go_in ;
input  [15:0] multiplier_in ;
input  [15:0] multiplicand_in ;
input  [15:0] addend_in ;
input  [2:0] rounding_mode_in ;
input  [3:0] op_i_in ;
input  [0:0] op_mod_i_in ;
input  [0:0] clock_in ;
input  [0:0] resetN_in ;
output [15:0] result_out ;
output [4:0] exceptions_out ;
output [0:0] valid_out ;

endmodule

