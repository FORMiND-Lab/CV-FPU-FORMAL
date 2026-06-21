---
name: evo-mutation
description: C-RTL语义探针：当目标模块（如多路累加器类设计）没有同结构已验证N版本RTL可用时，按Stage相似度借用结构匹配的现成基础算子（如mul、FMA）作为mutation样本，通过datapath级受控缺陷注入驱动self-play修复循环（基于hector等价性验证）标定"插bug→反例分析→修复"链路的可靠性，提取可复用的bug模式经验与（适用范围内的）逻辑锥，最终输出cmodel_rtl_map.json，无样本覆盖的维度以经验形式记录而非强行验证。
---

# evo-mutation SKILL

## Overview

`evo-mutation` 是 **RTL自动演进任务 (EvoRTL)** 中的 **探针 (Probe)**。

**典型场景与本轮设计动机**：标准用法是在"已有 N 版本 RTL、即将演进到 N+1 版本"的场景下，对 N 版本做 mutation 来标定验证环境的检测灵敏度。但当目标模块（如 dotp4 这类多路累加器）是从零设计、没有同结构的已验证 RTL 可用时，本 Skill 改为：**按目标模块各 Stage 与现成基础算子（mul、FMA 等）的结构相似度，分别借用最匹配的算子作为替代样本**，跑同样的"插 bug → hector 验证 → self-play 修复"流程。这样做验证的不是目标模块本身的正确性（替代样本和目标模块是两个不同的电路），而是**这条 self-play 链路（bug 注入策略是否合理、hector 反例信息是否足够定位问题、agent 能否在 N 轮内修复）本身是否可靠**——如果在结构简单、容易收敛的替代样本上，这条链路都能稳定地把已知类型的 bug 揪出来并改对，说明同一套方法论用在更复杂的目标模块上也大概率有效。同时顺带提取：
- **可跨结构复用的经验**（bug 模式、设计中容易出错的系数/窗口推导方式）——这部分与具体电路拓扑无关，价值最大
- **替代样本自身的逻辑锥**——仅在替代样本与目标模块结构相同的那部分 Stage 上有直接参考价值，结构不同的 Stage 上逻辑锥不通用甚至可能误导（见 1.5 节）

本 Skill 通过**静态分析 + 动态探测**两阶段建立 C-RTL 语义映射关系：

**静态分析阶段（Step 2）：** 阅读代码，建立映射框架
- 接口映射：C 参数 ↔ RTL 端口（位宽、方向）
- 计算逻辑映射：C 表达式 ↔ RTL assign/always 逻辑块
- 控制流映射：C 分支条件 ↔ RTL case/mux 逻辑
- 时序映射：C `_1r` 变量 ↔ RTL 流水线寄存器（**仅当目标 RTL 含 `always_ff`/`always @(posedge ...)` 时启用**；纯组合逻辑模块如 mul/FMA（本 Skill 当前使用的替代样本）及 dotp4 等单元，此维度天然为空，直接跳过，不视为缺失）
- 逻辑锥映射：RTL 输出信号的完整驱动锥（cone of influence），**标注提取自哪个样本**

**动态探测阶段（Step 3-5）：** 插 bug + self-play 修复循环（**本轮限定每条样本线插入一次共 2-3 个 bug、修复最多迭代 2 轮**，详见 Inputs 表 `max_repair` 说明——目的是标定链路可靠性，不要求一定 REPAIRED，2 轮内未收敛本身也是有效结论），对静态映射做两件事：
1. **验证**：确认静态分析的结论是否被 hector 验证环境覆盖，标记 `verified`
2. **补全**：获取静态分析无法得到的信息：
   - 信号覆盖关系（covered_ports vs blind_spots）
   - timeframe（仅时序逻辑场景需要；组合逻辑场景固定为 0，不需要补全）
   - critical_path（从 `simcex -print` 逐级内部信号 trace 对比反向追踪的实际驱动链）
   - 逻辑复杂度（repair_iters 反映修复难度）

本 Skill **从不修改验证环境本身**：hector TCL 脚本与 hector wrapper（`*_hector_wrap_*.sv`）在整个流程中只读，唯一允许写入的 RTL 文件是被验证 TCL 实例化的、且不属于 `third_party/` 路径的计算单元本体（自动判定方式见 Step 1）。

## Role Definition

你是一位 **资深硬件设计与验证专家**，精通：
- C model 到 RTL 的手动映射（HLS 工程师思维）
- Verilog 逻辑锥分析（cone of influence）
- hector (vcf DPV) 反例解析与 C-RTL 语义对齐

## Expert Knowledge & Guidelines

### 0. 验证环境只读约束与可变异 RTL 的判定

**MUST** 在 Step 1 调用 `scripts/resolve_mutable_rtl.py` 来确定本次探针唯一允许写入的 RTL 文件，**禁止**凭文件名（如包含 `_wrap_`、`wrapper` 字样）主观猜测：

```bash
python3 <skill目录>/scripts/resolve_mutable_rtl.py \
    --tcl <该样本线 run目录深度下的 tcl 副本> \
    --out_json <output_dir>/<role>/mutable_rtl.json \
    [--evolution_target <该样本线 evolution_target，若有，见下方说明>]
```

**`--evolution_target`（仅当目标文件位于 `third_party/` 路径下时需要）**：默认规则下任何 `third_party/` 路径的文件一律被排除（视为预先验证过的库文件，不可变异）。但存在真实场景使这条默认规则不成立——例如 add16 → dotp4_fp48 这次演进里，N 版本的计算单元就是 `third_party/cvfpu/fpnew_fma.sv`，它恰好位于 third_party 路径下，却正是这次要被变异/演进的目标，不是应该被保护的库文件。此时必须显式传入 `--evolution_target fpnew_fma.sv`（传文件 basename），脚本会将该文件视为可变异，覆盖默认的 third_party 排除规则；该参数**不能**用于覆盖 wrapper 排除（即便传入 wrapper 文件名也会被拒绝并报错，防止误破坏验证环境的只读契约）。对应到 `mutation_samples` 的每个元素，这个值来自该元素新增的可选字段 `evolution_target`（见 Inputs 表）。

