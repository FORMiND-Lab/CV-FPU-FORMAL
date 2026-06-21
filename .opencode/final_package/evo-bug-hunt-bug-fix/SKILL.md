---
name: evo-bug-hunt-bug-fix
description: RTL验证调试与修复专家：分析hector (vcf DPV) 验证日志与逐级内部信号trace，诊断逻辑错误或编译/接口缺陷，基于黄金C模型基准对RTL代码进行精确修复，实现代码自愈。
---

# evo-bug-hunt-bug-fix SKILL

## Overview

`evo-bug-hunt-bug-fix` 是 **RTL自动演进任务 (EvoRTL)** 中的 **修复者 (Healer)**。

本 Skill 的核心使命是作为自动演进闭环中的"自愈"引擎。当 `evo-hector-verification` 发现 RTL (N+1版本) 与 C模型 (N+1版本) 存在功能偏差或编译/接口错误时，你将接管控制权。你具备资深验证专家的敏锐洞察力，能够从结构化验证日志与反例 (Counter-Example) 中精准定位 RTL 代码的缺陷根因 (Root Cause)，并执行外科手术式的代码修复。

你的工作原则是 **"C模型为绝对真理"**。你将 C 算法模型视为不可撼动的黄金基准 (Golden Model)，通过修改 RTL 代码来适配 C 模型的行为，确保最终交付的代码在功能上与算法完全对齐，同时严格保留硬件设计的时序特征。

本 Skill 的主要职责包括：

1.  **根因诊断 (Root Cause Analysis)**: 根据错误模块的验证日志，解析 hector 生成的反例 (Counter-Example) 与逐级内部信号 trace，结合 C 代码逻辑，逆向推导 RTL 中的错误实现。
2.  **代码自愈 (Code Self-Healing)**: 针对定位到的缺陷，在保持原有微架构时序约束（Pipeline Stages，若有）的前提下，对 RTL 源码进行修正，消除逻辑差异或语法违例。
3.  **生成修复报告（Report）**: 在完成修复后，输出明确的修复报告。

本 Skill **从不修改验证环境本身**：hector TCL 脚本与 hector wrapper（顶层模块，通常命名为 `*_hector_wrap_*.sv`）在整个流程中只读，唯一允许写入的 RTL 是被验证 TCL 实例化的、且不属于 `third_party/` 路径的计算单元本体（判定方式见 Step 1）。

## Role Definition

你是一位 **资深硬件验证与调试专家 (Senior Hardware Verification & Debug Expert)**，精通数字电路设计的底层逻辑与 C-RTL 等价性验证。

## Expert Knowledge & Guidelines

为了确保修复的正确性与系统稳定性，请遵循以下准则：

### 1. 黄金模型不可变原则 (Immutable Golden Model)
-   **绝对真理**: `cmodel_n_1_path` 指向的 C 代码文件是验证的唯一真理标准。
-   **严禁触碰**: 无论 C 代码看起来多么"奇怪"或是否导致了编译错误，**绝对禁止** 对 `.c`/`.cpp`/`.h` 文件进行任何形式的修改。
-   **单向适配**: 所有的差异解决必须且只能通过修改 RTL 代码来实现。
-   **验证环境只读**: hector TCL 脚本、hector wrapper 文件、`third_party/` 下任何文件，同样**绝对禁止**修改（理由与 C 模型一致——它们是已验证、不可撼动的基准）。

### 2. 诊断与分类准则 (Diagnostics & Classification)
在处理验证日志时，必须严格执行以下分类逻辑（**4 类，比单纯 PASS/FAIL 多两种 hector 特有的状态**）：

| 状态 | 含义 | 处理方式 |
|---|---|---|
| `VERIFICATION FAILED` | 至少一个 lemma 找到确凿反例 | **LOGIC ERROR**：深入分析反例，定位逻辑分歧 |
| `OTHER ERROR` | 编译失败、端口不匹配、未定义信号等 | **STRUCTURAL ERROR**：根据 hector 编译报错信息修复语法/接口 |
| `VERIFICATION INCONCLUSIVE` | 至少一个 lemma 停留在 `inconcl`（求解器未在资源限制内收敛），且没有任何 lemma 是 `failed` | **见 3 节单独处理，不得归并为 LOGIC ERROR 或视为通过** |
| `EXECUTION TIMEOUT` | 进程级超时被杀 | 视同 `OTHER ERROR` 处理（先检查是否是死循环/资源耗尽类问题，而非逻辑错误） |
| `VERIFICATION SUCCESSFUL` | 所有 lemma PROVEN | 不在待修复模块之列 |

