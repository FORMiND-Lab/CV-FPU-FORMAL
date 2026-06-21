set _hector_comp_use_new_flow true
set _hector_softfloat_version custom
set _label "FP48 DOTP4 -> FP64"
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
    # TEMP: all lanes normal only
    assume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    assume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    assume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    assume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    assume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    assume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    assume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    assume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    set_hector_check_array_bounds false
    set_hector_check_excess_shift false
    set_hector_multiple_solve_scripts true
    set_hector_multiple_solve_scripts_list {orch_multipliers orch_custom_fma}
    set orch_solve_outputs_effort 2
    lemma result_eq = spec.result(1) == impl.result(1)
    lemma except_eq = spec.exceptions(1) == impl.exceptions(1)
    set_resource_limit 72000
}

# FP48 exponent is 8 bits: [46:39]
# inf/NaN: exp == 8'hff
# zero/subnormal: exp == 8'h00
# normal: 8'h00 < exp < 8'hff

proc case_split_dotp4 {} {
    caseSplitStrategy basic

    # --- Special value cases: single lane has inf/NaN ---
    # TEMP: disabled
    # caseBegin A0_inf_NaN
    # caseAssume (spec.a0(1)[46:39] == 8'hff)
    # caseBegin B0_inf_NaN
    # caseAssume (spec.b0(1)[46:39] == 8'hff)
    # caseBegin A1_inf_NaN
    # caseAssume (spec.a1(1)[46:39] == 8'hff)
    # caseBegin B1_inf_NaN
    # caseAssume (spec.b1(1)[46:39] == 8'hff)
    # caseBegin A2_inf_NaN
    # caseAssume (spec.a2(1)[46:39] == 8'hff)
    # caseBegin B2_inf_NaN
    # caseAssume (spec.b2(1)[46:39] == 8'hff)
    # caseBegin A3_inf_NaN
    # caseAssume (spec.a3(1)[46:39] == 8'hff)
    # caseBegin B3_inf_NaN
    # caseAssume (spec.b3(1)[46:39] == 8'hff)

caseBegin an_s0000_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0000_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0000_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0000_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s0001_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0001_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0001_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0001_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s0010_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0010_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0010_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0010_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s0011_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0011_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0011_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0011_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s0100_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0100_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0100_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0100_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s0101_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0101_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0101_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0101_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s0110_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0110_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0110_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0110_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s0111_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0111_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0111_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s0111_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] == spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s1000_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1000_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1000_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1000_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s1001_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1001_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1001_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1001_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s1010_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1010_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1010_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1010_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s1011_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1011_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1011_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1011_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] == spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s1100_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1100_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1100_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1100_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s1101_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1101_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1101_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1101_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] == spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s1110_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1110_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1110_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1110_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] == spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    caseBegin an_s1111_m0
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a0(1)[46:39] + spec.b0(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1111_m1
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))
    caseAssume ((spec.a1(1)[46:39] + spec.b1(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1111_m2
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a2(1)[46:39] + spec.b2(1)[46:39]) >= (spec.a3(1)[46:39] + spec.b3(1)[46:39]))

    caseBegin an_s1111_m3
    caseAssume (spec.a0(1)[46:39] != 8'h00) && (spec.a0(1)[46:39] != 8'hff)
    caseAssume (spec.b0(1)[46:39] != 8'h00) && (spec.b0(1)[46:39] != 8'hff)
    caseAssume (spec.a1(1)[46:39] != 8'h00) && (spec.a1(1)[46:39] != 8'hff)
    caseAssume (spec.b1(1)[46:39] != 8'h00) && (spec.b1(1)[46:39] != 8'hff)
    caseAssume (spec.a2(1)[46:39] != 8'h00) && (spec.a2(1)[46:39] != 8'hff)
    caseAssume (spec.b2(1)[46:39] != 8'h00) && (spec.b2(1)[46:39] != 8'hff)
    caseAssume (spec.a3(1)[46:39] != 8'h00) && (spec.a3(1)[46:39] != 8'hff)
    caseAssume (spec.b3(1)[46:39] != 8'h00) && (spec.b3(1)[46:39] != 8'hff)
    caseAssume (spec.a0(1)[47] != spec.b0(1)[47])
    caseAssume (spec.a1(1)[47] != spec.b1(1)[47])
    caseAssume (spec.a2(1)[47] != spec.b2(1)[47])
    caseAssume (spec.a3(1)[47] != spec.b3(1)[47])
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a0(1)[46:39] + spec.b0(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a1(1)[46:39] + spec.b1(1)[46:39]))
    caseAssume ((spec.a3(1)[46:39] + spec.b3(1)[46:39]) >= (spec.a2(1)[46:39] + spec.b2(1)[46:39]))

    # --- Single lane subnormal A ---
    # TEMP: disabled
    # caseBegin A0_dnorm ... (all subnormal cases disabled)

    # --- All lanes subnormal ---
    # TEMP: disabled
    # caseBegin all_dnorm ... (disabled)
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
    set_hector_case_splitting_procedure "case_split_dotp4"
    set_fml_var orch_distrib 16
    set orch_solve_outputs_effort 2
    #puts "=== Starting $_label proof ==="
    #set t0 [clock seconds]
    solveNB p
    #proofwait p
    #set t1 [clock seconds]
    #puts "=== $_label elapsed: [expr {$t1-$t0}] seconds ==="
    #listlemmas
    #listproofs
}

proc ual_debug_single {} {
    assume impl.go(1) == 1
    assume spec.rounding_mode(1) == 0
    assume spec.rounding_mode(1) == impl.rounding_mode(1)
    assume spec.a0(1) == impl.a0(1)
    assume spec.b0(1) == impl.b0(1)
    assume spec.a1(1) == impl.a1(1)
    assume spec.b1(1) == impl.b1(1)
    assume spec.a2(1) == impl.a2(1)
    assume spec.b2(1) == impl.b2(1)
    assume spec.a3(1) == impl.a3(1)
    assume spec.b3(1) == impl.b3(1)
    assume spec.a0(1)[46:39] != 8'h00
    assume spec.a0(1)[46:39] != 8'hff
    assume spec.b0(1)[46:39] != 8'h00
    assume spec.b0(1)[46:39] != 8'hff
    assume spec.a1(1) == 48'h0
    assume spec.b1(1) == 48'h0
    assume spec.a2(1) == 48'h0
    assume spec.b2(1) == 48'h0
    assume spec.a3(1) == 48'h0
    assume spec.b3(1) == 48'h0
    set_hector_check_array_bounds false
    set_hector_check_excess_shift false
    lemma result_eq_single = spec.result(1) == impl.result(1)
    set_resource_limit 7200
}

proc run_debug_single {} {
    set_host_file "host.qsub"
    set_user_assumes_lemmas_procedure "ual_debug_single"
    set_hector_case_splitting_procedure ""
    set_fml_var orch_distrib 4
    solveNB pd
    proofwait pd
    listlemmas
}
