# Install CarpetX on gp

* Download repo

    ```bash
    git clone https://github.com/lwJi/ETK-Compile-Guides.git
    ```

* Set env variable

    ```bash
    export ETKGUIDE="{path_to_ETK-Compile-Guides}/gp-slurm"
    export ETKPATH="$HOME/EinsteinToolkit"
    ```

* Download CarpetX, SpacetimeX and AsterX to ${ETKPATH}

    ```bash
    mkdir ${ETKPATH} && cd ${ETKPATH} && \
    curl -kLO https://raw.githubusercontent.com/gridaphobe/CRL/master/GetComponents && \
    chmod a+x GetComponents && \
    ./GetComponents --root Cactus --parallel --no-shallow https://raw.githubusercontent.com/lwJi/ETK-Compile-Guides/main/ThornList/asterx-gp.th
    ```

## gcc

* Load modules and activate spack env `gcc_12`

    ```bash
    source ${ETKGUIDE}/gcc/Load-Module-CarpetX.sh
    ```

* Compile `ETK`

    ```bash
    cd ${ETKPATH}/Cactus

    ${ETKGUIDE}/../CompileScript/Compile-ETK -c ${ETKGUIDE}/gcc/gp.cfg -t thornlists/asterx-gp.th --fresh
    ```

## Submit a job with SubmitJobs

* `${ETKGUIDE}/subscript-baremetal` is the job script for this machine. It sources `${ETKGUIDE}/gcc/Load-Module-CarpetX`, which also sets `SLURM_MPI_TYPE=pmix` so that `srun` launches as with `--mpi=pmix`. Fill in the partition in its `#SBATCH -p` line first; it is a placeholder.

* Run the following to submit a job

    ```bash
    ${ETKGUIDE}/../SubmitScript/SubmitJobs -n 1 -e ${ETKPATH}/Cactus/exe/cactus_etk -p params.par -s ${ETKGUIDE}/subscript-baremetal
    ```

* See `SubmitScript/README.md` for the options and for what a subscript may set

## Refs

* read `/home/spack/doc/Readme`

* check `/home/spack/rocky8/var/spack/environments/gcc12/spack.yaml` for installed packages in env `gcc_12`
