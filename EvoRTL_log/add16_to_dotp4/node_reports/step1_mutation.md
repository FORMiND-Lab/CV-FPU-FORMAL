# Step 1: evo-mutation (C-RTL 映射与 self-play 标定)

## 进入前阻塞问题（已与用户确认解决）
**问题**: 顶层 `hector_tcl` 给的是 N+1 的 dotp4_2lane TCL，但 `evolution_target=fpnew_fma.sv` 只在 N 的 add16 TCL 里成立。
- run_add16 TCL: top=fma_hector_wrap_fp16, 计算单元=third_party/cvfpu/fpnew_fma.sv
- run_dotp4_2lane TCL: top=dotp4_hector_wrap_fp48, 计算单元=formal/rtl/fpnew_dotp4_fp48_to_fp64.sv (不含 fpnew_fma.sv)
- formal/rtl/fpnew_dotp4_fp48_to_fp64.sv 已是完整 dotp4 实现 (6月20)

**用户决策**:
1. Step1 mutation 用 run_add16 TCL + evolution_target=fpnew_fma.sv (两份 TCL 不共用)
2. Step4 verification 用 run_dotp4_2lane TCL, 不带 evolution_target
3. 演进目标: 从 fpnew_fma.sv 重新演进出 dotp4 (现存 fpnew_dotp4_fp48_to_fp64.sv 视为参考答案, 不作输入; Step4 覆盖前先备份)

## 构造的 evo-mutation 输入 (单元素 mutation_samples)
- role: "fma"
- cmodel_dir: /home/zhangyang/workspace/eda/cosim_ref/formal/spec
- rtl_dir: /home/zhangyang/workspace/eda/cosim_ref/formal/rtl
- hector_tcl: /home/zhangyang/workspace/eda/cosim_ref/formal/run/run_add16/command_script_add16.tcl
- evolution_target: fpnew_fma.sv
- output_dir: /home/zhangyang/workspace/eda/cosim_ref/EvoRTL_log/add16_to_dotp4/mutation
- timeout_sec: 3600, workers: 32, max_repair: 2

## 执行记录 (子代理完成)
- resolve_mutable_rtl.py: mutable_rtl = third_party/cvfpu/fpnew_fma.sv (恰好一个, --evolution_target 生效) ✓
- 注入 3 个维度C(对阶/符号判定) bug: exponent_difference(-→+), addend_shamt(+3→+4), tentative_sign(^→&)
- 初始验证 VERIFICATION FAILED (预期触发); simcex 逐级 trace 定位首个分歧=exponent_difference
- r1 修复后 VERIFICATION SUCCESSFUL; final_status=REPAIRED, repair_iters=1
- cmodel_rtl_map.json 12029B 合法; fpnew_fma.sv md5 未变(27423ec...); 无残留 backup

## 遇到的问题
1. (进入前, 已与用户确认解决) hector_tcl/evolution_target 不匹配 — 见上。
2. (子代理自行解决, 需Step4留意) mutation_verify.py 把 vcf run 目录硬编码为 output_dir 下, 与 TCL 相对路径(../../spec, ../../rtl, ../../../third_party)深度不匹配, 导致 baseline 编译报 "no such file add_spec_fp16.cpp" 被误判 FAILED。子代理用相对符号链接(mutation_runs/third_party, <case>/spec, <case>/rtl)对齐深度解决, 未改任何受保护文件。
   **风险提示**: Step4 调用 evo-hector-verification 时务必正确设置 run_base_dir (=formal/run) 以匹配 run_dotp4_2lane TCL 的相对路径深度, 否则同样会出现编译路径错误被误判。
