process OPENMS_IDMAPPER {
    tag "$meta.id"
    label 'process_single'

    container 'quay.io/biocontainers/openms:3.6.0--hc52dbad_0'

    input:
    tuple val(meta), path(featurexml), path(id)

    output:
    tuple val(meta), path("${prefix}.idmapped.featureXML"), emit: featureXML
    tuple val("${task.process}"), val('openms'), eval("IDMapper --version 2>&1 | sed -n 's/^Version: \\([^ ]*\\).*/\\1/p'"), topic: versions, emit: versions_openms

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    IDMapper \\
        -in ${featurexml} \\
        -id ${id} \\
        -out ${prefix}.idmapped.featureXML \\
        -threads ${task.cpus} \\
        $args
    """

    stub:
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    touch ${prefix}.idmapped.featureXML
    """
}
