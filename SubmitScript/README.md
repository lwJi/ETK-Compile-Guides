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

        * without `-s`, `./subscript-baremetal` is used if it exists in the current directory, otherwise the `subscript-baremetal` shipped next to `SubmitJobs`

    - specify parameters through a SubScript

        * copy example `subscript` to your simulation directory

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

A subscript is an ordinary job script: `#SBATCH` defaults at the top, then module loads and environment setup, then one last line that starts the run.

```bash
submitjobs_run
```

`submitjobs_run` needs no arguments. It creates the next run directory `<job_name>_rNNNN`, copies the parameter file into it, and launches the executable from inside it, with output in `stdout.txt` and `stderr.txt`. It reads these variables, which `SubmitJobs` exports into the job:

| Variable | Meaning |
|---|---|
| `SUBMITJOBS_JOBNAME` | job name, from `-j` or the parameter file name |
| `SUBMITJOBS_PARFILE` | parameter file, as given to `-p` |
| `SUBMITJOBS_EXE` | executable from `-e`, as an absolute path |
| `SUBMITJOBS_LAUNCHER` | MPI launch command for this machine, for example `ibrun` or `srun --mpi=pmix`; with `-o 8` it becomes `env OMP_NUM_THREADS=8 ibrun` |

The launch command is `$SUBMITJOBS_LAUNCHER [arguments] $SUBMITJOBS_EXE <parameter file>`. The launcher is split on spaces; everything else is passed on unchanged.

Arguments to `submitjobs_run` go between the launcher and the executable. For example, `horizon/subscript-baremetal` passes a wrapper that runs in front of the executable on every rank:

```bash
submitjobs_run "${ETKGUIDE}/bind-horizon-gpu"
```

Command-line options win over the subscript. `-N`, `-m`, `-t`, `-q` and `-a` override the `#SBATCH` lines, and `-o` overrides an `OMP_NUM_THREADS` set in the subscript, so the subscript's value acts as the default. Write that default as `export OMP_NUM_THREADS="${OMP_NUM_THREADS:-1}"`: the subscript then sees the `-o` value too, which matters if it uses `OMP_NUM_THREADS` itself, for example in a launcher option passed to `submitjobs_run`.

Subscripts written for the earlier interface, ending in `create_and_organize_job_directory_and_launch_jobs "${SUBMITJOBS_PARFILE}" ...`, still work. That function is deprecated; it runs the `SUBMITJOBS_MPIRUN` string as before, so there a fixed `OMP_NUM_THREADS` in the subscript still wins over `-o`. When switching to `submitjobs_run`, drop the old arguments: they would be taken as part of the launch command. Also remove any `export SUBMITJOBS_MPIRUN=...` line and pass the wrapper to `submitjobs_run` instead: it ignores `SUBMITJOBS_MPIRUN`, so a wrapper added there, such as the Horizon GPU binder, would be dropped without an error.

## macOS (no scheduler)

* macOS is detected via `$OSTYPE` (a Mac's `$HOSTNAME` is not stable), and the job runs in the foreground with `mpirun` instead of being submitted to a scheduler

* `-m` is required (mapped to `mpirun -np`), `-n` must be `1` (no job chaining), and the scheduler-only options `-N`, `-t`, `-q`, `-a` are ignored

* copy `example/macos/subscript` next to your parameter file, then run e.g.

    ```
    SubmitJobs -n 1 -e cactus_etk -p params.par -m 4 -o 2 -s subscript
    ```

## Add configs for a new machine

* add a new `elif` branch in the `detect_machine` function of `SubmitJobs`, setting `scheduler` (`slurm` or `local`) and `launcher` (the MPI launch command)
