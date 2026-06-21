// Copyright 2019 ETH Zurich and University of Bologna.
//
// Copyright and related rights are licensed under the Solderpad Hardware
// License, Version 0.51 (the "License"); you may not use this file except in
// compliance with the License. You may obtain a copy of the License at
// http://solderpad.org/licenses/SHL-0.51. Unless required by applicable law
// or agreed to in writing, software, hardware and materials distributed under
// this License is distributed on an "AS IS" BASIS, WITHOUT WARRANTIES OR
// CONDITIONS OF ANY KIND, either express or implied. See the License for the
// specific language governing permissions and limitations under the License.
//
// SPDX-License-Identifier: SHL-0.51

// Evolved from fpnew_fma.sv (single-lane FP16 FMA) into a 4-lane FP48 dot
// product accumulating to FP64. Bit-exact with dotp4_spec_fp48.cpp.
//
//   result = round_to_fp64( a0*b0 + a1*b1 + a2*b2 + a3*b3 )
//
// FP48 operands: {1, 8, 39} (bias 127); FP64 result: {1, 11, 52} (bias 1023).

`include "common_cells/registers.svh"

module fpnew_dotp4_fp48_to_fp64 #(
  parameter int unsigned NumPipeRegs = 0,
  parameter type         TagType     = logic,
  parameter type         AuxType     = logic,
  // Do not change
  localparam int unsigned ExtRegEnaWidth = NumPipeRegs == 0 ? 1 : NumPipeRegs
) (
  input  logic                       clk_i,
  input  logic                       rst_ni,
  // Input operands (4 FP48 pairs)
  input  logic [47:0]                a0_i,
  input  logic [47:0]                b0_i,
  input  logic [47:0]                a1_i,
  input  logic [47:0]                b1_i,
  input  logic [47:0]                a2_i,
  input  logic [47:0]                b2_i,
  input  logic [47:0]                a3_i,
  input  logic [47:0]                b3_i,
  input  fpnew_pkg::roundmode_e      rnd_mode_i,
  input  TagType                     tag_i,
  input  logic                       mask_i,
  input  AuxType                     aux_i,
  // Input Handshake
  input  logic                       in_valid_i,
  output logic                       in_ready_o,
  input  logic                       flush_i,
  // Output signals
  output logic [63:0]                result_o,
  output fpnew_pkg::status_t         status_o,
  output logic                       extension_bit_o,
  output TagType                     tag_o,
  output logic                       mask_o,
  output AuxType                     aux_o,
  // Output handshake
  output logic                       out_valid_o,
  input  logic                       out_ready_i,
  // Indication of valid data in flight
  output logic                       busy_o,
  // External register enable override
  input  logic [ExtRegEnaWidth-1:0]  reg_ena_i,
  // Early valid for external structural hazard generation
  output logic                       early_out_valid_o
);

  // ----------
  // Constants
  // ----------
  localparam int unsigned EXP_BITS  = 8;
  localparam int unsigned MAN_BITS  = 39;
  localparam int unsigned FP48_BIAS = 127;
  // Mantissa width including implicit bit
  localparam int unsigned MAN_W   = MAN_BITS + 1;        // 40
  localparam int unsigned PROD_W  = 2 * MAN_W;           // 80
  localparam int unsigned ALIGN_W = PROD_W + 8 + 4;      // 92
  localparam int unsigned SUM_W   = ALIGN_W + 2;         // 94 (4-way same-sign headroom)
  // FP64 output format
  localparam int unsigned RES_EXP  = 11;
  localparam int unsigned RES_MAN  = 52;
  localparam int unsigned RES_BIAS = 1023;
  // Internal exponent container (holds exp_prod in [-127, +383] and max_exp)
  localparam int unsigned EXP_W   = 12;
  // Leading-zero count width: must represent 0..SUM_W-1
  localparam int unsigned LZC_W   = $clog2(SUM_W);       // 7
  // Pipelines: distribute requested registers across the three stages
  localparam int unsigned NUM_INP_REGS = (NumPipeRegs + 2) / 3;
  localparam int unsigned NUM_MID_REGS = (NumPipeRegs + 1) / 3;
  localparam int unsigned NUM_OUT_REGS = NumPipeRegs / 3;

  // ----------------
  // Type definition
  // ----------------
  typedef struct packed {
    logic                sign;
    logic [EXP_BITS-1:0] exp;
    logic [MAN_W-1:0]    man;
    logic                is_zero;
    logic                is_sub;
    logic                is_inf;
    logic                is_nan;
  } fp48_unpacked_t;

  // Unpack one FP48 operand (mirrors fp48_unpack in the C model)
  function automatic fp48_unpacked_t fp48_unpack(input logic [47:0] op);
    fp48_unpacked_t  r;
    logic [MAN_BITS-1:0] man39;
    r.sign  = op[47];
    r.exp   = op[46:39];
    man39   = op[38:0];
    r.is_zero = (r.exp == 8'h00) && (man39 == '0);
    r.is_sub  = (r.exp == 8'h00) && (man39 != '0);
    r.is_inf  = (r.exp == 8'hFF) && (man39 == '0);
    r.is_nan  = (r.exp == 8'hFF) && (man39 != '0);
    if (r.is_zero || r.is_nan || r.is_inf)
      r.man = '0;
    else if (r.is_sub)
      r.man = {1'b0, man39};
    else
      r.man = {1'b1, man39};
    return r;
  endfunction

  // ---------------
  // Input pipeline
  // ---------------
  // Operand layout: [0..3] = a0..a3, [4..7] = b0..b3
  logic                  [0:NUM_INP_REGS][7:0][47:0] inp_pipe_operands_q;
  fpnew_pkg::roundmode_e [0:NUM_INP_REGS]            inp_pipe_rnd_mode_q;
  TagType                [0:NUM_INP_REGS]            inp_pipe_tag_q;
  logic                  [0:NUM_INP_REGS]            inp_pipe_mask_q;
  AuxType                [0:NUM_INP_REGS]            inp_pipe_aux_q;
  logic                  [0:NUM_INP_REGS]            inp_pipe_valid_q;
  // Ready signal is combinatorial for all stages
  logic [0:NUM_INP_REGS] inp_pipe_ready;

  // Input stage: First element of pipeline is taken from inputs
  assign inp_pipe_operands_q[0][0] = a0_i;
  assign inp_pipe_operands_q[0][1] = a1_i;
  assign inp_pipe_operands_q[0][2] = a2_i;
  assign inp_pipe_operands_q[0][3] = a3_i;
  assign inp_pipe_operands_q[0][4] = b0_i;
  assign inp_pipe_operands_q[0][5] = b1_i;
  assign inp_pipe_operands_q[0][6] = b2_i;
  assign inp_pipe_operands_q[0][7] = b3_i;
  assign inp_pipe_rnd_mode_q[0] = rnd_mode_i;
  assign inp_pipe_tag_q[0]      = tag_i;
  assign inp_pipe_mask_q[0]     = mask_i;
  assign inp_pipe_aux_q[0]      = aux_i;
  assign inp_pipe_valid_q[0]    = in_valid_i;
  // Input stage: Propagate pipeline ready signal to upstream circuitry
  assign in_ready_o = inp_pipe_ready[0];
  // Generate the register stages
  for (genvar i = 0; i < NUM_INP_REGS; i++) begin : gen_input_pipeline
    logic reg_ena;
    assign inp_pipe_ready[i] = inp_pipe_ready[i+1] | ~inp_pipe_valid_q[i+1];
    `FFLARNC(inp_pipe_valid_q[i+1], inp_pipe_valid_q[i], inp_pipe_ready[i], flush_i, 1'b0, clk_i, rst_ni)
    assign reg_ena = (inp_pipe_ready[i] & inp_pipe_valid_q[i]) | reg_ena_i[i];
    `FFL(inp_pipe_operands_q[i+1], inp_pipe_operands_q[i], reg_ena, '0)
    `FFL(inp_pipe_rnd_mode_q[i+1], inp_pipe_rnd_mode_q[i], reg_ena, fpnew_pkg::RNE)
    `FFL(inp_pipe_tag_q[i+1],      inp_pipe_tag_q[i],      reg_ena, TagType'('0))
    `FFL(inp_pipe_mask_q[i+1],     inp_pipe_mask_q[i],     reg_ena, '0)
    `FFL(inp_pipe_aux_q[i+1],      inp_pipe_aux_q[i],      reg_ena, AuxType'('0))
  end

  // =========================================================================
  // Stage 0: Unpack & classify (8 operands)
  // =========================================================================
  fp48_unpacked_t ua [0:3];
  fp48_unpacked_t ub [0:3];

  for (genvar g = 0; g < 4; g++) begin : gen_unpack
    assign ua[g] = fp48_unpack(inp_pipe_operands_q[NUM_INP_REGS][g]);
    assign ub[g] = fp48_unpack(inp_pipe_operands_q[NUM_INP_REGS][4+g]);
  end

  // Cross-lane special classification
  logic any_nan, any_inf;
  logic result_nan, result_inf, result_inf_sign, result_is_special;

  assign any_nan =
        (ua[0].is_nan | ub[0].is_nan | (ua[0].is_inf & ub[0].is_zero) | (ua[0].is_zero & ub[0].is_inf))
      | (ua[1].is_nan | ub[1].is_nan | (ua[1].is_inf & ub[1].is_zero) | (ua[1].is_zero & ub[1].is_inf))
      | (ua[2].is_nan | ub[2].is_nan | (ua[2].is_inf & ub[2].is_zero) | (ua[2].is_zero & ub[2].is_inf))
      | (ua[3].is_nan | ub[3].is_nan | (ua[3].is_inf & ub[3].is_zero) | (ua[3].is_zero & ub[3].is_inf));

  assign any_inf =
        ((ua[0].is_inf & ~ub[0].is_zero) | (ub[0].is_inf & ~ua[0].is_zero))
      | ((ua[1].is_inf & ~ub[1].is_zero) | (ub[1].is_inf & ~ua[1].is_zero))
      | ((ua[2].is_inf & ~ub[2].is_zero) | (ub[2].is_inf & ~ua[2].is_zero))
      | ((ua[3].is_inf & ~ub[3].is_zero) | (ub[3].is_inf & ~ua[3].is_zero));

  assign result_nan        = any_nan;
  assign result_inf        = any_inf & ~any_nan;
  assign result_inf_sign   = ua[0].sign ^ ub[0].sign;     // lane-0 simplified (per C model)
  assign result_is_special = result_nan | result_inf;

  // =========================================================================
  // Stage 1: 4x exact 40x40 -> 80-bit mantissa multiply, per-lane exp/sign
  // =========================================================================
  logic [PROD_W-1:0]        prod      [0:3];   // 80-bit products
  logic signed [EXP_W-1:0]  exp_prod  [0:3];
  logic                     prod_sign [0:3];
  logic                     lane_zero [0:3];

  for (genvar g = 0; g < 4; g++) begin : gen_mul
    assign prod[g]      = ua[g].man * ub[g].man;
    assign exp_prod[g]  = $signed({4'b0, ua[g].exp}) + $signed({4'b0, ub[g].exp}) - 12'sd127;
    assign prod_sign[g] = ua[g].sign ^ ub[g].sign;
    assign lane_zero[g] = ua[g].is_zero | ub[g].is_zero;
  end

  // =========================================================================
  // Stage 2: max exponent + 4-way alignment (per-lane width ALIGN_W=92)
  // =========================================================================
  logic signed [EXP_W-1:0] exp_01, exp_23, max_exp;
  logic [EXP_W-1:0]        shift_amt [0:3];
  logic [ALIGN_W-1:0]      padded    [0:3];
  logic [ALIGN_W-1:0]      aligned   [0:3];

  always_comb begin : max_exp_tree
    exp_01  = (exp_prod[0] > exp_prod[1]) ? exp_prod[0] : exp_prod[1];
    exp_23  = (exp_prod[2] > exp_prod[3]) ? exp_prod[2] : exp_prod[3];
    max_exp = (exp_01 > exp_23) ? exp_01 : exp_23;
  end

  for (genvar g = 0; g < 4; g++) begin : gen_align
    // shift_amt = max_exp - exp_prod[i] is always >= 0 (max_exp dominates)
    assign shift_amt[g] = unsigned'(max_exp - exp_prod[g]);
    // Pad product to ALIGN_W: prod << (ALIGN_W-PROD_W) = << 12
    assign padded[g]    = {{(ALIGN_W-PROD_W){1'b0}}, prod[g]} << (ALIGN_W - PROD_W);
    assign aligned[g]   = (lane_zero[g] || (shift_amt[g] >= ALIGN_W))
                          ? '0
                          : (padded[g] >> shift_amt[g]);
  end

  // =========================================================================
  // Stage 3: 4-way signed (two's complement) reduction.
  // Internal width SUM_W+1 = 95 bits: a 4-way same-sign sum of terms each
  // up to ~2^92 reaches ~2^94, so a plain SUM_W=94-bit signed adder would
  // overflow on the very 4-same-sign case the plan flags. We carry one extra
  // bit so the magnitude (abs_sum) below is the exact SUM_W=94-bit value.
  // =========================================================================
  logic signed [SUM_W:0] term [0:3];   // 95-bit two's complement per lane
  logic signed [SUM_W:0] sum_signed;

  for (genvar g = 0; g < 4; g++) begin : gen_term
    assign term[g] = lane_zero[g]
                     ? '0
                     : (prod_sign[g]
                        ? -$signed({{(SUM_W+1-ALIGN_W){1'b0}}, aligned[g]})
                        :  $signed({{(SUM_W+1-ALIGN_W){1'b0}}, aligned[g]}));
  end

  assign sum_signed = (term[0] + term[1]) + (term[2] + term[3]);

  // =========================================================================
  // Stage 4: sign resolve + magnitude (two's complement MSB; exact-zero => 0)
  // =========================================================================
  logic            final_sign;
  logic [SUM_W-1:0] abs_sum;

  assign final_sign = sum_signed[SUM_W];
  assign abs_sum    = final_sign ? unsigned'(-sum_signed) : unsigned'(sum_signed);

  // ---------------
  // Internal pipeline
  // ---------------
  // Pipeline output signals as non-arrays
  logic [SUM_W-1:0]        abs_sum_q;
  logic                    final_sign_q;
  logic signed [EXP_W-1:0] max_exp_q;
  logic                    result_is_special_q;
  logic                    result_nan_q;
  logic                    result_inf_q;
  logic                    result_inf_sign_q;
  fpnew_pkg::roundmode_e   rnd_mode_q;

  // Internal pipeline signals, index i holds signal after i register stages
  logic                  [0:NUM_MID_REGS][SUM_W-1:0] mid_pipe_abs_sum_q;
  logic                  [0:NUM_MID_REGS]            mid_pipe_final_sign_q;
  logic signed           [0:NUM_MID_REGS][EXP_W-1:0] mid_pipe_max_exp_q;
  logic                  [0:NUM_MID_REGS]            mid_pipe_res_is_spec_q;
  logic                  [0:NUM_MID_REGS]            mid_pipe_res_nan_q;
  logic                  [0:NUM_MID_REGS]            mid_pipe_res_inf_q;
  logic                  [0:NUM_MID_REGS]            mid_pipe_res_inf_sign_q;
  fpnew_pkg::roundmode_e [0:NUM_MID_REGS]            mid_pipe_rnd_mode_q;
  TagType                [0:NUM_MID_REGS]            mid_pipe_tag_q;
  logic                  [0:NUM_MID_REGS]            mid_pipe_mask_q;
  AuxType                [0:NUM_MID_REGS]            mid_pipe_aux_q;
  logic                  [0:NUM_MID_REGS]            mid_pipe_valid_q;
  // Ready signal is combinatorial for all stages
  logic [0:NUM_MID_REGS] mid_pipe_ready;

  // Input stage: First element of pipeline is taken from upstream logic
  assign mid_pipe_abs_sum_q[0]      = abs_sum;
  assign mid_pipe_final_sign_q[0]   = final_sign;
  assign mid_pipe_max_exp_q[0]      = max_exp;
  assign mid_pipe_res_is_spec_q[0]  = result_is_special;
  assign mid_pipe_res_nan_q[0]      = result_nan;
  assign mid_pipe_res_inf_q[0]      = result_inf;
  assign mid_pipe_res_inf_sign_q[0] = result_inf_sign;
  assign mid_pipe_rnd_mode_q[0]     = inp_pipe_rnd_mode_q[NUM_INP_REGS];
  assign mid_pipe_tag_q[0]          = inp_pipe_tag_q[NUM_INP_REGS];
  assign mid_pipe_mask_q[0]         = inp_pipe_mask_q[NUM_INP_REGS];
  assign mid_pipe_aux_q[0]          = inp_pipe_aux_q[NUM_INP_REGS];
  assign mid_pipe_valid_q[0]        = inp_pipe_valid_q[NUM_INP_REGS];
  // Input stage: Propagate pipeline ready signal to input pipe
  assign inp_pipe_ready[NUM_INP_REGS] = mid_pipe_ready[0];

  // Generate the register stages
  for (genvar i = 0; i < NUM_MID_REGS; i++) begin : gen_inside_pipeline
    logic reg_ena;
    assign mid_pipe_ready[i] = mid_pipe_ready[i+1] | ~mid_pipe_valid_q[i+1];
    `FFLARNC(mid_pipe_valid_q[i+1], mid_pipe_valid_q[i], mid_pipe_ready[i], flush_i, 1'b0, clk_i, rst_ni)
    assign reg_ena = (mid_pipe_ready[i] & mid_pipe_valid_q[i]) | reg_ena_i[NUM_INP_REGS + i];
    `FFL(mid_pipe_abs_sum_q[i+1],      mid_pipe_abs_sum_q[i],      reg_ena, '0)
    `FFL(mid_pipe_final_sign_q[i+1],   mid_pipe_final_sign_q[i],   reg_ena, '0)
    `FFL(mid_pipe_max_exp_q[i+1],      mid_pipe_max_exp_q[i],      reg_ena, '0)
    `FFL(mid_pipe_res_is_spec_q[i+1],  mid_pipe_res_is_spec_q[i],  reg_ena, '0)
    `FFL(mid_pipe_res_nan_q[i+1],      mid_pipe_res_nan_q[i],      reg_ena, '0)
    `FFL(mid_pipe_res_inf_q[i+1],      mid_pipe_res_inf_q[i],      reg_ena, '0)
    `FFL(mid_pipe_res_inf_sign_q[i+1], mid_pipe_res_inf_sign_q[i], reg_ena, '0)
    `FFL(mid_pipe_rnd_mode_q[i+1],     mid_pipe_rnd_mode_q[i],     reg_ena, fpnew_pkg::RNE)
    `FFL(mid_pipe_tag_q[i+1],          mid_pipe_tag_q[i],          reg_ena, TagType'('0))
    `FFL(mid_pipe_mask_q[i+1],         mid_pipe_mask_q[i],         reg_ena, '0)
    `FFL(mid_pipe_aux_q[i+1],          mid_pipe_aux_q[i],          reg_ena, AuxType'('0))
  end
  // Output stage: assign selected pipe outputs to signals for later use
  assign abs_sum_q           = mid_pipe_abs_sum_q[NUM_MID_REGS];
  assign final_sign_q        = mid_pipe_final_sign_q[NUM_MID_REGS];
  assign max_exp_q           = mid_pipe_max_exp_q[NUM_MID_REGS];
  assign result_is_special_q = mid_pipe_res_is_spec_q[NUM_MID_REGS];
  assign result_nan_q        = mid_pipe_res_nan_q[NUM_MID_REGS];
  assign result_inf_q        = mid_pipe_res_inf_q[NUM_MID_REGS];
  assign result_inf_sign_q   = mid_pipe_res_inf_sign_q[NUM_MID_REGS];
  assign rnd_mode_q          = mid_pipe_rnd_mode_q[NUM_MID_REGS];

  // =========================================================================
  // Stage 5: normalize + round to FP64
  // =========================================================================
  logic [LZC_W-1:0]    lzc_cnt;
  logic                lzc_empty;
  logic [SUM_W-1:0]    norm_man;
  logic signed [13:0]  norm_exp;

  logic [RES_MAN-1:0]  man52_before;
  logic                lsb, round_bit, sticky_bit, round_up;
  logic [RES_MAN-1:0]  man52;
  logic                of_flag, uf_flag, nx_flag;
  logic [63:0]         regular_bits;
  logic [63:0]         special_bits;

  // Leading zero counter over the SUM_W=94-bit magnitude
  lzc #(
    .WIDTH ( SUM_W ),
    .MODE  ( 1     ) // count leading zeroes
  ) i_lzc (
    .in_i    ( abs_sum_q ),
    .cnt_o   ( lzc_cnt   ),
    .empty_o ( lzc_empty )
  );

  // Normalize: shift leading 1 to bit[SUM_W-1]
  assign norm_man = abs_sum_q << lzc_cnt;
  // norm_exp = max_exp + 899 - lzc  (899 = 897 + 2 for the SUM_W = ALIGN_W+2 widening)
  assign norm_exp = $signed(max_exp_q) + 14'sd899 - $signed({7'b0, lzc_cnt});

  // 53-bit window [SUM_W-2 : SUM_W-54] = [92:40]: drop leading 1 at bit[93]
  assign man52_before = norm_man[SUM_W-2 -: RES_MAN];   // bits [92:41]
  assign lsb          = man52_before[0];                 // bit[41]
  assign round_bit    = norm_man[SUM_W-54];              // bit[40]
  assign sticky_bit   = |norm_man[SUM_W-55:0];           // bits [39:0]

  always_comb begin : round_decision
    round_up = 1'b0;
    case (rnd_mode_q)
      fpnew_pkg::RNE: round_up = round_bit & (sticky_bit | lsb);
      fpnew_pkg::RTZ: round_up = 1'b0;
      fpnew_pkg::RDN: round_up = (round_bit | sticky_bit) &  final_sign_q;
      fpnew_pkg::RUP: round_up = (round_bit | sticky_bit) & ~final_sign_q;
      fpnew_pkg::RMM: round_up = round_bit;
      default:        round_up = 1'b0;
    endcase
  end

  assign man52 = man52_before + (round_up ? {{(RES_MAN-1){1'b0}}, 1'b1} : '0);

  // Assemble regular (non-special) result + flags
  always_comb begin : regular_assemble
    of_flag      = 1'b0;
    uf_flag      = 1'b0;
    nx_flag      = 1'b0;
    regular_bits = 64'b0;
    if (lzc_empty) begin
      // Exact zero: sign forced 0 (two's complement zero), no inexact
      regular_bits = 64'b0;
    end else begin
      nx_flag = round_bit | sticky_bit;
      if (norm_exp >= 14'sd2047) begin
        regular_bits = {final_sign_q, 11'h7FF, 52'b0};
        of_flag      = 1'b1;
        nx_flag      = 1'b1;
      end else if (norm_exp <= 14'sd0) begin
        regular_bits = {final_sign_q, 63'b0};
        uf_flag      = 1'b1;
        nx_flag      = 1'b1;
      end else begin
        regular_bits = {final_sign_q, norm_exp[RES_EXP-1:0], man52};
      end
    end
  end

  // Assemble special result
  always_comb begin : special_assemble
    if (result_nan_q)
      special_bits = 64'h7FF8000000000000;        // canonical qNaN
    else if (result_inf_q)
      special_bits = {result_inf_sign_q, 11'h7FF, 52'b0};
    else
      special_bits = 64'b0;
  end

  // Final results for output pipeline
  logic [63:0]        result_d;
  fpnew_pkg::status_t status_d;

  assign result_d    = result_is_special_q ? special_bits : regular_bits;
  assign status_d.NV = result_nan_q;
  assign status_d.DZ = 1'b0;
  assign status_d.OF = result_is_special_q ? 1'b0 : of_flag;
  assign status_d.UF = result_is_special_q ? 1'b0 : uf_flag;
  assign status_d.NX = result_is_special_q ? 1'b0 : nx_flag;

  // ----------------
  // Output Pipeline
  // ----------------
  logic               [0:NUM_OUT_REGS][63:0] out_pipe_result_q;
  fpnew_pkg::status_t [0:NUM_OUT_REGS]        out_pipe_status_q;
  TagType             [0:NUM_OUT_REGS]        out_pipe_tag_q;
  logic               [0:NUM_OUT_REGS]        out_pipe_mask_q;
  AuxType             [0:NUM_OUT_REGS]        out_pipe_aux_q;
  logic               [0:NUM_OUT_REGS]        out_pipe_valid_q;
  // Ready signal is combinatorial for all stages
  logic [0:NUM_OUT_REGS] out_pipe_ready;

  // Input stage: First element of pipeline is taken from inputs
  assign out_pipe_result_q[0] = result_d;
  assign out_pipe_status_q[0] = status_d;
  assign out_pipe_tag_q[0]    = mid_pipe_tag_q[NUM_MID_REGS];
  assign out_pipe_mask_q[0]   = mid_pipe_mask_q[NUM_MID_REGS];
  assign out_pipe_aux_q[0]    = mid_pipe_aux_q[NUM_MID_REGS];
  assign out_pipe_valid_q[0]  = mid_pipe_valid_q[NUM_MID_REGS];
  // Input stage: Propagate pipeline ready signal to inside pipe
  assign mid_pipe_ready[NUM_MID_REGS] = out_pipe_ready[0];
  // Generate the register stages
  for (genvar i = 0; i < NUM_OUT_REGS; i++) begin : gen_output_pipeline
    logic reg_ena;
    assign out_pipe_ready[i] = out_pipe_ready[i+1] | ~out_pipe_valid_q[i+1];
    `FFLARNC(out_pipe_valid_q[i+1], out_pipe_valid_q[i], out_pipe_ready[i], flush_i, 1'b0, clk_i, rst_ni)
    assign reg_ena = (out_pipe_ready[i] & out_pipe_valid_q[i]) | reg_ena_i[NUM_INP_REGS + NUM_MID_REGS + i];
    `FFL(out_pipe_result_q[i+1], out_pipe_result_q[i], reg_ena, '0)
    `FFL(out_pipe_status_q[i+1], out_pipe_status_q[i], reg_ena, '0)
    `FFL(out_pipe_tag_q[i+1],    out_pipe_tag_q[i],    reg_ena, TagType'('0))
    `FFL(out_pipe_mask_q[i+1],   out_pipe_mask_q[i],   reg_ena, '0)
    `FFL(out_pipe_aux_q[i+1],    out_pipe_aux_q[i],    reg_ena, AuxType'('0))
  end
  // Output stage: Ready travels backwards from output side
  assign out_pipe_ready[NUM_OUT_REGS] = out_ready_i;
  // Output stage: assign module outputs
  assign result_o        = out_pipe_result_q[NUM_OUT_REGS];
  assign status_o        = out_pipe_status_q[NUM_OUT_REGS];
  assign extension_bit_o = 1'b1; // always NaN-Box result
  assign tag_o           = out_pipe_tag_q[NUM_OUT_REGS];
  assign mask_o          = out_pipe_mask_q[NUM_OUT_REGS];
  assign aux_o           = out_pipe_aux_q[NUM_OUT_REGS];
  assign out_valid_o     = out_pipe_valid_q[NUM_OUT_REGS];
  assign busy_o          = (| {inp_pipe_valid_q, mid_pipe_valid_q, out_pipe_valid_q});

  // Early valid_o signal
  if (NUM_OUT_REGS > 0) begin : gen_early_out
    assign early_out_valid_o = |{out_pipe_valid_q[NUM_OUT_REGS] & ~out_pipe_ready[NUM_OUT_REGS],
                                 out_pipe_valid_q[NUM_OUT_REGS-1]};
  end else if (NUM_MID_REGS > 0) begin : gen_early_mid
    assign early_out_valid_o = |{mid_pipe_valid_q[NUM_MID_REGS] & ~mid_pipe_ready[NUM_MID_REGS],
                                 mid_pipe_valid_q[NUM_MID_REGS-1]};
  end else if (NUM_INP_REGS > 0) begin : gen_early_inp
    assign early_out_valid_o = |{inp_pipe_valid_q[NUM_INP_REGS] & ~inp_pipe_ready[NUM_INP_REGS],
                                 inp_pipe_valid_q[NUM_INP_REGS-1]};
  end else begin : gen_early_none
    assign early_out_valid_o = 1'b0;
  end

endmodule