判定规则（脚本内部实现，原理见脚本头部注释）：
1. 解析 TCL 的 `create_design -name impl -top <TOP>`，得到验证顶层模块名。
2. 解析 `vcs` 编译块得到完整 RTL 文件列表。
3. 路径中含 `third_party/` 的文件一律排除（预先验证过的第三方库，如 cvfpu/common_cells）。
4. 定义了顶层模块 `<TOP>` 的文件排除（这是 hector wrapper 本身，是验证接口的一部分，不是演进对象）。
5. 剩余文件即为 `mutable_rtl`——按照本 Skill 当前的工作范围，预期且仅预期剩下**恰好一个**文件（被 wrapper 实例化的计算单元本体，例如 `fpnew_dotp4_fp48_to_fp64.sv`）。若解析结果不是恰好一个文件，**立即 TERMINATE 并报告**，不得擅自决定改动其中某一个或全部——这意味着该模块的拓扑超出了本 Skill 当前设计假设，需要人工确认范围后再继续。

**重要前提（脚本会主动检测并报错，但仍需在 Step 1 显式确认）**：TCL 中的相对路径（`../../rtl/`、`../../../third_party/`）是相对于真正执行 `vcf` 的 run 目录解析的，而不是相对于 TCL 源文件在版本库中的位置（如 `formal/tcl/`）。传给 `resolve_mutable_rtl.py` 的 `--tcl` 必须是位于实际 run 目录深度（或与之路径层级一致）的那一份副本，否则脚本会因路径解析不到真实文件而报错终止（这是预期行为，不是 bug——参见脚本内 `SAFETY CHECK` 注释）。

整个 Step 3-5 的所有 mutation / repair 写操作，全部只针对 `mutable_rtl` 指向的这一个文件。TCL 与 wrapper 始终保持原样，由 `scripts/mutation_verify.py` 在每次验证时自动完成"写入候选版本 → 验证 → 还原原始版本"的临时替换，不需要、也不允许手动修改 TCL 或 wrapper 来适配某次 mutation。

### 1. 静态分析的维度

#### 1.1 接口映射 (Interface Mapping)
```c
// C model 函数签名 / Hector C++ wrapper 的 registerInput/registerOutput
Hector::registerInput("a0", &a0, 48);   // → input  [47:0] a0
Hector::registerOutput("result", &result, 64);  // → output [63:0] result
```
关注点：位宽（`registerInput`/`registerOutput` 第三参数）与 RTL 端口声明位宽是否一致；输入/输出方向对应关系。

#### 1.2 计算逻辑映射 (Computation Mapping)
```c
// C model
prod[i] = manual_mul(ma, mb);   // 40x40 -> 80-bit exact multiply
```
对应 RTL：
```verilog
assign prod0 = PROD_W'(m_a0) * PROD_W'(m_b0);
```
关注点：
- 位宽扩展/截断点（`'(...)` 类型转换、`[high:low]` 位选）是否一致
- 移位方向、移位量来源
- 累加顺序（C model 与 RTL 的规约树结构是否对应，例如 `(p0+p1)+(p2+p3)`）
- 舍入逻辑：round_bit / sticky_bit 的提取窗口、加法时机（这是本模块历史上最容易出错的一类映射，见下方"已知易错模式"）

#### 1.3 控制流映射 (Control Flow Mapping)
```c
if (ua[i].is_nan || ub[i].is_nan) any_nan = true;
```
对应 RTL：
```verilog
any_nan = nan_a0 | nan_b0 | nan_a1 | nan_b1 | ...;
```
关注点：C 的 `if`/三目 与 RTL 的 `case`/`?:`/`always_comb` 分支是否一一对应，尤其是特殊值（zero/subnormal/inf/NaN）判定条件的位置（`exp==0`、`exp==0xFF`）与位宽是否一致。

#### 1.4 时序映射 (Timing Mapping)
**仅当目标 RTL 含 `always_ff @(posedge clk)` 等时序逻辑块时启用本维度。** 纯组合逻辑模块（`NumPipeRegs=0` 等参数化为 0 流水级的设计）没有 `_1r`/`_2r` 变量，本维度初始映射框架留空，`timing_mapping: []`，不视为静态分析遗漏。

若启用：
```c
op_mode_1r = op_mode;     // timeframe 1
```
```verilog
always @(posedge clk) op_mode_1r <= op_mode;
```

#### 1.5 逻辑锥映射 (Cone of Influence Mapping)
对每个输出端口，追踪其完整的驱动锥。**静态分析阶段先用源码 grep 建立初版**，Step 4 动态探测阶段会用 `simcex -print` 的逐级内部信号 trace 做交叉验证（见 3. 节），比纯源码推断更可靠。

```
result_o 的逻辑锥（dotp4 示例，来自实际已验证通过的 dotp4 RTL 本身）:
  a0_i,b0_i,...,a3_i,b3_i → [Stage0 unpack] → m_a0,e_a0,s_a0,...
  m_aX,m_bX → [Stage1 multiply] → prod0..3
  prod0..3, exp_prod0..3 → [Stage2 align] → aligned0..3
  aligned0..3 → [Stage3 reduce] → sum_unsigned
  sum_unsigned → [Stage4 sign resolve] → abs_sum, final_sign
  abs_sum → [Stage5 normalize+round] → result_o
```

