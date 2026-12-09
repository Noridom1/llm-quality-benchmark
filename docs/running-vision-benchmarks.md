# Running the vision benchmarks (lmms-eval)

Eight image tasks run with lmms-eval (pinned `096b249`, v0.7.4) against any OpenAI-compatible endpoint.
Code: [`benchmarks/vision_lmms/`](../benchmarks/vision_lmms/README.md). Runs on the bench host, from the repo root
(`/data/phucnlt2/llm-quality-benchmark`). Output: `jobs/<RUN_ID>/vision_lmms/`.

| Benchmark | lmms-eval task | n | Metric |
|---|---|---|---|
| RealWorldQA | `realworldqa` | 765 | exact_match |
| MMMU (val) | `mmmu_val` | 900 | mmmu_acc |
| MMMU-Pro | `mmmu_pro_standard`, `mmmu_pro_vision` | 1730 + 1730 | mmmu_acc, report the mean |
| OCRBench | `ocrbench` | 1000 | accuracy |
| DocVQA (val) | `docvqa_val` | 5349 | ANLS |
| ChartQA | `chartqa` | 2500 | relaxed_overall |
| HallusionBench | `hallusion_bench_image` | 951 | aAcc / fAcc / qAcc (LLM judge) |

Stock prompts, YAMLs and scorers. Only `max_new_tokens` (65536) and transport (streaming, `reasoning_content`
fallback) are changed.

## 1. Setup (once)

```bash
benchmarks/vision_lmms/setup.sh      # uv + venv in /data/phucnlt2/lmms-eval/.venv, prefetch datasets into .../hf
```

`.env` in the repo root needs:

- `OPENAI_BASE_URL`: usually the thinking proxy `http://172.17.0.1:8081/v1`.
- `API_KEY`, `MODEL_NAME`: the model under test.
- `HF_TOKEN`
- `HLE_JUDGE_BASE_URL`, `HLE_JUDGE_API_KEY`: the HallusionBench judge (`deepseek/deepseek-v4.1-flash`).

For a Slurm-served model, `launch_qwen4.sh` writes `API_KEY` and `MODEL_NAME` into `.env` from the job key on stdin.

## 2. Run

```bash
RUN_ID=x benchmarks/vision_lmms/run.sh judge-check                          # judge sanity, expect 6/6
RUN_ID=<run> LIMIT=10 TASKS=chartqa,ocrbench benchmarks/vision_lmms/run.sh  # smoke test
mkdir -p jobs/<run>/vision_lmms
RUN_ID=<run> CONCURRENCY=16 setsid nohup benchmarks/vision_lmms/run.sh \
  > jobs/<run>/vision_lmms/run.log 2>&1 < /dev/null &                       # full run, survives logout
```

| Env | Default | Meaning |
|---|---|---|
| `RUN_ID` | required | output dir name |
| `TASKS` | all 8 (`env.sh`) | comma-separated task list |
| `LIMIT` | all | samples per task |
| `CONCURRENCY` | 32 | parallel requests; use 16 for a 1-GPU server (`max_running_requests` 48) |
| `MAX_NEW_TOKENS` | 65536 | generation cap |
| `VISION_BASE_URL`, `VISION_API_KEY_FILE` | from `.env` | override the endpoint |

A full run took 2.8 h (Qwen4-35B-A3B, 1x H200) to 4.2 h (1x RTX PRO 6000) at concurrency 16.

## 3. Results

At the end `run.sh` prints `summarize.py`: metrics per task and the output-token distribution. Rerun it by hand:

```bash
/data/phucnlt2/lmms-eval/.venv/bin/python -I benchmarks/vision_lmms/summarize.py jobs/<run>/vision_lmms 65536
```

Check `at cap` (no final answer) and empty answers before quoting scores. Example write-up:
[`results/qwen4-35b-a3b-fp8`](../results/qwen4-35b-a3b-fp8/README.md).

## Notes

- **No mid-run resume.** lmms-eval keeps responses in memory and writes `jobs/<run>/vision_lmms/cache` only when all
  tasks finish. A run that is killed (or whose server goes away) loses everything and restarts from zero. After a
  finished run, rerunning the same command is served from the cache. Empty responses are cached too: delete the cache
  to retry them.
- **No progress in `run.log`.** tqdm writes `\r` without a newline, and `run.sh` filters output through
  `grep --line-buffered`, so progress shows only at the end. Estimate progress from the server log instead.
- **Thinking models.** Keep the proxy in the path (it injects `reasoning_effort` and drops `stop`). Without it,
  answers are short or cut.
- **Judge.** HallusionBench uses DeepSeek-V4.1-Flash instead of the paper's gpt-4. Name the judge next to the score.
- **Stopping a run.** `pkill -u $USER -f "vision_lmms/entry.py"` (only your own processes).
