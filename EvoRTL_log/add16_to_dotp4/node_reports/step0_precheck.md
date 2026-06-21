# Step 0: 环境准备与输入检查

## 输入校验
- verification_backend = "hector" — 合法
- cmodel_n_path: /home/zhangyang/workspace/eda/cosim_ref/formal/spec/add_spec_fp16.cpp — 存在(file)
- cmodel_n_1_path: /home/zhangyang/workspace/eda/cosim_ref/formal/spec/dotp4_spec_fp48.cpp — 存在(file)
- cmodel_diff_path: "" — 空, 跳过(结构变化大, 无逐行diff)
- rtl_n_dir: /home/zhangyang/workspace/eda/cosim_ref/formal/rtl — 存在(dir, 非空)
- evolution_target: fpnew_fma.sv — 位于 third_party/cvfpu/fpnew_fma.sv, 必须显式声明
- hector_tcl: .../formal/run/run_dotp4_2lane/command_script_dotp4_2lane.tcl — 存在(file, 399650 bytes)
- run_base_dir: /home/zhangyang/workspace/eda/cosim_ref/formal/run — 存在(dir)
- max_iteration=20, mutation_max_iteration=2 — 非负整数

## 工作区初始化
- 旧目录 add16_to_dotp4 已备份为 add16_to_dotp4_backup_20260621_104843
- 创建纯净 EvoRTL_log/add16_to_dotp4

## 场景判定
hector 后端, add16 → dotp4_fp48 演进; N 版本计算单元 fpnew_fma.sv 位于 third_party/cvfpu/ 下, 非"从零设计", rtl_n_dir 本身适合做 mutation 样本 → Step1 构造单元素 mutation_samples。

## 遇到的问题
- 无