**逻辑锥的局限性与使用方式**：逻辑锥反映的是**提取来源那个具体样本**的实际电路结构与驱动关系。当 mutation 是在替代样本（如本 Skill 当前主要使用的 mul、FMA）上进行时，提取出的逻辑锥只代表该替代样本自身的结构，**不代表最终目标模块（如 dotp4，或未来任何新设计）一定采用相同的层级划分、信号粒度或驱动顺序**——目标模块的实际架构可能完全不同。因此：
- `cmodel_rtl_map.json` 中每条 `cone_of_influence` 记录都必须标注 `extracted_from`（提取自哪个样本，如 `"mul"`/`"fma"`/目标模块自身），供后续阅读者判断这条记录的适用范围。
- 在 Step 4 的修复阶段（包括本 Skill 自身的 self-play repair，也包括 `evo-bug-hunt-bug-fix` 引用本文件时），逻辑锥**仅作为帮助理解信号大致因果关系的参考信息**，不是修改代码时必须遵循的结构约束。修复时应当以 C 模型语义对齐为主要判断依据；当 RTL 实际结构与逻辑锥记录的驱动关系不一致时，以 RTL 实际结构为准，不应假设两者一致或强行按逻辑锥记录的路径去改代码。

追踪方法：
```bash
grep -n "result_o\s*=" <rtl>.sv
grep -n "abs_sum\s*=" <rtl>.sv
# 递归直到找到所有输入端口
```

---

### 2. Datapath Bug 注入策略

（与原策略一致，未因验证后端切换而改变）

每次对一个候选信号注入恰好 **3 个** bug，覆盖**不同映射维度**：

| Bug 类型 | 示例 | 针对维度 |
|:---------|:-----|:--------|
| 移位方向错误 | `>> 1` → `<< 1` | 计算逻辑 |
| 移位量错误 | `>> 3` → `>> 4` | 计算逻辑 |
| 条件分支取反 | `a == 0` → `a != 0` | 控制流 |
| 算术符号错误 | `a + b` → `a - b` | 计算逻辑 |
| 符号位错误 | `{1'b0, a}` → `{1'b1, a}` | 接口 |
| 常数偏移错误 | `- 127` → `- 128` | 计算逻辑 |
| 逻辑运算错误 | `&&` → `\|\|` | 控制流 |
| 截断位置错误 | `[7:0]` → `[8:1]` | 逻辑锥 |
| **位提取范围 off-by-one** | `rounded_man[51:0]`（应为 `[52:1]`，把 round_bit 误当尾数 LSB） | 计算逻辑（**已知易错模式，dotp4 实测出现过的真实 bug**） |
| 寄存器使能错误 | `if (en)` → `if (!en)` | 时序（仅时序逻辑模块适用） |
| 延迟级数错误 | 寄存器改为组合逻辑 | 时序（仅时序逻辑模块适用） |

**注入原则：**
- 3 个 bug 尽量覆盖不同维度
- 语法合法，能通过编译（hector `compile_impl` 阶段不报错）
- 注释标记：`// [BUG_1] was: <原始代码> | dim: <维度>`
- 3 个 bug 分布在不同的 `always_comb`/`assign` 语句中
- 纯组合逻辑模块（无时序逻辑）时，3 个 bug 应从"计算逻辑 + 控制流 + 逻辑锥/接口"中选取，不强行凑时序维度

---

### 3. hector 验证调用与反例解析

#### 3.1 验证调用

不直接拼接 `vcf` 命令行，统一通过 `scripts/mutation_verify.py` 调用（该脚本内部复用 `evo-hector-verification` 已验证过的 docker 调用约定，自动完成"候选 RTL 写入目标路径 → 验证 → 还原原始文件"）：

```bash
python3 <skill目录>/scripts/mutation_verify.py \
    --tcl <该样本线的 hector_tcl，run目录深度下的副本> \
    --candidate_rtl <output_dir>/<role>/mutation/<role>_mut_<signal>_v0.sv \
    --log_dir <output_dir>/<role>/mutation_runs/<role>_mut_<signal>_v0 \
    --timeout <timeout_sec> \
    --workers <workers> \
    [--evolution_target <该样本线 evolution_target，若有>]
```

输出 JSON：
```json
{"status": "VERIFICATION FAILED", "log_path": "...", "traces_dir": "...", "case_name": "..."}
```

`status` 取值（**5 种，比 hw-cbmc 场景多一种**）：

| status | 含义 | hw-cbmc 场景的对应概念 |
|---|---|---|
| `VERIFICATION SUCCESSFUL` | 所有 lemma PROVEN | `VERIFICATION SUCCESSFUL` |
| `VERIFICATION FAILED` | 至少一个 lemma 找到确凿反例 | `VERIFICATION FAILED` |
| `VERIFICATION INCONCLUSIVE` | **hector 特有**：至少一个 lemma 停留在 `inconcl`（求解器未在资源限制内收敛，既非证明也非反例），且没有任何 lemma 是 `failed` | 无对应概念 |
| `EXECUTION TIMEOUT` | 进程级超时被杀 | `EXECUTION TIMEOUT` |
| `OTHER ERROR` | 编译失败等非验证语义的执行错误 | `OTHER ERROR` |

#### 3.2 INCONCL 状态处理（hector 场景新增，MUST 显式处理，不得归并到 PASS 或 FAIL）

`inconcl` 不是"还在跑"的中间态（执行已经结束），也不是覆盖率缺口的信号——它单纯意味着这次 hector 调用没有给出确定性结论。处理方式按所在阶段区分：

**Step 3.3（插 bug，预期 FAIL）：**
- `VERIFICATION FAILED` → 进入 Step 4（按预期触发）
- `VERIFICATION SUCCESSFUL` 或 `VERIFICATION INCONCLUSIVE` → 视为同一类"未能确认 bug 已触发"：
  → 更换 bug 类型重试，最多 2 次
  → 仍无法得到 FAILED → 标记为 `blind_spots`，跳过（若是 INCONCLUSIVE 导致跳过，在 `blind_spots` 记录中注明 `"reason": "inconclusive after retries, not confirmed undetectable"`，与"PASS 说明 bug 确实无效"的语义区分开）

