// Note this is a dummy stub for C++ design.
module specmodule(rounding_mode_in , a0_in , b0_in , a1_in , b1_in , a2_in , b2_in , a3_in , b3_in , _clk_in , result_out , exceptions_out );

input  [7:0] rounding_mode_in ;
input  [47:0] a0_in ;
input  [47:0] b0_in ;
input  [47:0] a1_in ;
input  [47:0] b1_in ;
input  [47:0] a2_in ;
input  [47:0] b2_in ;
input  [47:0] a3_in ;
input  [47:0] b3_in ;
input  [0:0] _clk_in ;
output [63:0] result_out ;
output [7:0] exceptions_out ;

endmodule

module dotp4_hector_wrap_fp48(go_in , a0_in , b0_in , a1_in , b1_in , a2_in , b2_in , a3_in , b3_in , rounding_mode_in , clock_in , resetN_in , result_out , exceptions_out , valid_out );

input  [0:0] go_in ;
input  [47:0] a0_in ;
input  [47:0] b0_in ;
input  [47:0] a1_in ;
input  [47:0] b1_in ;
input  [47:0] a2_in ;
input  [47:0] b2_in ;
input  [47:0] a3_in ;
input  [47:0] b3_in ;
input  [2:0] rounding_mode_in ;
input  [0:0] clock_in ;
input  [0:0] resetN_in ;
output [63:0] result_out ;
output [4:0] exceptions_out ;
output [0:0] valid_out ;

endmodule

