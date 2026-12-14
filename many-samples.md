# Analysing many samples on Roihu

An **array job** runs the same analysis on many samples at once: you list your samples in
a file, and Slurm starts one task per line. This page takes you from data in Allas to
cross-sample tables, using a template shipped with the dataset project.

It assumes a CSC account and access to a CSC project with Roihu and Allas accessible. The
examples use the placeholders `$project_id`, `$project_name` and `$bucket`; replace them
with a real CSC project id (of the form `project_1234567`), a working directory name that
means something to you, and your Allas bucket. For the pipeline itself, and for the choice
of partition, cores and memory, see [Running EMtrace on Roihu](README.md).

1. [Open Roihu in your browser](#1-open-roihu-in-your-browser)
2. [Make a working directory](#2-make-a-working-directory)
3. [Fetch your reads from Allas](#3-fetch-your-reads-from-allas)
4. [One file per sample](#4-one-file-per-sample)
5. [List the samples](#5-list-the-samples)
6. [Copy the job template](#6-copy-the-job-template)
7. [Submit and watch](#7-submit-and-watch)
8. [Combine the results](#8-combine-the-results)
9. [Save the results to Allas](#9-save-the-results-to-allas)
10. [Keep a record](#10-keep-a-record)

### 1. Open Roihu in your browser

We recommend the Roihu web interface. Go to **<https://www.roihu.csc.fi/>** and log in
with your Haka or CSC account (both need [MFA](https://docs.csc.fi/accounts/mfa/)).

- pick your project in the left-hand panel;
- click **Open in Terminal** for a terminal inside the browser — this is where every
  command below is typed. Right-click to open it in a new tab;
- browse `/projappl/` and `/scratch/` in the same window, so you can inspect files, open
  a log, or edit a job script without leaving the page.

### 2. Make a working directory

```bash
PROJDIR=/scratch/$project_id/$USER/$project_name
mkdir -p $PROJDIR/reads $PROJDIR/results $PROJDIR/logs && cd $PROJDIR
```

Use the same `$PROJDIR` throughout: reads, results and logs all live here. `$PROJDIR` is
only set for the session in which you typed the line above: after logging in again, set it
once more before continuing.

### 3. Fetch your reads from Allas

```bash
module load allas
allas-conf
```

`allas-conf` asks for your CSC password and which project to connect to. The connection
lasts for the current session, so repeat these two lines whenever you log in again.

**Pass `--s3` to every `a-` command**, as the examples below do. Without it the commands
can fail with a misleading `No connection to Allas!` — the credentials are fine, only the
connection mode is wrong.

Files are downloaded into the current directory, so move there first. Write the list of
files to download to a file, check it, and loop over it:

```bash
cd $PROJDIR/reads
a-find --s3 -s -b $bucket $pattern 1> myfiles
cat myfiles                                      # check before downloading
for ob in $(cat myfiles); do a-get --s3 $ob; done
```

Keeping the listing in a file gives you a record of what was on the Allas side at pull
time, and lets the loop be re-run to fill in anything that failed.

### 4. One file per sample

EMtrace analyses one FASTQ file per sample. MinKNOW, however, writes many small files per
barcode, in `fastq_pass/barcode01/`, `fastq_pass/barcode02/` and so on. Join each
barcode's files into one; gzipped files can be joined as they are:

```bash
cd $PROJDIR/reads
RUN=run01
for d in fastq_pass/barcode*/; do
  b=$(basename $d)
  cat $d*.fastq.gz 1> ${RUN}.${b}.fastq.gz
done
```

Sample names must be unique within a results directory, because each sample writes to a
directory named after it. The array template takes each sample's name from its file name,
without `.fastq.gz` (`run01.barcode01` above). Including the run name, as above, keeps `barcode01` of one run
apart from `barcode01` of the next.

### 5. List the samples

One line per sample, giving the path to its FASTQ file:

```bash
cd $PROJDIR
ls -1 $PROJDIR/reads/*.fastq.gz 1> array.files
wc -l array.files          # how many samples: you need this number next
```

Open `array.files` in the file browser and check that it looks right.

### 6. Copy the job template

```bash
cd $PROJDIR
cp /dataset/project_2020379/templates/emtrace.array.bash .
```

This copies the template script to `$PROJDIR`, alongside `array.files`. Edit it in the web
interface: locate `emtrace.array.bash` in the file browser, click the drop-down next to the
file and select **Edit**. Three lines need attention, as the template's header says:

| Line | Change it to |
|---|---|
| `#SBATCH --account=...` | your own project id, written out in full |
| `#SBATCH --array=...` | `1-N`, where N is the number of lines in `array.files` |
| `PROJDIR=...` | your project directory from step 2 |

While you are in the file, check the
[annotation strategy](https://www.helsinki.fi/en/projects/emtrace/annotation-strategies)
on the `ANNS=` line: `abv.1g` (the default), `vi.chain2` or `vi.chain3`, as listed in the
template. Human background filtering is on by default; for another host, add `--hostgen`
to the `emtrace run` line ([README §4](README.md#4-read-length-and-background-filtering)).
For 16S amplicons, the template's comments show the `--profile 16S` line to use instead.

To limit how many samples run at the same time, add a `%` limit to the array range:

```bash
#SBATCH --array=1-96%20     # 96 samples in total, at most 20 running at any moment
```

### 7. Submit and watch

Submit from `$PROJDIR`, where the job file and `array.files` both are:

```bash
cd $PROJDIR
sbatch emtrace.array.bash      # prints a job id -- record it in the HISTORY section
```

Useful Slurm commands:

| Command | What it tells you |
|---|---|
| `squeue --me` | what is queuing or running |
| `sacct -j <jobid>` | status of each task in your array |
| `seff <jobid>` | how much time and memory a finished job actually used |
| `scancel <jobid>` | cancel the job |

Each task writes a log to `logs/emtrace.array.<task>.log`, and results appear in `results/<sample>/` as tasks
finish. If a sample fails, the errors leading to the failure are printed to its log.

For the expected run time, see
[measured runtimes on Roihu](README.md#6-measured-runtimes-on-roihu): with `abv.1g`,
libraries of 4–5 GB gzipped reads take under an hour each.

### 8. Combine the results

Once the whole array has finished, build tables across all samples. These can be run on a
login node:

```bash
cd $PROJDIR
emtrace batch-summary results -o summary.samples.tsv
emtrace batch-taxa results --target vi -o summary.taxa.vi.tsv
emtrace batch-abundance results -o tables --xlsx
```

- `batch-summary` — one row per sample, tracking the reads through each stage and the reads
  assigned to each taxonomic division.
- `batch-taxa` — one row per taxon per sample, with EM abundance and lineage. `--target`
  takes `vi` for viruses, `ba` for bacteria and archaea, or `ph` for phages.
- `batch-abundance` — species-by-sample tables, one per division group, ready for
  downstream analysis; `--xlsx` also writes an Excel workbook.

See the User Guide's
[Reports and figures](https://github.com/weinstein-bioinfo/EMtrace/blob/v1.0.7/docs/UserGuide.v1.0.md#reports-and-figures-resultsreports-resultsplots)
for the columns, and `emtrace <command> --help` for every option.

It is also worth recording what the array job actually consumed, which you can use to size
the next run:

```bash
cd $PROJDIR
sacct -j $jobid -o jobid,jobname,state,elapsed,maxrss --units=G --parsable2 1> job.stats.txt
```

### 9. Save the results to Allas

Scratch is cleaned automatically every 90 days, so archive anything you want to keep.
EMtrace already packs each sample's reports, tables, figures, consensus genomes and viral
reads into `results/<sample>/<sample>.tar.gz`, so collect those together with your
summaries and the job script:

```bash
cd $PROJDIR
tar -cvf $project_name.v202612.tar results/*/*.tar.gz summary.*.tsv tables \
  array.files emtrace.array.bash

module load allas
allas-conf
a-put --s3 -b $bucket $project_name.v202612.tar
```

Check that the upload arrived before deleting anything locally:

```bash
a-find --s3 -b $bucket $project_name
```

You can also use the **[Allas web interface](https://allas.csc.fi/)**: log in, select your
project, and browse the bucket to confirm the file is there and has a sensible size.

### 10. Keep a record

The template ends with a `HISTORY` block. Add a line there after every submission: date,
sample count, strategy, host filters, job id and outcome. For example:

```bash
# 2026/12/11 : 96 samples, abv.1g, hostgen=Homo_sapiens,Ixodes_ricinus, jobid=1234567, ALL DONE
```

Keep the edited job file, and the edited configuration if you used one, together with your
results. That is what lets you reconstruct months later exactly how a result was produced.

### Getting help

Write to **emtrace-support@helsinki.fi**. Include your job id and the log file of the
sample that failed.
