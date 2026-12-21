#!/usr/bin/env python3
"""1.20.1：读 macOS `sample` 的输出，列出主线程和全部线程里最耗时的本应用函数和系统函数。
用法：perf_sample.py sample.txt"""
import re, sys, collections

txt = open(sys.argv[1], errors="replace").read()
lines = txt.splitlines()
# 线程块：以 "    123 Thread_..." 开头
line_re = re.compile(r"^([\s+!:|]*)(\d+)\s+(.+?)\s+\(in ([^)]+)\)")
threads = []
cur = None
for ln in lines:
    m = re.match(r"^\s{4}(\d+)\s+Thread_\d+(.*)$", ln)
    if m:
        cur = {"total": int(m.group(1)), "name": m.group(2).strip(), "incl": collections.Counter(), "self": collections.Counter()}
        threads.append(cur)
        continue
    if cur is None:
        continue
    if ln.startswith("Total number in stack") or ln.startswith("Sort by top"):
        cur = None
        continue
    m = line_re.match(ln)
    if not m:
        continue
    depth = len(m.group(1))
    n = int(m.group(2)); fn = m.group(3); lib = m.group(4)
    fn = re.sub(r"\s+\+\s+\d+.*$", "", fn)[:110]
    key = f"{fn}  [{lib}]"
    cur["incl"][key] = max(cur["incl"][key], n) if False else cur["incl"][key] + n
    cur.setdefault("stack", []).append((depth, n, key))

def selftime(t):
    st = t.get("stack", [])
    out = collections.Counter()
    for i, (d, n, k) in enumerate(st):
        child = 0
        for d2, n2, _ in st[i + 1:]:
            if d2 <= d: break
            # 直接子节点：比它深的第一层
        # 简化：self = n - 下一层子节点之和
        j = i + 1; nd = None
        while j < len(st) and st[j][0] > d:
            if nd is None: nd = st[j][0]
            if st[j][0] == nd: child += st[j][1]
            j += 1
        out[k] += max(0, n - child)
    return out

IDLE=("mach_msg","__psynch_cvwait","__workq_kernreturn","kevent","__semwait","semaphore_timedwait_trap","semaphore_wait_trap","__select","__ulock_wait")
def isidle(k): return any(x in k for x in IDLE)
allself=collections.Counter(); bylib=collections.Counter(); rows=[]
for t in threads:
    s_=selftime(t)
    busy=sum(v for k,v in s_.items() if not isidle(k))
    rows.append((busy,t,s_))
    for k,v in s_.items():
        if isidle(k): continue
        allself[k]+=v
        bylib[k.rsplit("[",1)[-1].rstrip("]")]+=v
total_busy=sum(r[0] for r in rows)
n_main=max((t["total"] for t in threads), default=1)
print(f"== busy samples across all threads: {total_busy} (one full core ≈ {n_main})")
print("== busy by library:")
for k,v in bylib.most_common(14): print(f"   {v:6d} {k}")
print("== busiest functions (self):")
for k,v in allself.most_common(25): print(f"   {v:6d} {k}")
for busy,t,s_ in sorted(rows, key=lambda r:-r[0])[:6]:
    print(f"--- thread {t['name'] or '?'} busy={busy}")
    for k,v in [(k,v) for k,v in s_.most_common(40) if not isidle(k)][:10]:
        print(f"   {v:5d} {k}")
    app=[(v,k) for k,v in t["incl"].items() if "[DarkCurrent" in k]
    for v,k in sorted(app, reverse=True)[:8]:
        print(f"   incl {v:5d} {k}")
