module specmodule(
    rounding_mode_in,
    multiplier_in,
    multiplicand_in,
    addend_in,
    _clk_in,
    result_out,
    exceptions_out);

input [7:0] rounding_mode_in;
input [15:0] multiplier_in;
input [15:0] multiplicand_in;
input [15:0] addend_in;
input [0:0] _clk_in;
output [15:0] result_out;
output [7:0] exceptions_out;
reg [15:0] result_out;
reg [7:0] exceptions_out;
reg [7:0] extF80_roundingPrecision_ps;
reg [2047:0] softfloat_countLeadingZeros8_ps;
reg [7:0] softfloat_detectTininess_ps;
reg [7:0] softfloat_roundingMode_ps;
reg [7:0] softfloat_exceptionFlags_ps;
reg [31:0] stderr_ps;
reg [7:0] rounding_mode_ps;
reg [7:0] exceptions_ps;
reg [15:0] multiplier_ps;
reg [15:0] multiplicand_ps;
reg [15:0] addend_ps;
reg [15:0] result_ps;
reg [15:0] f_multiplicand_ps;
reg [15:0] f_addend_ps;
reg [15:0] f_result_ps;
reg [7:0] _atmp_0_ps;
reg [7:0] _atmp_1_ps;
reg [7:0] _atmp_2_ps;
reg [7:0] _atmp_3_ps;
reg [0:0] _scv_shft_0_show;
reg [0:0] _scv_shft_1_show;
reg [0:0] _scv_shft_2_show;
reg [0:0] _scv_shft_3_show;
reg [0:0] _scv_bd_0_show;
reg [0:0] _scv_shft_4_show;
reg [0:0] _scv_shft_5_show;
reg [0:0] _scv_shft_6_show;
reg [0:0] _scv_shft_7_show;
endmodule
