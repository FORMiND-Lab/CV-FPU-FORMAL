# Step 3: evo-rtl-implementation (初始 N+1 RTL 实现)

## 构造的 implementation skill 输入
- cmodel_n_path: formal/spec/add_spec_fp16.cpp
- cmodel_n_1_path: formal/spec/dotp4_spec_fp48.cpp
- rtl_n_dir: EvoRTL_log/add16_to_dotp4/tmp/rtl_n_clean (净化副本, 含 fpnew_fma.sv + dotp4 wrapper契约, 无答案)
- rtl_modification_plan_dir: EvoRTL_log/add16_to_dotp4/evolution_plan
- log_dir: EvoRTL_log/add16_to_dotp4/rtl_implementation/rtl

## 要点
- 从 fpnew_fma.sv 演进出新模块 fpnew_dotp4_fp48_to_fp64, 模块名/端口必须匹配 dotp4_hector_wrap_fp48.sv 实例化契约
- 禁读现成答案 formal/rtl/fpnew_dotp4_fp48_to_fp64.sv 及 *_backup_*
- 大文件渐进修改

## 执行记录 (子代理完成)
- 产出 fpnew_dotp4_fp48_to_fp64.sv (494行, 23066B, 模块名/endmodule 正常) ✓; baseline 其余文件镜像未改
- 常量: MAN_W=40,PROD_W=80,ALIGN_W=92,SUM_W=94; EXP_W=12; LZC_W=7; 窗口52b,round=bit40,sticky=|bit[39:0]
- Stage0解包×8 / Stage1 4路80b乘法(exp_prod=ea+eb-127) / Stage2 max树+padded<<12+aligned>>shift / Stage3补码规约 / Stage4 final_sign=MSB,abs_sum / Stage5 lzc(94)+norm_exp=max_exp+899-lzc+5种舍入→FP64
- 接口与 dotp4_hector_wrap_fp48.sv 实例逐一匹配 (已确认)
- 自检: begin/end 20/20, case/endcase, module/endmodule, 端口无尾逗号; 未做工具 elaboration(留验证阶段)

## 遇到的问题 / 存疑点 (Step4 验证重点复核)
1. **加法器宽度有意偏差**: 方案字面 SUM_W=94 补码, 但4路同号≈2^94 会溢出94b补码正数上限(2^93-1)。子代理将内部加法器取 SUM_W+1=95b, final_sign=sum_signed[94], abs_sum取低94b。需验证阶段重点复核此宽度。
2. 方案prose写27端口, 实际实例28个; 以实例连接为准全匹配(不影响)。
3. RES_BIAS/FP48_BIAS 两 localparam 未引用(exp_prod用字面12'sd127), 仅文档性。
- 无 TERMINATE
