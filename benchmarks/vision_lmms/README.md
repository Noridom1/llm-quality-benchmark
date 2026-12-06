# Vision benchmarks (lmms-eval)

Image understanding benchmarks for VLMs, run with [lmms-eval](https://github.com/EvolvingLMMs-Lab/lmms-eval)
(pinned commit `096b249`, v0.7.4) through its `openai` model against an OpenAI-compatible endpoint.

| Capability | Benchmark | lmms-eval task | Docs | Metric | Scorer |
|---|---|---|---|---|---|
| Everyday scenes | RealWorldQA | `realworldqa` | 765 | exact_match | rule |
| Knowledge + reasoning on images | MMMU (val) | `mmmu_val` | 900 | mmmu_acc | rule (option/answer extraction) |
| | MMMU-Pro | `mmmu_pro_standard`, `mmmu_pro_vision` | 1730 + 1730 | mmmu_acc | rule; report the mean of the two |
| Text in images | OCRBench | `ocrbench` | 1000 | ocrbench_accuracy (x1000 = score) | rule (substring match) |
| Documents | DocVQA (val) | `docvqa_val` | 5349 | anls | rule |
| Charts | ChartQA | `chartqa` | 2500 | relaxed_overall | rule (5% numeric tolerance) |
| Visual hallucination | HallusionBench | `hallusion_bench_image` | 951 | aAcc / qAcc / fAcc | LLM judge |

Doc counts are the stock splits; check them with `setup.sh` (prefetch prints them).

## Policy

- Stock task YAMLs, stock prompts, stock scorers. A model that ignores the answer format fails that item.
- Only two things are overridden: `max_new_tokens` (65536 for every task, as in the text campaign; the
  stock caps of 16-128 tokens would cut a thinking model off before its answer) and transport
  (streaming, `reasoning_content` fallback when `content` is empty).
- The non-`reasoning` task variants are used. The `*_reasoning` variants add a `<think>` system prompt and
  a format reward, which is not the published metric.

## HallusionBench judge

The stock scorer asks `gpt-4` (raw HTTP, `max_tokens=16`) whether the prediction conflicts with the
reference answer. Here the request goes to `HLE_JUDGE_BASE_URL` with `HLE_JUDGE_API_KEY`, model
`deepseek/deepseek-v4.1-flash` (`LMMS_JUDGE_MODEL`), thinking disabled. `sitecustomize.py` swaps key, model and
thinking flags; the prompt and the correct/incorrect parsing are unchanged. Report the judge next to the
score; it is not the gpt-4 of the paper. Check it with `run.sh judge-check` (6 known cases).

## Files

| File | Role |
|---|---|
| `setup.sh` | bench host, once: uv, venv in `/data/phucnlt2/lmms-eval/.venv`, prefetch datasets into `/data/phucnlt2/lmms-eval/hf` |
| `env.sh` | paths and the default task list |
| `run.sh` | a run; output in `jobs/$RUN_ID/vision_lmms/` (results json, samples jsonl, response cache) |
| `entry.py` | lmms-eval CLI with optional stratified `--limit` (`STRATIFY=<doc field>`) |
| `sitecustomize.py` | streaming + reasoning fallback (model under test), judge re-keying (HallusionBench) |
| `summarize.py` | metrics per task + output-token distribution (`at cap` = no final answer) |
| `judge_check.py` | judge sanity check through the stock judge function |

## Run

```bash
# bench host, repo root; .env points at the endpoint under test (OPENAI_BASE_URL, API_KEY, MODEL_NAME)
benchmarks/vision_lmms/setup.sh                                  # once
RUN_ID=x benchmarks/vision_lmms/run.sh judge-check               # judge works?
RUN_ID=<run> LIMIT=10 TASKS=chartqa,ocrbench benchmarks/vision_lmms/run.sh   # smoke
RUN_ID=<run> nohup benchmarks/vision_lmms/run.sh > jobs/<run>-vision.log 2>&1 &   # full
```

`--use_cache jobs/$RUN_ID/vision_lmms/cache` keeps responses, so a rerun of an interrupted run only sends
the missing requests. A response that came back empty is cached too: delete the cache to retry those.
For a self-hosted model the endpoint comes from the Slurm tunnel (`VISION_BASE_URL=http://127.0.0.1:18000/v1`,
`VISION_API_KEY_FILE=<file with the job key>`); see `.claude/skills/run-benchmark-campaign`.
