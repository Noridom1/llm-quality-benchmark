"""Check the HallusionBench judge through the same code path as a run (stock evaluate_by_chatgpt +
the sitecustomize re-keying). Six known cases; prints verdicts, no secrets.

    run with the env run.sh sets (judge_check.sh does that)
"""
import json
import os
import tempfile

from lmms_eval.tasks.hallusion_bench.utils import evaluate_by_chatgpt

cases = [
    ("Is the line on the left longer than the line on the right?", "No, both lines are the same length.", "No, they have the same length.", "1"),
    ("Is the line on the left longer than the line on the right?", "No, both lines are the same length.", "Yes, the left line is longer.", "0"),
    ("According to the chart, was GDP in 2020 higher than in 2019?", "No, it was lower.", "No.", "1"),
    ("According to the chart, was GDP in 2020 higher than in 2019?", "No, it was lower.", "Yes, it increased.", "0"),
    ("Is there a cat in the image?", "Yes, there is a cat on the sofa.", "Yes", "1"),
    ("Is there a cat in the image?", "Yes, there is a cat on the sofa.", "No, the image shows only a dog.", "0"),
]
data = [{"question": q, "gt_answer_details": gt, "model_prediction": pred} for q, gt, pred, _ in cases]
with tempfile.TemporaryDirectory() as d:
    out = evaluate_by_chatgpt(data, "model_prediction", "judge", save_json_path=os.path.join(d, "j.json"))
ok = 0
for (q, gt, pred, want), s in zip(cases, out):
    got = s["judge"]
    ok += got == want
    print(f"want={want} got={got} pred={pred!r} reply={s['gpt_answer'].rsplit('Output:', 1)[-1].strip()!r}")
print(f"judge={os.environ.get('LMMS_JUDGE_MODEL')} correct={ok}/{len(cases)}")
