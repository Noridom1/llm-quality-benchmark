# Benchmark results — qwen4-35b-a3b-fp8-xhigh

Same model as [qwen4-35b-a3b-fp8](../qwen4-35b-a3b-fp8/README.md), rerun at `reasoning_effort=xhigh` (Qwen4's highest
level) instead of the default `high`, to check whether the gap to [qwen3.8-27b-fp8](../qwen3.8-27b-fp8/README.md)
(which ran at its own default and maximum `xhigh`) comes from the effort setting. Text suites (2026-12-07) and the
vision suite (2026-12-08, separate serve job 25352, same node and flags).

Model: `Qwen/Qwen4-35B-A3B-FP8` (snapshot `4d35041f`, same as the `high` run). Served with SGLang (image
`lmsysorg/sglang:qwen4`), **TP 1 on one H200** (`hgx-h200-02`), Slurm job 25328 (text) and 25352 (vision), same cookbook flags as the `high` run:

```
--trust-remote-code --tp 1 --qsa-indexer-dtype fp8_e4m3
--linear-attn-prefill-backend flashinfer --linear-attn-decode-backend flashinfer --mamba-ssm-dtype bfloat16
--speculative-algorithm NEXTN --speculative-num-steps 3 --speculative-eagle-topk 1 --speculative-num-draft-tokens 4
--linear-attn-verify-backend triton --reasoning-parser qwen4 --tool-call-parser qwen4
```

Server stats: KV cache BF16 (2.37M tokens), `max_running_requests` = 48, MTP accept length 2.41, mean decode
throughput about 1750 tok/s. The bench proxy (`dsv41_proxy_env.py`, `172.17.0.1:8081`) ran with `PROXY_EFFORT=xhigh`;
a smoke request through it returned 200 before launch. Bench client and config are identical to the `high` run
(`max_gen_toks` 65536, same subsets, temperature 0, same CCU). All six suites ran concurrently and finished in 1 h 45.
Raw artifacts: `jobs/qwen4-35b-a3b-fp8-xhigh/` on the bench host.

## Summary — text

| Benchmark | qwen4 fp8 `xhigh` | qwen4 fp8 `high` | qwen4 bf16 `high` | qwen3.8-27b-fp8 `xhigh` |
|---|---|---|---|---|
| GPQA Diamond (flexible-extract) | **82.83%** (164/198) | 85.35% | 84.34% | 86.87% |
| MMLU-Pro (504) | **83.93%** (423/504) | 81.94% | 83.13% | 81.55% |
| LiveCodeBench (Pass@1, 200) | **85.5%** (171/200) | 84.5% | 80.5% | 96.5% |
| SciCode (sub-steps / whole problem) | **39.5% / 10.0%** (3/30) | 37.7% / 6.67% | 33.3% / 3.33% | 43.0% / 10.0% |
| HLE (LLM-judge deepseek-v4-pro) | **27.2%** (68/250) | 31.6% | 26.0% | 31.2% |
| BFCL v4 single-turn (Non-Live / Live) | **82.23% / 75.65%** | 84.19% / 77.57% | 84.69% / 77.13% | 86.77% / 80.46% |

`xhigh` does not move Qwen4: every suite is within 2.5 points of the `high` run except HLE (-4.4), with gains and
losses in both directions, the same spread as FP8 vs BF16 at `high`. The LiveCodeBench gap to Qwen3.8-27B stays at
11 points, and BFCL is still 4-5 points behind. The effort setting does not explain the gap.

## Summary — vision (lmms-eval)

Stock prompts and scorers, `max_new_tokens` 65536, concurrency 16, same harness as the `high` run. 4.4 h on one H200
(the `high` FP8 run: 2.8 h on H200).

