module specmodule(
    rounding_mode_in,
    a0_in,
    b0_in,
    a1_in,
    b1_in,
    a2_in,
    b2_in,
    a3_in,
    b3_in,
    _clk_in,
    result_out,
    exceptions_out);

input [7:0] rounding_mode_in;
input [47:0] a0_in;
input [47:0] b0_in;
input [47:0] a1_in;
input [47:0] b1_in;
input [47:0] a2_in;
input [47:0] b2_in;
input [47:0] a3_in;
input [47:0] b3_in;
input [0:0] _clk_in;
output [63:0] result_out;
output [7:0] exceptions_out;
reg [63:0] result_out;
reg [7:0] exceptions_out;
reg [7:0] softfloat_detectTininess_ps;
reg [7:0] softfloat_exceptionFlags_ps;
reg [7:0] extF80_roundingPrecision_ps;
reg [7:0] softfloat_roundingMode_ps;
reg [2047:0] softfloat_countLeadingZeros8_ps;
reg [31:0] stderr_ps;
reg [7:0] rounding_mode_ps;
reg [7:0] exceptions_ps;
reg [63:0] a0_ps;
reg [63:0] b0_ps;
reg [63:0] a1_ps;
reg [63:0] b1_ps;
reg [63:0] a2_ps;
reg [63:0] b2_ps;
reg [63:0] a3_ps;
reg [63:0] b3_ps;
reg [63:0] result_ps;
reg [7:0] _atmp_0_ps;
reg [7:0] _atmp_1_ps;
reg [7:0] _atmp_2_ps;
reg [7:0] _atmp_3_ps;
reg [7:0] _atmp_4_ps;
reg [7:0] _atmp_5_ps;
reg [7:0] _atmp_6_ps;
reg [7:0] _atmp_7_ps;
reg [7:0] _atmp_8_ps;
reg [7:0] _atmp_9_ps;
reg [7:0] _atmp_10_ps;
reg [7:0] _atmp_11_ps;
reg [7:0] _atmp_12_ps;
reg [0:0] _scv_shft_0_show;
reg [0:0] _scv_shft_1_show;
reg [0:0] _scv_shft_2_show;
reg [0:0] _scv_shft_3_show;
reg [0:0] _scv_shft_4_show;
reg [0:0] _scv_shft_5_show;
reg [0:0] _scv_shft_6_show;
reg [0:0] _scv_shft_7_show;
reg [0:0] _scv_shft_8_show;
reg [0:0] _scv_shft_9_show;
reg [0:0] _scv_shft_10_show;
reg [0:0] _scv_shft_11_show;
reg [0:0] _scv_shft_12_show;
reg [0:0] _scv_shft_13_show;
reg [0:0] _scv_shft_14_show;
reg [0:0] _scv_shft_15_show;
reg [0:0] _scv_shft_16_show;
reg [0:0] _scv_shft_17_show;
reg [0:0] _scv_shft_18_show;
reg [0:0] _scv_shft_19_show;
endmodule
