# Benchmark results — ergo-mxfp4

Model: `Amazon-FMR/Ergo` (1.1T MoE, 55B active, MXFP4 checkpoint, self-host). Run dates: 2026-12-03 to 2026-12-07.
Served with SGLang (`lmsysorg/sglang:ergo`, digest `sha256:9ee14efc…`, sglang `0.0.0.dev1+gf27c133cb`) directly on
**b300-dev-02** (8x B300 SXM6, no Slurm), TP 8 / EP 8:

```
python3 -m sglang.launch_server --model-path Amazon-FMR/Ergo --served-model-name ergo-mxfp4 \
  --tp-size 8 --ep-size 8 --moe-a2a-backend none --moe-runner-backend flashinfer_mxfp4 \
  --context-length 1048576 --max-running-requests 256
```

The server was first started with `--context-length 262144` (2026-12-03 17:50 +07) and restarted at 1M context
(2026-12-04 10:24 +07, the model card's `max_position_embeddings`), because DeepSWE trials hit `ContextWindowExceeded` at 262k.
The six non-agentic benchmarks finished before the restart; none of them came close to 262k, so they are not affected.
Bench client image: `ghcr.io/noridom1/llm-quality-benchmark:testing`, run on the same node. `max_gen_toks` = **65536**,
temperature 0, same subsets as [dsv41-nvfp4](../dsv41-nvfp4/README.md) and [glm5.3-fp8](../glm5.3-fp8/README.md).
Raw artifacts: `~/ergo/llm-quality-benchmark/jobs/ergo-mxfp4*/` on b300-dev-02.

## Summary

| Benchmark | ergo-mxfp4 | dsv41-nvfp4 | dsv41-flash-fp8 | glm5.3-fp8 |
|---|---|---|---|---|
| SWE-bench Pro (Pass@1, 200, network blocked, **git history stripped**) | ❌ stopped at 70/200: 65/70 hit the 250-call limit (format loop) | 77.0% ⚠️ | 55.0% ⚠️ | 69.5% ⚠️ |
| DeepSWE (reward, 64) | **65.6%** (42/64) | 70.3% | 65.6% | 75.0% |
| Terminal-Bench 4.x (63 tasks, k=1, smoke run) | **14.3%** (9/63); Harbor mean 15.5% (9/58) ⚠️ | – | – | – |
| GPQA Diamond (flexible-extract) | **88.89%** (176/198) | 88.89% | 90.91% | 85.86% |
| MMLU-Pro (504), bold answers accepted | **86.51%** (436/504) | 87.10% | 87.10% | 86.31% |
| MMLU-Pro (504), stock scorer | 70.44% (355/504) | – | – | – |
| LiveCodeBench (Pass@1, 200) | **96.0%** (192/200) | 96.0% | 96.5% | 93.0% |
| SciCode (sub-steps / whole problem) | **43.9% / 13.33%** (4/30) | 50.9% / 13.33% | 49.1% / 16.67% | 45.6% / 13.33% |
| HLE (LLM-judge deepseek-v4-pro) | **42.0%** (105/250) | 40.8% | 36.8% | 38.4% |
| BFCL v4 single-turn (Non-Live / Live) | **81.15% / 74.09%** | 84.40% / 75.87% | 85.04% / 78.39% | 88.29% / 80.53% |

⚠️ The reference SWE-bench Pro scores were run with the git-history leak (see their READMEs) and are not comparable
with this run, which strips git history before the agent starts.

Reading: on knowledge and reasoning Ergo MXFP4 is level with the references (GPQA, MMLU-Pro after the bold fix, LCB)
and has the highest HLE so far (+1.2 over dsv41-nvfp4, within noise on 250 questions). It is a few points lower on
SciCode sub-steps (-1.7 to -7.0) and on BFCL (Non-Live -3.3 to -7.1, Live -1.8 to -6.4); the BFCL gap comes mostly
from Java and JavaScript (see notes).

On the agentic side DeepSWE (65.6%) equals dsv41-flash-fp8 and is below dsv41-nvfp4 and glm5.3-fp8. SWE-bench Pro
could not be scored: Ergo answers mini-swe-agent with JSON tool calls instead of the required single ```bash block,
and at temperature 0 it repeats this until the 250-call limit in 93% of the finished instances. Terminal-Bench is a
smoke run on an overloaded server (41/63 trials hit the 8 h agent timeout) and is a lower bound.

## Per-benchmark notes

| Benchmark | CCU | Notes |
|---|---|---|
| GPQA | 32 | flexible-extract, 198 q, 176 correct, 0 invalid. strict-match 0% is the known lm-eval template artifact. 3 responses ran out of tokens (thinking spilled into content, 140-195k chars); one of them was extracted as `(S)`. |
| MMLU-Pro | 32 | 36 q/subject x 14 subjects. Stock regex `answer is \(?([A-J])\)?` marked **90/504** answers `[invalid]` because Ergo writes `The answer is **(F)**.` (markdown bold). By user decision the headline score accepts bold: strip `*`, then apply the same stock regex. 89/90 then extract, 81 of them correct -> **436/504 = 86.51%**; 1 answer (business) still has no answer line. Stock score 70.44% is kept for reference. Rescore script and output: `~/ergo/mmlu_rescore.py`, `~/ergo/mmlu_pro_rescored_bold_ok_ergo-mxfp4.json`. Per subject (stock -> bold ok, of 36): biology 30->34, business 22->32, chemistry 27->33, computer_science 22->33, economics 27->33, engineering 20->33, health 25->29, history 22->22, law 29->31, math 32->35, other 24->26, philosophy 27->30, physics 19->35, psychology 29->30. History (61%) is a real weakness, not a format issue. |
| LiveCodeBench | 32 (MULTIPROCESS) | first 200 problems, n=1. 192/200 (easy 65/66, medium 95/97, hard 32/37). All problems are dated 2023-05 to 2024-07, so the same contamination caveat as the GLM/DSV runs applies. The 8 failures are real code errors (wrong answer, TLE, runtime/syntax error; one used the character `⊕` instead of `^`). |
| SciCode | 16 | 30/65 problems, seed 42, without_background. 43.9% sub-steps, 4/30 whole problems. Problem 22: no code could be extracted for any of its 3 steps (empty files). Problem 37 step 2: "Failed to generate response" (single request failure, counted as fail). |
| HLE | 32 | 250 q (125 exact-match + 125 multiple-choice). deepseek-v4-pro judge: EM 59 + MC 46 = **105/250 (42.0%)**. Second judge qwen3.7-plus 110/250, Ergo self-judge 107/249; kappa vs deepseek 0.959 (qwen) / 0.984 (self). **29/250 responses hit the 65k-token limit** without a final answer (scored wrong); in about 13 of them the output is a degenerate repetition loop (e.g. `The hound ... The hound ...`, `. . . .`, `H_? H_? ...`), the rest are long but coherent reasoning. Kept as-is. |
| BFCL | 64 threads | single_turn (`--partial-eval`), 13/13 categories. Non-Live 81.15, Live 74.09, from the per-category score files (CSV overall / multi-turn are invalid for a partial run). Weak spots: simple_java 65.0% (21/100 `type_error`: lists/maps passed as strings, e.g. `'[101, 202, 303]'` instead of an ArrayList), simple_javascript 62.0% (8/50 answered in prose/markdown code instead of a function call). simple_python 89.2%, multiple 90.5%, parallel 85.0%, parallel_multiple 77.0%, irrelevance 85.8%; live_simple 79.8%, live_multiple 73.2%, live_irrelevance 83.0%. |
| SWE-bench Pro | 4 shards x 16 | **Stopped, not scored.** Agent sandbox `--network none` **and git history stripped** before the agent starts: `jobs/overrides/swebench_pro_nonet_strip.yaml` overrides the entrypoint with `git_strip_entry.sh` (remove remotes, all refs except the current branch, stash, reflog; `git gc --prune=now`). Tested on the NodeBB image: 32,331 -> 25,451 commits (= HEAD history), 543 -> 0 refs, ~6 s. Runs `ergo-mxfp4-nonet-strip-s{1..4}` (started 2026-12-06 16:40, stopped 2026-12-07 09:50 by user decision). When stopped, 70/200 instances had finished: **5 `Submitted`, 65 `LimitsExceeded`** (250 model calls, about 4 h each). In the looping instances almost every turn is the format error `found 0 actions` (Ergo emits a JSON tool call, mini-swe-agent needs one ```bash block), so no command runs and the patch is empty. Counted as model failures (stock prompt, no proxy rewriting). Even if all 5 submitted patches passed, the score would be ≤ 2.5% of 200 (7% of the 70 finished); the eval step was not run. Not used: `...-ctx262k-aborted` (262k context), `...-2h-sandbox-aborted` (sandbox `sleep 2h` expired under the slow server; fixed with `container_timeout: 48h`), `...-stream-aborted` (client-side streaming stall, see caveats). |
| DeepSWE | 8 | `64tasks-ccu8`, base URL `http://172.17.0.1/v1` (port-80 proxy). **42/64 = 65.6%**, all 64 trials scored: 48 ran to completion (41 reward 1), 16 `AgentTimeoutError` at the 90 min agent limit (1 of them still reward 1). f2p 0.72, p2p 0.999. 21 trials of the first pass were infrastructure failures (11 HTTP 503 at the first call, 10 `RuntimeError` DNS timeout at image build) and were rerun via resume; the first resume failed with HTTP 401 for all 21 (pier stores the API key masked in `config.json` and replays it), so they were moved to `~/ergo/deepswe-401-removed/`, `config.json` was patched with the real key and the resume repeated. Not used: `64tasks-ccu8-503fail-ufw`, `64tasks-ccu8-ctx262k-aborted` (`ContextWindowExceeded` at 262k). |
| Terminal-Bench | 12 | `tb-latest-k1-ccu12`, 54 h wall time. Harbor 0.27.0, `terminal-bench/terminal-bench@latest` (66 tasks), 3 GPU tasks excluded (`fp8-rmsnorm-gemm`, `jax-speedrun-gpu`, `math-eval-grader`) -> 63, agent `terminus-2`, k=1, 3 retries. Smoke run only. **9 reward 1.0**, 49 reward 0, 5 without reward (`Timeout` in environment/verifier). Harbor's mean over the 58 rewarded trials is 15.5%; counting the 5 as failures over 63 gives **14.3%**. 41 trials hit the stock 8 h agent timeout (`timeout_sec = 28800`), with 37 retries in total: the server was shared with DeepSWE and SWE-Pro (KV usage > 90%, ~1.3-1.5k tok/s total), so this measures the model under heavy serving load and is a lower bound. CCU 12 instead of the planned 24 because of the Docker address-pool limit shared with DeepSWE. An earlier 262k attempt `tb-latest-k2-ccu8` (12 trials) is not used. |