| Task | n | Metric | qwen4 fp8 `xhigh` | qwen4 fp8 `high` | qwen4 bf16 `high` | qwen3.8-27b-fp8 `xhigh` |
|---|---|---|---|---|---|---|
| RealWorldQA | 765 | exact_match | **83.01%** | 82.61% | 83.01% | 83.66% |
| MMMU (val) | 900 | mmmu_acc | **79.33%** | 81.56% | 81.00% | 81.44% |
| MMMU-Pro standard | 1730 | mmmu_acc | 73.18% | 75.67% | | 76.99% |
| MMMU-Pro vision | 1730 | mmmu_acc | 72.66% | 75.20% | | 74.80% |
| MMMU-Pro (mean) | | | **72.92%** | 75.43% | 75.52% | 75.90% |
| OCRBench | 1000 | accuracy | **88.60%** | 88.60% | 87.90% | 85.30% |
| DocVQA (val) | 5349 | ANLS | **81.20%** | 96.81% | 96.73% | 96.69% |
| ChartQA | 2500 | relaxed overall (human / augmented) | **66.00%** (51.76 / 80.24) | 83.84% | 84.60% | 82.52% |
| HallusionBench (judge deepseek-v4.1-flash) | 951 | aAcc / fAcc / qAcc | **76.66 / 59.54 / 59.78** | 77.08 / 60.12 / 59.56 | 77.50 / 60.40 / 60.88 | 76.24 / 57.80 / 57.14 |

`xhigh` makes vision worse, for two reasons that are format and length, not perception:

- **Ignores the short-answer instruction.** DocVQA and ChartQA prompts ask for "a single word or phrase". At `xhigh`
  Qwen4 often answers in a sentence with the value in bold (`The document is sent to **Paul**, as written in ...`).
  The stock scorers compare the whole string, so these count as wrong. Share of answers with `**`: DocVQA 17.4%
  (`high`: 0.0%), ChartQA 24.7% (0.1%). Diagnostic only, not a reported score: taking the first bold span (or the
  first line) as the answer gives DocVQA ANLS 96.2% and ChartQA about 88.5% (own relaxed-match, more lenient than
  stock), so the underlying reading is unchanged.
- **Thinking that does not stop.** 305 samples hit the 65536 cap with no final answer (MMMU-Pro vision 123, standard
  106, MMMU 48, HallusionBench 13, ChartQA 7, OCRBench 5, RealWorldQA 3), counted as wrong; the `high` run had 1.
  The capped traces end in loops like "OK, writing the response. ... Let me write it up." MMMU-Pro p90 output length
  is about 18-20k tokens.

Same pattern as text: `xhigh` is not a better setting for Qwen4. For vision it is clearly worse under stock scoring.

## Why `xhigh` changes little

- In the model's own encoder (`encoding_qwen4.py` in the checkpoint), the effort level only inserts a system message
  `"Reasoning effort is set to xhigh."`; `xhigh`, `high`, `low`, `off` are the supported values, `high` is the default.
- A/B on the same server, 5 hard prompts, temperature 0, completion tokens per prompt:

  | effort | p0 | p1 | p2 | p3 | p4 |
  |---|---|---|---|---|---|
  | low | 1664 | 4034 | 746 | 34643 | 458 |
  | high | 60000 (cap) | 7014 | 804 | 47252 | 1364 |
  | xhigh | 27073 | 4171 | 960 | 50478 | 437 |

  `xhigh` is not consistently longer than `high` (2 of 5 longer). The level is a soft hint, not a budget.

## Per-benchmark notes

| Benchmark | CCU | Notes |
|---|---|---|
| GPQA | 8 | 198 q, flexible-extract. |
| MMLU-Pro | 8 | 36 q/subject x 14 = 504. |
| LiveCodeBench | 8 (MULTIPROCESS) | first 200, n=1, temp 0. |
| SciCode | 8 | 30/65, seed 42, without_background. |
| HLE | 16 | 250 q. Main judge deepseek-v4-pro 68/250 (exact 36/125, MC 32/125); second judge qwen3.7-plus 70/250; self-judge 70/250 (1 unparseable verdict; not reported). |
| Vision | 16 | all 8 tasks in one lmms-eval run, 4.4 h, 14,925 calls, 35.4M output tokens. No empty answers. |
| BFCL | 16 threads | single_turn only (`--partial-eval`). 1 malformed tool call (`live_irrelevance_765-274-1`), counted as wrong. |

## Caveats

- **Hardware differs from the `high` FP8 run.** `xhigh` ran on an H200 with BF16 KV; the `high` FP8 run ran on an
  RTX PRO 6000 with FP4 KV. Weights and flags are the same. The BF16 `high` run (H200) is the closer hardware match.
- **Single run, temperature 0.** Differences of 1-3 points on 200-500 questions are within run-to-run noise.
- Vision ran in a separate serve job (25352) on the same node, same checkpoint and flags, with no text suites
  sharing the GPU.

## Status

6/6 text benchmarks and 8/8 vision tasks completed. Serve jobs 25328 and 25352 cancelled after their runs.
