#!/usr/bin/env python3
"""
Resolve which RTL files in a hector TCL's vcs block are safe to mutate.

Decision rule (NOT based on filename heuristics like "_wrap_" or "wrapper"):
  1. Parse `create_design -name impl -top <TOP>` to find the verification
     top module name.
  2. Parse the `vcs` block to get the full ordered list of .sv/.v files.
  3. ANY file under a `third_party/` path segment is EXCLUDED BY DEFAULT
     (pre-verified infrastructure, e.g. cvfpu/common_cells library files)
     -- UNLESS its filename matches --evolution_target (see below).
  4. The file that defines `module <TOP>` (matched via `^\\s*module\\s+TOP\\b`)
     is EXCLUDED -- it is the hector interface wrapper itself, not the
     evolution target.
  5. Everything else remaining is a MUTABLE candidate: these are the
     sub-module(s) instantiated (directly or transitively) by the top
     wrapper, i.e. the actual compute units under evolution.

This mirrors exactly how the dotp4 case was reasoned about by hand:
  - top_impl = dotp4_hector_wrap_fp48        -> excluded (wrapper)
  - fpnew_pkg.sv, lzc_hector.sv, ...          -> excluded (third_party/)
  - fpnew_dotp4_fp48_to_fp64.sv               -> MUTABLE (compute unit)

--evolution_target (the "third_party but it's actually the target" case):
  The blanket "anything under third_party/ is excluded" rule breaks down
  when the file genuinely being evolved happens to live under a
  third_party/ path -- this is a REAL scenario, not a hypothetical: in the
  add16 -> dotp4_fp48 evolution, the N-version compute unit is
  third_party/cvfpu/fpnew_fma.sv, which is exactly the file meant to be
  mutated/evolved into the N+1 compute unit. Path-string heuristics alone
  ("contains third_party") cannot distinguish "real pre-verified library
  file we must never touch" from "this evolution's actual target that
  happens to sit in a third_party/ directory for unrelated historical
  reasons" -- only the caller (evo-rtl, which knows what this run's
  evolution target is supposed to be) has that information.

  When --evolution_target <filename> is given, that file (matched by
  basename) is treated as mutable EVEN IF it is under third_party/,
  overriding the default exclusion. It is still excluded if it happens to
  define the verification top module (wrapper exclusion always applies
  regardless of --evolution_target -- you cannot declare the wrapper
  itself as the evolution target, that would break the verification
  environment's read-only contract).

Usage:
    python3 resolve_mutable_rtl.py --tcl <path/to/verify.tcl>
    -> prints JSON: {"top_impl": ..., "mutable_rtl": [...], "excluded": [...]}

    python3 resolve_mutable_rtl.py --tcl <path/to/verify.tcl> \\
        --evolution_target fpnew_fma.sv
    -> same, but fpnew_fma.sv is forced mutable despite being under third_party/
"""

import re
import json
import argparse
from pathlib import Path


def resolve_path(p: str, tcl_dir: Path) -> str:
    return str((tcl_dir / p).resolve())


def find_top_impl(text: str) -> str:
    m = re.search(r'create_design\s+.*?-name\s+impl.*?-top\s+(\S+)', text, re.DOTALL)
    if not m:
        m = re.search(r'create_design\s+.*?-top\s+(\S+).*?-name\s+impl', text, re.DOTALL)
    return m.group(1) if m else ""


def find_vcs_rtl_files(text: str, tcl_dir: Path) -> list[str]:
    rtl_files = []
    vcs_match = re.search(r'vcs\s+(.*?)compile_design\s+impl', text, re.DOTALL)
    if not vcs_match:
        return rtl_files
    for line in vcs_match.group(1).splitlines():
        line = line.strip().rstrip("\\").strip()
        if not line or line.startswith("#") or line.startswith("+incdir+"):
            continue
        if line.endswith(".sv") or line.endswith(".v"):
            rtl_files.append(resolve_path(line, tcl_dir))
    return rtl_files


def defines_module(file_path: str, module_name: str) -> bool:
    try:
        text = Path(file_path).read_text(errors="ignore")
    except OSError:
        return False
    return bool(re.search(
        r'(?m)^\s*module\s+' + re.escape(module_name) + r'\b', text
    ))


