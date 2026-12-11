process OPENMS_IDMAPPER {
    tag "$meta.id"
    label 'process_medium'

    conda "${moduleDir}/environment.yml"
    // TODO: copy the exact OpenMS container tag from another nf-core/modules openms module
    container "${ workflow.containerEngine == 'singularity' && !task.ext.singularity_pull_docker_container ?
        'https://depot.galaxyproject.org/singularity/openms:3.4.1--h81ffffe_1' :
        'biocontainers/openms:3.4.1--h81ffffe_1' }"

    input:
    tuple val(meta), path(featurexml), path(idxml)

    output:
    tuple val(meta), path("*.featureXML"), emit: featurexml
    tuple val("${task.process}"), val('openms'), eval("IDMapper --version 2>&1 | sed -n 's/^Version: \\([^ ]*\\).*/\\1/p'"), topic: versions, emit: versions_openms

    when:
    task.ext.when == null || task.ext.when

    script:
    def args   = task.ext.args ?: ''
    def prefix = task.ext.prefix ?: "${meta.id}_with_idents"
    if ("${featurexml}" == "${prefix}.featureXML") error "Input and output names are the same, set prefix in module configuration to disambiguate!"
    """
    IDMapper \\
        -in ${featurexml} \\
        -id ${idxml} \\
        -out ${prefix}.featureXML \\
        -threads ${task.cpus} \\
        $args
    """

    stub:
    def prefix = task.ext.prefix ?: "${meta.id}_with_idents"
    """
    touch ${prefix}.featureXML
    """
}
