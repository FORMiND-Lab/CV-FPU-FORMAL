#!/usr/bin/env python3
"""
evo_stats.py — EvoRTL 执行过程成本统计脚手架。

数据源（全部真实，非估算）：
  - token / cost / duration : opencode.db (message.data JSON 里的 tokens/cost/time)
        * 子代理阶段 -> 按其 session_id 精确聚合
        * 主编排阶段 -> 按时间窗口聚合, 并 exclude 子代理 session, 避免重复计入
  - verification time / peak memory : hector 原始日志
        * elapsed: 取 TCL 自打的 "=== <label> elapsed: N seconds ==="(纯求解, 不含编译/非累计)
        * peak memory: 取日志最后一个 "Peak Memory(MB):N"(session 累计峰值)

用法:
  # 登记一个子代理阶段(精确)
  evo_stats.py add --stage "Step1 mutation" --session ses_xxx [--hector_log a.log b.log] [--note ...]
  # 登记一个主编排阶段(时间窗口, 排除子代理)
  evo_stats.py add --stage "evo-rtl" --window auto --exclude_session ses_a ses_b [--note ...]
  # 登记一个只有 hector 成本的子行(token 含在父阶段)
  evo_stats.py add --stage "  ├─ 插bug验证" --hector_log v0.log --parent "Step1 mutation"
  # 生成报告
  evo_stats.py report [--out report.md]
"""
import argparse, json, sqlite3, re, os, sys, time, subprocess, threading
from pathlib import Path

DEFAULT_DB = os.path.expanduser("~/.local/share/opencode/opencode.db")
LEDGER = Path(__file__).with_name("ledger.json")

ELAPSED_RE  = re.compile(r'===\s*(?P<label>.+?)\s+elapsed:\s*(?P<sec>[\d.]+)\s*seconds\s*===')
PEAKMEM_RE  = re.compile(r'Peak Memory\(MB\)\s*:\s*(?P<mb>[\d.]+)')

def load_ledger():
    return json.loads(LEDGER.read_text()) if LEDGER.exists() else {"db": DEFAULT_DB, "stages": []}

def save_ledger(d):
    LEDGER.write_text(json.dumps(d, indent=2, ensure_ascii=False))

def msg_token_cost(d):
    if d.get("role") != "assistant":
        return 0, 0.0
    tk = d.get("tokens") or {}; ca = tk.get("cache") or {}
    n = (tk.get("input",0) or 0)+(tk.get("output",0) or 0)+(tk.get("reasoning",0) or 0)\
        +(ca.get("read",0) or 0)+(ca.get("write",0) or 0)
    return n, (d.get("cost",0) or 0)

def agg_by_session(cur, sid):
    tok=0; cost=0.0; cnt=0; tmin=tmax=None
    for tc, data in cur.execute("select time_created,data from message where session_id=?", (sid,)):
        n,c = msg_token_cost(json.loads(data))
        if n==0 and c==0: continue
        tok+=n; cost+=c; cnt+=1
        tmin = tc if tmin is None else min(tmin,tc)
        tmax = tc if tmax is None else max(tmax,tc)
    dur = (tmax-tmin)/1000.0 if tmin is not None else 0.0
    return tok, cost, cnt, dur, tmin, tmax

def agg_by_window(cur, t0, t1, exclude):
    tok=0; cost=0.0; cnt=0
    for sid, tc, data in cur.execute("select session_id,time_created,data from message"):
        if sid in exclude: continue
        if tc < t0 or tc > t1: continue
        n,c = msg_token_cost(json.loads(data))
        if n==0 and c==0: continue
        tok+=n; cost+=c; cnt+=1
    return tok, cost, cnt, (t1-t0)/1000.0

def hector_cost(paths):
    el=None; pk=None
    for p in paths:
        if not Path(p).exists(): continue
        txt = Path(p).read_text(errors="ignore")
        ms = ELAPSED_RE.findall(txt)
        if ms: el = float(ms[-1][1]) if el is None else el+float(ms[-1][1])
        pks = PEAKMEM_RE.findall(txt)
        if pks: pk = max(pk or 0, float(pks[-1]))
    return el, pk

# ---- live container memory sampling (real machine-side footprint) ----
_UNIT = {"B":1/1024/1024, "KIB":1/1024, "MIB":1.0, "GIB":1024.0,
         "KB":1/1024, "MB":1.0, "GB":1024.0}

def _to_mb(s):
    m = re.match(r'([\d.]+)\s*([A-Za-z]+)', s.strip())
    if not m: return None
    return float(m.group(1)) * _UNIT.get(m.group(2).upper(), 0)

def _sample_container(container):
    """return (container_mem_mb, proc_rss_sum_mb) one-shot, or (None,None)."""
    cm = rss = None
    try:
        out = subprocess.run(["docker","stats","--no-stream","--format","{{.MemUsage}}",container],
                             capture_output=True, text=True, timeout=10).stdout.strip()
        cm = _to_mb(out.split("/")[0]) if out else None
    except Exception: pass
    try:
        out = subprocess.run(["docker","exec",container,"sh","-c",
                              "ps -eo rss= 2>/dev/null | awk '{s+=$1} END{print s}'"],
                             capture_output=True, text=True, timeout=10).stdout.strip()
        rss = float(out)/1024.0 if out else None
    except Exception: pass
    return cm, rss

