---
name: evo-rtl
description: RTL自动演进流程总控：基于基准版本(N)的C/RTL及演进后(N+1)的C代码，编排修改规划、代码实现、形式化验证（可选 hw-cbmc 或 hector 后端）及Bug修复的闭环工作流，实现RTL功能的自动化演进。
---

# evo-rtl SKILL

## Overview

`evo-rtl` 是 **RTL自动演进任务 (EvoRTL)** 的 **核心编排器 (Workflow Orchestrator)**。

它的核心目标是实现 RTL 代码从 **基准版本 (N)** 到 **演进版本 (N+1)** 的自动化迭代。基于已验证功能等价的 N 版本 C 模型与 RTL 代码，以及包含新功能的 N+1 版本 C 模型，本 Skill 通过统筹调度以下五个执行 Skill 形成完整的自动化闭环：

1.  **Mutation (变异与映射)**: 调用 `evo-mutation`，建立精确的 C-RTL 映射关系（具体样本来源由 `verification_backend` 决定，见下）。
2.  **Plan (规划)**: 调用 `evo-generate-rtl-modification-plan`，结合 C 代码变更制定详细的 RTL 修改方案。
3.  **Act (实现)**: 调用 `evo-rtl-implementation`，基于修改方案在 N 版本 RTL 上执行代码修改，生成初始 N+1 版本。
4.  **Verify (验证)**: 根据 `verification_backend` 调用 `evo-hw-cbmc-verification` 或 `evo-hector-verification`，执行形式化验证以检查新版 RTL 与 C 模型的功能等价性。
5.  **Refine (修复)**: 若验证失败，调用对应后端的 `evo-bug-hunt-bug-fix`（同一个 Skill，内部按验证日志格式自适应处理两种后端）进行故障定位与修复。

作为流程总控，`evo-rtl` **不直接修改代码**，而是负责：
*   **流程编排**: 决策流程走向（如验证失败是否继续修复、验证成功或达到最大迭代次数时终止）。
*   **后端选择**: 根据 `verification_backend` 决定调用哪一套验证 Skill 及对应的输入参数形态（两种后端的验证环境表达方式不同，见 Inputs 表）。
*   **上下文管理**: 维护各 Skill 间的输入输出一致性。
*   **资源维护**: 管理全局日志与目录结构（如 `iter_n`），确保演进过程的可追溯性。

## 两种验证后端的关键差异（影响本 Skill 多处编排逻辑）

| 维度 | `hw-cbmc` | `hector` |
|---|---|---|
| 验证环境表达方式 | **多个独立 `.c` proof 文件**的列表，每个文件对应一个独立的等价性证明目标（可以是不同模块，如 `proof_add.c`、`proof_mul.c`） | **一个 TCL 脚本**，内部通过 `case_split` 切分出多个 case（不是多个文件，是同一份验证环境内部的逻辑划分） | 
| "增量验证"的粒度 | 按 `.c` 文件（即按模块）增量重跑 | 按 hector TCL 里的具体 `case`（同一 TCL 内的子证明）增量重跑——若一次失败涉及多个 case，可以只重跑失败的那些 case，但仍是同一个 TCL，不是多个独立文件 |
| `evo-mutation` 的样本来源 | 直接使用 `verification_environment_old` 指向的 N 版本 RTL/proof 本身做 mutation | 当 N 版本 RTL 不存在同结构样本时（典型场景：从零设计的新模块），使用 `mutation_samples`（如 mul、FMA 等结构相近的现成算子）做替代标定，而非 N 版本 RTL 本身（详见 `evo-mutation` SKILL Overview） |
| 验证结果状态 | `VERIFICATION SUCCESSFUL` / `VERIFICATION FAILED` / `OTHER ERROR` / `EXECUTION TIMEOUT`（4 态） | 同上 4 态 **+ `VERIFICATION INCONCLUSIVE`**（hector 特有，求解器未在资源限制内收敛，既非证明也非反例，见 `evo-bug-hunt-bug-fix` SKILL 3 节） |

## Execution Policy: Stateless & Fresh Start

为了保证演进过程的严谨性与可追溯性，你 **必须** 严格遵守以下执行策略：

1.  **分阶段执行原则 (Staged Execution)**:
    - **MUST** 严格按照 Workflow 定义的 STEP 顺序执行。
    - **MUST NOT** 跳过任何中间步骤。例如，严禁在 Plan 阶段直接生成代码，或在 Act 阶段直接运行验证。
    - **MUST NOT** 预测执行。严禁在当前 STEP 尚未完成或校验失败时，提前开始下一 STEP 的任务。

