#!/bin/bash -l
#SBATCH --job-name=emtrace
#SBATCH --account=project_1234567
#SBATCH --partition=small
#SBATCH --time=02:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=24
#SBATCH --mem=80G
#SBATCH --output=logs/%x.%j.log
#SBATCH --error=logs/%x.%j.log

# --- EMtrace on Roihu: one sample -------------------------------------------------------
# Edit before submitting:
#   1. --account above: your own CSC project id, written out in full (Slurm does not
#      expand variables in #SBATCH lines; the dataset project cannot be billed).
#   2. PROJDIR below: your working directory under /scratch.
#   3. The emtrace run line: reads, sample name, strategy (--anns), host filters
#      (--hostgen).
# Submit from PROJDIR, after creating logs/ there: sbatch emtrace.batch.bash
# Guide: https://github.com/weinstein-bioinfo/EMtrace-CSC

module use /dataset/project_2020379/modulefiles
module load emtrace/1.0.7

PROJDIR=/scratch/project_1234567/$USER/my_project
cd $PROJDIR

emtrace run --profile roihu --anns abv.1g -1 reads.fastq.gz -s mysample \
  -t $SLURM_CPUS_PER_TASK -r $PROJDIR/results --logs $PROJDIR/logs -v
