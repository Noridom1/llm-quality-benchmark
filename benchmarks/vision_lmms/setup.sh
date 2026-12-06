#!/usr/bin/env bash
# One-time setup on the bench host: uv, a Python 3.11 venv with lmms-eval (pinned commit, the one
# the VM trial used), then pre-download the datasets of the vision tasks so a run does not stall
# on downloads. Safe to rerun: finished steps are skipped, datasets resume from the HF cache.
#
#   benchmarks/vision_lmms/setup.sh            # install + prefetch default TASKS
#   TASKS=chartqa benchmarks/vision_lmms/setup.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
HERE=benchmarks/vision_lmms
. "$HERE/env.sh"

LMMS_COMMIT=096b24900e109fb52916e4c7f12ae41dc3913dc0

if ! command -v uv >/dev/null && [[ ! -x $LMMS_ROOT/bin/uv ]]; then
  mkdir -p "$LMMS_ROOT/bin"
  curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR="$LMMS_ROOT/bin" INSTALLER_NO_MODIFY_PATH=1 sh
fi
UV=$(command -v uv || echo "$LMMS_ROOT/bin/uv")

if [[ ! -x $LMMS_VENV/bin/python ]] || ! "$LMMS_VENV/bin/python" -c "import lmms_eval" 2>/dev/null; then
  "$UV" venv -q --python 3.11 "$LMMS_VENV"
  # filelock 4.x removed filelock._api, which lmms-eval's deps still import
  "$UV" pip install -q --python "$LMMS_VENV/bin/python" \
    "lmms_eval @ git+https://github.com/EvolvingLMMs-Lab/lmms-eval.git@$LMMS_COMMIT" "filelock<4"
fi
"$LMMS_VENV/bin/python" -c "import lmms_eval, importlib.metadata as m; print('lmms-eval', m.version('lmms_eval'))"

# Datasets: gated ones need HF_TOKEN (from .env); everything goes under $HF_HOME on /data.
set -a; . ./.env; set +a
export HF_TOKEN
"$LMMS_VENV/bin/python" -u "$HERE/prefetch.py" "$TASKS" 2>&1 | grep -v "Evaluation tracker args"
du -sh "$HF_HOME"
