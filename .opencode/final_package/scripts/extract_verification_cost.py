#!/usr/bin/env python3
"""
extract_verification_cost.py — 从 hector (vcf) 原始日志中提取单次验证的
真实耗时与峰值内存，补充进 evo-rtl 的 Cost 统计表。

为什么不能直接用 vcf 自带的 "Total Time(S)" 字段：
  vcf 在每条命令执行完后都会打印一个 summary block：
      =======================================================
      Total Time(S)  :318.42
      CPU Time(S)    :289.11
      Peak Memory(MB):3821
      =======================================================
  但 Total Time(S)/CPU Time(S) 是【自 vcf session 启动以来的累计值】，
  不是这一条命令单独的耗时 —— 如果同一个 session 里先跑了 compile_spec/
  compile_impl/compose（即 "make"），再跑 run_main，最后一个 summary block
  里的 Total Time 是 make+run_main 两段加起来的总和，不能直接当作
  "这次验证花了多久"。

  真正准确的单步耗时来源是 TCL 脚本自己打印的:
      === <label> elapsed: <N> seconds ===
  这一行是 run_main proc 内部用 `clock seconds` 在 solveNB/proofwait
  前后各打一次时间戳算出来的差值，只反映 run_main 本身（即真正的求解
  阶段），不包含 make 阶段的编译时间，也不是任何累计值。

  Peak Memory(MB) 则相反 —— 这个数字本身在 vcf 里就是【整个 session
  到当前为止的累计峰值】，这正是我们想要的："跑完这次验证，机器最高
  占用过多少内存"，所以直接取日志中【最后一个】 Peak Memory(MB) 数值
  即可，不需要做任何差值计算。

用法：
    python3 extract_verification_cost.py --log <path/to/raw_vcf.log>
    -> 打印 JSON: {"elapsed_seconds": 316, "peak_memory_mb": 3821, ...}

    支持批量：
    python3 extract_verification_cost.py --log_dir <dir> --pattern "*.log"
    -> 打印每个匹配文件的统计 + 一份汇总表（Markdown 格式，可直接贴进
       Cost 统计表）
"""

import argparse
import glob
import json
import re
from pathlib import Path


ELAPSED_RE = re.compile(
    r'===\s*(?P<label>.+?)\s+elapsed:\s*(?P<seconds>[\d.]+)\s*seconds\s*==='
)
PEAK_MEM_RE = re.compile(r'Peak Memory\(MB\)\s*:\s*(?P<mb>[\d.]+)')
TOTAL_TIME_RE = re.compile(r'Total Time\(S\)\s*:\s*(?P<sec>[\d.]+)')
LEMMA_STATUS_RE = re.compile(
    r'^(?P<lemma>\w+):\s*.+?\s+(?P<status>success|failed|inconcl)\s*$',
    re.MULTILINE,
)


def extract_one(log_path: str) -> dict:
    text = Path(log_path).read_text(errors="ignore")

    # 单步耗时：优先用 TCL 自己打的 "elapsed: N seconds"（不是累计值）。
    # 一份日志里可能有多个这种标记（比如同一个 case 跑了多次），
    # 全部收集，调用方可以自己挑选关心的那一次（通常是最后一次，
    # 即最终生效的那次验证结果）。
    elapsed_matches = [
        {"label": m.group("label"), "seconds": float(m.group("seconds"))}
        for m in ELAPSED_RE.finditer(text)
    ]

    # 峰值内存：取日志中最后一次出现的 Peak Memory(MB)（累计峰值，
    # 不需要做差值，最后一次就代表整个 session 跑到此刻的最高占用）。
    peak_mem_matches = [float(m.group("mb")) for m in PEAK_MEM_RE.finditer(text)]
    peak_memory_mb = peak_mem_matches[-1] if peak_mem_matches else None

    # 累计总耗时（vcf 自己打的 Total Time(S)，仅供参考——这是整个
    # session 从头到尾的累计值，包含编译+验证等全部步骤，不是单次
    # 验证的耗时，调用方不应把这个当成"验证耗时"使用）。
    total_time_matches = [float(m.group("sec")) for m in TOTAL_TIME_RE.finditer(text)]
    cumulative_total_time_s = total_time_matches[-1] if total_time_matches else None

    # 顺带提取最终的 lemma 状态，方便核对这次统计对应的是哪次结果
    # （PASS/FAIL/INCONCL 混在一起跑的日志里，时间和内存数字如果配错
    # 了对应的验证结果，统计出来的数字没有意义）。
    lemma_statuses = [
        {"lemma": m.group("lemma"), "status": m.group("status")}
        for m in LEMMA_STATUS_RE.finditer(text)
    ]

    return {
        "log_path": str(Path(log_path).resolve()),
        "verification_elapsed_seconds": (
            elapsed_matches[-1]["seconds"] if elapsed_matches else None
        ),
        "verification_label": (
            elapsed_matches[-1]["label"] if elapsed_matches else None
        ),
        "all_elapsed_markers": elapsed_matches,
        "peak_memory_mb": peak_memory_mb,
        "cumulative_total_time_s_REFERENCE_ONLY": cumulative_total_time_s,
        "final_lemma_statuses": lemma_statuses[-len(set(m["lemma"] for m in lemma_statuses)):]
            if lemma_statuses else [],
    }


def format_markdown_row(stats: dict, row_label: str) -> str:
    secs = stats["verification_elapsed_seconds"]
    mem = stats["peak_memory_mb"]
    secs_str = f"{int(secs // 60)}m{int(secs % 60):02d}s" if secs is not None else "N/A"
    mem_str = f"{mem:.0f} MB" if mem is not None else "N/A"
    return f"| {row_label} | {secs_str} | {mem_str} |"


def main(log: str | None, log_dir: str | None, pattern: str) -> None:
    if log:
        stats = extract_one(log)
        print(json.dumps(stats, indent=2, ensure_ascii=False))
        return

    if log_dir:
        paths = sorted(glob.glob(str(Path(log_dir) / pattern)))
        if not paths:
            print(json.dumps({"error": f"No files matched {pattern} under {log_dir}"}))
            return

        all_stats = []
        md_rows = [
            "| Log File | Verification Time | Peak Memory |",
            "|---|---|---|",
        ]
        for p in paths:
            stats = extract_one(p)
            all_stats.append(stats)
            md_rows.append(format_markdown_row(stats, Path(p).name))

        print(json.dumps(all_stats, indent=2, ensure_ascii=False))
        print()
        print("\n".join(md_rows))
        return

    raise SystemExit("Must specify either --log or --log_dir")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="Extract per-verification elapsed time and peak memory "
                     "from raw hector (vcf) log output, for filling in the "
                     "'Verification Time' / 'Peak Memory' columns of the "
                     "evo-rtl Cost summary table."
    )
    parser.add_argument("--log", default=None, help="Single log file path")
    parser.add_argument("--log_dir", default=None,
                         help="Directory containing multiple log files (batch mode)")
    parser.add_argument("--pattern", default="*.log",
                         help="Glob pattern for --log_dir mode, default '*.log'")
    args = parser.parse_args()
    main(args.log, args.log_dir, args.pattern)