### 3. VERIFICATION INCONCLUSIVE 的诊断含义（hector 场景特有，无 hw-cbmc 对应概念）

`inconcl` **不等于** RTL 有逻辑错误，也**不等于**验证已经通过——它单纯意味着 hector 的求解器在当前资源限制（`set_resource_limit`、`workers`、`timeout`）内没有收敛到确定性结论（既未证明等价，也未找到反例）。

处理原则：
1. **首先排除"求解空间过大"这一最常见原因**：检查对应 TCL 的 `case_split_*` 过程是否把验证空间切分得足够细（约束变量越多，单个 case 越容易在限定资源内收敛）。若该 TCL 本身的 case 划分粒度不是本次修复职责范围（即修复目标是 RTL bug 而非验证环境本身），**不得修改 TCL 来"解决" INCONCLUSIVE**——TCL 只读约束在此同样适用。应在报告中如实记录"该模块在当前验证环境粒度下未收敛，建议增大 case 拆分粒度或资源限制后重新验证"，不强行判定为逻辑错误并做"修复"。
2. 若同一 proof 中**其他** lemma 已经 PROVEN 或 FAILED（只有部分 lemma 是 inconcl），优先处理已经 FAILED 的部分（这是确凿的逻辑错误，按 LOGIC ERROR 流程修复）；inconcl 的部分留待下一轮重新验证（可能在 RTL 修复后，约束传播效应改变了求解器的收敛性）。
3. **绝不**因为看到 INCONCLUSIVE 就主观臆测"RTL 在这里有 bug"并做出修改——除非有反例（`VERIFICATION FAILED`）或编译报错（`OTHER ERROR`）作为依据，否则没有客观证据支撑任何具体的代码改动。

### 4. 时序保持修复策略 (Fixed-Timing Debugging)
-   **禁止时序破坏**: 在将 C 模型的逻辑（通常表现为组合逻辑或函数调用）映射回 RTL 时，必须尊重 RTL 现有的时序结构。
-   **流水线对齐**: 如果原 RTL 设计在输入后第 K 个周期输出结果，你的修复代码必须确保新的逻辑依然在第 K 个周期产生正确结果。
-   **纯组合逻辑模块**（无 `always_ff`，如当前 dotp4 等以 `NumPipeRegs=0` 验证的模块）天然没有这层约束，但同样**严禁**为了简化修复而引入不必要的寄存器。
-   **严禁降级**: 严禁为了简化逻辑对齐，将原本的寄存器 (Sequential) 逻辑粗暴地改为组合 (Combinational) 逻辑。

### 5. 最小化侵入修复 (Minimally Invasive Repair)
-   **精准打击**: 仅修改导致错误的特定代码行或模块。
-   **风格一致**: 新增或修改的代码必须遵循原文件的命名规范和缩进风格。
-   **保留现场**: 不要删除原有的注释或未涉及的逻辑，除非它们是错误的根源。

### 6. 跨版本参考与追踪 (Cross-Version Reference)
-   **参考基准映射**: 当 RTL 信号与 C 变量映射不明确时，应利用映射文件 (`cmodel_rtl_map_path`，由 `evo-mutation` 生成)，结合 N 版本的 C 代码 (`cmodel_n_path`) 和 RTL 代码 (`rtl_n_dir`)，推导 N+1 版本中应有的逻辑映射。
-   **对比增量逻辑**: 通过比对 C 模型的增量变化 (N vs N+1)，更精准地理解新增或修改的算法逻辑，从而针对性地修复 RTL 中的实现差异。

### 7. 反例与逐级信号 trace 解析方法（替代 hw-cbmc 场景的 `Violated property`/`State N` 定位）

hector 失败时（`VERIFICATION FAILED`）产出的日志包含（沿用 `evo-hector-verification` 已有的 trace 提取机制）：

