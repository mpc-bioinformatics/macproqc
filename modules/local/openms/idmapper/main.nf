process OPENMS_IDMAPPER {
    tag "$meta.id"
    label 'process_single'

    container 'quay.io/biocontainers/openms:3.6.0--hc52dbad_0'

    input:
    tuple val(meta), path(featurexml), path(id)

    output:
    tuple val(meta), path("${prefix}.idmapped.featureXML"), emit: featureXML
    tuple val("${task.process}"), val('openms'), eval("IDMapper --help 2>&1 | sed -nE 's/^Version: ([0-9.]+).*/\\1/p'"), topic: versions, emit: versions_openms

    when:
    task.ext.when == null || task.ext.when

    script:
    def args = task.ext.args ?: ''
    prefix = task.ext.prefix ?: "${meta.id}"
    """
    ## Some scores / values are wrongly encoded by some software (e.g. "number of matched peaks" (MS:1001121) as
    ## decimal liek "13.0" in PIA). Remove these possibly erroneous values from the mzid file before mapping.
    sed '/<cvParam .*accession="MS:1001121"/d' ${id} > ${id.baseName}.cleaned.${id.extension}

    IDMapper \\
        -in ${featurexml} \\
        -id ${id.baseName}.cleaned.${id.extension} \\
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
