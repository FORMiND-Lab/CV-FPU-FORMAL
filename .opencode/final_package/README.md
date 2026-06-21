# 本次改动打包说明

## 范围

`evo-hector-verification`、`evo-hw-cbmc-verification`、`evo-generate-rtl-modification-plan`、`evo-rtl-implementation` **未改动**——前两者按要求保留原样；后两者经检查确认完全不涉及验证后端，不需要改。

| 目录/文件 | 改动类型 | 说明 |
|---|---|---|
| `evo-mutation/SKILL.md` | 重写 | hw-cbmc → hector 后端迁移；新增 mul+FMA 双样本线设计（用于标定 self-play 链路可靠性、提取经验与部分逻辑锥，详见文档 Overview） |
| `evo-mutation/scripts/resolve_mutable_rtl.py` | 新增 | 解析 hector TCL，自动判定哪个 RTL 文件是允许变异的计算单元本体（排除验证 wrapper 与 third_party 库文件），已实测验证 |
| `evo-mutation/scripts/mutation_verify.py` | 新增 | 单次"候选 RTL 写入 → 跑 hector → 还原原文件"的封装，复用 `run_hector.py` 的 docker 调用约定；含 INCONCL 状态的显式判定 + 模块加载时的接口签名校验，已实测验证（含异常路径恢复、错误版本拦截两类测试） |
| `evo-bug-hunt-bug-fix/SKILL.md` | 重写 | hw-cbmc → hector 后端迁移；去掉本场景用不上的 bottom-up 依赖筛选步骤；新增 VERIFICATION INCONCLUSIVE 状态的诊断与处理原则 |
| `evo-rtl/SKILL.md` | 重写 | 新增 `verification_backend`（`hw-cbmc`/`hector`）参数化切换；对接 `evo-mutation` 新的 `mutation_samples` 接口；Step 4 Pass Criteria 加入 INCONCLUSIVE 三态判断；文档中**明确标注**了未经确认的接口假设（见下方"已知风险"） |
| `evo-rtl/scripts/generate_summary_report.py` | 改写 | 新增 `--verification_backend` 参数；hector 分支复用 `extract_verification_cost.py` 而非重新实现一套解析逻辑；已实测三种场景（hw-cbmc 分支、hector 分支、非法参数拦截） |
| `scripts/extract_verification_cost.py` | 新增 | 从 hector 原始日志提取单次验证的真实耗时（非累计值）与峰值内存，用于补充 Cost 统计表；已实测验证，并被 `generate_summary_report.py` 的 hector 分支直接复用 |

## 待办（本次讨论中明确列为后续工作，未在本次交付中实现）

- Stage3（多路规约求和）、Stage2/Stage4 的多路场景（多路同时对阶、多路精确抵消为 ±0）目前没有任何现成样本可覆盖，仅以文字经验形式记录在 `evo-mutation/SKILL.md` Step 6 的 `uncovered_dimensions` 字段说明中，未经动态验证。

## 已知风险与已加的防护

### `run_hector.py` 存在两个不兼容版本

原始 skills 包根目录下存在一个 259 行的早期草稿版（`run_one_case` 仅 5 参数、不支持 `run_base_dir`/`deep_trace`、返回 2-tuple），与 `evo-hector/scripts/` 下 509 行的当前正式版本（7 参数、返回 3-tuple，含完整 trace 提取机制）接口不兼容。`mutation_verify.py` 是按正式版本的签名写的。

**已加的防护**：`mutation_verify.py` 中加入了模块加载时的接口签名校验（`_verify_run_hector_interface()`），加载到不兼容版本时会在任何 TCL/RTL/docker 操作开始前就报出明确错误（列出缺失参数、加载来源路径）。已实测两种场景（正确版本通过、旧版本被正确拦截）。

**部署时请确认**只保留 `evo-hector/scripts/` 下的正式版 `run_hector.py`，不要让根目录那份旧草稿混入任何被 `mutation_verify.py` 搜索路径覆盖到的目录。

### `evo-rtl/SKILL.md` 中存在未经确认的接口假设

改写时没有打开过 `evo-hector-verification/SKILL.md` 的完整 Inputs 定义（该 Skill 本身不在本次改动范围内，按要求未读取/修改）。因此：

- Step 4 中 `evo-hector-verification` 的调用参数名（`origin_rtl_dir`/`c_model_n_1_path`/`hector_tcl`/`timeout`/`workers` 等）是**按 `evo-mutation`/`evo-bug-hunt-bug-fix` 中观察到的命名惯例推测的**，不是确认过的真实接口。文档内已用括号注明此点，**实际接入前必须对照 `evo-hector-verification/SKILL.md` 自身的 Inputs 表核对参数名是否一致**。
- "hector 是否支持按 case 粒度做增量重跑验证"（对应 hw-cbmc 场景下"只重新验证上一轮失败模块"的能力）**没有依据可以确认**，`evo-rtl/SKILL.md` 中已明确写"不假设其具体能力，默认按全量重跑处理"，没有臆造一个不确定存在的功能。

这两处都不是"忘了做"，是诚实标注为"需要使用前先核对，而不是假装已确认"。

## 使用方式

### evo-mutation

```bash
python3 evo-mutation/scripts/resolve_mutable_rtl.py --tcl <tcl路径> --out_json mutable_rtl.json
python3 evo-mutation/scripts/mutation_verify.py \
    --tcl <tcl路径> --candidate_rtl <变异后的.sv> --log_dir <输出目录> \
    --timeout 3600 --workers 16
```

完整流程按 `evo-mutation/SKILL.md` 的 Workflow 章节执行。`mutation_verify.py` 依赖同目录或相邻 `evo-hector/scripts/` 目录下能找到 `resolve_mutable_rtl.py`、`run_hector.py`、`analyze_hector.py`（后两者来自未改动的 `evo-hector-verification/scripts/`，不在本次打包内，需要自行放置）。

### evo-bug-hunt-bug-fix

按 `evo-bug-hunt-bug-fix/SKILL.md` 的 Workflow 章节执行，依赖 `verification_dir` 下由 `evo-hector-verification` 产出的 `report.md`/`analysis.json`/日志文件，本身不含可执行脚本。

### evo-rtl（顶层编排）

```
调用 evo-rtl SKILL
verification_backend: "hector"
...（完整参数见 evo-rtl/SKILL.md 的 Usage Example，含 hw-cbmc 和 hector 两种后端的完整示例）
```

收尾阶段会调用：
```bash
python3 evo-rtl/scripts/generate_summary_report.py \
    --output_dir <log_dir/case_name> --cur_iter <idx> \
    --old_rtl_dir <rtl_n_dir> --timeout <timeout> \
    --verification_backend hector
```
该脚本依赖能找到 `extract_verification_cost.py`（按脚本内 `_import_extract_verification_cost()` 的查找顺序，预期在 `evo-rtl/scripts/` 的同级或上两级 `scripts/` 目录下——本打包中的 `scripts/extract_verification_cost.py` 正好满足这个相对位置，保持打包的目录结构不变即可直接使用）。

### extract_verification_cost.py（独立工具，不属于任何 skill）

```bash
# 单文件
python3 scripts/extract_verification_cost.py --log <原始vcf日志路径>

# 批量，输出汇总 Markdown 表格
python3 scripts/extract_verification_cost.py --log_dir <日志目录> --pattern "*.log"
```
