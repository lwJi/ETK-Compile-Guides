# SubmitScript

## How to use SubmitScript

* Add this dir to your path

    ```bash
    export PATH="{path_to_ETK-Compile-Guides}/SubmitScript:$PATH"
    ```

* There two ways to use this script

    - specify parameters in commaned line

        * run
            ```
            SubmitJobs -n <num_jobs> -e <executable> -p <param_file> -N <nodes> -m <mpi_tasks> -o <omp_threads> -t <wall_time> -q <queue> -a <allocation> [-j <job_name>]
            ```

        * without `-s`, `./subscript-baremetal` is used if it exists in the current directory, otherwise `${ETKGUIDE}/subscript-baremetal`

    - specify parameters through a SubScript

        * each machine directory ships one, e.g. `frontera/subscript-baremetal` or `vista/subscript-baremetal` (`${ETKGUIDE}/subscript-baremetal` once `ETKGUIDE` is set); use it in place with `-s`, or copy it to your simulation directory

        * modify the parameters accordingly

        * run

            ```
            SubmitJobs -n <num_jobs> -e <executable> -p <param_file> -s <subscript> [-j <job_name>]
            ```

* Run the following for help infos

    ```
    SubmitJobs --help
    ```


## Job names

`-j` sets the exact job name. For example, `-j BNS -N 4 -m 32` uses `BNS`,
creates run directories starting at `BNS_r0000`, and records the latest
Slurm submission in `BNS.last-sbatch`. Without `-j`, the name defaults to
the parameter file's basename without the `.par` suffix.

Use distinct names for independent jobs running concurrently in the same
directory. For scaling studies, include the resources explicitly if desired,
for example `-j BNS-N4-MPI32`.

## Writing a subscript

A subscript is an ordinary job script: `#SBATCH` defaults at the top, then module loads and environment setup, then one last line that starts the run with the MPI launcher of the machine. `SubmitJobs` refuses a subscript without such a line, before anything is submitted. The line has to be in the subscript itself, not in a file it sources.

```bash
submitjobs_run ibrun
```

`submitjobs_run` creates the next run directory `<job_name>_rNNNN`, copies the parameter file into it, and launches the executable from inside it, with output in `stdout.txt` and `stderr.txt`. It reads these variables, which `SubmitJobs` exports into the job:

| Variable | Meaning |
|---|---|
| `SUBMITJOBS_JOBNAME` | job name, from `-j` or the parameter file name |
| `SUBMITJOBS_PARFILE` | parameter file, as given to `-p` |
| `SUBMITJOBS_EXE` | executable from `-e`, as an absolute path |
| `SUBMITJOBS_OMP_NUM_THREADS` | value of `-o`, empty if it was not given |
| `SUBMITJOBS_MPI_TASKS` | value of `-m`, empty if it was not given; `macos/subscript-baremetal` uses it for `mpirun -np` |

The launch command is `<arguments> $SUBMITJOBS_EXE <parameter file>`, with `env OMP_NUM_THREADS=<value>` in front if `-o` was given. The arguments are the launcher, then any launcher options, then any wrapper, and are passed on unchanged. For example, `horizon/subscript-baremetal` adds a wrapper that runs in front of the executable on every rank:

```bash
submitjobs_run ibrun "${ETKGUIDE}/bind-horizon-gpu"
```

Command-line options win over the subscript. `-N`, `-m`, `-t`, `-q` and `-a` override the `#SBATCH` lines, and `-o` overrides an `OMP_NUM_THREADS` set in the subscript, so the subscript's value acts as the default. Write that default as `export OMP_NUM_THREADS="${OMP_NUM_THREADS:-1}"`: the subscript then sees the `-o` value too, which matters if it uses `OMP_NUM_THREADS` itself, for example in a launcher option passed to `submitjobs_run`.

### Updating an old subscript

