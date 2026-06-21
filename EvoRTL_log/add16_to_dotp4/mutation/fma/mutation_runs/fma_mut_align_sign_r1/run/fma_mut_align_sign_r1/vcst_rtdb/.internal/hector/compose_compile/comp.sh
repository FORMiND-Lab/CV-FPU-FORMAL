#!/bin/sh
SCRATCHDIR=./vcst_rtdb/.internal/hector/compose_compile/


export VCS_HOME=$HECTOR_HOME/simon
export PATH=$VCS_HOME/bin:$PATH
export SYNOPSYS_SIM_SETUP=$SCRATCHDIR/sim.setup
unset SNPS_SIM_OVRD
unset SYNOPSYS_SIM


vlogan -kdb=common_elab /home/eda/cosim_ref/EvoRTL_log/add16_to_dotp4/mutation/fma/mutation_runs/fma_mut_align_sign_r1/run/fma_mut_align_sign_r1/vcst_rtdb/.internal/hector/mytb.v /home/eda/cosim_ref/EvoRTL_log/add16_to_dotp4/mutation/fma/mutation_runs/fma_mut_align_sign_r1/run/fma_mut_align_sign_r1/vcst_rtdb/.internal/hector/mytb.dummy.v +incdir+/eda/synopsys/vc_static/W-2024.09-SP1/hector/local +incdir+/eda/synopsys/vc_static/W-2024.09-SP1/hector/local/synfora +incdir+/home/eda/cosim_ref/EvoRTL_log/add16_to_dotp4/mutation/fma/mutation_runs/fma_mut_align_sign_r1/run/fma_mut_align_sign_r1/vcst_rtdb/.internal/hector/synfora_rtl/  -nc  -error=noMPD  -full64 -work compose

if [ $? != 0 ]; then
    echo "Error occured when compiling the design."
    exit 1
fi

vcs testbench -kdb=common_elab  -suppress=SM_BB_LIST  -o $SCRATCHDIR/simv -Mdir=$SCRATCHDIR/csrc -q -C -scm $SCRATCHDIR/svi.xml -Xmonet -error=ELW_UNBOUND -error=SM_IGN_CDE  -full64  -Xvcstatic_extns=1 

if [ $? != 0 ]; then
    echo "Error occured when compiling the design."
    exit 1
fi