def cmd_watch(a):
    """evo_stats.py watch --container C --out f.json --interval 0.5 -- <cmd...>"""
    stop = threading.Event()
    peak = {"container_mem_mb":0.0, "proc_rss_sum_mb":0.0, "n":0}
    def sampler():
        while not stop.is_set():
            cm, rss = _sample_container(a.container)
            if cm: peak["container_mem_mb"] = max(peak["container_mem_mb"], cm)
            if rss: peak["proc_rss_sum_mb"] = max(peak["proc_rss_sum_mb"], rss)
            peak["n"] += 1
            stop.wait(a.interval)
    th = threading.Thread(target=sampler, daemon=True); th.start()
    t0 = time.time()
    rc = subprocess.call(a.cmd) if a.cmd else 0
    stop.set(); th.join(timeout=5)
    res = {"container":a.container, "duration_s":round(time.time()-t0,1),
           "samples":peak["n"], "interval_s":a.interval, "cmd_returncode":rc,
           "container_mem_max_mb":round(peak["container_mem_mb"],1),
           "proc_rss_sum_max_mb":round(peak["proc_rss_sum_mb"],1)}
    Path(a.out).write_text(json.dumps(res, indent=2, ensure_ascii=False))
    print(json.dumps(res, indent=2, ensure_ascii=False))
    print(f"[watch] peak written to {a.out}", file=sys.stderr)
    return rc

def cmd_add(a):
    d = load_ledger()
    d["stages"].append({
        "stage": a.stage, "session": a.session, "window": a.window,
        "exclude_session": a.exclude_session or [], "hector_log": a.hector_log or [],
        "mem_watch_json": a.mem_watch_json, "parent": a.parent, "note": a.note,
    })
    save_ledger(d); print("added:", a.stage)

def cmd_report(a):
    d = load_ledger()
    con = sqlite3.connect(d.get("db", DEFAULT_DB)); cur = con.cursor()
    # auto window bounds = span of all sub-agent sessions
    bounds=[]
    for s in d["stages"]:
        if s.get("session"):
            _,_,_,_,tmin,tmax = agg_by_session(cur, s["session"])
            if tmin: bounds += [tmin, tmax]
    gmin, gmax = (min(bounds), max(bounds)) if bounds else (0,0)
    rows=[]
    for s in d["stages"]:
        tok=cost=dur=None; el=pk=None; wmem=None
        if s.get("session"):
            tok,cost,_,dur,_,_ = agg_by_session(cur, s["session"])
        elif s.get("window"):
            t0,t1 = (gmin,gmax) if s["window"]=="auto" else s["window"]
            tok,cost,_,dur = agg_by_window(cur, t0, t1, set(s.get("exclude_session",[])))
        if s.get("hector_log"):
            el,pk = hector_cost(s["hector_log"])
        if s.get("mem_watch_json") and Path(s["mem_watch_json"]).exists():
            wmem = json.loads(Path(s["mem_watch_json"]).read_text())
        rows.append((s["stage"], dur, tok, cost, el, pk, wmem, s.get("note")))
    out=["| 阶段 | Duration | Total Tokens | Cost | Verification Time | Peak Memory |",
         "|---|---|---|---|---|---|"]
    extra_notes=[]
    for st,dur,tok,cost,el,pk,wmem,note in rows:
        if wmem:
            memcell = f"{wmem['container_mem_max_mb']:.0f}MB (实测容器)"
            extra_notes.append(f"- {st}: 实测容器峰值={wmem['container_mem_max_mb']:.0f}MB, "
                               f"进程RSS和峰值={wmem['proc_rss_sum_max_mb']:.0f}MB"
                               + (f", vcf自报={pk:.0f}MB" if pk else ""))
        elif pk is not None:
            memcell = f"{pk:.0f}MB (vcf自报)"
        else:
            memcell = "—"
        out.append("| {} | {} | {} | {} | {} | {} |".format(
            st,
            "—" if dur is None else f"{dur:.0f}s",
            "—" if tok is None else f"{tok:,}",
            "—" if cost is None else f"${cost:.4f}",
            "—" if el is None else f"{el:.0f}s",
            memcell,
        ))
    md="\n".join(out)
    print(md)
    if a.out:
        notes=[f"- {st}: {note}" for st,_,_,_,_,_,_,note in rows if note]
        body = md
        if extra_notes: body += "\n\n## 内存实测明细\n" + "\n".join(extra_notes)
        if notes: body += "\n\n## 备注\n" + "\n".join(notes)
        Path(a.out).write_text(body+"\n", encoding="utf-8")
        print("\n[written]", a.out, file=sys.stderr)

def main():
    p=argparse.ArgumentParser(); sp=p.add_subparsers(dest="cmd", required=True)
    pa=sp.add_parser("add"); pa.set_defaults(fn=cmd_add)
    pa.add_argument("--stage", required=True); pa.add_argument("--session")
    pa.add_argument("--window"); pa.add_argument("--exclude_session", nargs="*")
    pa.add_argument("--hector_log", nargs="*"); pa.add_argument("--mem_watch_json")
    pa.add_argument("--parent"); pa.add_argument("--note")
    pr=sp.add_parser("report"); pr.set_defaults(fn=cmd_report); pr.add_argument("--out")
    pw=sp.add_parser("watch"); pw.set_defaults(fn=cmd_watch)
    pw.add_argument("--container", default="eda-hector")
    pw.add_argument("--out", required=True)
    pw.add_argument("--interval", type=float, default=0.5)
    pw.add_argument("cmd", nargs=argparse.REMAINDER,
                    help="-- 后接被监控的命令")
    a=p.parse_args()
    if getattr(a,"cmd",None) and a.cmd and a.cmd[0]=="--": a.cmd=a.cmd[1:]
    sys.exit(a.fn(a) or 0)

if __name__=="__main__":
    main()