2.  **职责隔离与子代理委托 (Separation of Concerns & Sub-Agent Delegation)**:
    - **MUST** 将具体任务委托给对应的子 Skill。
    - **MUST** 在调用每一个子 Skill（如 `evo-generate-rtl-modification-plan`, 每次循环中的验证 Skill 等）时，**启动一个全新的独立子 Agent** 来执行。严禁在当前 Agent 的同一上下文中混合执行多个 Skill，以彻底阻断上下文污染 (Context Contamination)。
    - **MUST NOT** 在本 Skill 中直接执行子 Skill 的工作（如：读取 C 代码、运行 `hw-cbmc`/`hector`、修改 `.v` 文件）。本 Skill 仅负责流程流转与结果断言。 

3.  **子代理约束下发 (Sub-Agent Constraint Promulgation)**:
    在启动子 Agent 执行任务时，**MUST** 明确向其下发以下两条全局约束：
    - **临时文件隔离**: 任何非 Skill 标准输出（如中间调试脚本、暂存缓存等）**MUST** 生成在 `log_dir/case_name/tmp/` 目录下，严禁污染主工作区。
    - **大文件渐进修改**: 在进行 RTL 源码级操作（特别是 `evo-rtl-implementation` 和 `evo-bug-hunt-bug-fix`）时，若遇行数过多或修改密集的复杂文件，**MUST** 将修改拆分为多个小步骤逐步应用并确认，**严禁** 在单次操作中强行完成大文件的批量修改，以防引入难以排查的语法或逻辑崩塌。

4.  **资源纯洁性 (Resource Purity)**:
    - **MUST NOT** 修改输入参数指定的源文件（如 `rtl_n_dir`, `cmodel_n_path`）。所有的修改只能发生在 `log_dir` 定义的工作区内。
    - **MUST NOT** 随意删除或覆盖 `iter_n` 的历史记录。每一轮迭代的现场必须被完整保留。
    - 当 `verification_backend == "hector"` 时，**MUST NOT** 修改任何 hector TCL 脚本或 hector wrapper 文件（与 `evo-mutation`/`evo-bug-hunt-bug-fix` 的只读约束一致）。

5. **RTL语法规范**
    - **MUST** 生成的RTL代码符合 `verilog-2005` 标准 和 `SystemVerilog 2017` 标准

## Inputs

| Input                      | Type           | Description                                                                 | Example                                     |
|----------------------------|----------------|-----------------------------------------------------------------------------|---------------------------------------------|
| `case_name`                | string         | 任务用例名称，用于标识当前演进任务                                          | `dotp4_fp48`                                |
| `verification_backend`     | string         | **新增**：`"hw-cbmc"` 或 `"hector"`，决定 Step 1/4 调用哪一套验证 Skill 及下方哪一组验证环境参数生效 | `"hector"` |
| `cmodel_n_path`            | string         | N版本（基准版本）C模型源代码文件路径                                        | `dotp4/fp32_fma/fma.c`                      |
| `cmodel_n_1_path`          | string         | N+1版本（目标版本）C模型源代码文件路径                                      | `dotp4/dotp4_v200/spec/dotp4_spec_fp48.cpp` |
| `cmodel_diff_path`         | string         | 描述N+1版本相对于N版本C代码改动的标准差异格式(.patch)文件路径；**当 N 版本不存在同结构 C 模型时**（典型场景：从零设计的新模块，N 版本只有结构不同的参考算子），此参数可为空，`evo-generate-rtl-modification-plan` 需改为直接基于 `cmodel_n_1_path` 独立生成方案，不依赖 diff | `dotp4/dotp4_v200/c_model_diff.patch` 或留空 |
| `rtl_n_dir`                | string         | N版本RTL源代码目录路径；**当从零设计新模块、没有 N 版本 RTL 时**，此参数指向一个空目录或占位目录，`evo-rtl-implementation` 需改为从零生成而非打补丁 | `dotp4/fp32_fma/rtl`                        |
| `verification_environment` | list[string]  **(仅 `verification_backend=="hw-cbmc"` 时使用)** | N+1版本的hw-cbmc等价性验证环境文件列表，演进后的RTL必须通过所有验证文件检查 | `["ne_dot/ne_dot_v200/cmodel/proof.c", ...]`|
| `verification_environment_old` | list[string]  **(仅 `verification_backend=="hw-cbmc"` 时使用)** | N版本hw-cbmc等价性验证环境文件列表，用于self-play阶段建立C和RTL的映射关系   | `["ne_dot/ne_dot_v100/cmodel/proof.c", ...]`|
| `hector_tcl`               | string  **(仅 `verification_backend=="hector"` 时使用)** | N+1版本的 hector 验证 TCL 脚本路径（**必须是位于实际 run 目录深度的副本**，见 `evo-mutation` SKILL 0 节），演进后的 RTL 必须通过该 TCL 内全部 case | `dotp4_fp48/formal/run/run_625/command_script_dotp4_625.tcl` |
| `run_base_dir`             | string  **(仅 `verification_backend=="hector"` 时使用)** | 传给 `evo-hector-verification` 的 run 目录父路径，**必须与 `hector_tcl` 内相对路径设计的目录深度匹配**（值的推导方法见 Step 4 第 2 步说明，不能凭经验设置固定值，需从该 TCL 实际写法反推） | `dotp4_fp48/formal/run` |
| `mutation_samples`         | list[object]  **(仅 `verification_backend=="hector"` 且 N 版本无同结构 RTL 可用时使用)** | 传给 `evo-mutation` 的替代样本列表（详见 `evo-mutation` SKILL Inputs），用于标定 self-play 链路可靠性；若 N 版本 RTL 本身就是合适的 mutation 样本（即不是从零设计的场景），此参数可省略，`evo-mutation` 直接对 N 版本本体做 mutation | 见 `evo-mutation` SKILL Usage Example |
| `evolution_target`         | string，可选  **(仅 `verification_backend=="hector"` 时使用)** | N 版本中真正要被演进的那个 RTL 文件的 basename，**仅当该文件位于 `third_party/` 路径下时必须填写**（典型场景：add16 → dotp4_fp48，N 版本计算单元是 `third_party/cvfpu/fpnew_fma.sv`，默认会被 `resolve_mutable_rtl.py` 当作不可变异的库文件误排除，必须显式声明才能被正确识别为演进目标）。若 N 版本计算单元不在 third_party 路径下，留空即可，按默认规则自动判定 | `fpnew_fma.sv` |
| `max_iteration`            | int            | 允许的最大修复迭代次数，超过此限制将终止流程并报告失败                      | `20`                                        |
| `mutation_max_iteration`  | int            | self-play阶段迭代最大次数（hw-cbmc 默认 5；hector 场景因 `evo-mutation` 标定用途，建议默认 2，详见 `evo-mutation` SKILL `max_repair` 说明） | `2`（hector）/ `5`（hw-cbmc）                |
| `timeout`                  | int            | 执行验证时的超时时间（单位为s）                                             | `3600`（hector 通常需要更长，见后续实测数据）/ `180`（hw-cbmc）|
| `thread`                   | int            | **(仅 `verification_backend=="hw-cbmc"` 时使用)** 执行hw-cbmc验证时开启的线程数 | `1`                                         |
| `workers`                  | int            | **(仅 `verification_backend=="hector"` 时使用)** 执行hector验证时的并行 worker 数 | `16`                                        |
| `log_dir`                  | string         | EvoRTL全局日志保存根目录，用于存储各阶段产生的代码、日志及报告              | `dotp4_fp48/EvoRTL_log`                     |

