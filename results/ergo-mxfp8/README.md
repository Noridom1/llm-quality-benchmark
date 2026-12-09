# Benchmark results — ergo-mxfp8

Model: `Amazon-FMR/Ergo-mxfp8` (1.1T MoE, 55B active, MXFP8 checkpoint, self-host). Run date: 2026-12-07.
Same node, image and client as [ergo-mxfp4](../ergo-mxfp4/README.md): SGLang (`lmsysorg/sglang:ergo`, digest
`sha256:9ee14efc…`, sglang `0.0.0.dev1+gf27c133cb`) on **b300-dev-02** (8x B300 SXM6, no Slurm), TP 8 / EP 8:

```
python3 -m sglang.launch_server --model-path Amazon-FMR/Ergo-mxfp8 --served-model-name ergo-mxfp8 \
  --tp-size 8 --ep-size 8 --moe-a2a-backend none --moe-runner-backend deep_gemm \
  --context-length 1048576 --max-running-requests 256 \
  --mem-fraction-static 0.82 --cuda-graph-max-bs-prefill 2048
```

The last two flags are needed for MXFP8 only. The weights take 151 GB per GPU (MXFP4: about 100 GB). With the default
`--mem-fraction-static` 0.901 the server ran out of memory during the DeepGEMM warmup / prefill CUDA graph capture;
0.82 alone still ran out of memory at the 12-16k-token prefill graphs. Both flags only change the KV-cache size and
which prefill sizes are graph-captured; they do not change the outputs.

Bench client image: `ghcr.io/noridom1/llm-quality-benchmark:testing`, same node, same `bench.sh` as MXFP4:
`max_gen_toks` = **65536**, temperature 0, same subsets and CCU, through `ergo_proxy.py` (:8081, drops `stop`).
Raw artifacts: `~/ergo/llm-quality-benchmark/jobs/ergo-mxfp8/` on b300-dev-02.

**Scope: the six non-agentic benchmarks, plus DeepSWE** (user decision). SWE-bench Pro and
Terminal-Bench were not run for MXFP8 (on MXFP4, SWE-bench Pro was stopped because of a format loop, see the MXFP4 README).
Vision benchmarks do not apply: Ergo is text-only.

## Summary

| Benchmark | ergo-mxfp8 | ergo-mxfp4 | dsv41-nvfp4 | dsv41-flash-fp8 | glm5.3-fp8 |
|---|---|---|---|---|---|
| GPQA Diamond (flexible-extract) | **92.42%** (183/198) | 88.89% | 88.89% | 90.91% | 85.86% |
| MMLU-Pro (504), bold answers accepted | **87.50%** (441/504) | 86.51% | 87.10% | 87.10% | 86.31% |
| MMLU-Pro (504), stock scorer | 73.02% (368/504) | 70.44% | – | – | – |
| LiveCodeBench (Pass@1, 200) | **96.5%** (193/200) | 96.0% | 96.0% | 96.5% | 93.0% |
| SciCode (sub-steps / whole problem) | **42.1% / 10.0%** (3/30) | 43.9% / 13.33% | 50.9% / 13.33% | 49.1% / 16.67% | 45.6% / 13.33% |
| HLE (LLM-judge deepseek-v4-pro) | **48.0%** (120/250) | 42.0% | 40.8% | 36.8% | 38.4% |
| BFCL v4 single-turn (Non-Live / Live) | **81.65% / 76.68%** | 81.15% / 74.09% | 84.40% / 75.87% | 85.04% / 78.39% | 88.29% / 80.53% |
| DeepSWE (64 tasks, reward) | **73.4%** (47/64) | 65.6% (42/64) | 70.3% | 65.6% | 75.0% |

Reading: MXFP8 is equal to or above MXFP4 on five of six benchmarks: HLE +6.0 (15 questions), GPQA +3.5
(7 questions), BFCL Live +2.6, MMLU-Pro +1.0, LCB +0.5. SciCode is lower (-1.8 sub-steps, one problem fewer). All of these
gaps are within about two standard errors at these sample sizes (HLE ±3.1, GPQA ±1.9 per score), so they point to
little or no quality loss from MXFP4, not to a proven MXFP8 advantage. HLE 48.0% is the highest of all runs so far. DeepSWE +7.8 over MXFP4 (5 tasks; ±5.6 per score at n=64), also
within noise, but MXFP8 ran DeepSWE with the server to itself (MXFP4 shared it with other benchmarks).

## Per-benchmark notes

