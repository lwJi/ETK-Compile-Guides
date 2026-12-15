#!/bin/bash

# Submit side of SubmitJobs.
#
# submit_chain owns the loop over the jobs, the dry run and what goes to
# stdout. A scheduler backend is two functions:
#
#   <scheduler>_command <job ID>  fill the array submit_command with the
#                                 command that starts one job after <job ID>
#                                 (empty for no dependency)
#   <scheduler>_start             run submit_command and set job_id to the ID
#                                 of the job it started; on failure print an
#                                 error and return non-zero
#
# Both read the options parsed by SubmitJobs, and index and num_jobs from
# submit_chain.
#
# stdout carries only the result, so it can be captured: one job ID per line,
# or with --dry-run one command per line. Everything else goes to stderr.

# Start num_jobs jobs, each one after the one before it, and the first after
# dependent_job_id if that was given
submit_chain() {
    local after=$dependent_job_id
    local index job_id
    local -a submit_command

    for ((index = 1; index <= num_jobs; index++)); do
        "${scheduler}_command" "$after"

        if [[ -n "$dry_run" ]]; then
            # The ID of a job that was never started: name it by its position
            echo "${submit_command[*]}"
            job_id="<job $index>"
        else
            "${scheduler}_start" || exit
            echo "$job_id"
        fi

        after=$job_id
    done
}

# ----------------------------------------------------------------------
# Slurm
# ----------------------------------------------------------------------

slurm_command() {
    local after=$1

    submit_command=(sbatch -J "$job_name" -o "stdlog.%j")

    # Resource options given on the command line override the #SBATCH lines
    [[ -n "$num_nodes" ]] && submit_command+=(-N "$num_nodes")
    [[ -n "$num_mpi_tasks" ]] && submit_command+=(-n "$num_mpi_tasks")
    [[ -n "$wall_time" ]] && submit_command+=(-t "$wall_time")
    [[ -n "$queue_name" ]] && submit_command+=(-p "$queue_name")
    [[ -n "$allocation_name" ]] && submit_command+=(-A "$allocation_name")

    # afterany: the next job starts however this one ends, so a job stopped by
    # its wall time is followed by one that continues from the checkpoint
    [[ -n "$after" ]] && submit_command+=(-d "afterany:$after")

    submit_command+=("$subscript")
}

slurm_start() {
    local output status

    echo >&2
    echo "Executing sbatch command:" >&2
    output=$(execute_command "${submit_command[@]}")
    status=$?

    # Keep a record of the latest submission next to the run directories
    echo "$output" | tee "${job_name}.last-sbatch" >&2

    if [[ $status -ne 0 ]]; then
        echo "Error: sbatch failed (exit code $status) for job $index of $num_jobs; stopping." >&2
        return 1
    fi

    job_id=$(sed -n 's/^Submitted batch job \([0-9][0-9]*\).*/\1/p' <<< "$output" | tail -n 1)

    if [[ -z "$job_id" ]]; then
        echo "Error: could not find a job ID in the sbatch output for job $index of $num_jobs; stopping." >&2
        return 1
    fi
}

# ----------------------------------------------------------------------
# Local: no scheduler (e.g. macOS), run in the foreground
# ----------------------------------------------------------------------

# The runs of a chain happen one after another in this process, so each one
# already starts after the one before it and the job ID argument is unused
local_command() {
    submit_command=(bash "$subscript")
}

local_start() {
    local status

    # Stand-in for a scheduler job ID: this process, and the position in the chain
    export SUBMITJOBS_JOBID="$$.$index"

    echo >&2
    echo "Running subscript locally:" >&2

    # Mirror the scheduler's output file
    execute_command "${submit_command[@]}" 2>&1 | tee "stdlog.$SUBMITJOBS_JOBID" >&2
    status=${PIPESTATUS[0]}

    job_id=$SUBMITJOBS_JOBID

    # Unlike a scheduler chain, stop at the first failure: nothing ends a local
    # run early except an error, and the next run would hit it again
    if [[ $status -ne 0 ]]; then
        echo "Error: local run $index of $num_jobs failed (exit code $status); stopping." >&2
    fi
    return $status
}
