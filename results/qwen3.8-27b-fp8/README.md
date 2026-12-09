# Benchmark results — qwen3.8-27b-fp8

Model: `Qwen/Qwen3.8-27B-FP8` (snapshot `017b9c7a`, FP8 from the checkpoint config), self-hosted. Run date: 2026-12-07.
Served with SGLang (image `lmsysorg/sglang:qwen4`, same image as the Qwen4 runs), **TP 1 on one H200** (`hgx-h200-02`),
Slurm job 25156. Flags:

```
--trust-remote-code --tp 1
--speculative-algorithm NEXTN --speculative-num-steps 3 --speculative-eagle-topk 1 --speculative-num-draft-tokens 4
--reasoning-parser qwen3 --tool-call-parser qwen3_coder
```

Server stats: KV cache BF16 (`kv_cache_dtype=auto`, 718k tokens), `max_running_requests` = 29 (set by SGLang from
memory), context 262144, MTP accept length about 3.05.

Bench client image: `ghcr.io/noridom1/llm-quality-benchmark:testing`. Config matches
[qwen4-35b-a3b-fp8](../qwen4-35b-a3b-fp8/README.md): `max_gen_toks` = **65536**, same subsets, temperature 0, same
client concurrency. Vision: lmms-eval (pinned 096b249) with stock prompts and scorers, `max_new_tokens` = 65536
([benchmarks/vision_lmms](../../benchmarks/vision_lmms/README.md)). Raw artifacts: `jobs/qwen3.8-27b-fp8/` on the bench host.

SWE-bench Pro and DeepSWE (docker benchmarks) were not run.

## Summary — text

| Benchmark | qwen3.8-27b-fp8 | qwen4 fp8 `xhigh` | qwen4-35b-a3b-fp8 (`high`) | qwen4-35b-a3b-bf16 | qwen4-35b-a3b-nvfp4 |
|---|---|---|---|---|---|
| GPQA Diamond (flexible-extract) | **86.87%** | 82.83% | 85.35% | 84.34% | 84.85% |
| MMLU-Pro (504) | **81.55%** | 83.93% | 81.94% | 83.13% | 83.53% |
| LiveCodeBench (Pass@1, 200) | **96.5%** (193/200) | 85.5% | 84.5% | 80.5% | 86.0% |
| SciCode (sub-steps / whole problem) | **43.0% / 10.0%** (3/30) | 39.5% / 10.0% | 37.7% / 6.67% | 33.3% / 3.33% | not finished |
| HLE (LLM-judge deepseek-v4-pro) | **31.2%** (78/250) | 27.2% | 31.6% | 26.0% | 24.0% |
| BFCL v4 single-turn (Non-Live / Live) | **86.77% / 80.46%** | 82.23% / 75.65% | 84.19% / 77.57% | 84.69% / 77.13% | 84.77% / 77.35% |
| SWE-bench Pro / DeepSWE | not run | | | | |

Qwen3.8-27B is clearly ahead on LiveCodeBench (+12 points over Qwen4 FP8), ahead on SciCode and BFCL (+2.6 / +2.9),
and level on GPQA, MMLU-Pro and HLE. Qwen3.8 ran at its default and maximum effort `xhigh`; Qwen4 at its default
`high`. A Qwen4 FP8 rerun at `xhigh` ([qwen4-35b-a3b-fp8-xhigh](../qwen4-35b-a3b-fp8-xhigh/README.md)) does not close
the gap (LiveCodeBench 85.5%, BFCL 82.23 / 75.65), so the effort setting does not explain it.

## Summary — vision (lmms-eval)