| Benchmark | CCU | Notes |
|---|---|---|
| GPQA | 32 | flexible-extract, 198 q, 183 correct. strict-match 0% is the known lm-eval template artifact. 4 responses are longer than 120k characters (MXFP4: 3). |
| MMLU-Pro | 32 | 36 q/subject x 14 subjects. Same bold rescore as MXFP4 (strip `*`, then the stock regex; `~/ergo/mmlu_rescore.py`, output `~/ergo/mmlu_pro_rescored_bold_ok_ergo-mxfp8.json`): stock 368 -> **441/504**; 4 answers still have no answer line (business 3, psychology 1; MXFP4: 1). Per subject (stock -> bold ok, of 36): biology 33->35, business 22->32, chemistry 28->34, computer_science 22->33, economics 31->34, engineering 26->32, health 25->31, history 21->22, law 26->30, math 27->35, other 22->24, philosophy 29->32, physics 25->36, psychology 31->31. History (61%) is weak in both quants. |
| LiveCodeBench | 32 (MULTIPROCESS) | first 200 problems, n=1. 193/200 (easy 66/66, medium 95/97, hard 32/37). Failed: 2849, 3000, 3018, 3203, 3211, 3233, 3344 (MXFP4 also failed 3211, 3233, 3344). One solution crashed the test runner with deep recursion (segfault trace in the log); scored as a fail by the stock harness. Same contamination caveat as the other runs. |
| SciCode | 16 | 30/65 problems, seed 42, without_background. 42.1% sub-steps, 3/30 whole problems, 1:40 h. 10 "Fail to extract python code" messages (MXFP4: 8); empty generated files for steps 2.1 and 22.1 (MXFP4: 22.1-22.3). No generation failures. |
| HLE | 32 | 250 q (125 exact-match + 125 multiple-choice). deepseek-v4-pro judge: EM 65 + MC 54 = **120/250 (48.0%)** (MXFP4: 59 + 46). Second judge qwen3.7-plus 118/250, self-judge 119/250; kappa vs deepseek 0.984 (qwen) / 0.992 (self). 27/250 responses are longer than 120k characters (MXFP4: 26), and 16 end in a repetition loop (MXFP4: 13), counted with the same heuristic (repetitive last 3k characters). So the looping comes from Ergo + greedy decoding, not from MXFP4. Kept as-is (scored wrong). |
| BFCL | 64 threads | single_turn (`--partial-eval`), 13/13 categories. Non-Live 81.65 (mean of simple [mean of python/java/javascript], multiple, parallel, parallel_multiple), Live 76.68 (1036/1351 over live simple/multiple/parallel/parallel_multiple), same formula as MXFP4 (which reproduces 81.15 / 74.09). The CSV overall (58.91 / 77.50) is invalid for a partial run. simple_python 90.75%, simple_java 64.0%, simple_javascript 66.0%, multiple 90.5%, parallel 85.0%, parallel_multiple 77.5%, irrelevance 86.7%; live_simple 83.3%, live_multiple 75.5%, live_parallel 62.5%, live_parallel_multiple 66.7%, live_relevance 75.0%, live_irrelevance 82.9%. Java/JavaScript remain the weak spots, as in MXFP4. |

## Caveats

- **Always reasoning, temperature 0, `stop` dropped by the proxy**: same as MXFP4.
- **Server flags differ from MXFP4** (`--mem-fraction-static 0.82 --cuda-graph-max-bs-prefill 2048`, MoE runner
  `deep_gemm` instead of `flashinfer_mxfp4`). Memory/performance settings only.
- **MMLU-Pro scoring deviates from stock** (bold answers accepted, user decision); both numbers are reported.
- **Small samples.** HLE 250, GPQA 198, SciCode 30 problems: differences of a few points between the quants are noise-level.
- **LiveCodeBench contamination**: problems from 2023-05 to 2024-07.
- **Hardware / stack.** B300 + model-specific SGLang build; not comparable in speed with the H200 runs.

## DeepSWE

64 tasks, CCU 8 (`bench.sh mxfp8 deepswe`), base URL `http://172.17.0.1/v1` via the port-80 proxy, job
`jobs/ergo-mxfp8/deepswe/64tasks-ccu8`. Unlike MXFP4, the server ran DeepSWE alone. Final: **47/64 = 73.4%**
(f2p 0.879, p2p 0.999, partial 0.969), 5 `AgentTimeoutError` (90 min, scored 0), no infrastructure errors
(no 401/403/503/DNS).

Ran in two parts on the same node, server command and job:

1. 2026-12-07 13:08-20:50 +07: 58/64 trials, 44 reward 1 (4 timeouts). Paused by user request (node needed).
2. 2026-12-09 20:31-22:10 +07: server restarted with the same flags; the 6 interrupted trials (no `result.json`;
   moved to `~/ergo/deepswe-interrupted-1209-2030/`) were rerun by resuming the job: geo-shapeindex, ipython,
   psd-tools passed; pwntools, superjson failed; dateutil timed out. +3.
   Before resuming, the real API key had to be patched into the job's `config.json` (pier stores it masked; resume
   replays it and every trial gets 401, see MXFP4).

**SSH outage during part 2.** Each DeepSWE trial creates two compose networks (`_default`,
`_pier-egress-internal`), allocated from 172.18.0.0/16 upward. With 6 trials in flight one of them got
172.27.0.0/16, whose connected route captured the jump host's source range (172.27.108.0/22), and direct ssh to
b300-dev-02 timed out (~20:33-21:50). The trials were not affected; access went via b300-dev-03 meanwhile, and a
specific route `172.27.108.0/22 via 10.230.87.1` restored direct ssh. Before future agentic runs on the dev nodes,
keep concurrency low enough to stay below 172.27, or configure Docker `default-address-pools`.

## Status

The six non-agentic benchmarks completed on 2026-12-07 (10:22-12:25 +07). DeepSWE completed on 2026-12-09
(47/64, see above); server stopped after the run.
SWE-bench Pro and Terminal-Bench were not run for MXFP8.
