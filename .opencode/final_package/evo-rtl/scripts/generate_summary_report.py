"""Generate summary report for successful evo-rtl

Usage:
    python3 generate_summary_report.py \
    --output_dir <output_dir> \
    --cur_iter <cur_iter> \
    --old_rtl_dir <old_rtl_dir>
    --timeout <timeout>
    --verification_backend <hw-cbmc|hector>

Output：
    - output_dir/evo_rtl_summary.md
    - output_dir/final/rtl
"""

import os
import shutil
import glob
import subprocess
import argparse
import re
import sys
from pathlib import Path


def _import_extract_verification_cost():
    """Locate and import extract_verification_cost.py without hardcoding
    an absolute path -- it lives alongside this script's evo-rtl skill
    directory structure as a sibling top-level scripts/ tool (see
    package README). Searches a few plausible relative locations rather
    than assuming one fixed layout, and fails loudly with a clear message
    if not found rather than silently falling back to a broken stub."""
    here = Path(__file__).resolve().parent
    candidates = [
        here / "extract_verification_cost.py",
        here.parent / "scripts" / "extract_verification_cost.py",
        here.parent.parent / "scripts" / "extract_verification_cost.py",
    ]
    for c in candidates:
        if c.is_file():
            sys.path.insert(0, str(c.parent))
            import extract_verification_cost
            return extract_verification_cost
    raise FileNotFoundError(
        "generate_summary_report.py: could not locate "
        "extract_verification_cost.py for hector-backend verification "
        "time collection. Expected it next to this script or under a "
        "sibling scripts/ directory. Searched: "
        + ", ".join(str(c) for c in candidates)
        + ". Without it, --verification_backend hector cannot collect "
          "verification time statistics; fix the path or fall back to "
          "--verification_backend hw-cbmc if this run actually used hw-cbmc."
    )


def collect_verification_time(iter_log_dir, timeout):
    """收集verification时间信息（hw-cbmc 日志格式，原有逻辑不变）"""
    verification_logs = glob.glob(os.path.join(iter_log_dir, "*.log"))
    verification_time_lines = []
    for log_file in verification_logs:
        with open(log_file, "r") as f:
            content = f.read()

            match = re.search(r'module_name:\s*(\w+)', content)
            module_name = match.group(1)
            if "EXECUTION TIMEOUT" in content:
                time_str = f"{timeout}s+ [TIMEOUT]"
            else:
                match = re.search(r"Runtime decision procedure\s*:\s*([\d.]+)s", content)
                if match:
                    time_str = f"{match.group(1)}s"
                else:
                    time_str = "UNKNOWN"

        verification_time_lines.append(f"- {module_name:<50} {time_str}")

    verification_time_content = "## Verification Time\n" + "\n".join(verification_time_lines) + "\n"
    return verification_time_content


def collect_verification_time_hector(iter_log_dir, timeout):
    """收集verification时间信息（hector 日志格式）。

    hector 的单步耗时不能直接照搬 hw-cbmc 那套正则（"module_name:"/
    "Runtime decision procedure" 这两个字段在 hector 日志里根本不存在
    —— hector 走的是 vcf 的 TCL "=== <label> elapsed: <N> seconds ==="
    标记 + 累计 "Peak Memory(MB)"，两边日志格式完全不同）。复用
    extract_verification_cost.py 里已经写好并实测过的解析逻辑，而不是
    在这里重新发明一套正则。
    """
    evc = _import_extract_verification_cost()
    log_files = sorted(glob.glob(os.path.join(iter_log_dir, "*.log")))
    if not log_files:
        return "## Verification Time\n（未找到 hector 日志文件，目录: " \
               f"{iter_log_dir}）\n"

    lines = []
    for log_file in log_files:
        stats = evc.extract_one(log_file)
        secs = stats["verification_elapsed_seconds"]
        mem = stats["peak_memory_mb"]
        label = stats["verification_label"] or Path(log_file).stem
        if secs is None:
            time_str = "UNKNOWN（未找到 elapsed 标记，可能仅为编译日志或执行中断）"
        elif secs >= timeout:
            time_str = f"{secs:.0f}s+ [TIMEOUT]"
        else:
            time_str = f"{secs:.0f}s"
        mem_str = f", peak={mem:.0f}MB" if mem is not None else ""
        lines.append(f"- {label:<60} {time_str}{mem_str}")

    return "## Verification Time\n" + "\n".join(lines) + "\n"

def collect_rtl_files(root_dir):
    """递归收集 root_dir 下所有 .v/.sv 文件，返回相对路径→绝对路径的映射"""
    files = {}
    for ext in ('*.v', '*.sv'):
        for abs_path in Path(root_dir).rglob(ext):
            rel_path = str(abs_path.relative_to(root_dir))
            files[rel_path] = str(abs_path.resolve())
    return files