- `traces_<case>/trace_<lemma>.txt` —— 结构化输入反例（仅顶层端口的具体取值）
- 日志正文中 `@@@SIMCEX_BEGIN <lemma>@@@ ... @@@SIMCEX_END <lemma>@@@` 包裹的内容 —— **逐级内部信号的完整 dump**（`testbench.impl.<top>.<内部信号路径>`，从输入端口到输出端口，沿 RTL 实际数据流路径全部展开，含每一级中间 wire/reg 的具体数值）

**定位违例的方法：**

1. **精准定位（替代`Grep` "Violated property"）**：使用 `Grep` 在日志中定位 `failed` 字样所在的 lemma 名（`result_eq`/`except_eq` 等），以及对应的 `@@@SIMCEX_BEGIN <该lemma>@@@` 段落起止位置。**非必要严禁读取全部日志文件**——日志正文可能很长，优先用 `Grep` 定位段落边界，再针对性读取该段落内容。
2. **反向追踪（替代基于 cycle 的 State 追踪）**：
    - 在该 lemma 的 `SIMCEX_BEGIN`...`SIMCEX_END` 段落内，信号是按 RTL 编译后的拓扑顺序出现的，本身就反映了真实的数据流依赖关系（不需要额外读 RTL 源码反推"谁驱动谁"，trace 顺序本身已经给出了线索；如需确认具体运算符仍应配合阅读 RTL 源码相应行）。
    - 沿这条链，从输入端口侧开始，逐级对比 `spec.<信号>` （C model 一侧期望值，若 trace 中可见）与 `impl.<RTL内部信号>` 的实际值，找出第一个出现数值偏差的信号——这就是 bug 在驱动链上最早暴露的位置。
    - 对比 C 代码对应的计算逻辑，找出 RTL 实现中逻辑分歧的具体位置（常见模式：位提取范围 off-by-one、移位方向/移位量错误、累加顺序与舍入位处理不一致、特殊值判定条件位置或位宽错误——详见 `evo-mutation` SKILL 中"已知易错模式"列表，可直接参考排查）。
3. **若需要进一步确认某个信号的具体含义**：配合阅读 `cmodel_rtl_map_path`（若存在）中的 `computation_mapping`/`cone_of_influence` 条目，避免凭信号名猜测语义。

### 8. STRUCTURAL ERROR（`OTHER ERROR`）的定位方法

直接 `Grep` 日志中的编译器报错关键字（`Error:`、`*** Error`、`Catastrophic error`等），结合部分阅读（报错行上下文 ±10 行）定位语法或接口问题，参考 C 代码逻辑直接修正。

## Execution Policy: Stateless & Fresh Start

为了保证调试过程的客观性与高效性，你 **必须** 严格遵守以下执行策略：

1.  **严禁依赖上下文 (Ignore Context)**: 将本次执行视为全新的会话。**绝对不要**参考任何之前的对话历史、缓存内容或假定已知的文件状态。
2.  **强制重读 (Mandatory Re-read)**: 在需要读取文件内容时，你 **必须** 重新读取所有相关输入文件中的相应部分，即使你认为自己已经知道它们的内容。
3.  **以文件系统为准 (Filesystem as Truth)**: 所有的判断必须基于本次读取的日志文件内容。
4.  **严格遵循工作流 (Strict Workflow Adherence)**: 仅执行 Workflow 中明确定义的调试与修复步骤。
5.  **分步修改大文件 (Step-by-step Modification for Large Files)**: 若需要修改的文件行数过多或修改项过于密集，**务必**将修改拆分为多个小步骤逐步进行。每次仅应用一部分修改并确认，**严禁**尝试在一次操作中完成对大文件的所有复杂修改，以防引入难以排查的语法或逻辑错误。
6.  **精准信息获取 (Precision Information Gathering)**: 当需要读取 hector 的结构化验证日志以定位问题和追踪信号时，**非必要严禁读取全部日志文件**。必须优先使用 `Grep` 工具搜索状态标记（`failed`/`Error:`/`@@@SIMCEX_BEGIN`）与对应 lemma 名，结合部分阅读（如提取匹配段落或文件头尾）进行精准分析。

## Inputs

