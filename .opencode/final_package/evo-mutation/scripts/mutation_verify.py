#!/usr/bin/env python3
"""
mutation_verify.py — run hector (vcf DPV) on ONE candidate version of the
mutable RTL file, for use inside the evo-mutation Step 3/4 bug-inject and
self-play repair loop.

Why this exists (rather than calling run_hector.py directly):
  evo-mutation never changes the TCL or the hector wrapper -- only the
  single mutable RTL file (resolved via resolve_mutable_rtl.py) is ever
  swapped between: (a) the known-good original, (b) a version with N bugs
  injected, (c) a repair attempt. run_hector.py itself is case-oriented
  (one TCL = one verification target) and doesn't know about "swap this
  one file in, verify, swap the original back" -- that swap-and-restore
  responsibility belongs here, one level above run_hector.py.

What this script does, in order:
  1. Resolves the mutable RTL path for the given TCL (resolve_mutable_rtl.py).
  2. Backs up the file currently sitting at that path.
  3. Copies --candidate_rtl into that path (the mutated/repaired version).
  4. Builds a single-case analysis.json (same schema as analyze_hector.py
     produces) and invokes run_hector.py's main() in-process for that one
     case, in a freshly-created run directory (so vcst_rtdb from a
     previous candidate never leaks into this one).
  5. Restores the original file at the mutable RTL path (always, even on
     exception) so the verified baseline is never left mutated on disk.
  6. Parses run_hector.py's structured log for PASS / FAIL / INCONCL /
     TIMEOUT / OTHER_ERROR and prints a single-line JSON verdict.

INCONCL handling (the one hector-specific behaviour that has no hw-cbmc
analogue): hector's `listlemmas` can report a lemma as `inconcl` -- the
solver did not converge within the resource limit, which is neither a
proof nor a counterexample. mutation_verify.py treats INCONCL as its own
distinct status, never silently folding it into PASS or FAIL:
  - During Step 3.3 (bug injection, expecting FAIL): INCONCL is treated
    the same as PASS for retry purposes -- the injected bug did not
    produce a confirmed counterexample, so a different bug/signal should
    be tried (same retry budget as a true PASS, max 2 retries).
  - During Step 4.5 (repair verification, expecting PASS): INCONCL does
    NOT count as REPAIRED. The repair loop must keep iterating (repair_idx
    += 1) exactly as it would on FAIL, up to max_repair.
  - If max_repair is exhausted while still INCONCL (never definitively
    FAIL nor PASS), final_status must be recorded as "INCONCLUSIVE", a
    third terminal state distinct from "REPAIRED" and "TIMEOUT" in
    probe_summary.

Usage:
    python3 mutation_verify.py \\
        --tcl <path/to/run_dir_copy/verify.tcl> \\
        --candidate_rtl <path/to/mutation/mod_mut_sig_v0.sv> \\
        --log_dir <output_dir/mutation_runs/mod_mut_sig_v0> \\
        --timeout 3600 --workers 16

    Prints JSON to stdout:
      {"status": "VERIFICATION FAILED", "log_path": "...", "traces_dir": "..."}

    status is one of:
      VERIFICATION SUCCESSFUL | VERIFICATION FAILED |
      VERIFICATION INCONCLUSIVE | EXECUTION TIMEOUT | OTHER ERROR
"""

import argparse
import inspect
import json
import re
import shutil
import sys
from pathlib import Path

_HERE = Path(__file__).resolve().parent


def _find_sibling_script_dir() -> Path:
    """Locate the directory containing run_hector.py / analyze_hector.py /
    resolve_mutable_rtl.py without hardcoding an absolute path -- checks
    this script's own directory first, then a sibling evo-hector/scripts/
    directory if the two skills are laid out side by side."""
    candidates = [
        _HERE,
        _HERE.parent / "evo-hector" / "scripts",
        _HERE.parent.parent / "evo-hector" / "scripts",
    ]
    for c in candidates:
        if (c / "run_hector.py").is_file():
            return c
    raise FileNotFoundError(
        "Could not locate run_hector.py. Expected it next to "
        "mutation_verify.py or under a sibling evo-hector/scripts/ "
        "directory. Searched: " + ", ".join(str(c) for c in candidates)
    )