## Outputs
```
log_dir/case_name
├── mutation/                        // evo-mutation 模块建立的C-RTL映射与变异修复记录
│   ├── cmodel_rtl_map.json          // 完整 C-RTL 映射表
│   │                                //   hw-cbmc: 对 N 版本 RTL 本体做 mutation 的产出
│   │                                //   hector + mutation_samples: 见 evo-mutation Outputs（mul/fma 双样本线分目录 + 合并产出）
│   └── ...                          // 具体结构随 verification_backend 不同而不同，详见 evo-mutation SKILL Outputs
├── evolution_plan/
│   ├── rtl_evolution_<module_a>_plan.md   // 模块A对应的RTL修改方案Markdown文档
│   ├── rtl_evolution_<module_b>_plan.md   // 模块B对应的RTL修改方案Markdown文档
│   └── ...                                // 其他待修改模块对应的方案文档
├── rtl_implementation/
│   └── rtl/                         // 基于修改方案生成的初始N+1版本RTL代码
│
├── iter_0/                          // 第0轮迭代（初始验证与修复）
│   ├── verification/
│   │   ├── rtl/                     // 本轮用于验证的RTL快照
│   │   ├── hw_cbmc_log/             // (hw-cbmc 后端) 执行日志及结构化结果
│   │   ├── hector_log/              // (hector 后端) 执行日志及结构化结果，含 traces_<case>/
│   │   ├── report.md                // 验证结果统计报告
│   │   └── analysis.json            // 构建验证命令的信息（hw-cbmc 额外含模块依赖关系；hector 不含，见 evo-bug-hunt-bug-fix SKILL 说明）
│   │
│   └── bug_hunt_bug_fix/            // (若验证失败) 故障定位与修复结果
│       ├── rtl/                     // 修复Bug后的RTL代码（将作为下一轮验证输入）
│       └── report.md                // 失败根因分析与代码修复详情报告
│
├── iter_.../                        // 后续修复迭代（结构同上）
│
├── iter_{max_iteration}/            // 最终轮迭代
│   └── verification/                // 最后一轮验证结果
│
├── final/
│   └── rtl/                         // 最终验证通过的、功能等价的N+1版本RTL代码
│
└── tmp/                             // EvoRTL执行过程中产生的临时文件
```

## Workflow

