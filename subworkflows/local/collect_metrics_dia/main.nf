include { DIAUDITOR }             from '../../../modules/local/diauditor/main'
include { MZQCTOHDF5 }            from '../../../modules/local/mzqctohdf5/main'
include { MZMLMETRICSEXTRACTION } from '../../../modules/local/mzmlmetricsextraction/main'
include { COMBINEHDF5 }           from '../../../modules/local/combinehdf5/main'

workflow COLLECT_METRICS_DIA {
    take:
    ch_mzml       // channel: [ val(meta), path(mzml) ] - the DIA runs
    psi_ms_obo    // val: path or URL of the PSI-MS controlled vocabulary (OBO), for the names of the DIAuditor metrics

    main:

    // the DIA metrics (per run and per isolation window) by DIAuditor, as tables and mzQC
    DIAUDITOR(ch_mzml)

    // the DIAuditor metrics (and the metadata of its mzQC) in HDF5 format
    // (the ontology, by default a URL, is downloaded only once per pipeline run and linked into every task;
    // the file name set in modules.config is only for clarity, COMBINEHDF5 stages its inputs separately)
    MZQCTOHDF5(
        DIAUDITOR.out.mzqc,
        channel.value(file(psi_ms_obo, checkIfExists: true))
    )

    // the ID-free mzML metrics not computed by DIAuditor (TIC, base peak, start time; selected in modules.config)
    MZMLMETRICSEXTRACTION(ch_mzml)

    // one HDF5 per run: the DIAuditor metrics are required, the mzML metrics are added if available
    // (their extraction may fail and be ignored with --ignore_failed_runs). The DIAuditor side is
    // packed into one value, as join(remainder: true) pads a missing side with a single null only.
    ch_hdf5_per_run = MZQCTOHDF5.out.hdf5
        .map { meta, hdf5 -> [ meta.id, [ meta, hdf5 ] ] }
        .join(
            MZMLMETRICSEXTRACTION.out.hdf5.map { meta, hdf5 -> [ meta.id, hdf5 ] },
            by: 0,
            remainder: true
        )
        .filter { _id, diauditor, _mzml_hdf5 -> diauditor != null }   // drops runs without DIAuditor metrics
        .map { _id, diauditor, mzml_hdf5 -> [ diauditor[0], mzml_hdf5 ? [ diauditor[1], mzml_hdf5 ] : [ diauditor[1] ] ] }

    COMBINEHDF5(ch_hdf5_per_run)

    emit:
    hdf5         = COMBINEHDF5.out.hdf5              // channel: [ val(meta), path(hdf5) ] - all metrics of a run (exported to mzQC and visualized)
    report       = DIAUDITOR.out.report              // channel: [ val(meta), path(tsv) ] - the DIAuditor metrics of the whole run
    mzqc         = DIAUDITOR.out.mzqc                // channel: [ val(meta), path(mzQC) ] - the DIAuditor metrics in mzQC format
    mzml_metrics = MZMLMETRICSEXTRACTION.out.hdf5    // channel: [ val(meta), path(hdf5) ] - the mzML metrics of a run
}