# Use a standard sys.path + import here (NOT importlib.util manual loading)
# so that these modules land in sys.modules like any normal import. This
# matters for testability: unit tests patch run_hector.run_one_case via
# `import run_hector; patch.object(run_hector, 'run_one_case', ...)`, which
# only affects the single shared module instance in sys.modules. A manual
# importlib.util load creates an independent module object that such a
# patch would silently miss.
_sibling_dir = str(_find_sibling_script_dir())
if _sibling_dir not in sys.path:
    sys.path.insert(0, _sibling_dir)

import resolve_mutable_rtl   # noqa: E402
import run_hector            # noqa: E402
import analyze_hector        # noqa: E402


def _verify_run_hector_interface() -> None:
    """Guard against silently loading an incompatible run_hector.py.

    There are at least two versions of run_hector.py known to exist in
    this codebase: an early draft (5-parameter run_one_case, no
    run_base_dir/deep_trace support, returns a 2-tuple) and the current
    one this script is written against (7-parameter run_one_case,
    returns a 3-tuple including traces_dir). _find_sibling_script_dir()
    picks whichever run_hector.py it finds first on a fixed search path;
    if someone copies the wrong version into mutation_verify.py's own
    directory (which is searched FIRST), it would be imported silently
    and this script would only fail later, deep inside main(), with a
    bare TypeError on the run_one_case(...) call that gives no hint
    about *why* the argument count is wrong.

    Check the actual signature right after import instead, and fail
    loudly with a specific, actionable message before any TCL/RTL/docker
    work has started.
    """
    required_params = {
        "case_name", "case_info", "timeout", "workers",
        "run_base_dir", "log_dir", "deep_trace",
    }
    try:
        sig = inspect.signature(run_hector.run_one_case)
    except (AttributeError, TypeError) as e:
        raise RuntimeError(
            "mutation_verify.py: the imported run_hector module does not "
            f"expose a usable run_one_case function ({e}). This usually "
            "means the wrong run_hector.py was found on the search path "
            f"(loaded from: {getattr(run_hector, '__file__', '?')})."
        ) from e

    actual_params = set(sig.parameters.keys())
    missing = required_params - actual_params
    if missing:
        raise RuntimeError(
            "mutation_verify.py: the imported run_hector.run_one_case is "
            "missing required parameter(s) "
            f"{sorted(missing)} (found parameters: {sorted(actual_params)}). "
            f"Loaded from: {getattr(run_hector, '__file__', '?')}\n\n"
            "This almost always means an OLDER/incompatible version of "
            "run_hector.py was found before the correct one -- e.g. a "
            "5-parameter draft (case_name, case_info, timeout, workers, "
            "hector_log_dir) without run_base_dir/deep_trace support and "
            "a 2-tuple return value, instead of the current 7-parameter "
            "version (...,  run_base_dir, log_dir, deep_trace) that "
            "returns a 3-tuple including traces_dir. Check "
            "_find_sibling_script_dir()'s search order and make sure no "
            "stray copy of an older run_hector.py sits in a directory "
            "searched before the correct evo-hector/scripts/run_hector.py."
        )


_verify_run_hector_interface()


# Extend run_hector's own status parsing with an INCONCL distinction.
# run_hector.parse_hector_status() currently folds "inconcl" into
# OTHER_ERROR (it only special-cases "failed" and "success"/"100% proven").
# We re-parse the same raw output here for the INCONCL signal specifically,
# without touching run_hector.py itself.
STATUS_INCONCLUSIVE = "VERIFICATION INCONCLUSIVE"


def refine_status_with_inconcl(raw_output: str, base_status: str) -> str:
    """If run_hector.py's base parse landed on OTHER_ERROR (or SUCCESS got
    contaminated) but the raw vcf output actually shows any lemma sitting
    at 'inconcl', report that distinctly instead of masking it as a
    generic OTHER_ERROR. FAILED always takes precedence (a real
    counterexample was found) over a co-occurring inconcl on some other
    lemma in the same proof."""
    if base_status == run_hector.STATUS_FAILED:
        return base_status
    has_inconcl = bool(re.search(r'\binconcl\b', raw_output))
    if has_inconcl and base_status != run_hector.STATUS_SUCCESS:
        return STATUS_INCONCLUSIVE
    return base_status