def collect_rtl_files_change(old_rtl_dir, final_rtl_dir):
    """收集rtl文件修改信息"""
    old_files = collect_rtl_files(old_rtl_dir)
    new_files = collect_rtl_files(final_rtl_dir)

    all_rel_paths = set(new_files.keys()) | set(old_files.keys())

    rtl_files_add = []
    rtl_files_delete = []
    rtl_files_change = []

    for rel_path in sorted(all_rel_paths):
        old_abs = old_files.get(rel_path)
        new_abs = new_files.get(rel_path)
        if old_abs and new_abs:
            cmd_add = f"diff -u {old_abs} {new_abs} | grep -E '^[+]' | grep -vE '^[+]{3} ' | wc -l"
            cmd_del = f"diff -u {old_abs} {new_abs} | grep -E '^[-]' | grep -vE '^[-]{3} ' | wc -l"
            add_lines = int(subprocess.getoutput(cmd_add))
            del_lines = int(subprocess.getoutput(cmd_del))

            if add_lines != 0 or del_lines != 0:
                rtl_files_change.append(f"- {rel_path:<50} -{del_lines:<8}   +{add_lines}")
        elif old_abs and not new_abs:
            rtl_files_delete.append(f"- {rel_path}")
        elif new_abs and not old_abs:
            rtl_files_add.append(f"- {rel_path}")

    rtl_change_content = "## RTL Change\n"
    if rtl_files_change:
        rtl_change_content += "### Change files\n" + "\n".join(rtl_files_change) + "\n\n"
    if rtl_files_delete:
        rtl_change_content += "### Delete files\n" + "\n".join(rtl_files_delete) + "\n\n"
    if rtl_files_add:
        rtl_change_content += "### Add files\n" + "\n".join(rtl_files_add) + "\n\n"

    return rtl_change_content

def generate_summary_report(output_dir, cur_iter, old_rtl_dir, timeout, verification_backend):
    """ 1. 复制最终生成的rtl到output_dir/final/rtl中
        2. 生成汇总信息evo_rtl_summary.md
    """
    iter_rtl_dir = os.path.join(output_dir, f"iter_{cur_iter}", "verification", "rtl")
    # 日志目录名随后端不同：hw-cbmc 沿用原有 hw_cbmc_log，hector 用 hector_log
    # （与 evo-hector-verification 实际产出的目录名保持一致，见 evo-rtl SKILL.md
    #  Outputs 章节）。
    log_subdir = "hw_cbmc_log" if verification_backend == "hw-cbmc" else "hector_log"
    iter_log_dir = os.path.join(output_dir, f"iter_{cur_iter}", "verification", log_subdir)
    final_rtl_dir = os.path.join(output_dir, "final", "rtl")
    summary_file = os.path.join(output_dir, "evo_rtl_summary.md")

    ### 1. 复制最终 rtl 到output_dir/final/rtl
    shutil.rmtree(final_rtl_dir, ignore_errors=True)
    shutil.copytree(iter_rtl_dir, final_rtl_dir)

    ### 2. 生成evo_rtl_summary.
    # Overview
    overview_content = (
        f"# Overview\n生成RTL成功（验证后端: {verification_backend}）。"
        f"共执行了 generate + {cur_iter} 轮修复。最终 RTL 在 `{final_rtl_dir}` 目录。\n"
    )

    # Verification Time
    if verification_backend == "hw-cbmc":
        verification_time_content = collect_verification_time(iter_log_dir, timeout)
    elif verification_backend == "hector":
        verification_time_content = collect_verification_time_hector(iter_log_dir, timeout)
    else:
        raise ValueError(
            f"Unknown verification_backend: {verification_backend!r}, "
            "expected 'hw-cbmc' or 'hector'"
        )

    # RTL Change
    rtl_change_content = collect_rtl_files_change(old_rtl_dir, final_rtl_dir)

    # 写入报告
    with open(summary_file, "w") as f:
        f.write(overview_content + "\n" + verification_time_content + "\n" + rtl_change_content)

    print(f"[FINISH] 报告生成完成: {summary_file}")


def main():
    parser = argparse.ArgumentParser(description="generate evo-rtl summary report")
    parser.add_argument("--output_dir",  required=True, help="output directory")
    parser.add_argument("--cur_iter",    required=True, type=int, help="current iteration")
    parser.add_argument("--old_rtl_dir", required=True, help="old rtl directory")
    parser.add_argument("--timeout",     required=True, type=int,
                         help="verification timeout in seconds (hw-cbmc or hector, "
                              "depending on --verification_backend)")
    parser.add_argument("--verification_backend", required=True,
                         choices=["hw-cbmc", "hector"],
                         help="which verification backend's log format to parse "
                              "for the Verification Time section")

    args = parser.parse_args()

    generate_summary_report(
        args.output_dir, args.cur_iter, args.old_rtl_dir,
        args.timeout, args.verification_backend,
    )

if __name__ == "__main__":
    main()
