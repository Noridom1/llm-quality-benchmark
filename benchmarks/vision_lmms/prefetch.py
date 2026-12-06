"""Download the datasets of lmms-eval tasks into $HF_HOME, through lmms-eval's own task loader
(so the exact dataset_path / name / split of each stock YAML is used), and print doc counts.

    python prefetch.py realworldqa,mmmu_val,...
"""
import sys
import time

from lmms_eval.tasks import TaskManager, get_task_dict

tasks = [t for t in sys.argv[1].split(",") if t]
tm = TaskManager()
for name in tasks:
    t0 = time.time()
    try:
        d = get_task_dict([name], tm)
    except Exception as e:  # keep going: one broken task should not block the others
        print(f"✗ {name}: {type(e).__name__}: {e}", flush=True)
        continue
    for tname, task in d.items():
        docs = task.eval_docs if hasattr(task, "eval_docs") else None
        n = len(docs) if docs is not None else "?"
        print(f"✓ {tname}: {n} docs ({time.time() - t0:.0f}s)", flush=True)
