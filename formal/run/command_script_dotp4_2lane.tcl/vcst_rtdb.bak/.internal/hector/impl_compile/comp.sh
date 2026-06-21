#!/bin/sh
SCRATCHDIR=./vcst_rtdb/.internal/hector/impl_compile/


export VCS_HOME=$HECTOR_HOME/simon
export PATH=$VCS_HOME/bin:$PATH
export SYNOPSYS_SIM_SETUP=$SCRATCHDIR/sim.setup
unset SNPS_SIM_OVRD
unset SYNOPSYS_SIM


vlogan -kdb=common_elab -sverilog +incdir+../../../third_party/cvfpu/common_cells/include ../../../third_party/cvfpu/fpnew_pkg.sv ../../../third_party/cvfpu/fpnew_classifier.sv ../../../third_party/cvfpu/fpnew_rounding.sv ../../../third_party/cvfpu/common_cells/src/cf_math_pkg.sv ../../../third_party/cvfpu/common_cells/src/lzc_hector.sv ../../../third_party/cvfpu/common_cells/src/rr_arb_tree.sv ../../rtl/fpnew_dotp4_fp48_to_fp64.sv ../../rtl/dotp4_hector_wrap_fp48.sv  -nc  -assert svaext  -error=noMPD  -full64 -work impl

if [ $? != 0 ]; then
    echo "Error occured when compiling the design."
    exit 1
fi

vcs dotp4_hector_wrap_fp48 -kdb=common_elab  -metadump  -o $SCRATCHDIR/simv -Mdir=$SCRATCHDIR/csrc -q -C -scm $SCRATCHDIR/svi.xml -Xmonet -error=ELW_UNBOUND -error=SM_IGN_CDE  -sverilog -assert svaext  -full64  -Xvcstatic_extns=1 

if [ $? != 0 ]; then
    echo "Error occured when compiling the design."
    exit 1
fi

