#!/bin/bash
# Download HF repos into the node-local HF cache that serve_tunnel.sbatch reads (/mnt/hf_hub_cache).
# No GPU needed. Pin the node that will serve the model: the cache is node-local.
#
#   sbatch --nodelist=hgx-h200-02 --export=ALL,REPOS="Qwen/Qwen4-35B-A3B Qwen/Qwen4-35B-A3B-FP8" download_models.sbatch
#
# Env:
#   REPOS     space-separated HF repo ids                               (required)
#   HF_CACHE  target hub cache (default /mnt/hf_hub_cache)
#   HF_TOKEN  optional, for gated repos
#SBATCH --job-name=hf-download
#SBATCH --partition=hardware-hcm
#SBATCH --nodes=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --time=06:00:00
#SBATCH --output=/shared/phucnlt2/job-logs/hf-download_%j.out
#SBATCH --error=/shared/phucnlt2/job-logs/hf-download_%j.out

set -euo pipefail
: "${REPOS:?set REPOS}"
export HOME=${SHARED_DIR:-/shared/phucnlt2}   # nodes without /shared (rtx): SHARED_DIR=/data/phucnlt2/shared
R=${LOCAL_ROOT:-/mnt/phucnlt2}
HF_CACHE=${HF_CACHE:-/mnt/hf_hub_cache}
umask 002   # shared cache: keep new files group-readable/writable for other users

echo "=== job ${SLURM_JOB_ID:-?} on $(hostname) $(date '+%F %T')"
echo "repos: $REPOS"
echo "target: $HF_CACHE"
if [[ ! -w $HF_CACHE ]]; then
  echo "✗ $HF_CACHE is not writable for $(id -un); not downloading. ls -ld:"; ls -ld "$HF_CACHE"; exit 2
fi
df -h "$HF_CACHE" | tail -1

# Small venv on node-local disk with the hf CLI
VENV=$R/venvs/hfcli
mkdir -p "$R/venvs" "$R/xdg-cache"
export XDG_CACHE_HOME=$R/xdg-cache
if [[ ! -x $VENV/bin/hf ]]; then
  # nodes have no python3-venv/ensurepip: build the venv with uv
  UV=$(command -v uv || ls "$R"/bin/uv /tmp/phucnlt2/*/uv /tmp/phucnlt2/*/*/uv 2>/dev/null | head -1 || true)
  if [[ -z $UV ]]; then
    mkdir -p "$R/bin"
    curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR="$R/bin" INSTALLER_NO_MODIFY_PATH=1 sh
    UV=$R/bin/uv
  fi
  rm -rf "$VENV"
  "$UV" venv -q "$VENV"
  "$UV" pip install -q --python "$VENV/bin/python" -U "huggingface_hub[hf_xet]"
fi
"$VENV/bin/hf" version || true

export HF_HUB_CACHE=$HF_CACHE HF_XET_HIGH_PERFORMANCE=1
unset HF_HUB_OFFLINE
for repo in $REPOS; do
  echo "--- $repo  $(date +%T)"
  for attempt in 1 2 3; do
    "$VENV/bin/hf" download "$repo" --max-workers 16 && break
    echo "attempt $attempt failed for $repo"; [[ $attempt == 3 ]] && exit 1; sleep 30
  done
  d=$HF_CACHE/models--${repo//\//--}
  echo "✓ $repo -> $d ($(du -sh "$d" | cut -f1))"
  ls -la "$d/snapshots/"*/ | head -40
done
df -h "$HF_CACHE" | tail -1
echo "=== done $(date '+%F %T')"