**Step 4.5（验证修复版本，预期 PASS）：**
- `VERIFICATION SUCCESSFUL` → `final_status = REPAIRED`，跳出循环
- `VERIFICATION FAILED` → `repair_idx += 1`，继续下一轮修复
- `VERIFICATION INCONCLUSIVE` → **同样 `repair_idx += 1`，继续迭代**，不得将 INCONCLUSIVE 计为修复成功。若日志中能解析出部分 lemma 已 PROVEN（例如 `result_eq` PROVEN 但 `except_eq` INCONCLUSIVE），可在 `signal_mapping`/`probe_summary` 中记录这一部分信息用于下一轮修复参考，但 `final_status` 不得置为 `REPAIRED`
- 若 `repair_idx` 达到 `max_repair` 时最后一次状态是 INCONCLUSIVE（而不是确凿的 FAILED）：`final_status = "INCONCLUSIVE"`（**第三种终止态**，与 `REPAIRED`、`TIMEOUT` 并列，在 `probe_summary` 中如实记录，不得归并为 `TIMEOUT`）

#### 3.3 反例与逐级信号 trace 解析

`mutation_verify.py` 失败时产出的 `traces_dir` 下包含（沿用 `evo-hector-verification` 已有的 `_extract_failed_traces` 机制，原样复用，不需要重新实现）：

```
traces_dir/
├── trace_<lemma>.txt          # 结构化输入反例（simcex -txt）
├── wave_<lemma>.fsdb          # 波形（Verdi）
```

此外 `log_path` 指向的完整执行日志中包含 `simcex <lemma> -print` 的**全部内部信号 dump**（不仅是顶层端口，含 `testbench.impl.<top>.<内部信号路径>` 逐级展开），用 `@@@SIMCEX_BEGIN <lemma>@@@` ... `@@@SIMCEX_END <lemma>@@@` 包裹。

**定位 bug 的方法（替代 hw-cbmc 场景下的 `grep "Violated property"` / `grep "State [0-9]"`）：**

1. 从 `log_path` 中按 `@@@SIMCEX_BEGIN ... @@@SIMCEX_END` 提取该 lemma 的完整内部信号 dump。
2. 按照 1.5 节建立的逻辑锥驱动链顺序（Stage0 → Stage1 → ... → 输出），逐级比较 **C model 侧（spec）的预期值** 与 **RTL 侧（impl）实际内部信号值**。
3. 第一个出现数值偏差的信号，就是 bug 注入点在驱动链上最早暴露的位置——结合 `[BUG_X]` 标记反查，确认是哪一个注入点导致了这里的偏差（可能不是字面上离这个信号最近的那个 BUG 标记，需要按驱动方向回溯）。
4. 这正是 dotp4 实际调试过程中使用的方法（手工对比 `Hector::printf` 打印值与 RTL `simcex -print` 内部信号，定位到 `rounded_man[51:0]` 应为 `rounded_man[52:1]` 这一具体 bug），现在通过 `simcex -print` 的完整 dump 自动获得同等信息，不需要再手动插 `Hector::printf`。

**没有 "State N" / cycle 编号的概念**：hector 证明的是组合逻辑等价性（一次性 phase 0/phase 1 模拟，不是 cycle-by-cycle 的 bounded model check）。timeframe 字段固定记为 `0`（组合逻辑场景），critical_path 的"层级"用 1.5 节的 Stage 编号代替 State 编号。

---

### 4. Self-Play 修复策略

修复循环中同时做两件事：**验证静态映射** + **补全动态信息**

- **验证静态映射**：从 trace 对比确认 C 表达式 ↔ RTL 逻辑块的对应是否正确
- **补全 critical_path**：从 3.3 节的逐级信号比对确认实际驱动链与首个分歧点
- **发现 blind_spots**：插 bug 后验证仍 PASS（或多次重试后仍 INCONCLUSIVE 未确认触发）的信号

## Execution Policy: Stateless & Fresh Start

1. **严禁依赖上下文**：将本次执行视为全新的会话
2. **强制重读**：必须重新读取所有相关输入文件
3. **以文件系统为准**：所有判断基于本次读取的文件内容
4. **严禁修改原始文件**：变异和修复文件只写入 `output_dir/<role>/mutation` 或 `output_dir/<role>/repair`（`<role>` 为 `mul` 或 `fma`）；**hector TCL 与 wrapper 文件在任何步骤下都不得被修改**，唯一允许写入的 RTL 是 Step 1 通过 `resolve_mutable_rtl.py` 确认的、该样本线对应的那一个文件，且只能通过 `mutation_verify.py` 间接地、临时地写入（验证完成后自动还原）
5. **分步修改大文件**：修改密集时，必须拆分为多个小步骤

## Inputs

本 Skill 这一轮的设计目标是 **dotp4（4 路点积累加器）** 这类多路累加结构，但当前没有同结构的已验证 N 版本 RTL 可作为 mutation 样本，因此改为：按 Stage 相似度，分别借用结构最匹配的现成 FP32 基础算子（mul、FMA）作为 mutation 样本，标定"插 bug → hector 反例分析 → 修复"这条 self-play 链路本身的可靠性，并提取可复用的经验与（部分）逻辑锥。每条样本线各自独立跑一遍 Step 1-5，Step 6 合并产出。

| Stage 覆盖范围 | 样本 | 理由 |
|---|---|---|
| Stage0（解包/分类）、Stage1（乘法精度处理）、Stage5（规格化舍入） | **mul** | 结构直接对应，单路乘法+单路舍入逻辑与 dotp4 这三层一致 |
| Stage2（对齐）、Stage4（符号判定）——**仅单路场景**，无法覆盖"多路同时对阶""多路精确抵消为 ±0" | **FMA** | FMA 自带对阶（`exponent_difference`/`addend_shamt`）与符号判定（`effective_subtraction`/`final_sign`）逻辑，是现成样本里唯一具备这两层结构的 |
| Stage3（规约求和）、Stage2/4 的**多路**场景（如 dotp4 实测出现过的 4 路同号溢出、多路精确抵消为 ±0） | **无样本覆盖** | mul/add/FMA 均不存在多路同时累加的结构，不强行搭建模拟壳体（成本与新写一个小模块相当，本轮不做）。这部分仅以经验形式记录在设计参考文档中（见 Step 6），不在本 Skill 的动态探测范围内 |

