# Step 2: evo-generate-rtl-modification-plan (制定 RTL 修改方案)

## 进入前决策 (已与用户确认)
1. cmodel_diff_path 为空: 跳过 plan skill 的 diff 预检, 直接对比 cmodel_n_path 与 cmodel_n_1_path 分析。
2. 答案泄漏风险: rtl_n_dir 改用净化副本 tmp/rtl_n_clean (含 formal/rtl 原内容 + third_party/cvfpu/fpnew_fma.sv, 剔除答案 fpnew_dotp4_fp48_to_fp64.sv, 保留 dotp4_hector_wrap_fp48.sv 作为 N+1 接口契约)。

## 目标接口契约 (来自 dotp4_hector_wrap_fp48.sv)
模块名 fpnew_dotp4_fp48_to_fp64; 端口 a0_i..a3_i/b0_i..b3_i(各48位), rnd_mode_i, tag_i, mask_i, aux_i, in_valid_i, in_ready_o, flush_i, result_o(64), status_o, extension_bit_o, tag_o, aux_o, mask_o, out_valid_o, out_ready_i, busy_o, reg_ena_i, early_out_valid_o。

## 构造的 plan skill 输入
- cmodel_n_path: formal/spec/add_spec_fp16.cpp
- cmodel_n_1_path: formal/spec/dotp4_spec_fp48.cpp
- rtl_n_dir: EvoRTL_log/add16_to_dotp4/tmp/rtl_n_clean
- cmodel_diff_path: "" (空)
- cmodel_rtl_map_path: EvoRTL_log/add16_to_dotp4/mutation/cmodel_rtl_map.json
- log_dir: EvoRTL_log/add16_to_dotp4/evolution_plan

## 执行记录 (子代理完成)
- 生成 rtl_evolution_fpnew_dotp4_fp48_to_fp64_plan.md (17982B, 138行, 非空) ✓
- 目标单元 fpnew_dotp4_fp48_to_fp64, 接口与 wrapper L69-102 实例逐一匹配 (REQ_00强制校验)
- 演进点分Stage: Stage0解包(FP48{1,8,39},8路,man40b,NaN/Inf分类) / Stage1乘法(4路40x40→80b,exp_prod=exp_a+exp_b-127) / Stage2对阶(4路对齐max_exp,<<12到ALIGN_W=92) / Stage3规约(4路补码SUM_W=94=ALIGN_W+ceil(log2 4)) / Stage4符号(补码MSB取final_sign,精确零天然sign=0) / Stage5规格化舍入(LZC@94,53b窗口,5种RISC-V舍入→FP64,norm_exp=max_exp+899-lzc)
- 已吸收 cmodel_rtl_map.json 两条盲区教训(N路求和宽度系数, 精确抵消符号判定)
- 未读取被禁答案文件; C模型用split-mul软件写法但注释声明RTL用补码SUM_W=94, 方案按补码映射

## 遇到的问题
- cmodel_diff_path 空 → 按指示跳过diff预检/解析, 改两份C模型直接对比 (已处理)
- 无 TERMINATE