Subscripts that end in `create_and_organize_job_directory_and_launch_jobs "${SUBMITJOBS_PARFILE}" ...` do not name a launcher, so `SubmitJobs` refuses to submit them. To update one:

* replace that line, including its arguments, with `submitjobs_run <launcher>`, using the launcher in your machine's `subscript-baremetal`; on Green Prairies that is `srun --mpi=pmix`
* remove any `export SUBMITJOBS_MPIRUN=...` line. If it added a wrapper, pass the wrapper after the launcher. On Horizon: `submitjobs_run ibrun "${ETKGUIDE}/bind-horizon-gpu"`

A `submitjobs_run` line without a launcher, as a short-lived version allowed, needs the launcher added as the first argument. Without any arguments `SubmitJobs` refuses the subscript. With only a wrapper it cannot tell, and the wrapper is taken as the launcher: `bind-horizon-gpu` then stops with an error, because the MPI rank is missing, but a wrapper without such a check runs the program without MPI.

## Chains, output and dry runs

`-n 3` starts three jobs, each one after the one before it has ended, however it ended (Slurm `afterany`). A job stopped by its wall time is therefore followed by one that can continue from the checkpoint. `-n 3:<job_id>` makes the first of them start after an existing job, and `-n 3:<job_id>:<job_id>` after several.

`SubmitJobs` prints one job ID per line on stdout and everything else on stderr, so the IDs can be captured:

```bash
ids=$(SubmitJobs -n 3 -e cactus_etk -p params.par -s subscript)
```

`--dry-run` starts nothing and writes no files. It prints the commands that would start the jobs on stdout, one per line. A job that would wait for an earlier one of the same chain shows that one as `JOB1`, `JOB2`, ... The lines are for inspection, not for pasting into a shell: the job also needs the variables and functions that `SubmitJobs` exports.

```
sbatch -J params -o stdlog.%j -N 4 -n 32 subscript
sbatch -J params -o stdlog.%j -N 4 -n 32 -d afterany:JOB1 subscript
```

## Scheduler and launcher

`SubmitJobs` has no list of machines. It picks the scheduler from what is installed where it is started, and prints it as `Scheduler` in the job configuration.

| Found on the `PATH` | Scheduler |
|---|---|
| `sbatch` | Slurm |
| no `sbatch`, on macOS | none, run in the foreground |

Anywhere else without `sbatch`, `SubmitJobs` stops with an error. It does not run locally there, because the host may be a login node.

The MPI launcher is named by the subscript, as the first argument to `submitjobs_run`: `ibrun` on TACC machines, `srun` on other Slurm machines, `mpirun` on macOS. If the launcher is missing or is not found when the job runs, the job stops with an error. The actual launch command is printed in the job log as `MPIRUN`.

Launcher options go after the launcher. For example, `gp-slurm/subscript-baremetal` ends with `submitjobs_run srun --mpi=pmix`.

## Local runs (macOS)

* on macOS without `sbatch`, the job runs in the foreground instead of being submitted

* `-m` is required (`macos/subscript-baremetal` passes it to `mpirun -np`), and the scheduler-only options `-N`, `-t`, `-q`, `-a` are ignored

* `-n 3` runs three times in a row. Unlike a Slurm chain it stops at the first run that fails. `-n 3:<job_id>` is an error, as there is no job to wait for

* the job ID of a local run is the process ID of `SubmitJobs` and the position in the chain, e.g. `54122.1`

* run e.g.

    ```
    SubmitJobs -n 1 -e cactus_etk -p params.par -m 4 -o 2 -s ${ETKGUIDE}/subscript-baremetal
    ```

## Add a new machine

* no change to `SubmitJobs` is needed

* add `<machine>/subscript-baremetal` next to the machine's build files: `#SBATCH` defaults, `source ${ETKGUIDE}/<variant>/Load-Module-CarpetX`, any environment workarounds, and `submitjobs_run <launcher> [launcher options] [wrapper]` as the last line
