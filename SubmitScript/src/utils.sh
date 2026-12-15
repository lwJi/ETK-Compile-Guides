#!/bin/bash

# ----------------
# Global Functions
# ----------------

# Execute and print the command
execute_command() {
    echo "\$ $@"
    "$@"
}
export -f execute_command

# Create the next run directory, <job_name>_rNNNN, and print its name
claim_run_directory() {
    local base="${1}_r" index=0 last dir err

    # Start one past the highest existing index
    last=$(compgen -G "${base}[0-9][0-9][0-9][0-9]" | sort | tail -n 1)
    [[ -n "$last" ]] && index=$((10#${last##*_r} + 1))

    # Plain mkdir is atomic: it fails if another job with the same name got
    # there first, in which case move on to the next index.
    printf -v dir '%s%04d' "$base" "$index"
    until err=$(mkdir "$dir" 2>&1); do
        [[ -e "$dir" ]] || { echo "Error: $err" >&2; return 1; }
        printf -v dir '%s%04d' "$base" "$((++index))"
    done
    echo "$dir"
}
export -f claim_run_directory

# Claim a run directory, copy the parameter file into it, and run the given
# launch command from inside it. Shared by submitjobs_run and the deprecated
# entry point below.
submitjobs_launch() {
    # Under Slurm the scheduler sets the job ID; a local run sets its own
    local job_id=${SLURM_JOB_ID:-${SUBMITJOBS_JOBID:-}}

    if [[ -z "$SUBMITJOBS_PARFILE" || -z "$SUBMITJOBS_JOBNAME" || -z "$job_id" ]]; then
        echo "Error: SUBMITJOBS_PARFILE, SUBMITJOBS_JOBNAME or the job ID is missing. Start the subscript through SubmitJobs."
        exit 1
    fi
    if [[ $# -eq 0 ]]; then
        echo "Error: No launch command. Start the subscript through SubmitJobs."
        exit 1
    fi

    local job_output_dir
    job_output_dir=$(claim_run_directory "$SUBMITJOBS_JOBNAME") || exit 1
    cp "$SUBMITJOBS_PARFILE" "$job_output_dir" || { echo "Error: Failed to copy $SUBMITJOBS_PARFILE to $job_output_dir"; exit 1; }
    mv "stdlog.$job_id" "$job_output_dir" 2>/dev/null || echo "Warning: stdlog.$job_id not found"

    (
        cd "$job_output_dir" || { echo "Error: Failed to change directory to $job_output_dir"; exit 1; }

        # Launch jobs
        echo "======================================================================"
        echo "Launch MPI code..."
        echo "----------------------------------------------------------------------"
        echo "MPIRUN = $*"
        echo
        echo "Job started on $(hostname) at $(date)"
        echo "======================================================================"

        time "$@" > stdout.txt 2> stderr.txt

        if [ $? -ne 0 ]; then
          echo "Error: MPI job failed."
          exit 1
        fi

        echo "======================================================================"
        echo "Job Ended at $(date)"
    )
}
export -f submitjobs_launch

# Run side of SubmitJobs: a subscript calls this as its last line, with the MPI
# launcher, its options and any per-rank wrapper as arguments, for example
#   submitjobs_run ibrun "${ETKGUIDE}/bind-horizon-gpu"
# The executable and the parameter file are added at the end. They come from
# what SubmitJobs exported:
#   SUBMITJOBS_JOBNAME          job name; run directories are <job name>_rNNNN
#   SUBMITJOBS_PARFILE          parameter file, as given to -p
#   SUBMITJOBS_EXE              executable, as an absolute path
#   SUBMITJOBS_OMP_NUM_THREADS  value of -o, empty if it was not given
#   SUBMITJOBS_MPI_TASKS        value of -m, empty if it was not given
submitjobs_run() {
    if [[ -z "$SUBMITJOBS_EXE" ]]; then
        echo "Error: SUBMITJOBS_EXE is missing. Start the subscript through SubmitJobs."
        exit 1
    fi
    if ! command -v "${1:-}" > /dev/null; then
        echo "Error: MPI launcher '${1:-}' not found. Name it in the subscript, e.g. submitjobs_run srun"
        exit 1
    fi

    # The parameter file is copied into the run directory: use its base name
    submitjobs_launch ${SUBMITJOBS_OMP_NUM_THREADS:+env OMP_NUM_THREADS="$SUBMITJOBS_OMP_NUM_THREADS"} \
        "$@" "$SUBMITJOBS_EXE" "$(basename "$SUBMITJOBS_PARFILE")"
}
export -f submitjobs_run

# Deprecated: the entry point subscripts called before submitjobs_run, with the
# parameter file, the job name and the job ID as arguments. The first two are
# still honored, so a subscript that passes its own job name keeps working; the
# job ID is found by submitjobs_launch. It still runs the flat SUBMITJOBS_MPIRUN
# string, so a subscript that edits that string keeps working too.
create_and_organize_job_directory_and_launch_jobs() {
    local SUBMITJOBS_PARFILE=$1 SUBMITJOBS_JOBNAME=$2
    submitjobs_launch $SUBMITJOBS_MPIRUN
}
export -f create_and_organize_job_directory_and_launch_jobs