| Input             | Type         | Description                                                                 | Example |
|:-------------------|:-------------|:------------------------------------------------------------------------------|:--------|
| `mutation_samples` | list[object] | 本轮要跑的样本列表，**固定为 2 个元素**：`role: "mul"` 和 `role: "fma"`，每个元素结构同下表 | 见下 |
| `output_dir`        | string       | 输出目录（两条样本线共用一个根目录，各自的中间产物落在子目录下） | `log/dotp4_fp48_probe` |
| `timeout_sec`       | int          | 单次 hector 验证超时时间（秒），默认 3600 | `3600` |
| `workers`           | int          | 单次 hector 验证的并行 worker 数，默认 16 | `16` |
| `max_repair`        | int          | **每个变异版本最大修复迭代次数，默认 2**（本轮目的是标定 self-play 链路本身是否可靠，不要求一定 REPAIRED；2 轮内查不出来本身也是有效结论，记录即可，不再继续迭代） | `2` |

`mutation_samples` 中每个元素的结构：

| 字段 | Type | Description | Example |
|:---|:---|:---|:---|
| `role` | string | `"mul"` 或 `"fma"`，决定本条样本线对应 Step 3.1 哪个维度的参考案例 | `"mul"` |
| `cmodel_dir` | string | 该样本的 cmodel 目录 | `fp32_mul/formal/spec` |
| `rtl_dir` | string | 该样本的 RTL 目录 | `fp32_mul/formal/rtl` |
| `hector_tcl` | string | 该样本的 hector 验证 TCL 脚本路径（**必须是位于实际 run 目录深度的副本**，见 0 节） | `fp32_mul/formal/run/run_xxx/verify.tcl` |
| `evolution_target` | string，可选 | 仅当该样本的可变异 RTL 文件位于 `third_party/` 路径下时需要（典型场景：add16→dotp4_fp48 演进，N 版本计算单元是 `third_party/cvfpu/fpnew_fma.sv`）。传文件 basename，会覆盖 `resolve_mutable_rtl.py` 默认的 third_party 排除规则，使该文件被正确识别为可变异目标，而不是被误判为不可触碰的库文件。不填则按默认规则处理（third_party 下一律不可变异） | `fpnew_fma.sv` |

## Outputs

```
output_dir/
├── cmodel_rtl_map.json              ← Step 6 合并两条样本线后的完整 C-RTL 映射表
├── mul/
│   ├── mutable_rtl.json             ← resolve_mutable_rtl.py 对 mul 样本的判定结果
│   ├── mutation/
│   │   ├── mul_mut_<signal>_v0.sv
│   │   └── ...
│   ├── repair/
│   │   ├── mul_mut_<signal>_r1.sv
│   │   └── ...
│   └── mutation_runs/
│       ├── mul_mut_<signal>_v0/     ← mutation_verify.py 单次调用的完整日志+trace
│       │   ├── run/                  ← hector run 目录（vcst_rtdb 等）
│       │   └── ...
│       └── ...
└── fma/
    ├── mutable_rtl.json             ← resolve_mutable_rtl.py 对 fma 样本的判定结果
    ├── mutation/
    │   ├── fma_mut_<signal>_v0.sv
    │   └── ...
    ├── repair/
    │   ├── fma_mut_<signal>_r1.sv
    │   └── ...
    └── mutation_runs/
        └── ...
```

### cmodel_rtl_map.json 完整格式

```json
{
  "module": "<mod>",
  "covered_ports": ["result_o", "status_o"],
  "blind_spots": ["internal_signal_x"],

  "interface_mapping": [
    {
      "c_param":   "a0",
      "c_type":    "uint64_t",
      "rtl_port":  "a0_i",
      "rtl_width": "[47:0]",
      "direction": "input",
      "source":    "static"
    }
  ],

  "computation_mapping": [
    {
      "c_expr":       "manual_mul(ma, mb)",
      "c_variables":  ["ma", "mb"],
      "rtl_signal":   "prod0",
      "rtl_location": "assign prod0 = PROD_W'(m_a0) * PROD_W'(m_b0)",
      "rtl_width":    "[79:0]",
      "source":       "static",
      "verified":     true,
      "verified_by":  "BUG_1 (mul width truncated) 触发 result_eq FAILED，trace对比定位到 prod0"
    }
  ],

  "control_flow_mapping": [
    {
      "c_condition":   "ua[i].is_nan || ub[i].is_nan",
      "c_branch":      "NaN 快速通道",
      "rtl_signal":    "any_nan",
      "rtl_construct": "always_comb 中 nan_a0 | nan_b0 | ...",
      "source":        "static",
      "verified":      true,
      "verified_by":   "BUG_2 (逻辑运算取反) 触发 result_eq FAILED"
    }
  ],

  "timing_mapping": [],

  "cone_of_influence": [
    {
      "output_signal": "result_o",
      "extracted_from": "dotp4 (target module itself)",
      "cone": [
        "a0_i,b0_i,...,a3_i,b3_i → [Stage0 unpack] → m_aX,e_aX,s_aX",
        "m_aX,m_bX → [Stage1 multiply] → prod0..3",
        "prod0..3 → [Stage2 align] → aligned0..3",
        "aligned0..3 → [Stage3 reduce] → sum_unsigned",
        "sum_unsigned → [Stage4 sign resolve] → abs_sum, final_sign",
        "abs_sum → [Stage5 normalize+round] → result_o"
      ],
      "depth": 5,
      "source": "static",
      "verified": true
    },
    {
      "output_signal": "result_o",
      "extracted_from": "mul (substitute sample, see Inputs table — structure not guaranteed to match dotp4's actual Stage2/3/4)",
      "cone": [
        "a_i,b_i → [unpack] → mantissa_a,mantissa_b,exponent_a,exponent_b",
        "mantissa_a,mantissa_b → [multiply] → product",
        "product,exponent_a,exponent_b → [normalize+round] → result_o"
      ],
      "depth": 2,
      "source": "static",
      "verified": false
    }
  ],

  "signal_mapping": [
    {
      "rtl_signal":    "rounded_man",
      "rtl_width":     "[52:0]",
      "rtl_type":      "wire",
      "c_variable":    "rounded_man_53",
      "timeframe":     0,
      "logic_type":    "combinational",
      "critical_path": "abs_sum → norm_mantissa → rounded_man → result_o",
      "source":        "dynamic",
      "verified":      true
    }
  ],

  "probe_summary": [
    {
      "signal":          "rounded_man",
      "bugs_injected":   3,
      "bug_dims":        ["计算逻辑", "控制流", "逻辑锥"],
      "static_verified": 3,
      "repair_iters":    2,
      "final_status":    "REPAIRED"
    }
  ]
}
```

