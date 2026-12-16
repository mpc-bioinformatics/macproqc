/*
 * Convert the QC metrics of a single run from mzQC into the HDF5 format of macproqc
 **/
process MZQCTOHDF5 {
    tag "${meta.id}"
    label 'process_single'

    container "ghcr.io/mpc-bioinformatics/macproqc-helpers:sha-99fd959"

    input:
    tuple val(meta), path(mzqc)
    path(obo)   // the PSI-MS ontology (OBO), or [] to let the script download it

    output:
    tuple val(meta), path("${prefix}.hdf5"), emit: hdf5
    tuple val("${task.process}"), val('macproqc_helpers'), eval('macproqc-helpers --version | sed "s;^macproqc-helpers ;;"'), topic: versions, emit: versions_macproqc_helpers

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    def obo_arg = obo ? "-obo ${obo}" : ''
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    python -m macproqc_helpers mzqc-to-hdf5 \\
        -mzqc ${mzqc} \\
        -out_hdf5 ${prefix}.hdf5 \\
        ${obo_arg} \\
        ${args}
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.hdf5
    """
}