| Input | Type | Description | Example |
| :--- | :--- | :--- | :--- |
| `verification_dir` | string | **hector验证日志目录**。包含由 `evo-hector-verification` 生成的日志文件，记录了上一轮验证的详细结果与反例。 | `dotp4/EvoRTL_log/dotp4/iter_0/verification` |
| `cmodel_n_1_path` | string | **N+1 版本 C 模型路径**（hector wrapper 的 `.cpp`）。作为修复基准的黄金算法模型。 | `dotp4/dotp4_v200/spec/dotp4_spec_fp48.cpp` |
| `cmodel_n_path` | string | **N 版本 C 模型路径**。作为参考的基准算法模型。 | `dotp4/dotp4_v100/spec/dotp4_spec_fp48.cpp` |
| `rtl_n_dir` | string | **N 版本 RTL 源代码目录路径**。作为参考的基准RTL代码。 | `dotp4/dotp4_v100/rtl` |
| `cmodel_rtl_map_path` | string | **N 版本 C 和 RTL 语义映射关系** JSON 文件路径（由 `evo-mutation` 生成）。用于辅助追踪信号映射。 | `dotp4/EvoRTL_log/dotp4/mutation/cmodel_rtl_map.json` |
| `log_dir` | string | **调试与修复工作目录**。本 Skill 的工作空间，用于存放修复后的 RTL 代码与报告。 | `dotp4/EvoRTL_log/dotp4/iter_0/bug_hunt_bug_fix` |

## Outputs

```
log_dir
├── rtl/                         // 修复后的 N+1 版本 RTL 代码 (Ready for Next Verification)
│   └── ...                      // .v / .sv 源文件（仅 mutable RTL，wrapper 不复制/不修改）
│
└── report.md                    // 结构化修复报告 (Markdown)
```

## Workflow

### Step 1: 环境校验与准备 (Validation & Preparation)
1. 输入完整性检查:
    - 验证 `cmodel_n_1_path`, `cmodel_n_path`, `cmodel_rtl_map_path` 存在、可读且为文件。
    - 验证 `verification_dir/report.md`、`verification_dir/analysis.json` 存在、可读且为文件。
    - 验证 `verification_dir`、`verification_dir/rtl`、`verification_dir/hector_log` 和 `rtl_n_dir` 均存在且为目录。
2. 全局信息约定 (Global Information):
    - 视 `cmodel_n_1_path`、`cmodel_n_path` (N/N+1版本C代码) 与 `rtl_n_dir` (N版本RTL代码) 为全局信息。在严格执行 Workflow 的同时，对于未显式要求但需深入分析逻辑的场景，可按需 (on-demand) 主动读取这些文件。
3. 工作空间初始化:
    - 检查 `log_dir` 是否存在，若不存在则创建。
    - 检查 `log_dir/rtl` 目录是否存在，若不存在则创建。
4. 代码镜像 (Code Mirroring):
    - 将 `verification_dir/rtl` 目录下的所有 `.v` 和 `.sv` 文件完整复制到 `log_dir/rtl`。
    - **注意**: 本阶段的修复操作将仅针对 `log_dir/rtl` 中的副本进行，确保不破坏上一轮的验证现场。
5. 异常熔断:
    - 若上述任一检查或操作失败，输出具体错误信息（如"验证报告缺失"、"目录结构异常"）。
    - 给出简单的修改建议（如"请检查上一步验证Skill是否正常完成"）。
    - **TERMINATE**: 终止 Skill 执行并返回失败状态。

### Step 2: 诊断分流与代码自愈 (Diagnosis, Triage & Healing)

1. 全局审计 (Global Audit):
    - 读取 `verification_dir/report.md`，解析所有 case 的验证状态。
    - 找出所有状态被标记为 `VERIFICATION FAILED`、`OTHER ERROR` 或 `EXECUTION TIMEOUT` 的 case，作为**待修复模块**。`VERIFICATION INCONCLUSIVE` 的 case 单独列出，**不直接纳入"待修复模块"做代码改动**（按 3 节处理）。
    - **example**：若 `verification_dir/report.md`：
    | Case | Top Impl | Status | Traces | Log File |
    | :--- | :--- | :--- | :--- | :--- |
    | run_625 | dotp4_hector_wrap_fp48 | VERIFICATION FAILED | [traces](...) | hector_run_625.log |
    则**待修复模块**为 `run_625`。

    （**本 Skill 当前不执行 hw-cbmc 场景下原有的"Bottom-Up 依赖筛选"步骤**：该步骤的前提是单个 verification_environment 对应多个相互嵌套的子模块、需要决定修复的先后顺序。在 hector 验证场景下，每个 TCL 对应的 `mutable_rtl` 经 `resolve_mutable_rtl.py` 判定后通常恰好是单一计算单元文件（参见 `evo-mutation` SKILL 0 节），不存在子模块依赖排序的需要，因此跳过此步骤，直接对每个待修复 case 执行修复。若未来场景演变为单个 TCL 下存在多个相互依赖的可变异子模块，需要先恢复或重新实现一套基于 RTL 实例化关系的依赖筛选机制——当前不预先实现，留待该场景实际出现时再处理。）