### Step 0: 环境准备与输入检查 (Pre-check)
1. 输入合法性检查:
    - 验证 `verification_backend` 取值为 `"hw-cbmc"` 或 `"hector"`，否则记录错误并跳转至 -> [Step 5: 分支A]。
    - 验证 `cmodel_n_1_path` 存在且为文件。
    - 若 `cmodel_diff_path` 非空：验证其存在且为文件。
    - 若 `rtl_n_dir` 指向的目录非空（即非"从零设计"场景）：验证其存在且为目录。
    - **若 `verification_backend == "hw-cbmc"`**：
        - 验证 `verification_environment` 列表中的所有路径均存在且为`.c`文件。
        - 验证 `verification_environment_old` 列表中的所有路径均存在且为`.c`文件。
    - **若 `verification_backend == "hector"`**：
        - 验证 `hector_tcl` 存在且为文件（提醒：必须是位于实际 run 目录深度的副本，见 `evo-mutation` SKILL 0 节，否则后续 `resolve_mutable_rtl.py` 会报路径错误）。
        - 若提供了 `mutation_samples`：验证列表中每个元素的 `cmodel_dir`/`rtl_dir`/`hector_tcl` 均存在。
    - 验证 `max_iteration` 为非负整数。
    - 验证 `mutation_max_iteration` 为非负整数。
    - **Error Handling**: 若上述任一检查失败，记录错误信息并直接跳转至 -> [Step 5: 分支A]

2. 工作区初始化:
    - 检查 `log_dir` 是否存在，若不存在则创建。
    - 检查 `log_dir/case_name` 是否存在：
        - 若存在: 将其重命名备份（如 `case_name_backup_timestamp`），防止覆盖历史数据。
        - 创建全新的 `log_dir/case_name` 目录，确保本次运行环境纯净。
        
3. 状态转换:
    - 初始化迭代计数器 `idx = 0`。
    - 仔细阅读[Execution Policy: Stateless & Fresh Start]中的内容，并在接下来的执行过程中严格遵循其中的原则。
    - 成功完成准备工作后，进入 -> [Step 1: 建立C-RTL映射与变异修复 (Mutation)]

### Step 1: 建立C-RTL映射与变异修复 (Mutation)
1. 调用 `evo-mutation` Skill，**输入参数形态按 `verification_backend` 分支**：

    **若 `verification_backend == "hw-cbmc"`**（沿用原有方式，对 N 版本 RTL 本体做 mutation）：
    ```yaml
    - inputs:
        - cmodel_dir:         dirname(cmodel_n_path)
        - rtl_dir:            rtl_n_dir
        - output_dir:         log_dir/case_name/mutation
        - harness_list:       verification_environment_old
        - timeout_sec:        timeout
        - max_repair:         mutation_max_iteration
    - outputs:
        - cmodel_rtl_map:     log_dir/case_name/mutation/cmodel_rtl_map.json
    ```

    **若 `verification_backend == "hector"`**：
    - 若 `rtl_n_dir` 非空且本身适合做 mutation 样本（即不是"从零设计"场景，**本次 add16 → dotp4_fp48 即此情况**）：构造单元素 `mutation_samples`（`role` 填该模块名，`cmodel_dir`/`rtl_dir` 取自 `cmodel_n_path`/`rtl_n_dir`，`hector_tcl` 取自顶层输入的 `hector_tcl`，**`evolution_target` 取自顶层输入的 `evolution_target`**，若顶层未填则该元素也不填），按下方调用。
    - 若提供了顶层输入 `mutation_samples`（典型场景：N 版本无同结构 RTL，使用替代样本标定）：直接透传，此时顶层 `evolution_target` 不生效（每个样本元素自己的 `evolution_target` 字段才生效，见 `evo-mutation` SKILL Inputs）。
    ```yaml
    - inputs:
        - mutation_samples:   mutation_samples（顶层透传，或上述单元素构造结果，含 evolution_target）
        - output_dir:         log_dir/case_name/mutation
        - timeout_sec:        timeout
        - workers:            workers
        - max_repair:         mutation_max_iteration
    - outputs:
        - cmodel_rtl_map:     log_dir/case_name/mutation/cmodel_rtl_map.json
    ```

2. 结果检查:
    - 验证 `log_dir/case_name/mutation` 目录是否成功生成，且目录下存在 `cmodel_rtl_map.json` 文件。
    - **Error Handling**: 若生成失败或缺失映射文件，记录错误信息，跳转至 -> [Step 5: 分支 A]。
3. 状态转换:
    - 成功后，进入 -> [Step 2: 制定RTL修改方案]

