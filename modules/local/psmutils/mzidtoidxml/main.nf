process PSMUTILS_MZIDTOIDXML {
    tag "$meta.id"
    label 'process_single'

    // TODO: switch back to 'quay.io/biocontainers/psm-utils:<version>' once it ships pyopenms (needed by
    // the idXML writer). Until then use the macproqc-helpers image, which includes psm-utils and pyopenms.
    // The sha must be bumped to a build of macproqc-helpers that contains psm-utils.
    container 'ghcr.io/mpc-bioinformatics/macproqc-helpers:sha-local'

    input:
    tuple val(meta), path(mzid)

    output:
    tuple val(meta), path("${prefix}.idXML"), emit: idxml
    tuple val("${task.process}"), val('psm-utils'), eval("python -c 'import psm_utils; print(psm_utils.__version__)'"), topic: versions, emit: versions_psmutils

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    psm_utils convert \\
        $args \\
        --input-filetype mzid \\
        --output-filetype idxml \\
        ${mzid} \\
        ${prefix}.idXML
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.idXML
    """
}
