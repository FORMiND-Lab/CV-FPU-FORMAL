# Step 4: 迭代验证与修复 (evo-hector + evo-bug-hunt-bug-fix)

## 前置 (编排器职责, 已完成)
- resolve_mutable_rtl.py(dotp4_2lane TCL, 无 evolution_target): mutable_rtl = formal/rtl/fpnew_dotp4_fp48_to_fp64.sv (唯一) ✓
- 备份原答案: tmp/ORIGINAL_ANSWER_fpnew_dotp4_fp48_to_fp64.sv.bak (417行)
- 演进版(494行)覆盖到 formal/rtl/fpnew_dotp4_fp48_to_fp64.sv (md5 9970296...)
- docker eda-hector 运行中
- iter_0/verification/rtl 快照已建

## 验证调用参数 (evo-hector-verification)
- verification_environment: [formal/run/run_dotp4_2lane/command_script_dotp4_2lane.tcl]
- timeout: 3600, thread: 1, workers: 32
- log_dir: iter_0/verification
- run_base_dir: formal/run  (匹配 dotp4_2lane TCL 的 ../../rtl, ../../../third_party 深度)

## 迭代记录
### iter_0 验证 (idx=0)
- 子代理 evo-hector-verification 完成; report.md / analysis.json / hector_log 均生成
- 单 case command_script_dotp4_2lane.tcl (top dotp4_hector_wrap_fp48): **VERIFICATION SUCCESSFUL**
  - result_eq PROVEN, except_eq PROVEN; 无 FAILED/inconcl/OTHER ERROR/TIMEOUT
  - 耗时 ~399s (脚本统计 384s, peak 1262MB), 退出码 0
- 编排器读 report.md 确认全量通过 → Pass 标准满足 → 跳转 Step5 分支C(成功); 无需调用 evo-bug-hunt-bug-fix

## 结论
iter_0 一次性通过, 演进出的 fpnew_dotp4_fp48_to_fp64 与 dotp4 C 模型 (625-case 2-lane 验证环境) 功能等价。

## 遇到的问题
- run_base_dir=formal/run 深度匹配正常 (Step1 标注的 mutation_verify.py 深度坑在 evo-hector 不存在, run_hector.py 支持 --run_base_dir)
- 日志开头两行 "error: process ID out of range" 为容器内作业清理噪音, 不影响结果
- 无 FAILED, 未进入修复循环, 无 TERMINATE
