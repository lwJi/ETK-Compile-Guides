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

# Create a new job directory, move files inside, and launch jobs
create_and_organize_job_directory_and_launch_jobs() {
    local param_file=$1
    local job_name=$2
    local job_id=$3

    # Validate input arguments
    if [[ -z "$param_file" || -z "$job_name" || -z "$job_id" ]]; then
        echo "Error: Missing required arguments. Usage: create_and_organize_job_directory_and_launch_jobs <param_file> <job_name> <job_id>"
        exit 1
    fi

    local job_output_dir
    job_output_dir=$(claim_run_directory "$job_name") || exit 1
    cp "$param_file" "$job_output_dir" || { echo "Error: Failed to copy $param_file to $job_output_dir"; exit 1; }
    mv "stdlog.$job_id" "$job_output_dir" 2>/dev/null || echo "Warning: stdlog.$job_id not found"
    # mv "$job_name.e$job_id" "$job_output_dir" 2>/dev/null || echo "Warning: $job_name.e$job_id not found"

    (
        cd "$job_output_dir" || { echo "Error: Failed to change directory to $job_output_dir"; exit 1; }

        # Launch jobs
        echo "======================================================================"
        echo "Launch MPI code..."
        echo "----------------------------------------------------------------------"
        echo "MPIRUN = $SUBMITJOBS_MPIRUN"
        echo
        echo "Job started on $(hostname) at $(date)"
        echo "======================================================================"

        time $SUBMITJOBS_MPIRUN > stdout.txt 2> stderr.txt

        if [ $? -ne 0 ]; then
          echo "Error: MPI job failed."
          exit 1
        fi

        echo "======================================================================"
        echo "Job Ended at $(date)"
    )
}
export -f create_and_organize_job_directory_and_launch_jobs
