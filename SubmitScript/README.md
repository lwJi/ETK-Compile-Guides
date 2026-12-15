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

## macOS (no scheduler)

* macOS is detected via `$OSTYPE` (a Mac's `$HOSTNAME` is not stable), and the job runs in the foreground with `mpirun` instead of being submitted to a scheduler

* `-m` is required (mapped to `mpirun -np`), `-n` must be `1` (no job chaining), and the scheduler-only options `-N`, `-t`, `-q`, `-a` are ignored

* copy `example/macos/subscript` next to your parameter file, then run e.g.

    ```
    SubmitJobs -n 1 -e cactus_etk -p params.par -m 4 -o 2 -s subscript
    ```

## Add configs for a new machine

* add a new `elif` branch in the `detect_machine` function of `SubmitJobs`, setting `scheduler` (`slurm` or `local`) and `launcher` (the MPI launch command)