## Caveats

- **Always reasoning.** Ergo always thinks; there is no effort switch. `ergo_proxy.py` (:8081) only drops `stop`
  (lm-eval's `until: ["Question:"]` would fire inside the thinking and create stub answers); nothing else is changed.
- **Temperature 0**, for comparability with the earlier runs. Greedy decoding plus long thinking produced the
  repetition loops seen in HLE (about 13/250). Not yet known whether this is MXFP4-specific; compare with MXFP8.
- **Higher CCU than the reference runs** (32 instead of 8 for GPQA / MMLU-Pro / LCB), since the server is local
  with 8 GPUs. Temperature 0 makes the score independent of CCU apart from batch-level numeric noise.
- **MMLU-Pro scoring deviates from stock** (bold answers accepted, user decision). Both numbers are reported.
- **LiveCodeBench contamination.** Problems from 2023-05 to 2024-07 predate the model, so 96% is likely inflated,
  as for the other models.
- **Context 262k -> 1M mid-campaign.** Only the agentic runs were restarted; the six non-agentic benchmarks ran at 262k.
- **DeepSWE 503 incident (UFW).** The node's firewall (default deny incoming/routed) blocked the per-trial squid
  proxies from reaching the port-80 proxy, so agents got HTTP 503 at the first call and exited with
  `NonZeroAgentExitCodeError`. Fixed with temporary UFW rules allowing 172.16.0.0/12 and 192.168.0.0/16 to port 80;
  affected trials are excluded or rerun.
- **SWE-bench Pro format loop.** Ergo replies to mini-swe-agent with JSON tool calls instead of one ```bash block.
  The stock harness answers with a format error; at temperature 0 Ergo repeats the same reply until `LimitsExceeded`
  (65/70 finished instances). This is a model failure under the stock rules; the run was stopped at 70/200.
- **SWE-bench Pro streaming stall.** The repo's mini-swe-agent streams by default (`MSWEA_STREAM`, a GLM patch). For
  each chunk litellm queues a logging/cost task; with 16 workers per process the client used 100% CPU and could not
  read responses (64 sockets with MB of unread data, 4 requests on the server). Rerun with `MSWEA_STREAM=0`.
- **SWE-bench Pro sandbox expiry.** mini-swe-agent's default `container_timeout: 2h` killed sandboxes of instances
  that ran longer on the slow server. Rerun with `48h`.
- **DeepSWE resume and masked key.** pier writes the API key masked into `config.json`; `resume` replays it and every
  trial gets HTTP 401. Patch the real key into `config.json` before resuming.
- **Docker address pools vs. the node's management network.** With DeepSWE (16 networks) and Terminal-Bench running,
  Docker allocated 172.27.0.0/16, which contains the jump host's address (172.27.108.x), so SSH to the node hung.
  Worked around with a placeholder network reserving that range plus a host route; remove both after the campaign.
- **Shared server for the agentic runs.** DeepSWE, SWE-bench Pro and Terminal-Bench ran at the same time on one
  server, so per-trial time limits (DeepSWE 90 min, Terminal-Bench 8 h) were hit more often than on a dedicated server.
- **SWE-bench Pro is git-stripped**, unlike the reference runs, so it is not comparable with their (leaked) scores.
- **Hardware / stack.** B300 + MXFP4 + a model-specific SGLang build; throughput is not comparable with the H200 runs.

## Status

Complete except SWE-bench Pro, which was stopped at 70/200 by user decision because of the format loop (not scored).
Vision benchmarks are not applicable: Ergo is text-only (`ErgoForCausalLM`, the server rejects `image_url` with 400).
MXFP8 (`Amazon-FMR/Ergo-mxfp8`) is being benchmarked next, non-agentic benchmarks only, in `results/ergo-mxfp8/`.
