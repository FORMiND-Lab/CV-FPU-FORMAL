module testbench (_scv_clk, _scv_reset );
input _scv_clk;
input _scv_reset;

specmodule  spec( );
dotp4_hector_wrap_fp48  impl( );
endmodule


config hector_config_cfg1;
design work.testbench;
default liblist work spec impl
instance testbench.spec liblist spec
instance testbench.impl liblist impl
endconfig
