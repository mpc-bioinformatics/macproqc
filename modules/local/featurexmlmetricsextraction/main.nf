/*
 * Extract the feature metrics (number of features, identified features, charge distributions)
 * from a featureXML file with annotated identifications
 **/
process FEATUREXMLMETRICSEXTRACTION {
    tag "${meta.id}"
    label 'process_single'

    container "ghcr.io/mpc-bioinformatics/macproqc-helpers:sha-ccb2100"

    input:
    tuple val(meta), path(featurexml)

    output:
    tuple val(meta), path("${prefix}.featurexml_metrics.hdf5"), emit: hdf5
    tuple val("${task.process}"), val('macproqc_helpers'), eval('macproqc-helpers --version | sed "s;^macproqc-helpers ;;"'), topic: versions, emit: versions_macproqc_helpers

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    python -m macproqc_helpers collect-metrics-from-featurexml \\
        -featurexml ${featurexml} \\
        -report_up_to_charge ${meta.report_up_to_charge ?: 5} \\
        -out_hdf5 ${prefix}.featurexml_metrics.hdf5 \\
        ${args}
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.featurexml_metrics.hdf5
    """
}
