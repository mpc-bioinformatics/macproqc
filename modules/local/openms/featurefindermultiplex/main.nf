process OPENMS_FEATUREFINDERMULTIPLEX {
    tag "$meta.id"
    label 'process_medium'

    conda "${moduleDir}/environment.yml"
    container 'quay.io/biocontainers/openms:3.6.0--hc52dbad_0'

    input:
    tuple val(meta), path(mzml)

    output:
    tuple val(meta), path("*.featureXML"), emit: featureXML
    tuple val("${task.process}"), val('openms'), eval("FeatureFinderMultiplex --version 2>&1 | sed -n 's/^Version: \\([^ ]*\\).*/\\1/p'"), topic: versions, emit: versions_openms

    when:
    task.ext.when == null || task.ext.when

    script:
    def args   = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    FeatureFinderMultiplex \\
        -in ${mzml} \\
        -out ${prefix}.featureXML \\
        -threads ${task.cpus} \\
        $args
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.featureXML
    """
}
