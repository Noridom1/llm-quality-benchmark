#!/bin/bash
# Import a Docker image as an enroot .sqsh on the node that will serve with it (node-local).
# No GPU needed.
#
#   sbatch --nodelist=hgx-h200-02 --export=ALL,IMAGE=lmsysorg/sglang:qwen4 import_image.sbatch
#   -> /mnt/phucnlt2/sqsh/lmsysorg_sglang_qwen4.sqsh   (pass it to serve_tunnel.sbatch as SQSH)
#
# Env:
#   IMAGE   docker image ref, Docker Hub by default                        (required)
#   OUT     output .sqsh (default /mnt/phucnlt2/sqsh/<image with / and : as _>.sqsh)
#SBATCH --job-name=enroot-import
#SBATCH --partition=hardware-hcm
#SBATCH --nodes=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --time=03:00:00
#SBATCH --output=/shared/phucnlt2/job-logs/enroot-import_%j.out
#SBATCH --error=/shared/phucnlt2/job-logs/enroot-import_%j.out

set -euo pipefail
: "${IMAGE:?set IMAGE}"
export HOME=${SHARED_DIR:-/shared/phucnlt2}   # nodes without /shared (rtx): SHARED_DIR=/data/phucnlt2/shared
R=${LOCAL_ROOT:-/mnt/phucnlt2}
NAME=$(echo "$IMAGE" | tr '/:' '__')
OUT=${OUT:-$R/sqsh/$NAME.sqsh}
mkdir -p "$(dirname "$OUT")" "$R/enroot/cache" "$R/enroot/data" "$R/enroot/tmp"
export ENROOT_CACHE_PATH=$R/enroot/cache ENROOT_DATA_PATH=$R/enroot/data TMPDIR=$R/enroot/tmp
export ENROOT_MAX_PROCESSORS=${SLURM_CPUS_PER_TASK:-16} ENROOT_MAX_CONNECTIONS=10

echo "=== job ${SLURM_JOB_ID:-?} on $(hostname) $(date '+%F %T')  image=$IMAGE -> $OUT"
df -h "$R" | tail -1
if [[ -s $OUT ]]; then echo "✓ already there: $(ls -la "$OUT")"; exit 0; fi
PART=${OUT%.sqsh}.part.sqsh
rm -f "$PART"
enroot import -o "$PART" "docker://$IMAGE"
mv "$PART" "$OUT"
ls -la "$OUT"
# sglang version inside, for the results README
enroot start "$OUT" python3 -c "import sglang; print('sglang', sglang.__version__)" 2>/dev/null || true
echo "=== done $(date '+%F %T')"