**字段说明：**
- `source: "static"`：静态分析建立，等待动态验证
- `source: "dynamic"`：动态探测获得，静态分析无法获得
- `verified: true`：已被 hector 验证行为确认（来自 `VERIFICATION FAILED` 时的 trace 对比，或最终 `VERIFICATION SUCCESSFUL` 时的整体确认）
- `verified: false`：静态分析推断，hector 未覆盖
- `final_status` 三态：`REPAIRED` / `TIMEOUT` / `INCONCLUSIVE`（最后一种为 hector 场景新增，见 3.2 节）

## Workflow

**总体编排**：本轮 `mutation_samples` 固定包含 2 个元素（`role: "mul"`、`role: "fma"`）。Step 1-5 对每个样本元素**各自独立**完整执行一遍（互不干扰，写入各自的子目录），Step 6 汇总时将两条样本线的产出合并为一份 `cmodel_rtl_map.json`，并补充 Stage3、Stage2/4-多路场景的经验记录（这部分没有样本覆盖，直接以文字形式写入，不经过 Step 1-5 的动态探测流程）。

### Step 1: 环境校验与准备
对 `mutation_samples` 中的每个样本元素：
1. 验证该样本的 `cmodel_dir`、`rtl_dir` 存在且可读，验证 `hector_tcl` 存在且可读
2. 创建 `output_dir/<role>/`、`output_dir/<role>/mutation`、`output_dir/<role>/repair`、`output_dir/<role>/mutation_runs` 目录
3. 调用 `scripts/resolve_mutable_rtl.py`，确认该样本的 `mutable_rtl` 恰好为一个文件，写入 `output_dir/<role>/mutable_rtl.json`；若不是恰好一个，TERMINATE 并报告（指明是哪个 `role` 出的问题）
4. 任一样本的任一检查失败则 TERMINATE（两条样本线没有部分执行的意义，校验阶段就要求两者都准备完整）

### Step 2: 静态分析建立初始映射框架 (Static Analysis)
对每个样本元素分别执行。所有条目初始标记 `source: "static"`，`verified: false`

2.1 深度阅读 C model（hector wrapper 的 `Hector::registerInput/registerOutput` + 计算逻辑）：
    - 提取 `registerInput`/`registerOutput` → 建立 `interface_mapping`
    - 识别是否存在 `_1r`/`_2r` 后缀变量；若完全没有，`timing_mapping` 留空，不视为缺失
    - 识别控制流条件及各分支计算逻辑 → 建立 `control_flow_mapping` 初始版本
    - 识别关键计算表达式 → 建立 `computation_mapping` 初始版本

2.2 深度阅读 `mutable_rtl.json` 指向的那一个 RTL 文件（**不读 wrapper、不读 third_party 文件**）：
    - 提取端口声明
    - 识别 `always_ff`（若有）/ `always_comb` / `assign`
    - 识别 `case`/`if-else` 控制流

2.3 建立逻辑锥映射 (Cone of Influence)：
    对每个输出端口，递归追踪完整驱动锥，直到输入端口为止，记录驱动链层级（depth）
    → 建立 `cone_of_influence`

2.4 收集信号候选列表：
    - 从逻辑锥里识别关键中间节点

### Step 3: Datapath Bug 注入 (Datapath Mutation)

**本轮固定对每条样本线（mul / FMA）各执行一次"插 3 个 bug"（不是对每个候选信号都跑一轮）**，3 个 bug 分别对应下表的维度 A/B/C 之一。`role: "mul"` 的样本线只做维度 A、B（mul 没有对阶/符号判定结构，不勉强凑维度 C）；`role: "fma"` 的样本线只做维度 C（FMA 已经在 Stage2/Stage5 维度上和 mul 重叠，本轮不重复消耗 FMA 样本去做 A/B，专注验证 mul 覆盖不到的维度 C）。

3.1 基于逻辑锥选择注入点：

**以下案例均来自 dotp4 实际调试中发现的真实 bug，仅用于说明"这一类问题长什么样"，帮助判断在当前样本（mul 或 FMA）里该往哪类信号去找注入点。案例中的具体信号名、文件、代码不要求在 mul/FMA 里有同名或同结构的对应——agent 必须基于本次 Step 2.3 对 mul/FMA 实际产出的 cone_of_influence，自主判断这一类问题在当前样本里最可能出现的位置，自主选定要修改的那一行。**