### Step 2: 制定RTL修改方案 (Plan)
1. 调用 `evo-generate-rtl-modification-plan` Skill:
    ```yaml
    - inputs:
        - cmodel_n_path:       cmodel_n_path
        - cmodel_n_1_path:     cmodel_n_1_path
        - rtl_n_dir:           rtl_n_dir
        - cmodel_diff_path:    cmodel_diff_path  # 可能为空，见 Inputs 表说明
        - cmodel_rtl_map_path: log_dir/case_name/mutation/cmodel_rtl_map.json
        - log_dir:             log_dir/case_name/evolution_plan
    - outputs:
        - plan_dir:            log_dir/case_name/evolution_plan
    ```
2. 结果检查:
    - 验证 `log_dir/case_name/evolution_plan` 目录是否成功生成，且目录下存在非空的 `rtl_evolution_<module_name>_plan.md` 文件。
    - **Error Handling**: 若生成失败、目录不存在或目录下无有效 Markdown 方案文件，跳转至 -> [Step 5: 分支 A]。
3. 状态转换:
    - 成功后，进入 -> [Step 3: 初始RTL实现]

### Step 3: 初始RTL实现 (Act)
1. 调用 `evo-rtl-implementation` Skill:
    ```yaml
    - inputs:
        - cmodel_n_path:              cmodel_n_path
        - cmodel_n_1_path:            cmodel_n_1_path
        - rtl_n_dir:                  rtl_n_dir
        - rtl_modification_plan_dir:  log_dir/case_name/evolution_plan
        - log_dir:                    log_dir/case_name/rtl_implementation/rtl
    - outputs:
        - rtl_dir:                    log_dir/case_name/rtl_implementation/rtl
    ```
2. 结果检查:
    - 验证 `log_dir/case_name/rtl_implementation/rtl` 目录下是否生成了 `.v` 或 `.sv` 文件。
    - **Error Handling**: 若生成失败或目录为空，跳转至 -> [Step 5: 分支 A]。
3. 状态转换:
    - 成功后，进入 -> [Step 4: 初始验证]

### Step 4: 迭代验证与修复 (Verify & Refine Loop)
* 初始化迭代计数器 `idx = 0`。
* 进入循环 `while (idx <= max_iteration)`:

1. 动态构建验证环境输入参数 (Dynamic Input Construction):
    - **获取 RTL 源码目录 (`current_rtl_source`)**:
        - 若 `idx == 0`: 使用初始实现目录 `log_dir/case_name/rtl_implementation/rtl`。
        - 若 `idx > 0`: 使用上一轮修复目录 `log_dir/case_name/iter_{idx-1}/bug_hunt_bug_fix/rtl`。
    - **（仅 `verification_backend == "hector"`，调用验证 Skill 前的必要前置步骤）将 `current_rtl_source` 写入 TCL 实际引用的路径**：
        - `evo-hector-verification` 不接受 RTL 目录参数，验证哪份 RTL 完全取决于 `hector_tcl` 的 `vcs` 块当前指向的文件内容（见 Step 4 第 2 步说明）。因此每轮验证前，必须先调用 `evo-mutation` SKILL 0 节描述的 `resolve_mutable_rtl.py`（**若 `evolution_target` 非空需一并传入**，否则 third_party 路径下的真实目标文件会被错误排除，`mutable_rtl` 判定为空导致后续步骤失败，见 `evo-mutation` SKILL 0 节）找出 `hector_tcl` 对应的 `mutable_rtl` 路径，再将 `current_rtl_source` 下对应的（通常是唯一一个）RTL 文件**复制覆盖**到该路径——**若 `evolution_target` 非空，这个路径会落在 `third_party/` 目录下**（例如 add16 → dotp4_fp48 场景下是 `third_party/cvfpu/fpnew_fma.sv`），而不是普通的 `formal/rtl/` 目录，复制时需以 `resolve_mutable_rtl.py` 实际返回的 `mutable_rtl` 路径为准，不能假设固定在某个目录下。hector 验证时读到的才是本轮要检验的版本。
        - 此步骤与 `evo-mutation` 内部 `mutation_verify.py` 做的"候选文件写入 → 验证 → 还原"动作类似，但这里是**永久写入**（不需要验证完再还原，因为这就是本轮要保留下来的演进结果，不是临时的变异测试），区别须明确：`evo-mutation` 阶段的写入是临时探测，Step 4 这里的写入是正式的版本推进。
    - **获取 待验证环境列表 (`current_verif_env`)，按 `verification_backend` 分支**:
        - **`hw-cbmc`**：
            - 若 `idx == 0`: 使用全量验证环境，即输入参数 `verification_environment`（多个独立 `.c` 文件）。
            - 若 `idx > 0`: 阅读上一轮的修复报告 `log_dir/case_name/iter_{idx-1}/bug_hunt_bug_fix/report.md`，提取报告中记录的所有**"待修复模块"**对应的 `.c` 验证环境文件路径，构建为增量验证列表（按文件粒度增量）。
        - **`hector`**：
            - 验证环境本身只有一份（`hector_tcl`，不是文件列表），不存在"按文件增量"的概念。
            - 若 `idx == 0`: 直接使用顶层输入的 `hector_tcl`，跑全部 case。
            - 若 `idx > 0`: 阅读上一轮的修复报告 `log_dir/case_name/iter_{idx-1}/bug_hunt_bug_fix/report.md`，**若报告中明确记录了仅有部分 case 失败**（而非整个 TCL 因 `OTHER ERROR`/编译失败而无法判定任何 case），可考虑后续在 `evo-hector-verification` 层面支持"仅重跑指定 case"（**当前 `evo-hector-verification` 是否支持按 case 粒度重跑、需要传入怎样的参数，需另行确认其 SKILL.md，本文档不假设其具体能力**）；若不确定或该能力不存在，**默认每轮都对同一份 `hector_tcl` 跑全部 case**，不做增量，依赖 hector 验证本身的速度（参考实测：dotp4 denorm 625-case 全量约 5~6 分钟，具体随 `timeout`/`workers`/case 数量变化）。

