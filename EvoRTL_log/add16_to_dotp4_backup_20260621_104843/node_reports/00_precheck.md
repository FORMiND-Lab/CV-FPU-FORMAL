# Node: Step 0 Pre-check (环境准备与输入检查)

## 输入合法性
- verification_backend = "hector" — 合法
- cmodel_n_path 存在: formal/spec/add_spec_fp16.cpp
- cmodel_n_1_path 存在: formal/spec/dotp4_spec_fp48.cpp
- cmodel_diff_path 为空 — 跳过
- rtl_n_dir 非空目录，存在
- hector_tcl 存在: formal/run/run_dotp4_2lane/command_script_dotp4_2lane.tcl
- max_iteration=20 / mutation_max_iteration=2 — 合法

## 环境
- docker 可用
- run_hector.py 仅有一份（evo-hector/scripts/），无旧草稿冲突；mutation_verify.py 的 _find_sibling_script_dir 候选#3 命中 final_package/evo-hector/scripts，wiring 正确

## 阻塞性问题（BLOCKER）
evolution_target 与 hector_tcl 不匹配，导致 Step 1 (mutation) 无法按配置启动。

1. `resolve_mutable_rtl.py --tcl run_dotp4_2lane/...tcl --evolution_target fpnew_fma.sv`
   报错: `--evolution_target 'fpnew_fma.sv' was specified but no file with that basename ended up in the mutable set`
   原因: run_dotp4_2lane 这份 TCL 的 vcs 块里根本没有 fpnew_fma.sv。

2. 不带 evolution_target 时该 TCL 干净解析为唯一可变异文件:
   `formal/rtl/fpnew_dotp4_fp48_to_fp64.sv`（dotp4 设计本体，top=dotp4_hector_wrap_fp48）。
   且该文件已经存在（6月20 17KB），并非“从零设计/无 N 版本 RTL”。

3. 与 SKILL Usage Example 3（add16→dotp4）不一致：
   - 示例里 mutation 用的是 N 版本 add16 的 TCL（command_script_add16.tcl），run_base_dir=formal；
   - 用户给的是 dotp4 N+1 的 TCL（run_dotp4_2lane），run_base_dir=formal/run。
   - 用户的 evolution_target=fpnew_fma.sv 是 add16 的 N 版本计算单元，但用户给的 TCL 是 dotp4 环境，两者对不上。

## 结论 / 解决
用户选择「提供 add16 的 N 版本 TCL 做 mutation」。

定位到 add16 N 版本 TCL: `formal/run/run_add16/command_script_add16.tcl`
- top_impl = fma_hector_wrap_fp16
- resolve_mutable_rtl.py --evolution_target fpnew_fma.sv → mutable_rtl 恰好一个: `third_party/cvfpu/fpnew_fma.sv` ✓
- run 目录深度 formal/run/run_add16/（两级），故 mutation 用 run_base_dir = formal/run

最终 mutation 配置:
- mutation hector_tcl = formal/run/run_add16/command_script_add16.tcl
- evolution_target = fpnew_fma.sv
- cmodel_dir = formal/spec, rtl_dir = formal/rtl
- Step4 验证仍用 dotp4 TCL（run_dotp4_2lane），run_base_dir=formal/run

注: formal/run/command_script_add16.tcl 是一个陈旧 run 目录（非 TCL 文件本体），不要用它。
