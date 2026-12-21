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

for t in sorted(threads, key=lambda t: -t["total"])[:4]:
    s = selftime(t)
    idle = sum(v for k, v in s.items() if "mach_msg" in k or "__psynch_cvwait" in k or "__workq_kernreturn" in k or "kevent" in k or "__semwait" in k)
    print(f"--- thread {t['name'] or '?'} samples={t['total']} idle≈{idle}")
    print("  self time:")
    for k, v in s.most_common(18):
        print(f"   {v:5d} {k}")
    print("  inclusive (app code):")
    app = [(v, k) for k, v in t["incl"].items() if "[DarkCurrent" in k]
    for v, k in sorted(app, reverse=True)[:22]:
        print(f"   {v:5d} {k}")