def resolve_mutable_rtl(tcl_path: str, evolution_target: str | None = None) -> dict:
    tcl_file = Path(tcl_path).resolve()
    tcl_dir = tcl_file.parent
    text = tcl_file.read_text(errors="ignore")

    top_impl = find_top_impl(text)
    all_rtl = find_vcs_rtl_files(text, tcl_dir)

    # SAFETY CHECK: relative paths in the TCL (../../rtl/, ../../../third_party/)
    # are written relative to the directory where `vcf` is actually executed
    # (the run directory, e.g. formal/run/run_625/), NOT necessarily relative
    # to wherever this TCL file happens to live on disk right now. If you pass
    # in the *source* copy of the TCL (e.g. under formal/tcl/) instead of a
    # copy sitting at the correct run-directory depth, every resolved path
    # will silently point at the wrong location -- you'd get an empty or
    # bogus mutable_rtl list with no error. Fail loudly instead of guessing.
    missing = [f for f in all_rtl if not Path(f).is_file()]
    if missing:
        raise FileNotFoundError(
            "resolve_mutable_rtl: the following RTL paths parsed from the "
            "TCL do not exist on disk:\n  " + "\n  ".join(missing) +
            "\n\nThis almost always means the TCL file was read from the "
            "wrong directory depth. The TCL's relative paths are resolved "
            "against its OWN directory, which must match the depth of the "
            "actual `vcf` run directory (e.g. formal/run/<case>/), not the "
            "source TCL directory (e.g. formal/tcl/). Pass the path to the "
            "copy of the TCL that sits at (or matches the depth of) the run "
            "directory, not the source-controlled original."
        )

    excluded = []
    mutable = []
    for f in all_rtl:
        basename = Path(f).name
        is_declared_target = (evolution_target is not None and basename == evolution_target)

        # Wrapper exclusion ALWAYS applies, even if someone mistakenly
        # passes the wrapper's own filename as --evolution_target -- the
        # verification environment's read-only contract is not overridable.
        if top_impl and defines_module(f, top_impl):
            excluded.append({
                "file": f,
                "reason": f"defines verification top module '{top_impl}' (hector wrapper) "
                          "-- wrapper exclusion cannot be overridden by --evolution_target"
            })
            continue

        if "third_party" in Path(f).parts:
            if is_declared_target:
                mutable.append(f)
                # Still recorded in excluded-style reasoning is unnecessary
                # here since it IS mutable; no entry added to `excluded`.
            else:
                excluded.append({
                    "file": f,
                    "reason": "third_party (pre-verified infrastructure); "
                              "pass --evolution_target " + basename +
                              " explicitly if this file is actually meant "
                              "to be evolved in this run"
                })
            continue

        mutable.append(f)

    if evolution_target is not None and not any(
        Path(f).name == evolution_target for f in mutable
    ):
        raise ValueError(
            f"--evolution_target {evolution_target!r} was specified but no "
            "file with that basename ended up in the mutable set. Either "
            "the filename doesn't match anything in the TCL's vcs block "
            "(check all_rtl_files in the result), or it matched the "
            "verification top module and was excluded as the wrapper "
            "(wrapper exclusion cannot be overridden)."
        )

    return {
        "tcl_script": str(tcl_file),
        "top_impl": top_impl,
        "evolution_target": evolution_target,
        "all_rtl_files": all_rtl,
        "mutable_rtl": mutable,
        "excluded": excluded,
    }


def main(tcl_path: str, out_json: str | None, evolution_target: str | None) -> None:
    result = resolve_mutable_rtl(tcl_path, evolution_target)
    text = json.dumps(result, indent=2)
    if out_json:
        Path(out_json).write_text(text)
        print(out_json)
    else:
        print(text)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="Resolve which RTL files referenced by a hector TCL are "
                     "safe to mutate (excludes the verification wrapper and "
                     "third_party/ library files, unless overridden by "
                     "--evolution_target)."
    )
    parser.add_argument("--tcl", required=True, help="Path to the hector TCL script")
    parser.add_argument("--evolution_target", default=None,
                         help="Basename of a file that should be treated as "
                              "mutable even if it sits under a third_party/ "
                              "path (e.g. 'fpnew_fma.sv' when that file is "
                              "this run's actual evolution target despite "
                              "living in a third_party/cvfpu/ directory). "
                              "Has no effect on files outside third_party/ "
                              "-- those are already mutable by default. "
                              "Cannot override the wrapper exclusion.")
    parser.add_argument("--out_json", default=None,
                         help="Optional path to write the result JSON; "
                              "if omitted, prints to stdout")
    args = parser.parse_args()
    main(args.tcl, args.out_json, args.evolution_target)