# Benchmark results — qwen4-35b-a3b-nvfp4

Model: `RadixArk/Qwen4-35B-A3B-NVFP4` (snapshot `7d83fac3`, ModelOpt NVFP4 checkpoint, auto-detected), self-hosted.
Run date: 2026-12-07.
Served with SGLang (image `lmsysorg/sglang:qwen4`, same as the FP8 run), **TP 1 on one RTX PRO 6000 Blackwell (96 GB, sm_120)**,
node `hoanq3-rtx6000x2-slurm-1`, Slurm job 25267. Flags are the same Qwen4 cookbook flags as the FP8/BF16 runs:

```
--trust-remote-code --tp 1 --qsa-indexer-dtype fp8_e4m3
--linear-attn-prefill-backend flashinfer --linear-attn-decode-backend flashinfer --mamba-ssm-dtype bfloat16
--speculative-algorithm NEXTN --speculative-num-steps 3 --speculative-eagle-topk 1 --speculative-num-draft-tokens 4
--linear-attn-verify-backend triton --reasoning-parser qwen4 --tool-call-parser qwen4
```

Server stats: `kv_cache_dtype=auto` resolved to FP4 (`fp4_e4m3_block16`, 4.68M tokens), `max_running_requests` = 48,
MTP accept length 2.42 on average (FP8 run: about 2.5), mean decode throughput about 1440 tok/s with all suites running.

Bench client image: `ghcr.io/noridom1/llm-quality-benchmark:testing`, same config as
[qwen4-35b-a3b-fp8](../qwen4-35b-a3b-fp8/README.md): `max_gen_toks` = **65536**, same subsets, temperature 0, same client
concurrency. Raw artifacts: `jobs/qwen4-35b-a3b-nvfp4/` on the bench host; serve logs in
`/shared/phucnlt2/job-logs/rtx-25267/`.

**Incomplete run.** The RTX node had to be released, so the serve job was cancelled at 14:30 (+07) after 4 h. SciCode
(64 of 113 sub-steps generated) and the vision suite (lmms-eval keeps answers in memory until all 8 tasks finish) were
lost and have no score. SWE-bench Pro and DeepSWE were not planned.

## Summary — text

| Benchmark | qwen4-35b-a3b-nvfp4 | qwen4-35b-a3b-fp8 | qwen4-35b-a3b-bf16 |
|---|---|---|---|
| GPQA Diamond (flexible-extract) | **84.85%** | 85.35% | 84.34% |
| MMLU-Pro (504) | **83.53%** | 81.94% | 83.13% |
| LiveCodeBench (Pass@1, 200) | **86.0%** (172/200) | 84.5% | 80.5% |
| SciCode (sub-steps / whole problem) | not finished | 37.7% / 6.67% | 33.3% / 3.33% |
| HLE (LLM-judge deepseek-v4-pro) | **24.0%** (60/250) | 31.6% | 26.0% |
| BFCL v4 single-turn (Non-Live / Live) | **84.77% / 77.35%** | 84.19% / 77.57% | 84.69% / 77.13% |
| Vision (8 lmms-eval tasks) | not finished | see FP8 README | see BF16 README |

NVFP4 matches FP8 and BF16 on GPQA, MMLU-Pro, LiveCodeBench and BFCL (gaps of 0.5-5 points, inside the noise of
200-500 questions; LiveCodeBench is even higher than both). HLE is lower than FP8 (24.0 vs 31.6) but close to BF16
(26.0); FP8 and BF16 already differ by 5.6 points on the same 250 questions, so this does not show a clear
quantization loss.

## Per-benchmark notes

| Benchmark | CCU | Notes |
|---|---|---|
| GPQA | 8 | 198 q, flexible-extract (strict-match 0 as in the other runs). |
| MMLU-Pro | 8 | 36 q/subject x 14 = 504. |
| LiveCodeBench | 8 (MULTIPROCESS) | first 200, n=1, temp 0. |
| SciCode | 8 | stopped at 64/113 generated sub-steps when the node was released. No score. |
| HLE | 16 | 250 q, all answers generated before the cancel (checked: no empty or truncated responses). The judge step was cut by the cancel and rerun separately (`scripts/judge_hle.sh`, judge only, no model calls): exact-match 33/125, multiple-choice 27/125. Only the main judge was run; no second judge or self-judge (the server was gone). |
| BFCL | 16 threads | single_turn only (`--partial-eval`). Non-Live and Live from the per-category score files. |
| Vision | 16 | ran from 10:44 to 14:30, about 70% through by the server request count, lost on cancel. |

## Caveats

- **Hardware.** RTX PRO 6000 (sm_120), same node as the FP8 run; BF16 ran on an H200. All three runs ran all text
  suites concurrently on one GPU.
- **Thinking.** `reasoning_effort=high` injected by the bench host proxy (`dsv41_proxy_18001.py` on `172.17.0.1:8082`,
  a copy of the FP8-run proxy pointed at tunnel port 18001), which also drops `stop`.
- **Temperature 0**, versus the vendor-recommended 1.0, for comparability with the other runs.
- **KV cache.** FP4 KV on top of NVFP4 weights, as in the FP8 run on the same GPU (also FP4 KV). Only weights differ
  between the FP8 and NVFP4 runs.
- The checkpoint is a third-party quantization (RadixArk), not an official Qwen release.

## Status

4/6 text benchmarks scored plus HLE (5/6); SciCode and vision not finished because the RTX node was released.
To finish: serve on a Blackwell GPU again, rerun SciCode (`benchmarks/scicode/run.sh`, same RUN_ID; resume via
`inspect eval-retry` is untested) and the vision suite from scratch (about 4 h on one GPU).
