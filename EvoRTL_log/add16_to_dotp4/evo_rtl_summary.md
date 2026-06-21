# Overview
生成RTL成功（验证后端: hector）。共执行了 generate + 0 轮修复。最终 RTL 在 `/home/zhangyang/workspace/eda/cosim_ref/EvoRTL_log/add16_to_dotp4/final/rtl` 目录。

## Verification Time
- FP48 DOTP4 -> FP64 (2-lane, 625 cases, bucket-level coverage) 384s, peak=1262MB

## RTL Change
### Add files
- fpnew_fma.sv

