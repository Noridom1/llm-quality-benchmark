# Benchmark results — qwen4-35b-a3b-bf16

Model: `Qwen/Qwen4-35B-A3B` (BF16, snapshot `849378c8`), self-hosted. Run date: 2026-12-06.
Served with SGLang (image `lmsysorg/sglang:qwen4`, same as the FP8 run), **TP 1 on one H200 (141 GB)**,
node `hgx-h200-02`, Slurm job 25120. Flags are the Qwen4 cookbook flags for H200, unchanged:

```
--trust-remote-code --tp 1 --qsa-indexer-dtype fp8_e4m3
--linear-attn-prefill-backend flashinfer --linear-attn-decode-backend flashinfer --mamba-ssm-dtype bfloat16
--speculative-algorithm NEXTN --speculative-num-steps 3 --speculative-eagle-topk 1 --speculative-num-draft-tokens 4
--linear-attn-verify-backend triton --reasoning-parser qwen4 --tool-call-parser qwen4
```

KV cache dtype `auto` resolved to **BF16** (1.31M tokens), `max_running_requests` = 48, MTP accept length about 2.6.

The plan was TP 2 on two RTX PRO 6000 (`hoanq3-rtx6000x2-slurm-1`). Two serve jobs there (25058, 25090) came up and
were cancelled by root after 14 and 21 minutes; the node owner then put a 1-day reservation on the node. Partial
outputs of those attempts are in `jobs/qwen4-35b-a3b-bf16-aborted-*` and are **not used**. The run moved to the H200.

Bench client and config are identical to [qwen4-35b-a3b-fp8](../qwen4-35b-a3b-fp8/README.md) (same image, subsets,
CCU, `max_gen_toks` = 65536, temperature 0, same proxy). Raw artifacts: `jobs/qwen4-35b-a3b-bf16/` on the bench host.

SWE-bench Pro and DeepSWE (docker benchmarks) were not run.

## Summary — text

| Benchmark | qwen4-35b-a3b-bf16 | qwen4-35b-a3b-fp8 | dsv41-flash-fp8 | glm5.3-fp8 |
|---|---|---|---|---|
| GPQA Diamond (flexible-extract) | **84.34%** | 85.35% | 90.91% | 85.86% |
| MMLU-Pro (504) | **83.13%** | 81.94% | 87.10% | 86.31% |
| LiveCodeBench (Pass@1, 200) | **80.5%** (161/200) | 84.5% (169/200) | 96.5% | 93.0% |
| SciCode (sub-steps / whole problem) | **33.3% / 3.33%** (1/30) | 37.7% / 6.67% (2/30) | 49.1% / 16.67% | 45.6% / 13.33% |
| HLE (LLM-judge deepseek-v4-pro) | **26.0%** (65/250) | 31.6% (79/250) | 36.8% | 38.4% |
| BFCL v4 single-turn (Non-Live / Live) | **84.69% / 77.13%** | 84.19% / 77.57% | 85.04% / 78.39% | 88.29% / 80.53% |
| SWE-bench Pro / DeepSWE | not run | not run | | |

## Summary — vision (lmms-eval)

| Task | n | Metric | BF16 | FP8 |
|---|---|---|---|---|
| RealWorldQA | 765 | exact_match | **83.01%** | 82.61% |
| MMMU (val) | 900 | mmmu_acc | **81.00%** | 81.56% |
| MMMU-Pro standard (10 options) | 1730 | mmmu_acc | 76.30% | 75.67% |
| MMMU-Pro vision | 1730 | mmmu_acc | 74.74% | 75.20% |
| MMMU-Pro (mean of the two) | | | **75.52%** | 75.43% |
| OCRBench | 1000 | accuracy | **87.90%** | 88.60% |
| DocVQA (val) | 5349 | ANLS | **96.73%** | 96.81% |
| ChartQA | 2500 | relaxed overall (human / augmented) | **84.60%** (83.68 / 85.52) | 83.84% |
| HallusionBench (judge deepseek-v4.1-flash) | 951 | aAcc / fAcc / qAcc | **77.50 / 60.40 / 60.88** | 77.08 / 60.12 / 59.56 |

Output lengths: no empty answers, no sample at the 65536 cap (max 18.8k tokens, MMMU).

## BF16 vs FP8

No consistent direction. BF16 is higher on MMLU-Pro (+1.2), BFCL Non-Live (+0.5), ChartQA (+0.8), HallusionBench and
MMMU-Pro standard; lower on HLE (-5.6), LiveCodeBench (-4.0), SciCode (-4.4 sub-steps), GPQA (-1.0). Every gap is
within about 1.5 standard errors for its sample size (HLE n=250: SE about 2.9 points; LCB n=200: about 2.7; SciCode
30 problems), so the FP8 checkpoint shows no measurable loss against BF16 on this suite. The text gaps go the
"wrong" way for a quantization effect (BF16 lower on the reasoning-heavy sets), which points to run-to-run noise
at temperature 0 with MTP and batched kernels, not to precision.

The comparison is **not a pure weight-precision ablation**:

| | BF16 run | FP8 run |
|---|---|---|
| Weights | BF16 | FP8 |
| GPU | 1x H200 (sm_90) | 1x RTX PRO 6000 (sm_120) |
| KV cache (`auto`) | BF16 | FP4 (`fp4_e4m3_block16`) |

## Per-benchmark notes

| Benchmark | CCU | Notes |
|---|---|---|
| GPQA | 8 | 198 q, flexible-extract (strict-match 0, as in all reference runs). |
| MMLU-Pro | 8 | 36 q/subject x 14 = 504. |
| LiveCodeBench | 8 | first 200, n=1, temp 0. |
| SciCode | 8 | 30/65, seed 42, without_background. 2 generations failed (problem 63 step 6, problem 24 step 2) plus 2 "fail to extract python code" steps, counted as wrong. |
| HLE | 16 | 250 q, no empty/truncated responses (median 2.0k chars, same as FP8). Main judge deepseek-v4-pro 65/250; second judge qwen3.7-plus 66/250; self-judge 67/250 (kappa 0.96-0.97, not reported). |
| BFCL | 16 threads | single_turn only (`--partial-eval`); Non-Live and Live from the per-category score files. |
| Vision | 16 | all 8 tasks in one lmms-eval run (`jobs/qwen4-35b-a3b-bf16/vision_lmms/`), about 2.8 h. |

## Caveats

- **Thinking.** Qwen4 thinks by default; `dsv41_proxy.py` still sits in front (injects `reasoning_effort: "high"`, drops `stop`).
- **Temperature 0**, versus the vendor-recommended 1.0, for comparability with the other runs.
- **Hardware and KV dtype differ from the FP8 run** (table above).

## Status

6/8 text benchmarks (docker ones skipped) and 8/8 vision tasks completed on Qwen4-35B-A3B BF16. Serve job 25120 cancelled.