2. 调用验证 Skill，**按 `verification_backend` 分支**：

    **若 `verification_backend == "hw-cbmc"`**：
    ```yaml
    调用 evo-hw-cbmc-verification Skill:
    - inputs:
        - origin_rtl_dir:           current_rtl_source
        - c_model_n_1_path:         cmodel_n_1_path
        - verification_environment: current_verif_env
        - log_dir:                  log_dir/case_name/iter_{idx}/verification
        - timeout:                  timeout
        - thread:                   thread
    - outputs:
        - verification_report:      log_dir/case_name/iter_{idx}/verification/report.md
    ```

    **若 `verification_backend == "hector"`**（参数已对照 `evo-hector/SKILL.md` 实际内容及 `run_hector.py` 代码确认，非推测）：
    ```yaml
    调用 evo-hector-verification Skill:
    - inputs:
        - verification_environment: [hector_tcl]   # list[string]，本场景固定单元素；见上方第1步关于增量的说明
        - timeout:                  timeout
        - workers:                  workers
        - log_dir:                  log_dir/case_name/iter_{idx}/verification
        - run_base_dir:             <与 hector_tcl 设计的目录深度匹配的 run 目录父路径，见下方说明>
    - outputs:
        - verification_report:      log_dir/case_name/iter_{idx}/verification/report.md
    ```
    **关键**：`evo-hector-verification` **不接受 `origin_rtl_dir` 或 `c_model_n_1_path` 参数**——这是该 Skill 的核心设计原则："所有路径从 TCL 脚本自动解析，无需手动指定 RTL 目录"，`current_rtl_source`（本轮要验证的 RTL 版本）**必须已经是 `hector_tcl` 内部 `vcs` 块路径能够解析到的实际文件**，不能通过额外参数传入。这意味着：每轮验证前，需要先把 `current_rtl_source` 目录下的 RTL 文件**复制/覆盖**到 `hector_tcl` 所在 TCL 实际引用的 RTL 路径位置（即 `evo-mutation` SKILL 0 节判定出的 `mutable_rtl` 路径），再调用本 Skill——这一步复制动作由 `evo-rtl` 自己在调用前完成，不是 `evo-hector-verification` 的职责。

    `run_base_dir` **是路径解析正确性的关键**（也是本次调试中反复踩坑的根因——见 `evo-mutation` SKILL 0 节"SAFETY CHECK"说明）：必须设为 `hector_tcl` 内相对路径（`../../rtl/`、`../../../third_party/`）所依赖的目录深度的父路径，使得 `<run_base_dir>/<case_name>/` 这个实际 run 目录与 TCL 设计时假设的深度一致。`evo-hector/SKILL.md` 给出的具体推导方法：若 TCL 是为 `formal/run/run_xxx/` 这一深度设计的，则 `run_base_dir` 应设为 `.../formal/run`。**该值必须从 `hector_tcl` 本身的相对路径写法反推，不能凭经验猜测一个固定值**，每个 case 可能不同。

