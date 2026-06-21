#!/bin/sh
SCRATCHDIR=./vcst_rtdb/.internal/hector/verdi_compose_compile/


export VCS_HOME=$HECTOR_HOME/simon
export PATH=$VCS_HOME/bin:$PATH
export SYNOPSYS_SIM_SETUP=$SCRATCHDIR/sim.setup
unset SNPS_SIM_OVRD
unset SYNOPSYS_SIM


vlogan -sverilog -override_timescale=1ns/1ns -Xmonet -Xvd_opts=-silent,-ssy,-ssv,-ssz ./vcst_rtdb/.internal/hector/verdi/mytb.v +incdir+/eda/synopsys/vc_static/W-2024.09-SP1/hector/local +incdir+/eda/synopsys/vc_static/W-2024.09-SP1/hector/local/synfora +incdir+/home/eda/cosim_ref/EvoRTL_log/add16_to_dotp4/mutation/fma/mutation_runs/fma_mut_align_sign_v0/run/fma_mut_align_sign_v0/vcst_rtdb/.internal/hector/synfora_rtl/  -kdb=common_elab  -nc  -assert svaext  -error=noMPD  -full64 -work verdi_compose

if [ $? != 0 ]; then
    echo "Error occured when compiling the design."
    exit 1
fi

vcs hector_config_cfg1 -kdb=common_elab  -Xpartialdesign -Xvd_opts=-silent,-ssy,-ssv,-ssz -suppress=TFIPC -Xvcstatic_extns=1   -o $SCRATCHDIR/simv -Mdir=$SCRATCHDIR/csrc -q -C -scm $SCRATCHDIR/svi.xml -Xmonet -error=ELW_UNBOUND -error=SM_IGN_CDE  -full64 

if [ $? != 0 ]; then
    echo "Error occured when compiling the design."
    exit 1
fi

