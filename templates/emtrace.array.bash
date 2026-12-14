#!/bin/bash -l
#SBATCH --job-name=emtrace.array
#SBATCH --account=<project>
#SBATCH --partition=small
#SBATCH --time=02:00:00
#SBATCH --cpus-per-task=24
#SBATCH --mem=80G
#SBATCH --array=1-5
#SBATCH --output=logs/%x.%a.log
#SBATCH --error=logs/%x.%a.log
#
# EMtrace array job — one array task per nanopore library.
#
# Resources: 24 cores / 80 GB took ~30 min per library with the default
# annotation (abv.1g) and human host filtering in the Framework A runs.
# vi.chain3 fits too: its 38 GB index is loaded in parts, and a full run with
# assembly peaked at 14 GB (Dec 2026).  abv (full RefSeq bacteria) is also
# loaded in parts but searches more: allow more time.
#
# EDIT BEFORE SUBMITTING:
#   --account     your Roihu project
#   PROJDIR       your working directory under /scratch
#   --array=1-5   change 5 to the number of lines in array.files
#
# Submit with:   sbatch emtrace.array.bash

module use /dataset/project_2020379/modulefiles
module load emtrace/1.0.7

PROJDIR=/scratch/<project>/$USER/myproject
cd $PROJDIR
mkdir -p logs results

# Annotation strategy (emtrace run --help; User Guide, "Annotation strategies").
#   abv.1g     RefSeq archaea/bacteria (1 genome per genus) + all viruses [default]
#   vi.chain2  abv.1g, then DIAMOND vs UniRef100 viral proteins for divergent viruses
#   vi.chain3  as vi.chain2 with GenBank viral diversity added
ANNS=abv.1g

# One line per library in array.files: the path to its FASTQ file.
READS=$(sed -n ${SLURM_ARRAY_TASK_ID}p array.files)
SAMPLE=$(basename $READS | sed -E 's/\.(fastq|fq)(\.gz)?$//')

emtrace run --config "$EMTRACE_CONFIG" \
    -1 $READS -s $SAMPLE \
    --anns $ANNS \
    -t $SLURM_CPUS_PER_TASK \
    -r $PROJDIR/results \
    --logs $PROJDIR/logs

# 16S amplicons instead: replace `--config "$EMTRACE_CONFIG" ... --anns $ANNS` with
#   emtrace run --profile 16S -1 $READS -s $SAMPLE -t $SLURM_CPUS_PER_TASK \
#       -r $PROJDIR/results --logs $PROJDIR/logs
#
# Reference-based assembly of a virus found above (adds Medaka polishing):
#   emtrace run --config "$EMTRACE_CONFIG" -p ass --ref_auto -1 $READS -s $SAMPLE ...


# ==========================================================================
# BATCH SUMMARIES
# Run on a login node once the whole array has finished, from $PROJDIR:
#
#   emtrace batch-summary   results      # QC + composition, one row per library
#   emtrace batch-abundance results      # species x sample tables per division
#   emtrace batch-taxa      results      # see `emtrace <command> --help`
#
# ==========================================================================
# HISTORY
# Record every submission here so a result can be traced back to its run.
#
# YYYY/MM/DD : N libraries, abv.1g, jobid=
#
