#!/bin/sh
SCRATCHDIR=./vcst_rtdb/.internal/hector/spec_compile/


export VCS_HOME=$HECTOR_HOME/simon
export PATH=$VCS_HOME/bin:$PATH
export SYNOPSYS_SIM_SETUP=$SCRATCHDIR/sim.setup
unset SNPS_SIM_OVRD
unset SYNOPSYS_SIM


vlogan ./vcst_rtdb/.internal/hector/verdi/spec_dummy.v -kdb -kdb=common_elab  -nc  -error=noMPD  -full64 -work spec

if [ $? != 0 ]; then
    echo "Error occured when compiling the design."
    exit 1
fi

vcs specmodule   -o $SCRATCHDIR/simv -Mdir=$SCRATCHDIR/csrc -q -C -scm $SCRATCHDIR/svi.xml -Xmonet -error=ELW_UNBOUND -error=SM_IGN_CDE  -full64  -Xvcstatic_extns=1 

if [ $? != 0 ]; then
    echo "Error occured when compiling the design."
    exit 1
fi