| Task | n | Metric | qwen3.8-27b-fp8 | qwen4 fp8 `xhigh` | qwen4 fp8 `high` | qwen4 bf16 `high` |
|---|---|---|---|---|---|---|
| RealWorldQA | 765 | exact_match | **83.66%** | 83.01% | 82.61% | 83.01% |
| MMMU (val) | 900 | mmmu_acc | **81.44%** | 79.33% | 81.56% | 81.00% |
| MMMU-Pro standard (10 options) | 1730 | mmmu_acc | 76.99% | 73.18% | 75.67% | |
| MMMU-Pro vision | 1730 | mmmu_acc | 74.80% | 72.66% | 75.20% | |
| MMMU-Pro (mean of the two) | | | **75.90%** | 72.92% | 75.43% | 75.52% |
| OCRBench | 1000 | accuracy | **85.30%** (853/1000) | 88.60% | 88.60% | 87.90% |
| DocVQA (val) | 5349 | ANLS | **96.69%** | 81.20% | 96.81% | 96.73% |
| ChartQA | 2500 | relaxed overall (human / augmented) | **82.52%** (81.44 / 83.60) | 66.00% | 83.84% | 84.60% |
| HallusionBench (judge deepseek-v4.1-flash) | 951 | aAcc / fAcc / qAcc | **76.24 / 57.80 / 57.14** | 76.66 / 59.54 / 59.78 | 77.08 / 60.12 / 59.56 | 77.50 / 60.40 / 60.88 |

Vision is level with Qwen4-35B-A3B overall: slightly ahead on RealWorldQA and MMMU-Pro, behind on OCRBench (-3.3) and
a little behind on ChartQA and HallusionBench. Qwen4 FP8 at `xhigh` scores lower than at `high` on vision (DocVQA 81.2,
ChartQA 66.0, MMMU-Pro 72.9): it often ignores the short-answer format and 305 samples hit the cap
([details](../qwen4-35b-a3b-fp8-xhigh/README.md)).

Output lengths: no empty answers. 20 samples hit the 65536 cap (HallusionBench 13, MMMU-Pro standard 3, vision 4),
counted as wrong; Qwen4 FP8 had 1. Thinking is longer at `xhigh` (MMMU-Pro p90 about 13k tokens).

## Per-benchmark notes

| Benchmark | CCU | Notes |
|---|---|---|
| GPQA | 8 | 198 q, flexible-extract 86.87% (strict-match 0, as in the other runs). |
| MMLU-Pro | 8 | 36 q/subject x 14 = 504. |
| LiveCodeBench | 8 (MULTIPROCESS) | 85.5% | first 200, n=1, temp 0. Contamination caveat of `release_latest` applies. |
| SciCode | 8 | 39.5% / 10.0% | 30/65, seed 42, without_background. 4 "fail to extract python code" steps, counted as wrong. |
| HLE | 16 | 250 q. Main judge deepseek-v4-pro 78/250 (exact 43/125, MC 35/125); second judge qwen3.7-plus 82/250; self-judge 79/250 (not reported). |
| BFCL | 16 threads | single_turn only (`--partial-eval`). Non-Live and Live from the per-category score files. |
| Vision | 16 | all 8 tasks in one lmms-eval run, 5.9 h (Qwen4 FP8 on H200: 2.8 h), slower because of `xhigh` thinking and the text suites sharing the GPU for the first 5 h. |

## Caveats

- **Thinking effort: each model at its own default.** Qwen3.8 supports `xhigh` (default, also its highest), `medium`
  and `low`; it rejects `high` (HTTP 400 "Unexpected reasoning effort high. Supported types are xhigh (default), medium,
  and low."). The bench proxy therefore ran with `PROXY_EFFORT=none` (it still drops `stop`) and the server default
  `xhigh` applied. Qwen4 supports `xhigh`, `high` (default), `low`, `off`; the Qwen4 runs used its default `high`, not
  its maximum. Level names are per model and not calibrated against each other. Qwen4 FP8 rerun at `xhigh` (column
  `qwen4 fp8 xhigh`, H200) moved within noise of `high` on text, so the gap is not from the effort setting; on vision
  it is worse than `high` (format failures and capped thinking).
- **400 incident.** The first launch sent `high` and every request failed with 400. That run was moved to
  `jobs/qwen3.8-27b-fp8-aborted-1796614276` and is **not** used; all numbers above are from the relaunch at 10:30 (+07).
- **Hardware.** H200, BF16 KV cache. Qwen4 FP8 and NVFP4 ran on an RTX PRO 6000 with FP4 KV; Qwen4 BF16 on an H200.
- **Temperature 0**, versus the vendor-recommended sampling, for comparability with the other runs.
- **HallusionBench judge** is DeepSeek-V4.1-Flash, not the paper's gpt-4.

## Status

6/8 text benchmarks (docker ones skipped) and 8/8 vision tasks completed on Qwen3.8-27B-FP8. Serve job 25156 cancelled
after the run.