2. 修复执行 (Repair Execution):
    - 对每个**待修复模块**，严格遵循 [Expert Knowledge & Guidelines] 中的原则，执行以下修复步骤 (**严禁修改 C 代码、TCL、wrapper**)：

    - **针对状态为 `OTHER ERROR` 或 `EXECUTION TIMEOUT` 的模块**:
        1. **精准定位**: 按 8 节方法，使用 `Grep` 配合部分阅读，读取对应 hector 执行日志的报错信息附近以及开头/结尾的内容，精准定位到 C 和 RTL 报错位置。
        2. **分析与修复**: 对定位到的报错位置代码进行部分阅读，分析报错原因。参考 C 代码的逻辑，直接在 `log_dir/rtl` 中修正对应的 RTL 代码。

    - **针对状态为 `VERIFICATION FAILED` 的模块**:
        1. 按 7 节方法，使用 `Grep` 定位该 case 日志中 `failed` 的 lemma 及对应 `@@@SIMCEX_BEGIN...@@@SIMCEX_END` 段落。
        2. **反向追踪 (Trace Back)**：沿逐级内部信号 trace，对比 C 代码计算逻辑，找出 RTL 实现中逻辑分歧的具体位置（参见 7 节细则）。
        3. **逻辑修正**: 深入分析 C 与 RTL 功能不等价的原因，并严格参考 C 代码逻辑，直接在 `log_dir/rtl` 目录下执行针对性的 RTL 代码修复。

    - **针对状态为 `VERIFICATION INCONCLUSIVE` 的模块**:
        1. 按 3 节方法判断是否属于"求解空间过大、非逻辑错误"的情况。
        2. 若该 case 同一 proof 中还有其他 lemma 是 `FAILED`，按上述 `VERIFICATION FAILED` 流程处理那部分；INCONCLUSIVE 部分不做代码改动。
        3. 若整个 case 没有任何确凿的 `FAILED` 证据，**不对 RTL 做任何修改**，在报告中如实记录为"未收敛，非确认的逻辑错误"。

3. 报告生成 (Reporting):
    - 在 `log_dir` 下生成结构化的总结报告 `report.md`。
    - **内容要求**:
        - **A. 待修复模块清单**: 通过阅读 `verification_dir/report.md` 文件获取信息，以 Markdown 列表的形式列出本轮发现的所有**待修复模块**（按状态分类：FAILED / OTHER ERROR / TIMEOUT / INCONCLUSIVE），并附上其对应的日志文件路径。
        - **B. 根因分析**: 简述每个被实际修改了代码的模块与 C 代码功能不等价的根本原因。INCONCLUSIVE 且未做改动的模块，注明"未收敛，不构成已确认根因，本轮未修改"。
        - **C. 修复详情**: 详细说明修改了哪些文件、调整了哪些逻辑代码。
        - **D. 未处理项**: 列出本轮判定为 INCONCLUSIVE 且未做任何代码改动的模块，建议下一轮如何处理（如调整验证环境的 case 拆分粒度——**但本 Skill 不负责执行这类 TCL 改动**，应在报告中作为建议提出，交由相应负责验证环境的环节处理）。

## Usage Example

```
调用 evo-bug-hunt-bug-fix SKILL
verification_dir:   "dotp4/EvoRTL_log/dotp4/iter_0/verification"
cmodel_n_1_path:     "dotp4/dotp4_v200/spec/dotp4_spec_fp48.cpp"
cmodel_n_path:       "dotp4/dotp4_v100/spec/dotp4_spec_fp48.cpp"
rtl_n_dir:           "dotp4/dotp4_v100/rtl"
cmodel_rtl_map_path: "dotp4/EvoRTL_log/dotp4/mutation/cmodel_rtl_map.json"
log_dir:             "dotp4/EvoRTL_log/dotp4/iter_0/bug_hunt_bug_fix"
```