| 维度 | 适用样本 | 案例（来自 dotp4，仅供理解问题类型，不规定具体改哪一行） |
|---|---|---|
| **A：位宽/精度处理类** | mul | `prod0 = m_a0 * m_b0` 未显式扩展到目标位宽（应为 `prod0 = PROD_W'(m_a0) * PROD_W'(m_b0)`），依赖隐式位宽推断在某些综合/验证工具上下文里被截断为操作数原始位宽而非乘积所需的完整位宽。→ 在 mul 的乘法主信号（C 模型与 RTL 中对应尾数相乘的那个表达式）附近寻找类似的隐式位宽依赖点。 |
| **B：舍入位提取窗口类** | mul | `rounded_man[51:0]` 直接截取，把 round_bit 误当成尾数最低位；正确做法是先 `(rounded_man >> 1)` 剥离 round_bit、再 `+ round_up`，不能颠倒顺序（先加再截取会让 round_up 产生的进位无法传播到真正的尾数位）。→ 在 mul 的舍入/规格化输出信号附近寻找类似的位窗口提取或"先加后截 vs 先截后加"顺序问题。 |
| **C：对阶/符号判定类** | FMA | 累加宽度系数推导错误（如 dotp4 中 `SUM_W = ALIGN_W + 2` 这类需要预留进位余量的系数，若漏算或算错会导致符号判定错误甚至最终结果符号取反）；以及规格化指数偏移常数计算错误（如 `norm_exp` 公式里的固定偏移量算错 1～2，这类常数通常来自多个 bias 量的代数运算，容易在推导时漏一项或算错符号）。→ 在 FMA 的 `exponent_difference`/`addend_shamt`/`final_sign`/`tentative_sign` 等对阶与符号判定相关信号附近寻找类似的宽度系数或符号推导问题。**注意**：FMA 仅有单路加数，这里只能验证"算法层面的宽度/偏移系数是否推导正确"这一类问题，不能验证"多路同时对阶""多路精确抵消为 ±0"（dotp4 中真实出现过、由 4 路同时累加触发的符号判定问题）——后者没有任何现成样本可覆盖，归入 Stage3/Stage2-4-多路场景的经验清单，不在本轮验证范围内。 |

3.2 生成变异 RTL：
```bash
cp <mutable_rtl_path> <output_dir>/<role>/mutation/<role>_mut_<signal>_v0.sv
# 注入 2-3 个 bug（mul 样本线注入维度A+B共2个，fma 样本线注入维度C共1个；
# 若该样本线的逻辑锥里能找到同一维度的多个独立信号，也可以在同一维度下
# 选 2 个不同信号注入，凑满该样本线允许的 bug 数量，但不得跨维度注入
# 该样本线不适用的维度），标记 // [BUG_1] was: <原始代码> | dim: <维度>
```

3.3 执行初始验证（预期 FAIL）：
```bash
python3 <skill目录>/scripts/mutation_verify.py \
    --tcl <该样本线的 hector_tcl> \
    --candidate_rtl <output_dir>/<role>/mutation/<role>_mut_<signal>_v0.sv \
    --log_dir <output_dir>/<role>/mutation_runs/<role>_mut_<signal>_v0 \
    --timeout <timeout_sec> --workers <workers> \
    [--evolution_target <该样本线 evolution_target，若有>]
```
按 3.2 节判断结果（**5 态判断，INCONCL 处理见 3.2 节，不得跳过**）。

### Step 4: Self-Play 修复循环 + 动态信息提炼
（同时完成：验证静态映射 + 补全动态信息。**对每条样本线（mul、fma）各自独立执行本 Step**，互不共享 `repair_idx` 或修复产物。）

初始化（以下以 `<role>` 代指当前正在处理的样本线，即 `mul` 或 `fma`）：
```
current_rtl = <output_dir>/<role>/mutation/<role>_mut_<signal>_v0.sv
current_log = <output_dir>/<role>/mutation_runs/<role>_mut_<signal>_v0/ 下的 log_path
repair_idx  = 1
```

LOOP: while `repair_idx <= max_repair`（**本轮 `max_repair` 默认 2，标定用途，不要求一定 REPAIRED**）

4.1 分析失败日志（按 3.3 节方法，**不再使用 `grep "Violated property"`/`"State [0-9]"`**）：
    - 从 `@@@SIMCEX_BEGIN...@@@SIMCEX_END` 提取全量内部信号 trace
    - 按逻辑锥驱动链顺序对比 spec 期望值与 impl 实际值，定位首个分歧信号

4.2 验证静态映射 + 定位 bug：
    - 从首个分歧信号反向追溯，结合 `[BUG_X]` 标记确认维度
    - 静态映射正确 → `verified: true` + `verified_by`
    - 静态映射有误 → 修正 `computation_mapping`/`control_flow_mapping` 对应条目

4.3 补全动态信息：
    - `timeframe` 固定为 `0`（组合逻辑场景）
    - 更新 `critical_path`（来自 4.1 的驱动链定位）
    - 更新 `logic_type`

4.4 生成修复版本：
```bash
cp current_rtl <output_dir>/<role>/repair/<role>_mut_<signal>_r<idx>.sv
# 修复定位到的 bug：[BUG_X] → [FIXED_X] restored: <原始代码>
```

4.5 执行验证：
```bash
python3 <skill目录>/scripts/mutation_verify.py \
    --tcl <该样本线的 hector_tcl> \
    --candidate_rtl <output_dir>/<role>/repair/<role>_mut_<signal>_r<idx>.sv \
    --log_dir <output_dir>/<role>/mutation_runs/<role>_mut_<signal>_r<idx> \
    --timeout <timeout_sec> --workers <workers> \
    [--evolution_target <该样本线 evolution_target，若有>]
```

4.6 判断结果（**5 态判断，按 3.2 节"Step 4.5"分支处理，INCONCL 视同 FAILED 继续迭代，不得提前判定成功**）：
    - `VERIFICATION SUCCESSFUL` → `final_status = REPAIRED`，break
    - `VERIFICATION FAILED` 或 `VERIFICATION INCONCLUSIVE` → `repair_idx += 1`，继续
END LOOP

超时/耗尽处理：
- 最后一次是 `EXECUTION TIMEOUT` → `final_status = TIMEOUT`
- 最后一次是 `VERIFICATION INCONCLUSIVE`（从未出现过确凿 FAILED 之外的收敛）→ `final_status = INCONCLUSIVE`
- 从已有日志提炼部分动态信息，继续下一个候选信号

