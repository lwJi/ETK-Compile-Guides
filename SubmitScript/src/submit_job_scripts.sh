#!/bin/bash

# Function to submit jobs using Slurm
submit_job_slurm() {
    # Default value for last job ID if no dependency is provided
    local last_job_id=${dependent_job_id:-NoPreviousJob}

    # Loop through the number of jobs to be submitted
    for ((i = 1; i <= num_jobs; i++)); do
        # Start building the sbatch command
        local submit_command="sbatch -J $job_name \
                                     -o stdlog.%j"

        # Add resource-specific arguments if provided
        [[ -n "$num_omp_threads" ]] && export OMP_NUM_THREADS=$num_omp_threads
        [[ -n "$num_nodes" ]] && submit_command+=" -N $num_nodes"
        [[ -n "$num_mpi_tasks" ]] && submit_command+=" -n $num_mpi_tasks"
        [[ -n "$wall_time" ]] && submit_command+=" -t $wall_time"
        [[ -n "$queue_name" ]] && submit_command+=" -p $queue_name"
        [[ -n "$allocation_name" ]] && submit_command+=" -A $allocation_name"

        # Add job dependency if applicable
        [[ $last_job_id != "NoPreviousJob" ]] && submit_command+=" -d afterany:$last_job_id"

        # Add the job script
        submit_command+=" $subscript"

        # Log and execute the sbatch command
        echo
        echo "Executing sbatch command:"
        local sbatch_output sbatch_status
        sbatch_output=$(execute_command $submit_command)
        sbatch_status=$?
        echo "$sbatch_output" | tee "${job_name}.last-sbatch"

        if [[ $sbatch_status -ne 0 ]]; then
            echo "Error: sbatch failed (exit code $sbatch_status) for job $i of $num_jobs; stopping." >&2
            exit 1
        fi

        # Capture the last job ID from sbatch output
        last_job_id=$(sed -n 's/^Submitted batch job \([0-9][0-9]*\).*/\1/p' <<< "$sbatch_output" | tail -n 1)

        if [[ -z "$last_job_id" ]]; then
            echo "Error: could not find a job ID in the sbatch output for job $i of $num_jobs; stopping." >&2
            exit 1
        fi
    done
}

# Run job locally in the foreground (no scheduler, e.g. macOS)
submit_job_local() {
    # Job chaining is a scheduler concept; only a single foreground run is supported
    if [[ "$num_jobs" -gt 1 ]]; then
        echo "Error: local runs support only a single job, got -n $num_jobs." >&2
        exit 1
    fi
    if [[ -n "$dependent_job_id" ]]; then
        echo "Error: job dependencies are not supported for local runs." >&2
        exit 1
    fi

    # Scheduler-only options have no effect locally
    [[ -n "$num_nodes" ]] && echo "Note: -N (nodes) is ignored for local runs."
    [[ -n "$wall_time" ]] && echo "Note: -t (wall time) is ignored for local runs."
    [[ -n "$queue_name" ]] && echo "Note: -q (queue) is ignored for local runs."
    [[ -n "$allocation_name" ]] && echo "Note: -a (allocation) is ignored for local runs."

    [[ -n "$num_omp_threads" ]] && export OMP_NUM_THREADS=$num_omp_threads

    # Use the PID as the job ID and mirror the scheduler's stdout file
    export SUBMITJOBS_JOBID=$$

    echo
    echo "Running subscript locally:"
    execute_command bash "$subscript" 2>&1 | tee "stdlog.$SUBMITJOBS_JOBID"

    return ${PIPESTATUS[0]}
}

# Submit job using PBS
submit_job_pbs() {
    # Default value for last job ID if no dependency is provided
    local last_job_id=${dependent_job_id:-NoPreviousJob}

    # Loop through the number of jobs to be submitted
    for ((i = 1; i <= num_jobs; i++)); do
        # Start building the qsub command
        local submit_command="qsub -N $job_name \
                                   -o stdlog.%j"

        # Add resource-specific arguments if provided
        [[ -n "$num_omp_threads" ]] && export OMP_NUM_THREADS=$num_omp_threads

        if [[ -n "$num_nodes" && -z "$num_mpi_tasks" ]]; then
            submit_command+=" -l select=$num_nodes:ncpus=$num_mpi_tasks"
        fi

        [[ -n "$wall_time" ]] && submit_command+=" -l walltime=$wall_time"
        [[ -n "$queue_name" ]] && submit_command+=" -q $queue_name"
        [[ -n "$allocation_name" ]] && submit_command+=" -A $allocation_name"

        # Add job dependency if applicable
        [[ $last_job_id != "NoPreviousJob" ]] && submit_command+=" -W depend=afterany:$last_job_id"

        # Add the job script
        submit_command+=" $subscript"

        # Log and execute the qsub command
        echo
        echo "Executing qsub command:"
        execute_command $submit_command | tee "${job_name}.last-qsub"

        # Capture the last job ID from qsub output
        last_job_id=$(tail -n 1 "${job_name}.last-qsub" | awk '{ print $NF }')
    done
}
