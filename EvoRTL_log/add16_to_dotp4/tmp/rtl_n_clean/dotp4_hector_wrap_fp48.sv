//============================================================================
// dotp4_hector_wrap_fp48.sv — Hector DPV Implementation Wrapper
// 4-lane FP48 dot product -> FP64 scalar
//
// Wraps fpnew_dotp4_fp48_to_fp64 into the Hector DPV interface convention.
// Style follows fma_hector_wrap_fp16.sv exactly.
//
// FP48 format: {1, 8, 39}  sign=1, exp=8 (bias=127), man=39
//
// Hector interface convention:
//   Inputs:  go, [operands], rounding_mode, clock, resetN
//   Outputs: result, exceptions, valid
//============================================================================

`include "common_cells/registers.svh"

module dotp4_hector_wrap_fp48
  import fpnew_pkg::*;
#(
  parameter int unsigned NUM_PIPE_REGS = 0
) (
  // ---- Hector-standard outputs ----
  output logic [63:0] result,          // FP64 dot product result
  output logic [4:0]  exceptions,      // {NV, DZ, OF, UF, NX}
  output logic        valid,

  // ---- Hector-standard inputs ----
  input  logic        go,              // Start computation (single-cycle pulse)

  // 4 pairs of FP48 operands
  input  logic [47:0] a0,
  input  logic [47:0] b0,
  input  logic [47:0] a1,
  input  logic [47:0] b1,
  input  logic [47:0] a2,
  input  logic [47:0] b2,
  input  logic [47:0] a3,
  input  logic [47:0] b3,

  input  logic [2:0]  rounding_mode,  // RISC-V: 0=RNE,1=RTZ,2=RDN,3=RUP,4=RMM

  // ---- Clock and reset ----
  input  logic        clock,
  input  logic        resetN           // Active-low reset (Hector convention)
);

  //==========================================================================
  // Internal signals
  //==========================================================================

  logic                   dotp_in_valid;
  logic                   dotp_in_ready;
  logic                   dotp_out_valid;
  logic [63:0]            dotp_result;
  fpnew_pkg::status_t     dotp_status;
  fpnew_pkg::roundmode_e  dotp_rm;

  //==========================================================================
  // Input mapping
  //==========================================================================

  assign dotp_rm       = fpnew_pkg::roundmode_e'(rounding_mode);
  assign dotp_in_valid = go;

  //==========================================================================
  // fpnew_dotp4_fp48_to_fp64 instance (DUT)
  //==========================================================================

  fpnew_dotp4_fp48_to_fp64 #(
    .NumPipeRegs (NUM_PIPE_REGS),
    .TagType     (logic),
    .AuxType     (logic)
  ) i_dotp4 (
    .clk_i             (clock),
    .rst_ni            (resetN),
    .a0_i              (a0),
    .b0_i              (b0),
    .a1_i              (a1),
    .b1_i              (b1),
    .a2_i              (a2),
    .b2_i              (b2),
    .a3_i              (a3),
    .b3_i              (b3),
    .rnd_mode_i        (dotp_rm),
    .tag_i             (1'b0),
    .mask_i            (1'b1),
    .aux_i             (1'b0),
    .in_valid_i        (dotp_in_valid),
    .in_ready_o        (dotp_in_ready),
    .flush_i           (1'b0),
    .result_o          (dotp_result),
    .status_o          (dotp_status),
    .extension_bit_o   (),
    .tag_o             (),
    .aux_o             (),
    .mask_o            (),
    .out_valid_o       (dotp_out_valid),
    .out_ready_i       (1'b1),
    .busy_o            (),
    .reg_ena_i         ('0),
    .early_out_valid_o ()
  );

  //==========================================================================
  // Output mapping
  //==========================================================================

  assign valid  = dotp_out_valid;
  assign result = dotp_result;

  assign exceptions = {
    dotp_status.NV,   // bit 4: Invalid Operation
    dotp_status.DZ,   // bit 3: Divide by Zero (always 0 for dotp)
    dotp_status.OF,   // bit 2: Overflow
    dotp_status.UF,   // bit 1: Underflow
    dotp_status.NX    // bit 0: Inexact
  };

endmodule
