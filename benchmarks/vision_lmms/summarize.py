"""Print the metrics of every lmms-eval results file under OUT and, for each samples file, the
output-token distribution ("at cap" = hit MAX_NEW_TOKENS, i.e. no final answer).

    python -I summarize.py jobs/<RUN_ID>/vision_lmms 65536
"""
import glob
import json
import os
import sys

out, cap = sys.argv[1], int(sys.argv[2])

for f in sorted(glob.glob(os.path.join(out, "**", "*_results.json"), recursive=True)):
    r = json.load(open(f))
    print(f"== {os.path.relpath(f, out)}  ({r.get('total_evaluation_time_seconds', '?')} s)")
    for task, m in r.get("results", {}).items():
        n = (r.get("n-samples", {}).get(task) or {}).get("effective", "?")
        vals = {k.split(",")[0]: v for k, v in m.items() if "stderr" not in k and k != "alias" and isinstance(v, (int, float))}
        print(f"   {task:24} n={n:<5} " + "  ".join(f"{k}={v:.4f}" for k, v in vals.items()))

bins = [(0, 2048, "<2k"), (2048, 8192, "2-8k"), (8192, 16384, "8-16k"), (16384, cap * 0.99, "16k-cap"), (cap * 0.99, 1e18, "at cap")]
for f in sorted(glob.glob(os.path.join(out, "**", "*_samples_*.jsonl"), recursive=True)):
    n, empty = [], 0
    for line in open(f):
        s = json.loads(line)
        tc = s.get("token_counts") or []
        tc = tc[0] if isinstance(tc, list) and tc else tc
        v = tc.get("output_tokens") if isinstance(tc, dict) else None
        if v is not None:
            n.append(v)
        resp = s.get("filtered_resps")
        resp = resp[0] if isinstance(resp, list) and resp else resp
        empty += not (resp or "").strip() if isinstance(resp, str) else 0
    if not n:
        print(f"[tokens] {os.path.basename(f)}: no token counts, empty responses={empty}")
        continue
    n.sort()
    q = lambda p: n[min(len(n) - 1, int(p * len(n)))]
    print(f"[tokens] {os.path.basename(f)} n={len(n)} p50={q(.5)} p90={q(.9)} max={n[-1]} empty={empty}  "
          + "  ".join(f"{lab}:{sum(a <= x < b for x in n)}" for a, b, lab in bins))
