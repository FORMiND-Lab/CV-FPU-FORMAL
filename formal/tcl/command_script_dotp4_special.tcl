set _hector_comp_use_new_flow true
set _hector_softfloat_version custom
set _label "FP48 DOTP4 -> FP64 (special values, add64-style, no Inf/NaN sub-split)"
set_hector_multiple_solve_scripts true
set_hector_multiple_solve_scripts_list {orch_multipliers orch_custom_fma}

proc compile_spec {} {
    create_design -name spec -top hector_wrapper
    cppan -DSOFTFLOAT_FAST_INT64 -I../../../third_party/softfloat/include \
          -I../../../third_party/softfloat/source/RISCV \
          ../../spec/dotp4_spec_fp48.cpp \
          ../../../third_party/softfloat/source/f64_add.c \
          ../../../third_party/softfloat/source/f64_mulAdd.c \
          ../../../third_party/softfloat/source/s_mulAddF64.c \
          ../../../third_party/softfloat/source/s_addMagsF64.c \
          ../../../third_party/softfloat/source/s_subMagsF64.c \
          ../../../third_party/softfloat/source/s_roundPackToF64.c \
          ../../../third_party/softfloat/source/s_normRoundPackToF64.c \
          ../../../third_party/softfloat/source/s_normSubnormalF64Sig.c \
          ../../../third_party/softfloat/source/s_shortShiftRightJam64.c \
          ../../../third_party/softfloat/source/s_shiftRightJam32.c \
          ../../../third_party/softfloat/source/s_shiftRightJam64.c \
          ../../../third_party/softfloat/source/s_countLeadingZeros64.c \
          ../../../third_party/softfloat/source/s_countLeadingZeros32.c \
          ../../../third_party/softfloat/source/s_countLeadingZeros16.c \
          ../../../third_party/softfloat/source/s_countLeadingZeros8.c \
          ../../../third_party/softfloat/source/s_mul64To128.c \
          ../../../third_party/softfloat/source/s_add128.c \
          ../../../third_party/softfloat/source/s_sub128.c \
          ../../../third_party/softfloat/source/s_shortShiftRightJam128.c \
          ../../../third_party/softfloat/source/s_shiftRightJam128.c \
          ../../../third_party/softfloat/source/s_shortShiftLeft128.c \
          ../../../third_party/softfloat/source/RISCV/s_propagateNaNF64UI.c \
          ../../../third_party/softfloat/source/RISCV/softfloat_raiseFlags.c \
          ../../../third_party/softfloat/source/softfloat_state.c
    compile_design spec
}

proc compile_impl {} {
    create_design -name impl -top dotp4_hector_wrap_fp48 -clock clock -reset resetN -negReset
    vcs -sverilog \
        +incdir+../../../third_party/cvfpu/common_cells/include \
        ../../../third_party/cvfpu/fpnew_pkg.sv \
        ../../../third_party/cvfpu/fpnew_classifier.sv \
        ../../../third_party/cvfpu/fpnew_rounding.sv \
        ../../../third_party/cvfpu/common_cells/src/cf_math_pkg.sv \
        ../../../third_party/cvfpu/common_cells/src/lzc_hector.sv \
        ../../../third_party/cvfpu/common_cells/src/rr_arb_tree.sv \
        ../../rtl/fpnew_dotp4_fp48_to_fp64.sv \
        ../../rtl/dotp4_hector_wrap_fp48.sv
    compile_design impl
}

proc ual_main {} {
    assume impl.go(1) == 1
    assume spec.rounding_mode(1) < 5
    assume spec.rounding_mode(1) == impl.rounding_mode(1)
    assume spec.a0(1) == impl.a0(1)
    assume spec.b0(1) == impl.b0(1)
    assume spec.a1(1) == impl.a1(1)
    assume spec.b1(1) == impl.b1(1)
    assume spec.a2(1) == impl.a2(1)
    assume spec.b2(1) == impl.b2(1)
    assume spec.a3(1) == impl.a3(1)
    assume spec.b3(1) == impl.b3(1)
 
    # GLOBAL constraint: lock into the special-value equivalence class.
    # "||" is not supported by hector's assume expression parser (tested,
    # confirmed syntax error). Rewritten via De Morgan's law using only
    # "&&" and "!=", both confirmed-safe operators already used elsewhere
    # in this script: NOT(all operands are non-special) == (at least one
    # operand is special).
    assume !((spec.a0(1)[46:39] != 8'hff) && (spec.b0(1)[46:39] != 8'hff) && (spec.a1(1)[46:39] != 8'hff) && (spec.b1(1)[46:39] != 8'hff) && (spec.a2(1)[46:39] != 8'hff) && (spec.b2(1)[46:39] != 8'hff) && (spec.a3(1)[46:39] != 8'hff) && (spec.b3(1)[46:39] != 8'hff))
 
    set_hector_check_array_bounds false
    set_hector_check_excess_shift false
    set_hector_multiple_solve_scripts true
    set_hector_multiple_solve_scripts_list {orch_multipliers orch_custom_fma}
    set orch_solve_outputs_effort 2
    lemma result_eq = spec.result(1) == impl.result(1)
    lemma except_eq = spec.exceptions(1) == impl.exceptions(1)
    set_resource_limit 72000
}
# ============================================================================
# add64-style special-value cases: do NOT sub-split Inf vs NaN -- the
# earlier 16-case version that split each operand into _Inf/_NaN caused
# all 8 *_Inf cases to hang at 0% while all 8 *_NaN cases converged to
# 100%, suggesting man==0 introduces some pathological complexity in the
# RTL/solver interaction (or in the C model's man==0 boundary handling).
# add64's own proven case_split_add64 never makes this split -- it just
# uses exp==0x7ff as one undivided case per operand and lets hector's
# internal solver handle the Inf/NaN distinction inside that case. We
# mirror that exactly here: one case per operand, exp==0xff undivided.
# ============================================================================
proc case_split_special {} {
    caseSplitStrategy basic

    caseBegin A0_inf_NaN
    caseAssume (spec.a0(1)[46:39] == 8'hff)

    caseBegin B0_inf_NaN
    caseAssume (spec.b0(1)[46:39] == 8'hff)

    caseBegin A1_inf_NaN
    caseAssume (spec.a1(1)[46:39] == 8'hff)

    caseBegin B1_inf_NaN
    caseAssume (spec.b1(1)[46:39] == 8'hff)

    caseBegin A2_inf_NaN
    caseAssume (spec.a2(1)[46:39] == 8'hff)

    caseBegin B2_inf_NaN
    caseAssume (spec.b2(1)[46:39] == 8'hff)

    caseBegin A3_inf_NaN
    caseAssume (spec.a3(1)[46:39] == 8'hff)

    caseBegin B3_inf_NaN
    caseAssume (spec.b3(1)[46:39] == 8'hff)
}

proc make {} {
    compile_spec
    compile_impl
    compose
}

proc run_main {} {
    global _label
    set_host_file "host.qsub"
    set_user_assumes_lemmas_procedure "ual_main"
    set_hector_case_splitting_procedure "case_split_special"
    set_fml_var orch_distrib 8
    set orch_solve_outputs_effort 2
   # puts "=== Starting $_label proof ==="
    #set t0 [clock seconds]
    solveNB p
   # proofwait p
   # set t1 [clock seconds]
   # puts "=== $_label elapsed: [expr {$t1-$t0}] seconds ==="
   # listlemmas
   # listproofs
}