3. 验证结果分析:
    - 读取并解析 `log_dir/case_name/iter_{idx}/verification/report.md`。
    - **Pass Criteria**（**按 `verification_backend` 分支，hector 多一种需要处理的状态**）：
        - **`hw-cbmc`**：所有模块的状态均为 `VERIFICATION SUCCESSFUL` 或 `EXECUTION TIMEOUT`（超时暂视为不阻塞流程的非失败状态）。
        - **`hector`**：所有 case 的状态均为 `VERIFICATION SUCCESSFUL` 或 `EXECUTION TIMEOUT`。**`VERIFICATION INCONCLUSIVE` 不计入"全部通过"**，但也不直接等同于 `VERIFICATION FAILED`——按 `evo-bug-hunt-bug-fix` SKILL 3 节的原则，INCONCLUSIVE 不构成确凿的逻辑错误证据，不应触发"存在失败"分支去做代码修改；若一轮验证里只有 INCONCLUSIVE（没有任何确凿 FAILED），既不算通过也不算需要修复，应记录状态后**直接进入下一轮重新验证**（`idx += 1`，不调用 `evo-bug-hunt-bug-fix`，因为没有可供修复的确凿证据），除非 `idx == max_iteration` 已达上限。
    - **Branching Logic**:
        - 若 **全部通过**:
            - 检查（`hw-cbmc`）顶层输入参数 `verification_environment` 中的所有验证环境，或（`hector`）`hector_tcl` 中的所有 case，是否均在本轮 `report.md` 中被标记为 `VERIFICATION SUCCESSFUL` 或 `EXECUTION TIMEOUT`。
            - 若 **是**（即已完成全量验证且均通过）: 立即跳出循环，跳转至 -> [Step 5: 分支 C (验证成功)]。
            - 若 **否**（即本次仅为增量验证且通过，**仅 `hw-cbmc` 场景可能出现**；`hector` 场景按上方第1步说明默认不做增量，不会落入此分支）: 清理本轮 `verification/` 目录下的内容恢复干净环境。回到本环节的 **第 2 步**，保持其他参数不变，将 `current_verif_env` 修改为顶层输入的全量验证环境，重新执行一次全量验证。
        - 若 **存在确凿失败** (`VERIFICATION FAILED` 或 `OTHER ERROR`，**不包括纯 INCONCLUSIVE，见上方 Pass Criteria 说明**):
            - 检查 `idx == max_iteration`:
                - 是 -> 跳转至 -> [Step 5: 分支 B (达到最大迭代次数)]
                - 否 -> 继续执行步骤 4 (Bug Repair)。
        - 若 **仅存在 INCONCLUSIVE**（`hector` 场景特有，无确凿 FAILED）:
            - 检查 `idx == max_iteration`:
                - 是 -> 跳转至 -> [Step 5: 分支 B，状态报告中注明"最终状态为 INCONCLUSIVE 而非确凿 FAILED"]
                - 否 -> `idx += 1`，跳过步骤 4，直接回到本环节第 2 步重新验证（不调用 `evo-bug-hunt-bug-fix`，因为没有可修复的确凿依据；如连续多轮都是 INCONCLUSIVE 而非 FAILED 或 SUCCESSFUL，应在最终报告中如实体现，提示可能需要人工介入调整验证环境的 case 拆分粒度或资源限制）。

4. 调用 `evo-bug-hunt-bug-fix` Skill（同一 Skill 服务两种后端，内部按日志格式自适应，见其 SKILL.md）:
    ```yaml
    - inputs:
        - verification_dir:     log_dir/case_name/iter_{idx}/verification
        - cmodel_n_1_path:      cmodel_n_1_path
        - cmodel_n_path:        cmodel_n_path
        - rtl_n_dir:            rtl_n_dir
        - cmodel_rtl_map_path:  log_dir/case_name/mutation/cmodel_rtl_map.json
        - log_dir:              log_dir/case_name/iter_{idx}/bug_hunt_bug_fix
    - outputs:
        - fixed_rtl_dir:        log_dir/case_name/iter_{idx}/bug_hunt_bug_fix/rtl
        - repair_report:        log_dir/case_name/iter_{idx}/bug_hunt_bug_fix/report.md
    ```
    - 修复完成后，`idx` 自增 1，进入下一轮循环。

### Step 5: 结果汇总与终止 (Finalization)
根据触发条件进入以下分支之一：

[分支 A]: 执行异常终止 (Execution Error)
1. 错误定位: 报告错误发生的 **Step (阶段)** 及 **具体步骤**。
2. 错误详情: 输出捕获到的错误信息（如"文件路径不存在"、"子Skill调用失败"、"依赖文件缺失"、"`verification_backend` 取值非法"等）。
3. 修复建议: 根据错误类型提供针对性的排查建议（如"检查输入路径权限"、"确认子Skill是否已注册"、"查看详细日志 log_dir/case_name/..."、"确认 hector_tcl 是否为正确 run 目录深度的副本"）。
4. **EXIT**: 终止流程并返回失败状态。

[分支 B]: 达到最大迭代次数且验证未通过 (Max Iterations Reached)
1. 状态报告: "已完成 {max_iteration} 轮迭代，但最终 RTL 未通过 {verification_backend} 等价性验证。"（若最终状态为 INCONCLUSIVE 而非确凿 FAILED，需在报告中明确区分，见 Step 4 第 3 步说明）
2. 现场保留: 保留所有迭代日志 `iter_0` 至 `iter_{max_iteration}` 供人工分析。
3. **EXIT**: 返回失败状态。

