# Running EMtrace on Roihu

[EMtrace](https://www.helsinki.fi/en/projects/emtrace) is available to users with a 
[CSC](https://research.csc.fi/) account as a preinstalled dataset module. The
dataset carries the command-line pipeline, every tool it calls and its reference
databases — nothing needs to be installed!

The desktop app is not available on Roihu: run the analysis here and open the results on
your own computer ([§9](#9-viewing-the-results)). To see EMtrace work before running your
own data, start with the
[tutorial demos](https://www.helsinki.fi/en/projects/emtrace/examples-and-exercises): they
take a few minutes.

- [Running EMtrace on Roihu](#running-emtrace-on-roihu)
    - [1. Load the module](#1-load-the-module)
    - [2. Run one sample](#2-run-one-sample)
    - [3. Configuration and profiles](#3-configuration-and-profiles)
    - [4. Read length and background filtering](#4-read-length-and-background-filtering)
    - [5. Choosing a partition, cores and memory](#5-choosing-a-partition-cores-and-memory)
    - [6. Measured runtimes on Roihu](#6-measured-runtimes-on-roihu)
    - [7. A batch job](#7-a-batch-job)
    - [8. Inspecting what is installed](#8-inspecting-what-is-installed)
    - [9. Viewing the results](#9-viewing-the-results)
    - [10. Troubleshooting](#10-troubleshooting)

To analyse more than a handful of samples, continue to
[Analysing many samples with array jobs](many-samples.md).

### 1. Load the module

Start by loading the module with these two lines:

```bash
module use /dataset/project_2020379/modulefiles
module load emtrace/1.0.7
```

Add the `module use` line to `~/.bashrc` to make it permanent. The module sets several environment variables:

- `EMTRACE_DB_DIR` — the reference databases;
- `EMTRACE_CONFIG` — the full configuration for this installation ([§3](#3-configuration-and-profiles));
- `EMTRACE_DEMO` — the EMtrace tutorial and its reads;
- `CW_EXTRA_BIND_MOUNTS` — lets EMtrace start *Medaka*, which runs in a container of its
  own. Leave it set.

EMtrace and every tool it calls (*Minimap2*, *Chopper*, *Porechop_ABI*, *DIAMOND*,
*orfipy*, *SAMtools*, *BCFtools*, *Medaka*) run inside containers, so other modules loaded
alongside do not change which versions it uses.

### 2. Run one sample

The dataset project supplies files only: it has **no compute allocation and no writable
space**. Run jobs from your own CSC project, bill them to that project, and write the
output there. You do not need to be a member of the dataset project. The examples use the
placeholders `$project_id` and `$project_name`; replace them with a real CSC project id
(of the form `project_1234567`) and a working directory name that means something to you.
Every member of a CSC project owns a directory of their own under
`/scratch/<project id>/$USER/`.

```bash
PROJDIR=/scratch/$project_id/$USER/$project_name
mkdir -p $PROJDIR/results $PROJDIR/logs && cd $PROJDIR

emtrace run --profile roihu --anns abv.1g -1 reads.fastq.gz -s mysample \
  -t $SLURM_CPUS_PER_TASK -r $PROJDIR/results --logs $PROJDIR/logs -v
```

- `--profile roihu` selects the settings prepared for this installation
  ([§3](#3-configuration-and-profiles)).
- `--anns` selects an
  [annotation strategy](https://www.helsinki.fi/en/projects/emtrace/annotation-strategies).
  `abv.1g`, the default, detects known viruses fast and specifically.
- `-1` gives the FASTQ file, plain or gzipped. A sample is **one file**: join the files
  MinKNOW writes for one barcode first ([how](many-samples.md#4-one-file-per-sample)).
- `-s` sets the sample name; results go to `<res-dir>/<sample>/`. Sample names must be
  unique within a results directory.
- **Always pass `-r`.** Without it, results go to the current directory. EMtrace writes its
  intermediate files inside the sample's results directory too, so point `-r` at your
  scratch, never at your home directory.
- The default workflow, `-p main`, runs adapter trimming, quality filtering, host
  filtering, annotation, EM abundance, reporting, figures, packing and cleanup. To also
  build consensus genomes, use `-p main,assembly`; see
  [Examples](https://www.helsinki.fi/en/projects/emtrace/examples-and-exercises). To add
  assembly to a sample already analysed, run that step alone with the same `-s` and `-r`:
  `-p ass --ref_auto`.

Do not run this on a login node. Use an interactive session for a test, and `sbatch` for
real work ([§7](#7-a-batch-job)).

### 3. Configuration and profiles

Every run uses one of these:

- **`--profile virome` (the default), for virome and pathogen detection.** Already set up
  for this installation, so passing nothing gives the same run. `--profile roihu` is
  another name for it.
- **`--profile 16S`, for 16S rRNA amplicons.** A 16S read-length filter, the
  `16S.rrnDB.dedup` database and no host filtering.
- **`--config <file>`, to change a parameter not available on the command line:** copy the
  installation's configuration, edit the copy, and pass the copy.

`--config` and `--profile` cannot be combined, and `--config` *replaces* the defaults
rather than adding to them: a file holding only the keys you changed would lose every
database and host entry. So copy the whole file:

```bash
cp $EMTRACE_CONFIG $PROJDIR/emtrace.config.yaml
```

Many parameters also have a command-line option, which needs no copy; see
`emtrace run --help`.

The array template ([many-samples.md](many-samples.md)) passes
`--config "$EMTRACE_CONFIG"`, the installation's own file, which gives the same settings
as the default profile. To change a parameter for every sample, point it at your edited
copy instead.

### 4. Read length and background filtering

**Read length.** Preprocessing keeps reads of at least **200 bp** at average quality 10.
EMtrace's own default is 400 bp, lowered on Roihu because typical nanopore libraries from
ticks and tissue have median read lengths of 200–350 bp and a 400 bp floor discarded most
of them. Change it with `--minreadlength`. The `stats_fastq.csv` report
([Results](https://www.helsinki.fi/en/projects/emtrace/results-and-reports)) shows how many
reads each stage kept.

**Background filtering.** The module filters against `Homo_sapiens` by default, which
catches handling and library-preparation contamination. Name other hosts with `--hostgen`,
comma-separated, and keep the human one alongside the study host:

```bash
--hostgen Homo_sapiens,Ixodes_ricinus
```

As of December 2026, the installed filters are:

| Group | Keys |
|---|---|
| Human | `Homo_sapiens` (default) |
| Ticks and mosquitoes | `Ixodes_ricinus`, `Ixodes_persulcatus`, `Culex_pipiens_pallens` |
| Livestock and pets | `Bos_taurus`, `Sus_scrofa`, `Equus_caballus`, `Ovis_aries`, `Canis_lupus_fam`, `Felis_catus` |
| Rodents and wildlife | `Mus_musculus`, `Rattus_norvegicus`, `Myodes_glareolus` (bank vole), `Sorex_araneus` (common shrew), `Myotis_daubentonii` (bat), `Neovison_vison` (mink), `Vulpes_lagopus` (arctic fox) |
| Not a genome | `kitome` — sequences from lab kits and protocols, worth adding for low-biomass samples |

The authoritative list is the **Host Genome Databases** section of
`emtrace databases --list` ([§8](#8-inspecting-what-is-installed)). Each installed filter
has a prebuilt index, so naming one costs only the time to map the reads.

For a host that is missing, write to emtrace-support@helsinki.fi to have it added. Until
then, pass its genome FASTA from your own directory; it is then indexed in memory on every
run, which adds time and memory:

```bash
--hostgen Homo_sapiens,/scratch/$project_id/$USER/hostgenomes/study_host.fna.gz
```

Filtering removes only reads that align closely, so a genome from another genus removes
very little. Where no close reference exists, expect the annotation step rather than host
filtering to do the work.

### 5. Choosing a partition, cores and memory

A starting point for one nanopore library with `abv.1g` and human filtering:

```bash
#SBATCH --partition=small
#SBATCH --cpus-per-task=24
#SBATCH --mem=80G
#SBATCH --time=02:00:00
```

A run keeps 9–13 cores busy on average, so `small`, which bills per core, fits better than
`medium`, which bills a whole node. *Minimap2* holds a whole index in memory: 80 GB covers
the 23 GB `abv.1g` index and the 9 GB human index with room to spare.

The same settings cover `vi.chain2` and `vi.chain3`, which load their indexes in parts,
one after another. `abv` and `vi.chain1` need no more memory either, but each read is
searched against all five parts of the complete RefSeq index: expect a much longer run,
and raise `--time`.

The exception is the `core_nt` chain for environmental and faecal samples
([Annotation strategies](https://www.helsinki.fi/en/projects/emtrace/annotation-strategies#toc_3)):
request 64 cores, 120 GB and 8 hours, whatever the sample size.

### 6. Measured runtimes on Roihu

| Run | Libraries | Reads per library | Strategy | Cores | Elapsed per library | Peak memory |
|---|---|---|---|---|---|---|
| Benchmark, Sep 2026 | 10 | 4.1–4.5 GB gz | `abv.1g`, human filter | 24 | 28–48 min | within 80 GB |
| Discovery with assembly, Dec 2026 | 1 | 320 MB | `vi.chain3`, assembly and *Medaka* | — | 8 min | 14 GB |
| Large-database chain, 2026 | 96 | 0.1–390 MB gz | `minimap.core_nt,diamondp.uniref100.abv` | 64 | 2 h 45 m – 3 h 35 m | 48 GB mean, 65 GB max |
| Tutorial demos | 4 | 8,000–12,000 reads | `abv.1g`, `vi.chain2`, `--ref_auto`, 16S | 8 | 1–5 min | — |

For the large-database chain, the time barely depends on the sample: *Minimap2* indexes
the 930 Gbases of `core_nt` in parts on every run, and that, not the reads, sets the cost.

### 7. A batch job

For one sample, use the script below,
[templates/emtrace.batch.bash](templates/emtrace.batch.bash). For many samples, copy the
array template installed on Roihu and follow [many-samples.md](many-samples.md):

```bash
cp /dataset/project_2020379/templates/emtrace.array.bash $PROJDIR/
```

A copy of it is in [templates/emtrace.array.bash](templates/emtrace.array.bash). The
batch script:

```bash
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

module use /dataset/project_2020379/modulefiles
module load emtrace/1.0.7

PROJDIR=/scratch/project_1234567/$USER/my_project
cd $PROJDIR

emtrace run --profile roihu --anns abv.1g -1 reads.fastq.gz -s mysample \
  -t $SLURM_CPUS_PER_TASK -r $PROJDIR/results --logs $PROJDIR/logs -v
```

Two things to know before submitting:

- **Write your project id out in full** on the `--account` line. Slurm does not expand
  shell variables in `#SBATCH` lines, and a dataset project has no compute allocation and
  cannot be billed.
- **Submit from `$PROJDIR`, after creating `logs/`** ([§2](#2-run-one-sample)). Slurm opens
  the log file before the script starts, so a missing `logs/` directory loses the log.

Useful Slurm commands:

| Command | What it tells you |
|---|---|
| `squeue --me` | what is queuing or running |
| `sacct -j <jobid>` | status of each task |
| `seff <jobid>` | time and memory a finished job actually used |
| `scancel <jobid>` | cancel the job |

### 8. Inspecting what is installed

```bash
emtrace databases --list    # annotation databases and host filters
emtrace run --help          # all options of emtrace run
emtrace --help              # all subcommands
cat /dataset/project_2020379/EMtrace/1.0.7/VERSIONS    # tool versions
```

`emtrace databases --list` shows both the annotation databases and the host filters. The
container's defaults are the Roihu ones, so the list holds no databases you cannot use.

Databases are pre-installed and read-only, so `emtrace databases --install` fails. If you
need a database or host genome that is missing, write to emtrace-support@helsinki.fi.

### 9. Viewing the results

Each sample gets `results/<sample>/`. The `pack` step writes `<sample>.tar.gz` there, with
the reports, tables, figures, consensus genomes and viral reads: the file to share or
archive. See [Results and reports](https://www.helsinki.fi/en/projects/emtrace/results-and-reports)
for what each file holds.

To browse a sample interactively, copy its directory to your own computer and open it in
the EMtrace desktop app with **File ▶ Open Job**. The HTML reports open in any browser.

Scratch is cleaned every 90 days: move anything worth keeping to
[Allas](https://docs.csc.fi/data/Allas/).

### 10. Troubleshooting

| Symptom | Cause |
|---|---|
| `module load emtrace` reports that the module does not exist | the `module use` line was not run ([§1](#1-load-the-module)) |
| results appear in an unexpected directory | `-r` was omitted ([§2](#2-run-one-sample)) |
| one sample's results replaced another's | two samples were given the same `-s` name ([§2](#2-run-one-sample)) |
| a run with `--config` cannot find any database or host | the config file holds only the changed keys; copy the whole file ([§3](#3-configuration-and-profiles)) |
| most reads are lost at quality filtering | reads shorter than `--minreadlength`; check `stats_fastq.csv` ([§4](#4-read-length-and-background-filtering)) |
| `emtrace databases --install` fails | expected — the dataset is read-only ([§8](#8-inspecting-what-is-installed)) |
| the strategy `16S.silva` fails | its database is not installed on Roihu ([§8](#8-inspecting-what-is-installed)) |
| *Medaka* polishing fails to start | `CW_EXTRA_BIND_MOUNTS` was unset ([§1](#1-load-the-module)) |
| the job is rejected for lack of a billing project | `--account` names the dataset project or a variable ([§7](#7-a-batch-job)) |
| the job ran but left no Slurm log | `logs/` did not exist at submission ([§7](#7-a-batch-job)) |

For anything else, including questions about interpreting results, write to
**emtrace-support@helsinki.fi**. Include your job id and the log of the sample that failed,
from `$PROJDIR/logs`.
