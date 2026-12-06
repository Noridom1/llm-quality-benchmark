# Sourced by setup.sh and run.sh. Paths are on the bench host's /data (never in the repo).
LMMS_ROOT=${LMMS_ROOT:-/data/phucnlt2/lmms-eval}
LMMS_VENV=${LMMS_VENV:-$LMMS_ROOT/.venv}
export HF_HOME=${LMMS_HF_HOME:-$LMMS_ROOT/hf}
export HF_HUB_ENABLE_HF_TRANSFER=0
# Stock lmms-eval task names. MMMU-Pro is reported as the mean of standard (10 options) and vision.
TASKS=${TASKS:-realworldqa,mmmu_val,mmmu_pro_standard,mmmu_pro_vision,ocrbench,docvqa_val,chartqa,hallusion_bench_image}