### Step 5: 汇总更新映射框架 (Mapping Consolidation)

对每条样本线、其涉及的每个候选信号，分别执行：
1. 更新该样本线的 `covered_ports` / `blind_spots`
2. 将动态确认的 `signal_mapping` 条目标记 `source: "dynamic"`
3. 将静态映射中已验证的条目标记 `verified: true` + `verified_by`
4. 将静态映射中未被验证覆盖的条目保留但标记 `verified: false`
5. 更新 `probe_summary`：`static_verified`、`repair_iters`、`final_status`（三态之一）

### Step 6: 汇总输出 (Output Generation)

1. **合并两条样本线的产出**：将 `role: "mul"` 和 `role: "fma"` 各自的 `interface_mapping`/`computation_mapping`/`control_flow_mapping`/`cone_of_influence`/`signal_mapping`/`probe_summary` 条目合并进同一份顶层数组，每条记录已经在 Step 2-5 中标注了来源（`cone_of_influence` 的 `extracted_from` 字段、`probe_summary` 的 `signal` 字段可结合 `role` 前缀区分，如 `"mul:product"`、`"fma:exponent_difference"`）。

2. **补充无样本覆盖部分的经验记录**：新增一个顶层字段 `uncovered_dimensions`（**仅文字记录，不经过 Step 1-5 的动态探测，不是 `verified` 概念适用的范围**），列出 Stage3（规约求和）以及 Stage2/Stage4 的多路场景（多路同时对阶、多路精确抵消为 ±0）这些当前没有任何样本能覆盖的部分，内容来自 dotp4 实际调试中已确认的真实教训，格式：

```json
"uncovered_dimensions": [
  {
    "dimension": "Stage3 多路规约求和的宽度系数",
    "no_sample_reason": "mul/add/FMA 均不存在多路同时累加的结构",
    "known_lesson": "N 路累加最坏情况需要 ALIGN_W + ceil(log2(N)) 位才能避免同号溢出截断（dotp4 实测：4路同号累加从 ALIGN_W=92 扩到 SUM_W=94 才解决符号判定错误）",
    "applies_to": "任何 N>=2 路并行累加后做统一规格化的设计"
  },
  {
    "dimension": "多路精确抵消为 ±0 的符号判定",
    "no_sample_reason": "mul/add/FMA 均只有单一加数或单一乘积，不存在多个独立项精确抵消为零的场景",
    "known_lesson": "基于符号-量值表示的逐步累加器（如反复执行同号取加、异号取较大者减较小者）在多步精确抵消为零时，最终符号位不可靠，不能直接用最后一次累加操作的符号位代表整体结果符号；应使用补码表示的天然符号位（补码 0 的符号位恒为 0），或在结果为零时显式按 IEEE 754 舍入模式规则强制符号（非 RDN 模式下为 +0）",
    "applies_to": "任何 N>=2 路的有符号累加器，尤其是输入可能恰好相互抵消的场景"
  }
]
```

3. 将完整映射信息（含合并后的各 mapping 数组与 `uncovered_dimensions`）写出 `output_dir/cmodel_rtl_map.json`

## Constraints

### 执行顺序
**MUST** 严格按照 `Step 1 → Step 2 → Step 3 → Step 4 → Step 5 → Step 6`

### 访问权限
| 路径 | 权限 |
|:-----|:-----|
| 每条样本线的 `cmodel_dir` 目录 | 只读 |
| 每条样本线的 `rtl_dir` 目录 | 只读 |
| 每条样本线的 `hector_tcl` 文件 | **只读，永不修改** |
| hector wrapper 文件（各样本线 `<role>/mutable_rtl.json` 中 `excluded` 列出的 wrapper 文件） | **只读，永不修改** |
| `third_party/` 下任何文件 | **只读，永不修改** |
| `output_dir/<role>/mutation/*` | 读写 |
| `output_dir/<role>/repair/*` | 读写 |
| `output_dir/<role>/mutation_runs/*` | 读写（由 `mutation_verify.py` 管理） |
| `output_dir/cmodel_rtl_map.json` | 读写（Step 6 合并产出） |
| `output_dir/<role>/mutable_rtl.json` | 读写 |
| 其他任何路径 | **禁止** |

### 核心约束
- **禁止**修改 `cmodel_dir` 或 `rtl_dir` 下的任何原始文件
- **禁止**修改任何 hector TCL 或 hector wrapper 文件，即使是临时调试目的
- 每个变异版本恰好注入 **3 个** bug，覆盖不同映射维度
- **禁止**跳过 Step 2 的静态分析直接插 bug
- **禁止**修复失败后直接停下，必须迭代到 `max_repair` 上限
- **禁止**将 `VERIFICATION INCONCLUSIVE` 归并为 `VERIFICATION SUCCESSFUL`（视为修复成功）或归并为 `VERIFICATION FAILED`（计入插 bug 成功触发）——必须按 3.2 节区分处理
- 静态映射条目未经动态验证的必须保留 `verified: false`，不得标记为 true
- 纯组合逻辑模块的 `timing_mapping` 留空是预期行为，不得为了"补全"而虚构时序映射条目

## Usage Example

```
调用 evo-mutation SKILL
mutation_samples:
  - role:        "mul"
    cmodel_dir:  fp32_mul/formal/spec
    rtl_dir:     fp32_mul/formal/rtl
    hector_tcl:  fp32_mul/formal/run/run_mul/verify_mul.tcl
  - role:        "fma"
    cmodel_dir:  fp32_fma/formal/spec
    rtl_dir:     fp32_fma/formal/rtl
    hector_tcl:  fp32_fma/formal/run/run_fma/verify_fma.tcl
output_dir:    log/dotp4_fp48_probe
timeout_sec:   3600
workers:       16
max_repair:    2
```