# Benchmark results — qwen4-35b-a3b-fp8

Model: `Qwen/Qwen4-35B-A3B-FP8` (snapshot `4d35041f`), self-hosted. Run date: 2026-12-04.
Served with SGLang 0.5.24.dev1+gcd1dc28 (image `lmsysorg/sglang:qwen4`), **TP 1 on one RTX PRO 6000 Blackwell (96 GB, sm_120)**,
node `hoanq3-rtx6000x2-slurm-1`, Slurm job 24869. Flags follow the Qwen4 cookbook for H200:

```
--trust-remote-code --tp 1 --qsa-indexer-dtype fp8_e4m3
--linear-attn-prefill-backend flashinfer --linear-attn-decode-backend flashinfer --mamba-ssm-dtype bfloat16
--speculative-algorithm NEXTN --speculative-num-steps 3 --speculative-eagle-topk 1 --speculative-num-draft-tokens 4
--linear-attn-verify-backend triton --reasoning-parser qwen4 --tool-call-parser qwen4
```

The plan was one H200 on hgx-h200-02, but the queue put a 1-GPU job there at the earliest 22 h later
(higher-priority jobs ahead), so the run moved to the idle RTX node. The model was loaded with the same
flags; MTP gave accept length about 2.5, `max_running_requests` = 48.

Bench client image: `ghcr.io/noridom1/llm-quality-benchmark:testing`. Config matches
[dsv41-flash-fp8](../dsv41-flash-fp8/README.md): `max_gen_toks` = **65536**, same subsets, temperature 0.
Vision: lmms-eval (pinned 096b249) with stock task prompts and scorers, `max_new_tokens` = 65536 ([benchmarks/vision_lmms](../../benchmarks/vision_lmms/README.md)).
Raw artifacts: `jobs/qwen4-35b-a3b-fp8/` on the bench host.

SWE-bench Pro and DeepSWE (docker benchmarks) were not run.

## Summary — text

| Benchmark | qwen4-35b-a3b-fp8 | dsv41-flash-fp8 | glm5.3-fp8 |
|---|---|---|---|
| GPQA Diamond (flexible-extract) | **85.35%** | 90.91% | 85.86% |
| MMLU-Pro (504) | **81.94%** | 87.10% | 86.31% |
| LiveCodeBench (Pass@1, 200) | **84.5%** (169/200) | 96.5% | 93.0% |
| SciCode (sub-steps / whole problem) | **37.7% / 6.67%** (2/30) | 49.1% / 16.67% | 45.6% / 13.33% |
| HLE (LLM-judge deepseek-v4-pro) | **31.6%** (79/250) | 36.8% | 38.4% |
| BFCL v4 single-turn (Non-Live / Live) | **84.19% / 77.57%** | 85.04% / 78.39% | 88.29% / 80.53% |
| SWE-bench Pro / DeepSWE | not run | | |

The reference models are much larger (DeepSeek-V4.1-Flash, GLM-5.3); Qwen4-35B-A3B has 3B active parameters.

## Summary — vision (lmms-eval)

| Task | n | Metric | Score |
|---|---|---|---|
| RealWorldQA | 765 | exact_match | **82.61%** |
| MMMU (val) | 900 | mmmu_acc | **81.56%** |
| MMMU-Pro standard (10 options) | 1730 | mmmu_acc | 75.67% |
| MMMU-Pro vision | 1730 | mmmu_acc | 75.20% |
| MMMU-Pro (mean of the two) | | | **75.43%** |
| OCRBench | 1000 | accuracy | **88.60%** (886/1000) |
| DocVQA (val) | 5349 | ANLS | **96.81%** |
| ChartQA | 2500 | relaxed overall (human / augmented) | **83.84%** (83.44 / 84.24) |
| HallusionBench (judge deepseek-v4.1-flash) | 951 | aAcc / fAcc / qAcc | **77.08 / 60.12 / 59.56** |

Output lengths: no empty answers; 1 MMMU sample hit the 65536 cap, everything else ended below 19k tokens.

## Per-benchmark notes

| Benchmark | CCU | Notes |
|---|---|---|
| GPQA | 8 | 198 q, flexible-extract 85.35% (strict-match 0, as in the reference runs: the model does not use the strict answer format). |
| MMLU-Pro | 8 | 36 q/subject x 14 = 504. |
| LiveCodeBench | 8 (MULTIPROCESS) | first 200, n=1, temp 0. Contamination caveat of `release_latest` applies. |
| SciCode | 8 | 30/65, seed 42, without_background. 1 generation failed (problem 35 step 1) plus a few "fail to extract python code" steps, all counted as wrong. |
| HLE | 16 | 250 q. Main judge deepseek-v4-pro 79/250; second judge qwen3.7-plus 80/250; self-judge 80/250 (kappa 0.97-0.99, not reported). |
| BFCL | 16 threads | single_turn only (`--partial-eval`). Non-Live and Live from the per-category score files; the CSV overall / multi-turn columns are invalid for a partial run. |
| Vision | 16 | all 8 tasks in one lmms-eval run (`jobs/qwen4-35b-a3b-fp8/vision_lmms/`), about 4.2 h. HallusionBench judge passed a 6/6 sanity check before the run. |

Text client concurrency was lowered from the reference runs (HLE 32 -> 16, MMLU-Pro 8, BFCL 32 -> 16 threads)
because the single-GPU server runs at most 48 requests at once. This changes speed only, not results.

## Caveats

- **Hardware.** RTX PRO 6000 (sm_120), not the H200 the cookbook targets. Kernels can differ, so small numeric
  differences against an H200 run are possible; throughput is not comparable.
- **Thinking.** Qwen4 thinks by default (`reasoning_effort=high`). The bench host proxy `dsv41_proxy.py` still sat in
  front of the server: it injects the same `reasoning_effort: "high"` and drops `stop`, so lm-eval stop strings cannot cut the thinking.
- **Temperature 0**, versus the vendor-recommended 1.0 (top_p 0.95, top_k 20), for comparability with the other runs.
- **KV cache.** `kv_cache_dtype=auto` resolved to FP4 (`fp4_e4m3_block16`) on the RTX PRO 6000.
- **BF16 run:** see [qwen4-35b-a3b-bf16](../qwen4-35b-a3b-bf16/README.md) (1x H200, BF16 KV). No consistent gap against FP8.

## Status

6/8 text benchmarks (no docker ones skipped) and 8/8 vision tasks completed on Qwen4-35B-A3B-FP8.