def main(
    tcl_path: str,
    candidate_rtl: str,
    log_dir: str,
    timeout: int,
    workers: int,
    deep_trace: bool,
    evolution_target: str | None = None,
) -> dict:
    tcl_path = str(Path(tcl_path).resolve())
    candidate_rtl = Path(candidate_rtl).resolve()
    log_dir_p = Path(log_dir).resolve()
    log_dir_p.mkdir(parents=True, exist_ok=True)

    if not candidate_rtl.is_file():
        raise FileNotFoundError(f"--candidate_rtl not found: {candidate_rtl}")

    # Step 1: resolve which file in the TCL's RTL list is mutable, and
    # confirm there is exactly one (evo-mutation's contract: it only ever
    # touches the single compute-unit file, never the wrapper).
    #
    # evolution_target is passed through for cases like add16 -> dotp4_fp48
    # where the file actually being evolved (e.g. fpnew_fma.sv) happens to
    # live under a third_party/ path and would otherwise be wrongly
    # excluded by the default "third_party is always off-limits" rule --
    # see resolve_mutable_rtl.py's module docstring for the full rationale.
    info = resolve_mutable_rtl.resolve_mutable_rtl(tcl_path, evolution_target)
    mutable = info["mutable_rtl"]
    if len(mutable) != 1:
        raise RuntimeError(
            "mutation_verify.py expects exactly ONE mutable RTL file per "
            f"TCL (evo-mutation's wrapper/TCL-are-read-only contract), but "
            f"resolve_mutable_rtl found {len(mutable)}: {mutable}. "
            "If this module genuinely has more than one evolvable file, "
            "this script needs --target_rtl to disambiguate which one "
            "--candidate_rtl is replacing."
        )
    target_path = Path(mutable[0])
    backup_path = target_path.with_suffix(target_path.suffix + ".mutation_verify_backup")

    # Step 2: back up the current (known-good) file before touching it.
    shutil.copy2(target_path, backup_path)

    try:
        # Step 3: swap in the candidate.
        shutil.copy2(candidate_rtl, target_path)

        # Step 4: build a single-case analysis.json the same way
        # analyze_hector.py would, then call run_hector.run_one_case()
        # in-process (importing it directly rather than shelling out,
        # since the docker exec / host.qsub plumbing already lives there
        # and must not be duplicated).
        case_name = candidate_rtl.stem
        case_info = analyze_hector.parse_tcl(tcl_path)

        run_dir = log_dir_p / "run"
        log_path, base_status, traces_dir = run_hector.run_one_case(
            case_name=case_name,
            case_info=case_info,
            timeout=timeout,
            workers=workers,
            run_base_dir=run_dir,
            log_dir=log_dir_p,
            deep_trace=deep_trace,
        )

        raw_output = Path(log_path).read_text(errors="ignore")
        status = refine_status_with_inconcl(raw_output, base_status)

        result = {
            "status": status,
            "log_path": log_path,
            "traces_dir": traces_dir,
            "case_name": case_name,
        }
        return result

    finally:
        # Step 5: ALWAYS restore the original file, even if run_hector
        # raised. The verified baseline on disk must never be left mutated.
        shutil.move(str(backup_path), str(target_path))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="Run hector verification on one candidate version of "
                     "the mutable RTL file, restoring the original "
                     "afterwards. For use by evo-mutation's bug-inject "
                     "and self-play repair loop."
    )
    parser.add_argument("--tcl", required=True,
                         help="Path to the hector TCL, sitting at the "
                              "SAME DIRECTORY DEPTH as a real vcf run "
                              "directory (see resolve_mutable_rtl.py "
                              "docstring) -- not the source-controlled "
                              "original under formal/tcl/.")
    parser.add_argument("--candidate_rtl", required=True,
                         help="Path to the mutated/repaired .sv file to "
                              "verify (e.g. mutation/mod_mut_sig_v0.sv)")
    parser.add_argument("--log_dir", required=True,
                         help="Output directory for this single verification run")
    parser.add_argument("--timeout", type=int, default=3600)
    parser.add_argument("--workers", type=int, default=16)
    parser.add_argument("--deep_trace", action="store_true")
    parser.add_argument("--evolution_target", default=None,
                         help="Basename of the file actually being evolved, "
                              "needed when that file sits under a "
                              "third_party/ path and would otherwise be "
                              "wrongly excluded as pre-verified "
                              "infrastructure (e.g. 'fpnew_fma.sv' in the "
                              "add16 -> dotp4_fp48 evolution). See "
                              "resolve_mutable_rtl.py for full rationale.")
    args = parser.parse_args()

    try:
        result = main(
            args.tcl, args.candidate_rtl, args.log_dir,
            args.timeout, args.workers, args.deep_trace,
            args.evolution_target,
        )
        print(json.dumps(result, indent=2))
    except Exception as e:
        print(json.dumps({"status": "OTHER ERROR", "error": str(e)}, indent=2))
        sys.exit(1)