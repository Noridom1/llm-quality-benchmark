#!/usr/bin/env bash
# Vision benchmarks with lmms-eval (stock task YAMLs, stock prompts and scorers) against the
# OpenAI-compatible endpoint in .env. Run on the bench host after setup.sh.
#
#   RUN_ID=qwen4-35b-a3b-fp8 benchmarks/vision_lmms/run.sh                # all TASKS (env.sh)
#   RUN_ID=... LIMIT=20 TASKS=chartqa,ocrbench benchmarks/vision_lmms/run.sh   # smoke test
#   RUN_ID=x benchmarks/vision_lmms/run.sh judge-check      # HallusionBench judge only
#
# Env:
#   RUN_ID           required; output in jobs/$RUN_ID/vision_lmms/
#   TASKS LIMIT      lmms-eval task list (default: env.sh), samples per task (default: all)
#   CONCURRENCY      parallel requests (default 32)
#   MAX_NEW_TOKENS   generation cap for every task (default 65536, same as the text campaign;
#                    the stock caps of 16-128 tokens would cut a thinking model's answer)
#   STRATIFY         doc field for a round-robin --limit spread (optional)
#   ENV_FILE         env file (default .env)
#   VISION_BASE_URL / VISION_API_KEY_FILE   override OPENAI_BASE_URL / API_KEY from .env
#   LMMS_JUDGE_BASE_URL / LMMS_JUDGE_API_KEY / LMMS_JUDGE_MODEL   HallusionBench judge
#                    (default HLE_JUDGE_* from .env, model deepseek/deepseek-v4.1-flash)
# No secret is printed. lmms-eval logs HF_TOKEN in its "Evaluation tracker args" line: filtered.
set -euo pipefail
cd "$(dirname "$0")/../.."
HERE=benchmarks/vision_lmms
. "$HERE/env.sh"
: "${RUN_ID:?set RUN_ID}"
set -a; . "./${ENV_FILE:-.env}"; set +a

BASE_URL=${VISION_BASE_URL:-$OPENAI_BASE_URL}
if [[ -n ${VISION_API_KEY_FILE:-} ]]; then KEY=$(tr -d '\n' < "$VISION_API_KEY_FILE"); else KEY=$API_KEY; fi
MODEL=${MODEL_NAME#openai/}
CONC=${CONCURRENCY:-32}
MAXTOK=${MAX_NEW_TOKENS:-65536}
OUT=jobs/$RUN_ID/vision_lmms
mkdir -p "$OUT"

# Model under test: the openai model reads OPENAI_API_BASE + OPENAI_API_KEY.
export OPENAI_API_BASE=$BASE_URL OPENAI_API_KEY=$KEY HF_TOKEN
# HallusionBench judge: raw HTTP to $OPENAI_API_URL, re-keyed by the sitecustomize shim.
export OPENAI_API_URL=${LMMS_JUDGE_BASE_URL:-${HLE_JUDGE_BASE_URL:-}}
export LMMS_JUDGE_KEY=${LMMS_JUDGE_API_KEY:-${HLE_JUDGE_API_KEY:-}}
export LMMS_JUDGE_MODEL=${LMMS_JUDGE_MODEL:-deepseek/deepseek-v4.1-flash}
if [[ ,$TASKS, == *,hallusion_bench_image,* && ( -z $OPENAI_API_URL || -z $LMMS_JUDGE_KEY ) ]]; then
  echo "✗ hallusion_bench_image needs a judge: set HLE_JUDGE_BASE_URL/HLE_JUDGE_API_KEY in .env" >&2; exit 2
fi
# Streaming + reasoning_content fallback + judge routing
export LMMS_STREAM_PATCH=1 PYTHONPATH="$PWD/$HERE${PYTHONPATH:+:$PYTHONPATH}"
[[ -n ${STRATIFY:-} ]] && export LMMS_STRATIFY_FIELD=$STRATIFY

if [[ ${1:-} == judge-check ]]; then   # test the HallusionBench judge only, no model calls
  exec "$LMMS_VENV/bin/python" -u "$HERE/judge_check.py"
fi

LIMIT_ARG=(); [[ -n ${LIMIT:-} ]] && LIMIT_ARG=(--limit "$LIMIT")
echo "[vision_lmms] run=$RUN_ID model=$MODEL base=$BASE_URL tasks=$TASKS limit=${LIMIT:-all}"
echo "[vision_lmms] concurrency=$CONC max_new_tokens=$MAXTOK judge=$LMMS_JUDGE_MODEL out=$OUT"
"$LMMS_VENV/bin/python" -u "$HERE/entry.py" --model openai \
  --model_args "model_version=$MODEL,timeout=3600,num_concurrent=$CONC,max_retries=2" \
  --tasks "$TASKS" "${LIMIT_ARG[@]}" --gen_kwargs "max_new_tokens=$MAXTOK" \
  --use_cache "$OUT/cache" --log_samples --output_path "$OUT" 2>&1 | grep --line-buffered -v "Evaluation tracker args"
"$LMMS_VENV/bin/python" -I "$HERE/summarize.py" "$OUT" "$MAXTOK" || true