[分支 C]: 验证成功 (Success)
1. 成果归档: 调用 `generate_summary_report.py` 脚本，完成成果归档
    - inputs: `log_dir/case_name`, `idx`, `rtl_n_dir`, `timeout`, `verification_backend`
    - **注**：该脚本当前仅正确解析 hw-cbmc 格式日志（`module_name:`/`Runtime decision procedure` 字段、`hw_cbmc_log` 目录名）。`verification_backend == "hector"` 时，验证耗时统计部分应改用 `extract_verification_cost.py`（见独立工具脚本）替代，该脚本尚未与 `generate_summary_report.py` 集成，调用前需先行确认或改造（已记录为已知待办）。
2. 成功报告: "经过 {idx} 轮迭代，成功生成功能等价的 RTL 代码。最终代码位于: log_dir/case_name/final/rtl"。
3. **EXIT**: 返回成功状态。

## Usage Example

### hw-cbmc 后端（原有用法）
```
调用 evo-rtl SKILL
case_name:                "ne_dot"
verification_backend:     "hw-cbmc"
cmodel_n_path:            "ne_dot/ne_dot_v100/cmodel/ne_dot.h"
cmodel_n_1_path:          "ne_dot/ne_dot_v200/cmodel/ne_dot.h"
cmodel_diff_path:         "ne_dot/ne_dot_v200/c_model_diff.patch"
rtl_n_dir:                "ne_dot/ne_dot_v100/rtl"
verification_environment:     ["ne_dot/ne_dot_v200/cmodel/proof_add.c", "ne_dot/ne_dot_v200/cmodel/proof_mul.c"]
verification_environment_old: ["ne_dot/ne_dot_v100/cmodel/proof_add.c", "ne_dot/ne_dot_v100/cmodel/proof_mul.c"]
max_iteration:                20
mutation_max_iteration:      5
timeout:                  180
thread:                   1
log_dir:                  "ne_dot/EvoRTL_log"
```

### hector 后端，从零设计新模块（本次 dotp4 场景）
```
调用 evo-rtl SKILL
case_name:                "dotp4_fp48"
verification_backend:     "hector"
cmodel_n_path:            "dotp4/fp32_fma/spec/fma_spec.cpp"   # 结构相近的参考算子，非真正的"N版本同结构"
cmodel_n_1_path:          "dotp4/dotp4_v200/spec/dotp4_spec_fp48.cpp"
cmodel_diff_path:         ""                                    # 从零设计，无 diff 可用
rtl_n_dir:                ""                                    # 从零设计，无 N 版本 RTL
hector_tcl:               "dotp4/dotp4_v200/formal/run/run_625/command_script_dotp4_625.tcl"
run_base_dir:             "dotp4/dotp4_v200/formal/run"        # 与 hector_tcl 内 ../../rtl/ 等相对路径设计的深度匹配，见 Step 4 第 1/2 步说明
mutation_samples:
  - role:        "mul"
    cmodel_dir:  "dotp4/fp32_mul/formal/spec"
    rtl_dir:     "dotp4/fp32_mul/formal/rtl"
    hector_tcl:  "dotp4/fp32_mul/formal/run/run_mul/verify_mul.tcl"
  - role:        "fma"
    cmodel_dir:  "dotp4/fp32_fma/formal/spec"
    rtl_dir:     "dotp4/fp32_fma/formal/rtl"
    hector_tcl:  "dotp4/fp32_fma/formal/run/run_fma/verify_fma.tcl"
max_iteration:                20
mutation_max_iteration:      2
timeout:                  3600
workers:                  16
log_dir:                  "dotp4/EvoRTL_log"
```

### hector 后端，N 版本 RTL 存在但位于 third_party 路径下（add16 → dotp4_fp48 演进）
```
调用 evo-rtl SKILL
case_name:                "add16_to_dotp4"
verification_backend:     "hector"
cmodel_n_path:            "cosim_ref/formal/spec/fma_spec_fp16.cpp"
cmodel_n_1_path:          "cosim_ref/formal/spec/dotp4_spec_fp48.cpp"
cmodel_diff_path:         ""                                    # 结构变化大（单路FMA→4路点积），无有意义的逐行diff
rtl_n_dir:                "cosim_ref/formal/rtl"                # 注意: N版本真正的计算单元不在这里, 见 evolution_target
evolution_target:         "fpnew_fma.sv"                        # 真正要演进的文件在 third_party/cvfpu/ 下，必须显式声明，否则会被默认规则误排除
hector_tcl:               "cosim_ref/formal/run_add16/command_script_add16.tcl"
run_base_dir:             "cosim_ref/formal"                    # 注意：add16 这份TCL的run目录深度是 formal/run_add16，与 dotp4 那份 formal/run/run_625 的两层深度不同，run_base_dir 必须按各自TCL实际写法分别推导，不能直接套用同一个值
max_iteration:                20
mutation_max_iteration:      2
timeout:                  3600
workers:                  16
log_dir:                  "cosim_ref/EvoRTL_log"
```