#!/bin/bash
# Nộp cả pipeline 3 tầng, mỗi tầng chỉ chạy khi tầng trước THÀNH CÔNG.
set -e

PREP=$(sbatch --parsable scripts/05-prepare.sh)
echo "Tầng 1 (prepare)  -> job $PREP"

SWEEP=$(sbatch --parsable --dependency=afterok:$PREP scripts/04-sweep.sh)
echo "Tầng 2 (sweep)    -> job $SWEEP  [chờ $PREP]"

COLLECT=$(sbatch --parsable --dependency=afterok:$SWEEP scripts/06-collect.sh)
echo "Tầng 3 (collect)  -> job $COLLECT  [chờ $SWEEP]"

echo
echo "Xem trạng thái:  squeue -u \$USER -o '%.10i %.14j %.8T %.20E'"
echo "Cột E = Dependency đang chờ."
